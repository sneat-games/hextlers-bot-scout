package scout

import (
	"encoding/json"
	"os/exec"
	"strings"
	"testing"

	sj "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

func marketBoard(player, home int, connected bool) object {
	edges := [][2]int{{0, 3}, {2, 3}, {2, 5}, {4, 5}, {4, 6}, {5, 6}, {3, 7}}
	roads := [][3]int{}
	if connected {
		roads = append(roads, [3]int{0, 3, player}, [3]int{2, 3, player})
	}
	sites := [][2]int{{player, home}, {0, 0}, {0, 0}, {0, 0}, {2, 1}, {0, 0}, {0, 0}, {0, 0}}
	return object{
		"player": player, "sites": sites, "edges": edges, "roads": roads, "opening": false, "stock": 11,
		"income": [][]command{{{0, 8, false}, {1, 9, false}, {5, 4, false}}, {}, {{0, 8, false}, {1, 9, false}, {2, 11, false}}, {}, {}, {}, {}, {}},
	}
}

func scoutCosts() object {
	return object{"road": []int{1, 0, 1, 0, 0, 0}, "settle": []int{1, 0, 1, 0, 1, 1}, "city": []int{0, 3, 0, 0, 2, 0}}
}

func publicView(board object, mine hand, totals, peers []int) object {
	return object{
		"seat": board["player"], "active": 1, "partners": peers, "mine": mine, "menu": []command{{"wait"}},
		"totals": totals, "scores": []int{0, 2, 3, 4, 5}, "limits": []int{0, 7, 7, 7, 7}, "goal": 10,
		"board": board, "cost": scoutCosts(), "market": object{
			"rev": 31, "sent": 0, "offer": nil, "rates": hand{4, 4, 4, 0, 4, 4}, "kinds": []int{0, 2, 1, 4, 5},
		},
	}
}

func publicOffer(view object, give, take hand, peers []int, replies object) {
	market := view["market"].(object)
	market["sent"] = 1
	market["offer"] = object{"give": give, "take": take, "peers": peers, "replies": replies}
}

func publicScript(t *testing.T) func(string, any, any, int) (string, uint64) {
	t.Helper()
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	decode, _ := sj.Module.Attr("decode")
	encode, _ := sj.Module.Attr("encode")
	return func(fn string, view, board any, difficulty int) (string, uint64) {
		t.Helper()
		thread := &starlark.Thread{Name: fn}
		thread.SetMaxExecutionSteps(100000)
		call := func(f starlark.Value, args ...starlark.Value) starlark.Value {
			t.Helper()
			v, err := starlark.Call(thread, f, starlark.Tuple(args), nil)
			if err != nil {
				if fn == "choose" && strings.Contains(err.Error(), `key "unknown" not in dict`) {
					return starlark.String("rejected unknown action")
				}
				t.Fatal(err)
			}
			return v
		}
		value := func(x any) starlark.Value {
			t.Helper()
			data, err := json.Marshal(x)
			if err != nil {
				t.Fatal(err)
			}
			v := call(decode, starlark.String(data))
			v.Freeze()
			return v
		}
		args := []starlark.Value{value(view), starlark.MakeInt(difficulty), starlark.MakeInt(2), starlark.MakeInt(2)}
		if fn == "choose" {
			args = append(args, starlark.False, value(board))
		}
		return string(call(encode, call(globals[fn], args...)).(starlark.String)), thread.ExecutionSteps()
	}
}

func checkPublicTrade(t *testing.T, run func(string, any, any, int) (string, uint64), view object, want command) {
	t.Helper()
	expected, err := json.Marshal(want)
	if err != nil {
		t.Fatal(err)
	}
	if got, steps := run("trade", view, nil, 2); got != string(expected) {
		t.Fatalf("got %s, want %s (%d steps)", got, expected, steps)
	}
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketPostsBaskets(t *testing.T) {
	run := publicScript(t)
	peers := []int{2}
	wood, wool := hand{0: 1}, hand{5: 1}
	for _, tc := range []struct {
		name             string
		mine, give, take hand
		total, handSize  int
	}{
		{"one for one", hand{5, 0, 1, 0, 1}, wood, wool, 7, 7},
		{"modest opening when Scout is richer", hand{5, 0, 1, 0, 1}, wood, wool, 7, 3},
		{"one for two when partner is rich", hand{5, 0, 1}, wood, hand{4: 1, 5: 1}, 6, 10},
		{"one for two when equally rich", hand{5, 0, 1}, wood, hand{4: 1, 5: 1}, 6, 6},
		{"one for two when Scout is rich", hand{5, 0, 1}, wood, hand{4: 1, 5: 1}, 6, 2},
		{"one for two without spending scarce grain", hand{1: 2, 4: 3, 5: 3}, wool, hand{0: 1, 2: 1}, 8, 3},
	} {
		t.Run(tc.name, func(t *testing.T) {
			view := publicView(marketBoard(1, 2, true), tc.mine, []int{0, tc.total, tc.handSize}, peers)
			checkPublicTrade(t, run, view, command{"offer", 31, tc.give, tc.take, peers})
		})
	}
	t.Run("two for three with two kinds on each side", func(t *testing.T) {
		view := publicView(marketBoard(1, 1, false), hand{1, 2, 1}, []int{0, 4, 10}, peers)
		want := command{"offer", 31, hand{0: 1, 2: 1}, hand{1: 1, 4: 2}, peers}
		checkPublicTrade(t, run, view, want)
		market := view["market"].(object)
		market["sent"] = 1
		checkPublicTrade(t, run, view, nil)
		market["sent"] = 0
		view["other_hands"] = []hand{{}, {}, {0, 1, 0, 0, 0, 9}}
		checkPublicTrade(t, run, view, want)
		view["other_hands"] = []hand{{}, {}, {10}}
		checkPublicTrade(t, run, view, want)
	})
	t.Run("accessible bank price beats worse peer and respects reserve", func(t *testing.T) {
		view := publicView(marketBoard(1, 2, true), hand{5, 0, 1, 0, 1}, []int{0, 7, 3}, peers)
		view["market"].(object)["rates"] = hand{2, 4, 4, 0, 4, 4}
		checkPublicTrade(t, run, view, command{"offer", 31, wood, wool, peers})
		view["market"].(object)["sent"] = 1
		checkPublicTrade(t, run, view, command{"bank", 31, hand{2}, wool})
		view["partners"] = []int{}
		checkPublicTrade(t, run, view, command{"bank", 31, hand{2}, hand{1: 1}})
	})
	t.Run("seven and outstanding build suppress publication", func(t *testing.T) {
		view := publicView(marketBoard(1, 2, true), hand{6, 0, 1, 0, 1}, []int{0, 8, 4}, peers)
		for _, move := range []command{{"discard", 0}, {"settle", 2}, {"city", 0}} {
			view["menu"] = []command{{"wait"}, move}
			checkPublicTrade(t, run, view, nil)
		}
	})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketProgressivePrices(t *testing.T) {
	run := publicScript(t)
	peers := []int{2}
	for _, tc := range []struct {
		name             string
		mine, take       hand
		ownHome, partner int
		gives            []hand
	}{
		{"wool after a failed equal-hands opening", hand{1, 2, 1, 0, 1}, hand{5: 1}, 2, 5, []hand{{1: 1}, {1: 2}}},
		{"rich Scout improves at each mixed shortage attempt", hand{1: 2, 4: 3, 5: 3}, hand{0: 1, 2: 1}, 2, 3, []hand{{5: 1}, {1: 1, 5: 1}, {1: 1, 5: 2}}},
		{"three upgrade cards with mixed payment", hand{1, 2, 2}, hand{1: 1, 4: 2}, 1, 5, []hand{{0: 1, 2: 1}, {0: 1, 2: 2}}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			view := publicView(marketBoard(1, tc.ownHome, tc.ownHome == 2), tc.mine, []int{0, 0, tc.partner}, peers)
			market := view["market"].(object)
			for attempt, give := range tc.gives {
				market["sent"], market["rev"] = attempt, 31+attempt*3
				market["offer"] = nil
				checkPublicTrade(t, run, view, command{"offer", 31 + attempt*3, give, tc.take, peers})
				market["sent"], market["rev"] = attempt+1, 33+attempt*3
				market["offer"] = object{"give": give, "take": tc.take, "peers": peers, "replies": object{"2": nil}}
				checkPublicTrade(t, run, view, command{"cancel", 33 + attempt*3})
			}
			market["offer"] = nil
			checkPublicTrade(t, run, view, nil)
			market["sent"], market["used"] = 1, []int{3}
			checkPublicTrade(t, run, view, nil)
		})
	}
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketResolvesBaskets(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(1, 1, true)
	roads := board["roads"].([][3]int)
	board["roads"] = append(roads, [3]int{4, 5, 2}, [3]int{2, 5, 2})
	peers := []int{2, 3, 4}
	view := publicView(board, hand{4, 3, 1, 0, 1}, []int{0, 9, 6, 6, 6}, peers)
	view["scores"] = []int{0, 7, 2, 5, 3}
	wood, grain := hand{0: 1}, hand{4: 1}
	exact := []hand{wood, grain}
	publicOffer(view, wood, grain, peers, object{"2": exact, "3": exact, "4": exact})
	checkPublicTrade(t, run, view, command{"accept", 31, 4})
	view["scores"] = []int{0, 7, 2, 2, 2}
	checkPublicTrade(t, run, view, command{"accept", 31, 3})
	board["roads"] = roads
	view["scores"] = []int{0, 7, 2, 5, 3}
	publicOffer(view, wood, grain, []int{4, 3, 2}, object{"2": exact, "3": exact, "4": exact})
	checkPublicTrade(t, run, view, command{"accept", 31, 2})
	publicOffer(view, wood, grain, peers, object{"2": []hand{{2}, grain}, "3": nil, "4": exact})
	checkPublicTrade(t, run, view, command{"accept", 31, 4})
	publicOffer(view, wood, grain, peers, object{"2": exact, "3": exact})
	checkPublicTrade(t, run, view, nil)
	board["roads"] = append(roads, [3]int{4, 5, 2}, [3]int{2, 5, 2})
	view["mine"] = hand{5, 3, 2, 0, 2}
	publicOffer(view, wood, grain, peers, object{"2": exact, "3": exact, "4": exact})
	checkPublicTrade(t, run, view, command{"accept", 31, 4})

	t.Run("claim victory now unless a better bank rate is available", func(t *testing.T) {
		view := publicView(marketBoard(1, 2, true), hand{4, 0, 1, 0, 1}, []int{0, 6, 7}, []int{2})
		board := view["board"].(object)
		board["roads"] = append(board["roads"].([][3]int), [3]int{4, 5, 2}, [3]int{2, 5, 2})
		view["scores"] = []int{0, 9, 9}
		wool := hand{5: 1}
		publicOffer(view, wood, wool, []int{2}, object{"2": []hand{{3}, wool}})
		checkPublicTrade(t, run, view, command{"accept", 31, 2})
		view["scores"] = []int{0, 9, 10}
		checkPublicTrade(t, run, view, command{"cancel", 31})
		view["scores"] = []int{0, 8, 9}
		publicOffer(view, wood, wool, []int{2}, object{"2": []hand{wood, wool}})
		checkPublicTrade(t, run, view, command{"cancel", 31})
		view["scores"] = []int{0, 9, 9}
		view["market"].(object)["offer"], view["market"].(object)["sent"] = nil, 2
		checkPublicTrade(t, run, view, command{"offer", 31, hand{3}, wool, []int{2}})
		publicOffer(view, wood, wool, []int{2}, object{"2": []hand{{3}, wool}})
		for _, rate := range []int{2, 3} {
			view["market"].(object)["rates"] = hand{rate, 4, 4, 0, 4, 4}
			checkPublicTrade(t, run, view, command{"cancel", 31})
		}
	})
	t.Run("buy mixed shortage with a different but affordable counter", func(t *testing.T) {
		view := publicView(marketBoard(1, 1, false), hand{1, 2, 2}, []int{0, 5, 10}, []int{2})
		want := hand{1: 1, 4: 2}
		publicOffer(view, hand{0: 1, 2: 1}, want, []int{2}, object{"2": []hand{{2: 2}, want}})
		checkPublicTrade(t, run, view, command{"accept", 31, 2})
		publicOffer(view, hand{0: 1, 2: 1}, want, []int{2}, object{"2": []hand{{2: 3}, want}})
		checkPublicTrade(t, run, view, command{"cancel", 31})
	})
	t.Run("expansion city can win with a metropolis", func(t *testing.T) {
		board := marketBoard(1, 2, true)
		board["sites"].([][2]int)[4] = [2]int{2, 2}
		view := publicView(board, hand{4, 0, 1, 0, 1}, []int{0, 6, 6}, []int{2})
		view["scores"] = []int{0, 5, 7}
		view["cost"].(object)["metropolis"] = []int{2, 4, 0, 0, 0, 0}
		wool := hand{5: 1}
		publicOffer(view, wood, wool, []int{2}, object{"2": []hand{wood, wool}})
		board["mode"] = "expansion"
		checkPublicTrade(t, run, view, command{"cancel", 31})
		board["mode"] = "standard"
		checkPublicTrade(t, run, view, command{"accept", 31, 2})
	})
	t.Run("total and useful kinds cannot fund a rival settlement", func(t *testing.T) {
		board := marketBoard(1, 1, false)
		board["sites"].([][2]int)[4] = [2]int{2, 2}
		board["roads"] = [][3]int{{4, 5, 2}, {2, 5, 2}}
		view := publicView(board, hand{1: 2, 4: 1, 5: 6}, []int{0, 9, 3}, []int{2})
		view["scores"] = []int{0, 4, 7}
		give, take := hand{5: 3}, hand{1: 1, 4: 1}
		view["market"].(object)["sent"] = 2
		checkPublicTrade(t, run, view, command{"offer", 31, give, take, []int{2}})
		publicOffer(view, give, take, []int{2}, object{"2": []hand{give, take}})
		checkPublicTrade(t, run, view, command{"accept", 31, 2})
	})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketResponder(t *testing.T) {
	run := publicScript(t)
	view := publicView(marketBoard(2, 2, true), hand{1, 0, 1, 0, 1, 1}, []int{0, 6, 4}, []int{})
	view["board"].(object)["sites"].([][2]int)[1] = [2]int{2, 1}
	view["board"].(object)["sites"].([][2]int)[4] = [2]int{1, 1}
	delete(view, "menu")
	delete(view["market"].(object), "rates")
	stone, wool := hand{1: 3}, hand{5: 1}
	publicOffer(view, stone, wool, []int{2}, object{})
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
	view["mine"], view["totals"] = hand{1, 0, 1, 0, 1, 2}, []int{0, 6, 5}
	checkPublicTrade(t, run, view, command{"reply", 31, 2, stone, wool})
	view["mine"], view["totals"] = hand{1, 2, 1, 0, 1, 2}, []int{0, 6, 7}
	checkPublicTrade(t, run, view, command{"reply", 31, 2, stone, wool})
	publicOffer(view, hand{1: 2}, wool, []int{2}, object{})
	checkPublicTrade(t, run, view, command{"reply", 31, 2, hand{1: 1}, wool})
	view["limits"] = []int{0, 7, 9}
	checkPublicTrade(t, run, view, command{"reply", 31, 2, hand{1: 2}, wool})
	board := view["board"].(object)
	board["roads"] = append(board["roads"].([][3]int), [3]int{4, 5, 1}, [3]int{2, 5, 1})
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
	publicOffer(view, stone, wool, []int{3}, object{})
	checkPublicTrade(t, run, view, nil)
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketCounterCompletesUpgrade(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(2, 1, false)
	board["sites"].([][2]int)[4] = [2]int{1, 1}
	view := publicView(board, hand{2, 3, 0, 0, 1}, []int{0, 6, 6}, []int{})
	wool, wood, grain := hand{5: 1}, hand{0: 1}, hand{4: 1}
	publicOffer(view, wool, wood, []int{2}, object{})
	checkPublicTrade(t, run, view, command{"reply", 31, 2, grain, wood})
	view["mine"] = hand{0, 3, 0, 0, 1}
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketOwnMetropolisUnlock(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(1, 2, false)
	board["mode"] = "expansion"
	board["sites"].([][2]int)[4] = [2]int{2, 2}
	view := publicView(board, hand{1, 4, 0, 0, 0, 2}, []int{0, 7, 5}, []int{2})
	view["scores"] = []int{0, 9, 9}
	view["cost"].(object)["metropolis"] = []int{2, 4, 0, 0, 0, 0}
	wool, wood := hand{5: 1}, hand{0: 1}
	checkPublicTrade(t, run, view, nil)
	for _, tc := range []struct {
		mode     string
		unlocked bool
		doesWin  bool
	}{{"expansion", false, false}, {"standard", true, false}, {"expansion", true, true}} {
		board["mode"], board["metropolisUnlocked"] = tc.mode, tc.unlocked
		view["market"].(object)["sent"], view["market"].(object)["offer"] = 0, nil
		var opening command
		resolution := command{"cancel", 31}
		if tc.doesWin {
			opening = command{"offer", 31, wool, wood, []int{2}}
			resolution = command{"accept", 31, 2}
		}
		checkPublicTrade(t, run, view, opening)
		publicOffer(view, wool, wood, []int{2}, object{"2": []hand{wool, wood}})
		checkPublicTrade(t, run, view, resolution)
	}
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketReserveScarceExpansionGrain(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(2, 1, true)
	board["mode"] = "expansion"
	board["sites"].([][2]int)[4] = [2]int{1, 1}
	board["income"].([][]command)[0] = []command{{0, 6, false}, {2, 8, false}}
	view := publicView(board, hand{4: 2}, []int{0, 5, 2}, []int{})
	brick, grain := hand{2: 1}, hand{4: 1}
	publicOffer(view, brick, grain, []int{2}, object{})
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
	view["mine"], view["totals"] = hand{0: 1, 4: 2, 5: 1}, []int{0, 5, 4}
	checkPublicTrade(t, run, view, command{"reply", 31, 2, brick, grain})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketCounterCeiling(t *testing.T) {
	run := publicScript(t)
	peers := []int{2}
	view := publicView(marketBoard(1, 2, true), hand{5, 0, 1}, []int{0, 6, 6}, peers)
	wood, want := hand{0: 1}, hand{4: 1, 5: 1}
	publicOffer(view, wood, want, peers, object{"2": []hand{{3}, want}})
	checkPublicTrade(t, run, view, command{"cancel", 31})
	view["totals"] = []int{0, 6, 3}
	checkPublicTrade(t, run, view, command{"accept", 31, 2})
	view["totals"] = []int{0, 6, 6}
	publicOffer(view, wood, want, peers, object{"2": []hand{{2}, want}})
	checkPublicTrade(t, run, view, command{"accept", 31, 2})

	t.Run("actual discard limit governs both raise and counter", func(t *testing.T) {
		board := marketBoard(1, 2, true)
		board["mode"] = "expansion"
		board["sites"].([][2]int)[1] = [2]int{1, 2}
		board["income"].([][]command)[1] = []command{{4, 6, false}}
		view := publicView(board, hand{1: 2, 4: 3, 5: 3}, []int{0, 8, 8}, peers)
		want, quoted, selected := hand{0: 1, 2: 1}, hand{4: 2, 5: 1}, hand{1: 1, 5: 2}
		market := view["market"].(object)
		market["sent"] = 2
		checkPublicTrade(t, run, view, command{"offer", 31, selected, want, peers})
		publicOffer(view, hand{5: 1}, want, peers, object{"2": []hand{quoted, want}})
		checkPublicTrade(t, run, view, command{"accept", 31, 2})
		larger := hand{0: 1, 2: 2}
		publicOffer(view, hand{5: 1}, want, peers, object{"2": []hand{quoted, larger}})
		checkPublicTrade(t, run, view, command{"cancel", 31})
		view["limits"] = []int{0, 9, 7}
		publicOffer(view, hand{5: 1}, want, peers, object{"2": []hand{quoted, want}})
		checkPublicTrade(t, run, view, command{"cancel", 31})
		market["offer"], market["sent"] = nil, 2
		checkPublicTrade(t, run, view, nil)
	})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketLeaderSafety(t *testing.T) {
	run := publicScript(t)
	twoCards, wool := hand{0: 2}, hand{5: 1}
	wood := hand{0: 1}
	for _, goal := range []int{4, 10, 13} {
		view := publicView(marketBoard(1, 2, true), hand{5, 0, 1, 0, 1}, []int{0, 7, 6, 6}, []int{2, 3})
		view["goal"], view["scores"] = goal, []int{0, 1, goal - 1, 1}
		checkPublicTrade(t, run, view, command{"offer", 31, wood, wool, []int{3}})
		publicOffer(view, wood, wool, []int{2, 3}, object{"2": []hand{wood, wool}, "3": nil})
		checkPublicTrade(t, run, view, command{"cancel", 31})
		view["market"].(object)["offer"] = nil
		checkPublicTrade(t, run, view, command{"offer", 31, twoCards, wool, []int{3}})
		publicOffer(view, twoCards, wool, []int{2, 3}, object{"2": []hand{wood, wool}, "3": []hand{twoCards, wool}})
		checkPublicTrade(t, run, view, command{"accept", 31, 3})
	}
	view := publicView(marketBoard(1, 2, true), hand{5, 0, 1, 0, 1}, []int{0, 7, 6, 6}, []int{2, 3})
	view["scores"] = []int{0, 2, 8, 5}
	checkPublicTrade(t, run, view, command{"offer", 31, wood, wool, []int{3}})
	view["scores"] = []int{0, 2, 7, 7}
	checkPublicTrade(t, run, view, command{"offer", 31, wood, wool, []int{2, 3}})
	view["scores"] = []int{0, 2, 3, 2}
	checkPublicTrade(t, run, view, command{"offer", 31, wood, wool, []int{2, 3}})
	view["scores"] = []int{0, 4, 7, 3}
	publicOffer(view, wood, wool, []int{2, 3}, object{"2": []hand{wood, wool}, "3": nil})
	checkPublicTrade(t, run, view, command{"cancel", 31})
	view["market"].(object)["sent"] = 2
	checkPublicTrade(t, run, view, command{"accept", 31, 2})

	fallback := publicView(marketBoard(1, 2, false), hand{7}, []int{0, 7, 6}, []int{2})
	fallback["scores"] = []int{0, 9, 9}
	stone := hand{1: 1}
	checkPublicTrade(t, run, fallback, command{"bank", 31, hand{4}, stone})
	publicOffer(fallback, wood, stone, []int{2}, object{"2": []hand{wood, stone}})
	checkPublicTrade(t, run, fallback, command{"cancel", 31})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketOpponentCost(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(2, 2, false)
	board["sites"].([][2]int)[4] = [2]int{1, 1}
	view := publicView(board, hand{4: 3}, []int{0, 4, 3}, []int{})
	view["scores"] = []int{0, 7, 5}
	grain, wool := hand{4: 1}, hand{5: 1}
	publicOffer(view, wool, grain, []int{2}, object{})
	checkPublicTrade(t, run, view, command{"reply", 31, 2, wool, grain})
	view["opponentCost"] = object{"city": []int{0, 3, 0, 0, 1, 0}}
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
	view["scores"] = []int{0, 9, 9}
	delete(view, "opponentCost")
	checkPublicTrade(t, run, view, command{"pass", 31, 2})
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketResourceValue(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(1, 2, true)
	income := board["income"].([][]command)
	common := []command{{0, 6, false}, {1, 6, false}, {4, 6, false}, {5, 6, false}}
	income[0] = common
	peers := []int{2}
	view := publicView(board, hand{2: 1, 4: 2, 5: 2}, []int{0, 5, 5}, peers)
	wo, gr, st := hand{5: 1}, hand{4: 1}, hand{1: 1}
	wood := hand{0: 1}
	checkPublicTrade(t, run, view, command{"offer", 31, wo, wood, peers})
	income[0] = common[:3]
	checkPublicTrade(t, run, view, command{"offer", 31, gr, wood, peers})
	income[0] = common
	view["mine"] = hand{1: 1, 2: 1, 4: 3, 5: 1}
	checkPublicTrade(t, run, view, command{"offer", 31, gr, wood, peers})
	board["mode"] = "expansion"
	checkPublicTrade(t, run, view, command{"offer", 31, st, wood, peers})
	board["mode"] = "standard"
	view["mine"], view["market"].(object)["sent"] = hand{1: 1, 2: 1, 4: 1, 5: 2}, 1
	checkPublicTrade(t, run, view, command{"offer", 31, hand{1: 1, 5: 1}, wood, peers})
	income[0] = common[:3]
	checkPublicTrade(t, run, view, nil)
}

// specscore:verifies feature/scout#ac:score
func TestPublicDevelopment(t *testing.T) {
	run := publicScript(t)
	board := marketBoard(1, 2, true)
	board["sites"].([][2]int)[1] = [2]int{1, 1}
	board["cost"] = scoutCosts()
	income := board["income"].([][]command)
	safeCity := []command{{0, 8, false}, {1, 9, false}, {5, 4, false}}
	safeSite := []command{{0, 8, false}, {1, 9, false}, {2, 11, false}}
	income[0], income[1], income[2] = []command{{4, 10, false}, {2, 2, false}, {0, 6, false}}, safeCity, safeSite
	menu := []command{{"wait"}, {"settle", 2}, {"city", 1}}
	check := func(want string) {
		t.Helper()
		for level := 1; level <= 3; level++ {
			if got, steps := run("choose", menu, board, level); got != want {
				t.Fatalf("level %d, got %s want %s (%d steps)", level, got, want, steps)
			}
		}
	}
	check("2")
	roads := board["roads"].([][3]int)
	board["roads"] = append(roads, [3]int{4, 5, 2}, [3]int{2, 5, 2})
	check("1")
	edges := board["edges"]
	board["edges"] = [][2]int{{0, 3}, {2, 3}, {2, 5}, {4, 6}, {5, 6}, {3, 7}}
	board["roads"] = append(roads, [3]int{4, 6, 2}, [3]int{5, 6, 2})
	check("1")
	board["edges"] = edges
	board["roads"] = append(roads, [3]int{3, 7, 2})
	check("2")
	board["roads"] = roads
	income[0] = []command{{5, 4, false}, {4, 12, false}, {1, 3, false}}
	check("1")
	income[1], income[2] = []command{{5, 9, false}, {4, 6, false}, {4, 5, false}}, []command{{0, 11, false}, {5, 9, false}}
	check("2")
	income[1], income[2] = income[2], income[1]
	check("1")
	board["scores"], board["goal"] = []int{0, 9, 2}, 10
	menu = []command{{"wait"}, {"unknown"}, {"settle", 2}}
	check(`"rejected unknown action"`)
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketPriceModel(t *testing.T) {
	model, err := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean", "public-prices").CombinedOutput()
	if err != nil {
		t.Fatalf("Lean: %v\n%s", err, model)
	}
	prices := strings.Fields(string(model))
	if len(prices) != 3*11*11 {
		t.Fatalf("Lean returned %d prices", len(prices))
	}
	thread := &starlark.Thread{Name: "public price model"}
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	i := 0
	for wanted := 1; wanted <= 3; wanted++ {
		for ours := 0; ours <= 10; ours++ {
			for theirs := 0; theirs <= 10; theirs++ {
				args := starlark.Tuple{starlark.MakeInt(wanted), starlark.MakeInt(ours), starlark.MakeInt(theirs)}
				actual, err := starlark.Call(thread, globals["_peer_price"], args, nil)
				if err != nil || actual.String() != prices[i] {
					t.Fatalf("price %v: got %v (%v), Lean %s", args, actual, err, prices[i])
				}
				i++
			}
		}
	}
}

// specscore:verifies feature/scout#ac:market
func TestPublicMarketBudget(t *testing.T) {
	run := publicScript(t)
	sites := make([][2]int, 54)
	income := make([][]command, 54)
	edges := make([][2]int, 0, 72)
	roads := make([][3]int, 0, 28)
	for i := range sites {
		income[i] = []command{{0, 8, true}, {1, 9, true}, {2, 11, false}}
		edges = append(edges, [2]int{i, (i + 1) % 54})
		if i < 18 {
			edges = append(edges, [2]int{i, i + 27})
		}
		if i%2 == 0 {
			roads = append(roads, [3]int{i, i + 1, 1 + i/2%4})
		}
	}
	for seat := 1; seat <= 4; seat++ {
		sites[2*(seat-1)] = [2]int{seat, 1}
	}
	board := object{"player": 1, "sites": sites, "income": income, "edges": edges, "roads": roads, "opening": false, "stock": 11}
	peers := []int{2, 3, 4}
	view := publicView(board, hand{5, 0, 1}, []int{0, 6, 6, 6, 6}, peers)
	want := command{"offer", 31, hand{1}, hand{4: 1, 5: 1}, peers}
	checkPublicTrade(t, run, view, want)
	_, steps := run("trade", view, nil, 2)
	// Leave ample room for host projection and validation in its own budget.
	if steps > 30000 {
		t.Fatalf("public board and market used %d Starlark steps", steps)
	}
	t.Logf("54-corner public market used %d Starlark steps", steps)
}
