package scout

import (
	"fmt"
	"os/exec"
	"strings"
	"testing"

	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

// specscore:verifies feature/scout#ac:score
func TestScore(t *testing.T) {
	th := &starlark.Thread{Name: "scout"}
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	model, err := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean").CombinedOutput()
	if err != nil {
		t.Fatal(string(model), err)
	}
	lines := strings.Split(strings.TrimSpace(string(model)), "\n")
	const kinds = 23
	const settings = 27
	menus := [][]string{
		{"attack", "wait", "road", "attack"}, {"wait", "attack", "road", "wait"},
		{"wait", "road", "attack", "attack"}, {"trade", "wait", "move", "attack"},
		{"settle", "city", "promote", "capture"}, {"wait", "farm", "road", "farm"},
		{"wait", "improve", "farm", "improve"}, {"wait", "farm", "improve", "city"},
		{"discard", "discard", "discard", "discard"}, {"wait", "wall", "road", "wall"},
		{"wait", "progress-play", "progress-play", "trade"}, {"trade", "activate", "promote", "wait"},
		{"wait", "development-buy", "trade", "wait"}, {"wait", "development-buy", "development-play", "wait"},
		{"development-buy", "city", "development-play", "wait"}, {"wait", "settle", "chase", "city"},
	}
	pending := []starlark.Tuple{
		{starlark.Tuple{starlark.String("provider-choice"), starlark.MakeInt(1)}, starlark.Tuple{starlark.String("progress-pass")}},
		{},
	}
	stride := kinds + len(menus) + len(pending)
	if len(lines) != settings*stride {
		t.Fatal(len(lines))
	}
	args := starlark.Tuple{starlark.NewList(nil), starlark.MakeInt(1), starlark.MakeInt(1), starlark.MakeInt(1)}
	if _, err := starlark.Call(th, globals["choose"], args, nil); err == nil {
		t.Fatal("empty accepted")
	}
	args[0] = starlark.Tuple{starlark.Tuple{starlark.String("unknown")}}
	if _, err := starlark.Call(th, globals["choose"], args, nil); err == nil {
		t.Fatal("unknown action accepted")
	}
	scores := map[string]int{}
	positions := map[string]bool{}
	for i, row := range lines {
		if i%stride >= kinds+len(menus) {
			items := pending[i%stride-kinds-len(menus)]
			args[0] = items
			index, err := starlark.Call(th, globals["choose"], append(args, starlark.True), nil)
			if len(items) == 0 {
				if err == nil || row != "pending empty" {
					t.Fatal(row, index, err)
				}
			} else if err != nil || row != "pending "+index.String() {
				t.Fatal(row, index, err)
			}
			continue
		}
		if i%stride >= kinds {
			items := starlark.Tuple{}
			for _, k := range menus[i%stride-kinds] {
				items = append(items, starlark.Tuple{starlark.String(k)})
			}
			args[0] = items
			index, err := starlark.Call(th, globals["choose"], args, nil)
			if err != nil || row != "menu "+index.String() {
				t.Fatal(row, index, err)
			}
			positions[index.String()] = true
			continue
		}
		var l, r, a, n int
		var k string
		if _, err := fmt.Sscan(row, &l, &r, &a, &k, &n); err != nil {
			t.Fatal(err)
		}
		args = starlark.Tuple{starlark.String(k), starlark.MakeInt(l), starlark.MakeInt(r), starlark.MakeInt(a)}
		got, err := starlark.Call(th, globals["score"], args, nil)
		if err != nil || got.String() != fmt.Sprint(n) {
			t.Fatal(row, got, err)
		}
		scores[k] = n
		if i%stride != kinds-1 {
			continue
		}
		if len(scores) != kinds || scores["improve"] != 10 || scores["timber"] != 9 || scores["wait"] != 1 ||
			scores["discard"] != 1 || scores["wall"] != 9 || scores["progress-play"] != 8 || scores["activate"] != scores["promote"] {
			t.Fatal("unexpected action scores", scores)
		}
		for x, xp := range scores {
			for y, yp := range scores {
				args[0] = starlark.Tuple{starlark.Tuple{starlark.String(x)}, starlark.Tuple{starlark.String(y)}}
				index, err := starlark.Call(th, globals["choose"], args, nil)
				want := "0"
				if yp > xp {
					want = "1"
				}
				if err != nil || index.String() != want {
					t.Fatal(row, x, y, index, err)
				}
			}
		}
		scores = map[string]int{}
	}
	if len(positions) != 4 {
		t.Fatal(positions)
	}
}

// specscore:verifies feature/scout#ac:score
func TestImprovementOffers(t *testing.T) {
	th := &starlark.Thread{Name: "scout"}
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for track := 0; track < 3; track++ {
		for other := 0; other < 3; other++ {
			if other == track {
				continue
			}
			for next := 1; next <= 5; next++ {
				for later := 1; later <= 5; later++ {
					menu := starlark.Tuple{
						starlark.Tuple{starlark.String("wait")},
						starlark.Tuple{starlark.String("improve"), starlark.MakeInt(track), starlark.MakeInt(next)},
						starlark.Tuple{starlark.String("farm"), starlark.MakeInt(8)},
						starlark.Tuple{starlark.String("improve"), starlark.MakeInt(other), starlark.MakeInt(later)},
					}
					expectChoice(t, th, globals, menu, 2, 2, 2, 1)
				}
			}
		}
	}
	bold := starlark.Tuple{
		starlark.Tuple{starlark.String("improve"), starlark.MakeInt(1), starlark.MakeInt(2)},
		starlark.Tuple{starlark.String("road"), starlark.MakeInt(17), starlark.MakeInt(22)},
	}
	expectChoice(t, th, globals, bold, 2, 3, 2, 1)
}

func expectChoice(t *testing.T, th *starlark.Thread, g starlark.StringDict, menu starlark.Tuple, level, risk, aggression, want int) {
	t.Helper()
	args := starlark.Tuple{menu, starlark.MakeInt(level), starlark.MakeInt(risk), starlark.MakeInt(aggression)}
	got, err := starlark.Call(th, g["choose"], args, nil)
	if err != nil || got.String() != fmt.Sprint(want) {
		t.Fatalf("choose%v = %v, %v, want %d", args, got, err, want)
	}
}

// specscore:verifies feature/scout#ac:score
func TestPreRoll(t *testing.T) {
	th := &starlark.Thread{Name: "scout"}
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	wait := starlark.Tuple{starlark.String("wait")}
	timber := starlark.Tuple{starlark.String("timber")}
	progress := starlark.Tuple{starlark.String("progress-play"), starlark.String("provider-card")}
	activate := starlark.Tuple{starlark.String("activate"), starlark.MakeInt(19), starlark.MakeInt(3)}
	promote := starlark.Tuple{starlark.String("promote"), starlark.MakeInt(7), starlark.MakeInt(4)}
	for l := 1; l <= 3; l++ {
		for r := 1; r <= 3; r++ {
			for a := 1; a <= 3; a++ {
				expectChoice(t, th, globals, starlark.Tuple{wait}, l, r, a, 0)
				expectChoice(t, th, globals, starlark.Tuple{wait, timber}, l, r, a, 1)
				expectChoice(t, th, globals, starlark.Tuple{wait, progress}, l, r, a, 1)
				expectChoice(t, th, globals, starlark.Tuple{wait, activate, promote}, l, r, a, 1)
				expectChoice(t, th, globals, starlark.Tuple{wait, promote, activate}, l, r, a, 1)
			}
		}
	}
}
