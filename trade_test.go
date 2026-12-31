package scout

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"testing"

	sj "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

type hand [9]int
type object map[string]any
type command []any

// specscore:verifies feature/scout#ac:market
func TestMarketProofs(t *testing.T) {
	source, err := os.ReadFile("pack/Choose.lean")
	if err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command("lean", "-DwarningAsError=true", "--stdin")
	cmd.Stdin = bytes.NewReader(append(source, `
#print axioms Market.once
#print axioms Market.keepSupply
#print axioms Market.lotWidth
#print axioms Market.supplies
#print axioms Board.contestedValue
#print axioms Board.lockedMetropolisUnavailable
#print axioms Market.peerPriceBounds
#print axioms Market.wealthOrdering
#print axioms Market.nextStageImproves
#print axioms Market.priceRespectsCaps
#print axioms Market.premiumRemovesExposure
#print axioms Market.rejectsTiedWin
#print axioms Market.coverShortfall
#print axioms Market.keepFunded
#print axioms Market.preferNonrival
#print axioms Market.preferLowerScore
#print axioms Market.preferCheaper
#print axioms Market.neverOversold
#print axioms Classic.upgradeReturnsSettlement
#print axioms Classic.waitBound
#print axioms Classic.soonerIsBetter
#print axioms Classic.morePointsAreBetter
#print axioms Classic.ownGoalWins
`...))
	report, err := cmd.CombinedOutput()
	const want = "'Market.once' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Market.keepSupply' depends on axioms: [propext, Quot.sound]\n" +
		"'Market.lotWidth' depends on axioms: [propext]\n" +
		"'Market.supplies' does not depend on any axioms\n" +
		"'Board.contestedValue' depends on axioms: [propext]\n" +
		"'Board.lockedMetropolisUnavailable' depends on axioms: [propext]\n" +
		"'Market.peerPriceBounds' depends on axioms: [propext]\n" +
		"'Market.wealthOrdering' depends on axioms: [propext, Quot.sound]\n" +
		"'Market.nextStageImproves' depends on axioms: [propext]\n" +
		"'Market.priceRespectsCaps' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Market.premiumRemovesExposure' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Market.rejectsTiedWin' depends on axioms: [propext, Quot.sound]\n" +
		"'Market.coverShortfall' depends on axioms: [propext, Quot.sound]\n" +
		"'Market.keepFunded' depends on axioms: [propext, Quot.sound]\n" +
		"'Market.preferNonrival' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Market.preferLowerScore' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Market.preferCheaper' depends on axioms: [propext]\n" +
		"'Market.neverOversold' depends on axioms: [propext, Quot.sound]\n" +
		"'Classic.upgradeReturnsSettlement' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Classic.waitBound' depends on axioms: [propext, Quot.sound]\n" +
		"'Classic.soonerIsBetter' depends on axioms: [propext, Quot.sound]\n" +
		"'Classic.morePointsAreBetter' depends on axioms: [propext, Quot.sound]\n" +
		"'Classic.ownGoalWins' depends on axioms: [propext]\n"
	if err != nil || string(report) != want {
		t.Fatalf("unexpected Lean proof audit: %v\n%s", err, report)
	}
}

