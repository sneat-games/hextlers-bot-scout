package scout

import (
	"fmt"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
	"os/exec"
	"strings"
	"testing"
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
	const kinds = 15
	const settings = 27
	menus := [][]string{
		{"attack", "wait", "road", "attack"}, {"wait", "attack", "road", "wait"},
		{"wait", "road", "attack", "attack"}, {"trade", "wait", "move", "attack"},
		{"settle", "city", "promote", "capture"}, {"wait", "farm", "road", "farm"},
		{"wait", "improve", "farm", "improve"}, {"wait", "farm", "improve", "city"},
	}
	stride := kinds + len(menus)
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
		if len(scores) != kinds || scores["improve"] != 10 {
			t.Fatal("missing actions")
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
		for next := 1; next <= 5; next++ {
			menu := starlark.Tuple{
				starlark.Tuple{starlark.String("wait")},
				starlark.Tuple{starlark.String("improve"), starlark.MakeInt(track), starlark.MakeInt(next)},
				starlark.Tuple{starlark.String("farm"), starlark.MakeInt(8)},
				starlark.Tuple{starlark.String("improve"), starlark.MakeInt((track + 1) % 3), starlark.MakeInt(1)},
			}
			index, err := starlark.Call(th, globals["choose"], starlark.Tuple{menu, starlark.MakeInt(2), starlark.MakeInt(2), starlark.MakeInt(2)}, nil)
			if err != nil || index.String() != "1" {
				t.Fatal(menu, index, err)
			}
		}
	}
}