// specscore:verifies feature/scout#ac:market
func TestTrade(t *testing.T) {
	var inputs, expected bytes.Buffer
	var supply any
	add := func(seat int, mine, rates hand, partners []int, sent int, action string, offer any, want command) {
		kinds := []int{}
		for _, i := range []int{0, 2, 1, 4, 5, 3, 6, 7, 8} {
			if rates[i] != 0 {
				kinds = append(kinds, i)
			}
		}
		menu := []command{}
		if seat == 1 {
			menu = append(menu, command{"wait"}, command{action, 22})
		}
		view := object{"seat": seat, "active": 1, "mine": mine, "partners": partners, "menu": menu,
			"market": object{"rev": 31, "sent": sent, "rates": rates, "kinds": kinds, "offer": offer, "supply": supply}}
		if err := json.NewEncoder(&inputs).Encode(view); err != nil {
			t.Fatal(err)
		}
		if err := json.NewEncoder(&expected).Encode(want); err != nil {
			t.Fatal(err)
		}
	}
	wood, stone := hand{1}, hand{0, 1}
	brick, iron, grain, wool := hand{2: 1}, hand{3: 1}, hand{4: 1}, hand{5: 1}
	cloth := hand{8: 1}
	peers := []int{2, 3}
	ask := command{"offer", 31, wood, stone, peers}
	for _, rate := range []int{2, 3, 4} {
		rates := hand{rate, 4, 4, 0, 4, 4}
		for n := 0; n < 10; n++ {
			mine := hand{n, 1}
			var bank, offer command
			if n >= 2+rate {
				bank = command{"bank", 31, hand{rate}, stone}
			}
			if n >= 3 {
				offer = ask
			}
			add(1, mine, rates, peers, 0, "road", nil, offer)
			add(1, mine, rates, peers, 1, "road", nil, bank)
			add(1, mine, rates, []int{}, 0, "wait", nil, bank)
		}
	}
	base := hand{4, 4, 4, 0, 4, 4}
	// Without peers Scout asks the bank only for a card that it still has.
	for _, left := range []int{0, 1, 3} {
		var bank command
		if left > 0 {
			bank = command{"bank", 31, hand{4}, stone}
		}
		supply = hand{3, left, 3, 0, 3, 3}
		add(1, hand{6, 1}, base, []int{}, 0, "wait", nil, bank)
	}
	supply = nil
	rates := hand{4, 3, 4, 2, 3, 3, 3, 3, 3}
	for _, move := range []string{"settle", "city", "metropolis", "farm", "improve", "wall", "discard", "attack", "defeat", "capture"} {
		add(1, hand{6, 1}, rates, peers, 0, move, nil, nil)
	}
	// Preserve target quantities, resolve equal surpluses by kind and skip
	// disabled resources. Do not spend precious commodities proactively.
	add(1, hand{1, 1, 1, 0, 1, 1}, base, peers, 0, "wait", nil, nil)
	add(1, hand{1, 4, 3}, rates, peers, 0, "wait", nil, command{"offer", 31, stone, wood, peers})
	add(1, hand{3, 5, 1, 1, 2, 1}, rates, peers, 0, "wait", nil, command{"offer", 31, stone, brick, peers})
	add(1, hand{2, 3, 0, 3, 2, 1}, rates, peers, 1, "wait", nil, command{"bank", 31, hand{3: 2}, brick})
	add(1, hand{2, 3, 0, 0, 0, 0, 9, 9, 9}, rates, peers, 0, "wait", nil, nil)
	add(1, hand{2, 4, 2, 0, 2, 1}, rates, peers, 0, "wait", nil, command{"offer", 31, stone, iron, peers})
	add(1, hand{2, 4, 2, 0, 2, 1}, base, peers, 0, "wait", nil, nil)
	// Grain and wool are useful with or without Cities & Knights and Iron World.
	for _, prices := range []hand{base, rates, {4, 4, 4, 0, 4, 4, 4, 4, 4}, {4, 4, 4, 4, 4, 4}} {
		add(1, hand{3, 3, 1, 0, 1, 0}, prices, peers, 0, "wait", nil, command{"offer", 31, wood, grain, peers})
		add(1, hand{2, 3, 3, 0, 2, 0}, prices, peers, 0, "wait", nil, command{"offer", 31, brick, wool, peers})
		add(1, hand{2, 3, 2, 0, 1, 2}, prices, peers, 0, "wait", nil, command{"offer", 31, wool, grain, peers})
	}
	discount := hand{4, 4, 4, 0, 2, 4}
	add(1, hand{2, 3, 2, 0, 4, 0}, discount, peers, 1, "wait", nil, command{"bank", 31, hand{4: 2}, wool})
	add(1, hand{2, 3, 2, 0, 3, 0}, discount, peers, 1, "wait", nil, nil)
	add(1, hand{2, 3, 2, 0, 1, 5}, base, peers, 1, "wait", nil, command{"bank", 31, hand{5: 4}, grain})
	add(1, hand{2, 3, 2, 0, 1, 4}, base, peers, 1, "wait", nil, nil)

	deal := func(give, take hand, replies object) object {
		return object{"peers": peers, "give": give, "take": take, "replies": replies}
	}
	reply := command{"reply", 31, 2, wood, stone}
	for n := 0; n < 5; n++ {
		for size := 1; size <= 4; size++ {
			var want command
			if n > 1 {
				want = reply
			} else {
				want = command{"pass", 31, 2}
			}
			add(2, hand{0, n}, rates, peers, 1, "", deal(wood, hand{0, size}, object{}), want)
		}
	}
	add(2, hand{0, 3}, rates, peers, 1, "", deal(hand{2}, stone, object{}), command{"reply", 31, 2, hand{2}, stone})
	add(2, hand{5: 2}, base, peers, 1, "", deal(grain, wool, object{}), command{"reply", 31, 2, grain, wool})
	add(2, hand{4: 1}, base, peers, 1, "", deal(wool, grain, object{}), command{"pass", 31, 2})
	mixedGive, mixedTake := hand{0: 1, 6: 1}, hand{1: 1, 8: 1}
	mixed := deal(mixedGive, mixedTake, object{})
	add(2, hand{1: 2, 8: 2}, rates, peers, 1, "", mixed, command{"reply", 31, 2, mixedGive, mixedTake})
	add(2, hand{1: 1, 8: 2}, rates, peers, 1, "", mixed, command{"reply", 31, 2, wood, cloth})
	add(2, hand{0, 3}, rates, peers, 1, "", deal(wood, stone, object{"2": nil}), nil)
	add(4, hand{0, 3}, rates, peers, 1, "", mixed, nil)
	add(2, hand{0, 3}, rates, peers, 1, "", nil, nil)
	exact, counter := []hand{wood, stone}, []hand{{2}, stone}
	resolve := func(n int, answers object, want command) {
		add(1, hand{n, 1}, rates, peers, 1, "road", deal(wood, stone, answers), want)
	}
	cancel, accept := command{"cancel", 31}, command{"accept", 31, 2}
	resolve(4, object{"2": exact}, nil)
	resolve(4, object{"2": nil, "3": nil}, cancel)
	resolve(4, object{"2": exact, "3": exact}, accept)
	first := deal(wood, stone, object{"2": exact, "3": exact})
	first["peers"] = []int{3, 2}
	add(1, hand{3, 1}, rates, []int{3, 2}, 1, "road", first, command{"accept", 31, 3})
	resolve(3, object{"2": []hand{wood, {0, 2}}, "3": nil}, accept)
	resolve(4, object{"2": counter, "3": exact}, command{"accept", 31, 3})
	resolve(4, object{"2": counter, "3": nil}, accept)
	resolve(3, object{"2": counter, "3": nil}, cancel)
	resolve(6, object{"2": []hand{{4}, stone}, "3": []hand{wood, {0, 0, 1}}}, cancel)
	resolve(6, object{"2": []hand{{0, 0, 1}, stone}, "3": nil}, cancel)
	wild := deal(hand{}, hand{}, object{})
	wild["flex"] = []int{2, 2}
	add(2, hand{0, 2, 2}, base, peers, 1, "", wild, command{"reply", 31, 2, hand{2}, hand{0, 1, 1}})
	add(2, hand{0, 2}, base, peers, 1, "", wild, command{"pass", 31, 2})
	wild = deal(wood, hand{}, object{})
	wild["flex"] = []int{0, 1}
	add(2, hand{5, 2}, base, peers, 1, "", wild, reply)
	wild = deal(hand{}, wood, object{})
	wild["flex"] = []int{2, 0}
	add(2, hand{2}, base, peers, 1, "", wild, command{"reply", 31, 2, hand{0, 0, 2}, wood})
	runTrades(t, inputs.Bytes(), expected.Bytes())
}

func runTrades(t *testing.T, inputs, expected []byte) {
	t.Helper()
	cmd := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean", "market")
	cmd.Stdin = bytes.NewReader(inputs)
	model, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("Lean: %v\n%s", err, model)
	}
	lines := func(b []byte) [][]byte { return bytes.Split(bytes.TrimSpace(b), []byte("\n")) }
	views, want, lean := lines(inputs), lines(expected), lines(model)
	if len(views) != 168 || len(want) != len(views) || len(lean) != len(views) {
		t.Fatalf("inputs=%d expected=%d Lean=%d", len(views), len(want), len(lean))
	}
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	decode, _ := sj.Module.Attr("decode")
	encode, _ := sj.Module.Attr("encode")
	for i, raw := range views {
		if !bytes.Equal(lean[i], want[i]) {
			t.Fatalf("view %s: Lean %s want %s", raw, lean[i], want[i])
		}
		for n := 0; n < 27; n++ {
			thread := &starlark.Thread{Name: fmt.Sprintf("trade %d", i)}
			thread.SetMaxExecutionSteps(100000)
			call := func(fn starlark.Value, args ...starlark.Value) starlark.Value {
				t.Helper()
				result, err := starlark.Call(thread, fn, starlark.Tuple(args), nil)
				if err != nil {
					t.Fatalf("view %s: %v", raw, err)
				}
				return result
			}
			view := call(decode, starlark.String(raw))
			view.Freeze()
			output := call(globals["trade"], view, starlark.MakeInt(1+n/9), starlark.MakeInt(1+(n/3)%3), starlark.MakeInt(1+n%3))
			actual := call(encode, output).(starlark.String)
			if string(actual) != string(want[i]) {
				t.Fatalf("view %s: Starlark %s want %s", raw, actual, want[i])
			}
		}
	}
}
