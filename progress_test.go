package scout

import (
	"encoding/json"
	"slices"
	"testing"

	sj "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

// The engine supplies the official route scorer. Use a small independent
// exhaustive oracle for the hand-built routes in these policy fixtures.
const routeOracle = `
def fixture_route(roads, sites, seat):
    links = [[] for _ in sites]
    for i, (a, b, owner) in enumerate(roads):
        if owner == seat:
            links[a].append((b, i))
            links[b].append((a, i))
    longest = 0
    for start in range(len(sites)):
        todo = [(start, 0, 0)]
        for _ in range(512):
            if not todo:
                break
            here, used, length = todo.pop()
            longest = max(longest, length)
            if not length or sites[here][0] in (0, seat):
                todo.extend([(v, used | (1 << edge), length + 1) for v, edge in links[here] if not used & (1 << edge)])
        if todo:
            fail("fixture trails exceed the oracle budget")
    return longest
`

func progressScript(t *testing.T) (starlark.StringDict, starlark.Value) {
	t.Helper()
	options := &syntax.FileOptions{}
	globals, err := starlark.ExecFileOptions(options, &starlark.Thread{}, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	oracle, err := starlark.ExecFileOptions(options, &starlark.Thread{}, "fixture_route.star", routeOracle, nil)
	if err != nil {
		t.Fatal(err)
	}
	return globals, oracle["fixture_route"]
}

func progressChoice(t *testing.T, globals starlark.StringDict, oracle starlark.Value, board object, pending bool, menu []command, want int) uint64 {
	t.Helper()
	thread := &starlark.Thread{Name: t.Name()}
	thread.SetMaxExecutionSteps(100000)
	decode, _ := sj.Module.Attr("decode")
	value := func(x any) starlark.Value {
		t.Helper()
		data, err := json.Marshal(x)
		if err != nil {
			t.Fatal(err)
		}
		result, err := starlark.Call(thread, decode, starlark.Tuple{starlark.String(data)}, nil)
		if err != nil {
			t.Fatal(err)
		}
		return result
	}
	boardValue := value(board)
	if _, ok := board["route"]; ok {
		if err := boardValue.(*starlark.Dict).SetKey(starlark.String("routeLength"), oracle); err != nil {
			t.Fatal(err)
		}
	}
	boardValue.Freeze()
	var maxSteps uint64
	for level := 1; level <= 3; level++ {
		start := thread.ExecutionSteps()
		thread.SetMaxExecutionSteps(thread.ExecutionSteps() + 100000)
		args := starlark.Tuple{value(menu), starlark.MakeInt(level), starlark.MakeInt(2), starlark.MakeInt(2), starlark.Bool(pending), boardValue}
		index, err := starlark.Call(thread, globals["choose"], args, nil)
		if err != nil {
			if starlarkErr, ok := err.(*starlark.EvalError); ok {
				t.Fatal(starlarkErr.Backtrace())
			}
			t.Fatal(err)
		}
		selected, err := starlark.AsInt32(index)
		if err != nil || selected < 0 || selected >= len(menu) {
			t.Fatalf("invalid choice %v from %v", index, menu)
		}
		if want >= 0 && selected != want {
			t.Fatalf("level %d chose index %s, expected %d (%v) from %v", level, index, want, menu[want], menu)
		}
		maxSteps = max(maxSteps, thread.ExecutionSteps()-start)
	}
	return maxSteps
}

func progressFacts(board object) object { return board["progress"].(object) }

func progressFixture() object {
	sites := make([][2]int, 20)
	sites[0], sites[2], sites[4], sites[6], sites[8] = [2]int{1, 2}, [2]int{1, 1}, [2]int{2, 2}, [2]int{2, 1}, [2]int{3, 2}
	sites[9], sites[10], sites[11], sites[13] = [2]int{1, 0}, [2]int{1, 0}, [2]int{2, 0}, [2]int{3, 0}
	knights := make([][]command, len(sites))
	knights[9] = []command{{91, 1, false}}
	knights[10] = []command{{101, 2, true}}
	knights[11] = []command{{111, 2, true}}
	knights[13] = []command{{131, 1, true}}
	for i := range knights {
		if knights[i] == nil {
			knights[i] = []command{}
		}
	}
	terrain := [][2]int{{0, 6}, {1, 5}, {4, 3}, {4, 9}, {5, 11}, {2, 4}, {1, 10}, {0, 9}, {5, 5}, {-1, 0}}
	tiles := [][]int{{0, 1, 7}, {0, 2, 3}, {0, 5, 10}, {2, 3, 7}, {4, 5, 6}, {8, 12, 16}, {6, 12, 17}, {9, 11, 14}, {8, 13, 16}, {17, 18, 19}}
	income := make([][]command, len(sites))
	for i := range income {
		income[i] = []command{}
	}
	for i, tile := range terrain {
		if tile[0] >= 0 {
			commodity := slices.Contains([]int{0, 1, 5}, tile[0])
			for _, v := range tiles[i] {
				income[v] = append(income[v], command{tile[0], tile[1], commodity})
			}
		}
	}
	return object{
		"player": 1, "opening": false, "mode": "expansion", "sites": sites, "income": income, "stock": 8,
		"edges":  [][2]int{{0, 1}, {1, 3}, {3, 5}, {5, 9}, {9, 10}, {9, 11}, {4, 7}, {7, 11}, {11, 12}, {12, 15}, {8, 13}, {13, 14}, {10, 16}, {1, 17}, {3, 16}, {7, 15}},
		"roads":  [][3]int{{0, 1, 1}, {1, 3, 1}, {3, 5, 1}, {5, 9, 1}, {9, 10, 1}, {9, 11, 1}, {4, 7, 2}, {7, 11, 2}, {11, 12, 2}, {12, 15, 2}, {8, 13, 3}, {13, 14, 3}},
		"scores": []int{0, 4, 8, 6}, "goal": 12, "totals": []int{0, 14, 9, 5}, "limits": []int{0, 7, 7, 7},
		"mine": hand{5, 2, 2, 0, 1, 1, 1, 0, 2}, "cost": scoutCosts(),
		"progress": object{
			"phase": "", "actor": 1, "terrain": terrain, "tiles": tiles, "robber": 9, "robberOnline": true,
			"kinds": []int{0, 1, 2, 4, 5, 6, 7, 8}, "rates": hand{4, 4, 4, 0, 4, 4, 4, 4, 4},
			"walls": make([]int, len(sites)), "knights": knights, "levels": [][3]int{{}, {2, 2, 1}, {1, 3, 1}, {2, 2, 2}},
			"improvePrices": []int{2, 2, 3}, "crane": 0, "clinic": [][]int{}, "promoted": []int{}, "fleet": []int{},
			"merchant": -1, "merchantSeat": 0, "barbarians": 6, "cards": []int{0, 2, 3, 1},
		},
	}
}

func noOpposingWallets(board object) { board["totals"] = []int{0, 14, 0, 0} }
func noKnights(board object)         { progressFacts(board)["knights"] = [][]command{} }
func noRoadStock(board object)       { board["stock"] = 0 }
func conserveRightOfWay(board object) {
	board["roads"] = [][3]int{}
}

// specscore:verifies feature/scout#ac:progress
func TestProgressCardScenarios(t *testing.T) {
	globals, oracle := progressScript(t)
	scenarios := []struct {
		id, play, save  string
		improve, hinder func(object)
	}{
		{"dialwright", "set a productive roll", "save without meaningful income", nil, func(b object) { progressFacts(b)["terrain"] = [][2]int{}; progressFacts(b)["levels"] = [][3]int{} }},
		{"hoistwright", "enable a discounted improvement today", "save when even the discount is unaffordable", nil, func(b object) { progressFacts(b)["improvePrices"] = []int{5, 5, 5} }},
		{"bastion-works", "add a free wall to protect a large hand", "save when every eligible city already has a wall", nil, func(b object) { progressFacts(b)["walls"].([]int)[0] = 1 }},
		{"contour-survey", "give the more productive number to our tiles", "save when no pips can be exchanged", nil, func(b object) { progressFacts(b)["terrain"] = [][2]int{{0, 6}} }},
		{"catchment", "collect twice from each touched grain tile", "save when holding the whole grain supply", nil, func(b object) { b["mine"] = hand{4: 19} }},
		{"ward-clinic", "discount a city this turn", "save when the discounted city is still unaffordable", nil, func(b object) { b["mine"] = hand{1: 1} }},
		{"quarry-charter", "collect needed stone", "save without a touching stone tile", nil, func(b object) { progressFacts(b)["terrain"] = [][2]int{{0, 6}} }},
		{"paver-crews", "build into a productive new site", "save without free road stock", nil, noRoadStock},
		{"forge-tutors", "promote an eligible knight", "save at the rank and promotion limits", nil, func(b object) { progressFacts(b)["promoted"] = []int{91, 101} }},
		{"right-of-way", "remove the rival award road", "save when no removal improves the position", setRivalRoute, conserveRightOfWay},
		{"mustering-call", "ready a knight before an imminent invasion", "save when every knight is ready", nil, func(b object) { progressFacts(b)["knights"].([][]command)[9][0][2] = true }},
		{"quiet-inquiry", "inspect a rival with a real progress hand", "save when no rival holds progress", nil, func(b object) { progressFacts(b)["cards"] = []int{0, 2, 0, 0} }},
		{"border-writ", "clear a rival knight from our road", "save without an eligible rival knight", nil, noKnights},
		{"seizure-order", "discard half of leading rivals' wallets", "save when no eligible rival holds cards", nil, noOpposingWallets},
		{"roving-levy", "block production and levy several rivals", "save while the robber is offline", nil, func(b object) { progressFacts(b)["robberOnline"] = false }},
		{"pledge-levy", "take a rival knight and open replacement", "save without a rival knight", nil, noKnights},
		{"tribute-feast", "collect from richer-scoring rivals", "save when nobody is ahead", nil, func(b object) { b["scores"] = []int{0, 8, 8, 6} }},
		{"quayside-barter", "offer excess wood for a commodity", "save when only a last build material could be offered", nil, func(b object) { b["mine"] = hand{0: 1, 2: 1, 4: 1, 5: 1} }},
		{"tithe-audit", "audit a leading rival with at least two cards", "save when leading rivals have no cards", nil, noOpposingWallets},
		{"market-steward", "claim a merchant point with a usable port", "save when no tile touches our home", nil, func(b object) { progressFacts(b)["tiles"] = [][]int{} }},
		{"convoy-license", "open a two-for-one port for spare wood", "save when existing ports already match the offer", nil, func(b object) { progressFacts(b)["rates"] = hand{2, 2, 2, 0, 2, 2, 2, 2, 2} }},
		{"bulk-requisition", "call a resource with real production and rival wallets", "save against empty wallets", nil, noOpposingWallets},
		{"guild-requisition", "call a commodity produced by rival cities", "save against empty wallets", nil, noOpposingWallets},
	}
	covered := make([]string, 0, len(scenarios))
	for _, tc := range scenarios {
		covered = append(covered, tc.id)
		t.Run(tc.id, func(t *testing.T) {
			menu := []command{{"wait"}, {"progress-play", tc.id}}
			t.Run(tc.play, func(t *testing.T) {
				board := progressFixture()
				if tc.improve != nil {
					tc.improve(board)
				}
				progressChoice(t, globals, oracle, board, false, menu, 1)
			})
			t.Run(tc.save, func(t *testing.T) {
				board := progressFixture()
				tc.hinder(board)
				progressChoice(t, globals, oracle, board, false, menu, 0)
			})
		})
	}
	catalogue := globals["_PROGRESS_CARDS"].(*starlark.Dict).Keys()
	if len(catalogue) != 23 || len(catalogue) != len(covered) {
		t.Fatalf("covered %d card fixtures, catalogue has %d playable cards", len(covered), len(catalogue))
	}
	for i, id := range covered {
		if string(catalogue[i].(starlark.String)) != id {
			t.Fatalf("fixture %d is %q, catalogue contains %s", i, id, catalogue[i])
		}
	}
	for _, automatic := range []string{"public-archive", "civic-charter"} {
		if slices.Contains(covered, automatic) {
			t.Fatalf("automatic card %q has no bot play decision", automatic)
		}
	}
}

func setRivalRoute(board object) {
	board["roads"] = [][3]int{{0, 1, 1}, {1, 3, 1}, {3, 5, 1}, {5, 9, 1}, {4, 7, 2}, {7, 11, 2}, {11, 12, 2}, {12, 15, 2}, {15, 18, 2}, {8, 13, 3}, {13, 14, 3}}
	board["route"] = object{"holder": 2, "lengths": []int{0, 4, 5, 2}, "minimum": 5, "points": 2}
}

func contourTiles(board object) {
	facts := progressFacts(board)
	facts["terrain"] = [][2]int{{4, 3}, {5, 5}, {2, 4}}
	facts["tiles"] = [][]int{{0}, {4}, {8}}
}

// specscore:verifies feature/scout#ac:progress
func TestProgressPromptScenarios(t *testing.T) {
	globals, oracle := progressScript(t)
	cases := []struct {
		name, phase string
		context     any
		setup       func(object)
		menu        []command
		want        int
	}{
		{"Dialwright keeps the white die on a path to the best sum", "white", nil, func(b object) {
			progressFacts(b)["terrain"] = [][2]int{{1, 12}}
			progressFacts(b)["tiles"] = [][]int{{0, 2}}
		}, []command{{"progress-die", 1}, {"progress-die", 5}, {"progress-die", 6}}, 2},
		{"Dialwright chooses red six to finish the productive roll", "red", 6, func(b object) {
			progressFacts(b)["terrain"] = [][2]int{{1, 12}}
			progressFacts(b)["tiles"] = [][]int{{0, 2}}
		}, []command{{"progress-die", 1}, {"progress-die", 3}, {"progress-die", 6}}, 2},
		{"Bastion Works builds its optional free wall", "wall", nil, nil, []command{{"progress-pass"}, {"progress-wall", 0}}, 1},
		{"Contour Survey begins a favorable swap", "number-first", nil, contourTiles, []command{{"progress-pass"}, {"progress-number", 2}, {"progress-number", 0}}, 2},
		{"Contour Survey finishes the swap that boosts paying grain", "number-second", 0, contourTiles, []command{{"progress-pass"}, {"progress-number", 2}, {"progress-number", 1}}, 2},
		{"Contour Survey passes rather than improve only rivals", "number-second", 0, func(b object) {
			contourTiles(b)
			progressFacts(b)["terrain"] = [][2]int{{4, 5}, {5, 3}, {2, 4}}
		}, []command{{"progress-pass"}, {"progress-number", 1}, {"progress-number", 2}}, 0},
		{"Paver Crews takes a usable road and can pass afterwards", "road", nil, nil, []command{{"progress-pass"}, {"progress-build", 7, 15}, {"progress-build", 1, 17}}, 2},
		{"Forge Tutors promotes a ready higher-rank defender", "promote", nil, func(b object) {
			progressFacts(b)["levels"].([][3]int)[1][1] = 3
		}, []command{{"progress-pass"}, {"progress-promote", 9, 91}, {"progress-promote", 10, 101}}, 2},
		{"Quiet Inquiry picks the larger rival progress hand", "inquiry-seat", nil, nil, []command{{"progress-pass"}, {"progress-seat", 3}, {"progress-seat", 2}}, 2},
		{"Quiet Inquiry takes the stronger revealed card", "inquiry", 2, nil, []command{{"progress-pass"}, {"progress-take-card", "border-writ", 2}, {"progress-take-card", "market-steward", 1}}, 2},
		{"Border Writ displaces an opposing knight only for a benefit", "intrigue", nil, nil, []command{{"progress-pass"}, {"progress-displace", 11, 111}}, 1},
		{"Border Writ retreat preserves the better blocking junction", "retreat", []any{18, []int{91, 1}}, func(b object) {
			setRivalRoute(b)
			b["roads"] = append(b["roads"].([][3]int), [3]int{17, 18, 1}, [3]int{7, 17, 1})
			b["edges"] = append(b["edges"].([][2]int), [2]int{17, 18}, [2]int{7, 17})
		}, []command{{"progress-retreat", 17}, {"progress-retreat", 7}}, 1},
		{"Seizure Order discards surplus wood before a needed material", "seizure", nil, nil, []command{{"progress-give", 4}, {"progress-give", 1}, {"progress-give", 0}}, 2},
		{"Roving Levy blocks a rival city and avoids our own", "robber-levy", nil, nil, []command{{"progress-robber", 0}, {"progress-robber", 4}}, 1},
		{"Roving Levy accepts a mandatory blind draw", "robber-draw", nil, nil, []command{{"progress-draw"}}, 0},
		{"Pledge Levy targets the stronger knight when surrender is forced", "pledge-seat", nil, nil, []command{{"progress-pass"}, {"progress-seat", 3}, {"progress-seat", 2}}, 2},
		{"Pledge Levy owner surrenders the less useful knight", "pledge-take", nil, nil, []command{{"progress-knight", 10, 101}, {"progress-knight", 9, 91}}, 1},
		{"Pledge Levy places the strongest legal replacement", "pledge-replace", []any{2, true}, nil, []command{{"progress-pass"}, {"progress-replace", 17, 1}, {"progress-replace", 17, 2}}, 2},
		{"Tribute Feast gives away surplus before funded build inputs", "tribute", nil, nil, []command{{"progress-give", 4}, {"progress-give", 5}, {"progress-give", 0}}, 2},
		{"Quayside Barter offers excess wood to the less threatening seat", "harbor", nil, func(b object) {
			b["scores"] = []int{0, 4, 11, 6}
		}, []command{{"progress-pass"}, {"progress-offer", 2, 0}, {"progress-offer", 3, 4}, {"progress-offer", 3, 0}}, 3},
		{"Quayside Barter reply gives an excess commodity", "harbor-reply", nil, func(b object) {
			b["mine"] = hand{6: 2, 8: 5}
		}, []command{{"progress-reply", 6, 0}, {"progress-reply", 8, 0}}, 1},
		{"Tithe Audit chooses the point leader with two available cards", "audit-seat", nil, nil, []command{{"progress-pass"}, {"progress-seat", 3}, {"progress-seat", 2}}, 2},
		{"Tithe Audit takes grain to finish an affordable city", "audit-take", []int{2, 2}, func(b object) { b["mine"] = hand{1: 3, 4: 1} }, []command{{"progress-take", 0, 4}, {"progress-take", 4, 1}}, 1},
		{"Market Steward uses the stronger exchange rate", "merchant", nil, nil, []command{{"progress-pass"}, {"progress-merchant", 1}, {"progress-merchant", 0}}, 2},
		{"Convoy License discounts the genuinely spare resource", "fleet", nil, nil, []command{{"progress-pass"}, {"progress-kind", 4}, {"progress-kind", 0}}, 2},
		{"Bulk Requisition values exposed resource production and shortage", "resource", nil, func(b object) { b["mine"] = hand{1: 3, 4: 1} }, []command{{"progress-pass"}, {"progress-kind", 0}, {"progress-kind", 4}}, 2},
		{"Guild Requisition prefers a commodity that rival cities can supply", "commodity", nil, func(b object) { b["mine"] = hand{6: 4, 7: 4} }, []command{{"progress-pass"}, {"progress-kind", 6}, {"progress-kind", 8}}, 2},
		{"Required cap discard keeps the higher-value card", "discard", nil, nil, []command{{"progress-discard", "market-steward"}, {"progress-discard", "hoistwright"}}, 1},
		{"Required invasion reward picks a less accessible deck", "reward", nil, nil, []command{{"progress-reward", 0}, {"progress-reward", 2}}, 1},
		{"Required pillage protects the highest yielding city", "pillage", nil, func(b object) { b["sites"].([][2]int)[2] = [2]int{1, 2} }, []command{{"progress-pillage", 0}, {"progress-pillage", 2}}, 1},
		{"Roadworks takes a usable road", "development-roadworks", nil, nil, []command{{"progress-build", 7, 15}, {"progress-build", 1, 17}}, 1},
		{"Harvest covers a shortage", "development-harvest", nil, func(b object) { b["mine"] = hand{0: 4} }, []command{{"development-resource", 0}, {"development-resource", 4}}, 1},
		{"Levy considers public rival production", "development-levy", nil, func(b object) { b["mine"] = hand{1: 3, 4: 1} }, []command{{"development-resource", 0}, {"development-resource", 4}}, 1},
		{"Robber victim choice hits the stronger rival", "robber-victim", nil, nil, []command{{"progress-steal", 3}, {"progress-steal", 2}}, 1},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			board := progressFixture()
			if tc.setup != nil {
				tc.setup(board)
			}
			facts := progressFacts(board)
			facts["phase"], facts["context"] = tc.phase, tc.context
			progressChoice(t, globals, oracle, board, true, tc.menu, tc.want)
		})
	}
}

// specscore:verifies feature/scout#ac:routes
func TestLongestRouteScenarios(t *testing.T) {
	globals, oracle := progressScript(t)
	t.Run("recruit at the rival junction", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["edges"] = append(board["edges"].([][2]int), [2]int{3, 7})
		board["roads"] = append(board["roads"].([][3]int), [3]int{3, 7, 1})
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"recruit", 3}, {"recruit", 7}}, 2)
	})
	t.Run("move the active knight to block a rival trail", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["edges"] = append(board["edges"].([][2]int), [2]int{5, 7})
		board["roads"] = append(board["roads"].([][3]int), [3]int{5, 7, 1})
		progressFacts(board)["knights"].([][]command)[9][0][2] = true
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"move", 9, 7, 91}}, 1)
	})
	t.Run("conserve when cutting the incumbent would hand another seat the game", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["roads"] = append(board["roads"].([][3]int), [3]int{5, 7, 1}, [3]int{14, 16, 3}, [3]int{16, 17, 3}, [3]int{17, 19, 3})
		board["route"].(object)["lengths"] = []int{0, 4, 5, 5}
		board["scores"] = []int{0, 6, 9, 10}
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"recruit", 7}}, 0)
	})
	t.Run("leave the knight in place when vacating its junction wins the game for a rival", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["edges"] = append(board["edges"].([][2]int), [2]int{5, 7}, [2]int{8, 9}, [2]int{9, 13}, [2]int{14, 16}, [2]int{16, 17}, [2]int{17, 19})
		roads := slices.Delete(board["roads"].([][3]int), 9, 10)
		board["roads"] = append(roads, [3]int{5, 7, 1}, [3]int{8, 9, 3}, [3]int{9, 13, 3}, [3]int{14, 16, 3}, [3]int{16, 17, 3}, [3]int{17, 19, 3})
		board["route"].(object)["lengths"] = []int{0, 4, 5, 5}
		board["scores"] = []int{0, 6, 9, 10}
		progressFacts(board)["knights"].([][]command)[9][0][2] = true
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"move", 9, 7, 91}}, 0)
	})
	t.Run("settle on the junction before a city upgrade", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["edges"] = append(board["edges"].([][2]int), [2]int{5, 12})
		board["roads"] = append(board["roads"].([][3]int), [3]int{5, 12, 1})
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"city", 2}, {"settle", 12}}, 2)
	})
	t.Run("claim the award even when the road reaches no new settlement", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["route"] = object{"holder": 0, "lengths": []int{0, 4, 4, 2}, "minimum": 5, "points": 2}
		board["roads"] = slices.Delete(board["roads"].([][3]int), 8, 9)
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"road", 9, 10}}, 1)
	})
	t.Run("Right of Way removes the rival endpoint that breaks its award", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		progressFacts(board)["phase"] = "remove-road"
		progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, {"progress-remove", 13, 14}, {"progress-remove", 15, 18}}, 2)
	})
	t.Run("Right of Way relocates a separate own spur to earn the award", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["route"] = object{"holder": 0, "lengths": []int{0, 4, 4, 2}, "minimum": 5, "points": 2}
		board["roads"] = append(slices.Delete(board["roads"].([][3]int), 8, 9), [3]int{17, 19, 1})
		board["edges"] = append(board["edges"].([][2]int), [2]int{17, 19})
		board["sites"].([][2]int)[19] = [2]int{1, 1}
		progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"progress-play", "right-of-way"}}, 1)
		progressFacts(board)["phase"] = "remove-road"
		progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, {"progress-remove", 13, 14}, {"progress-remove", 17, 19}}, 2)
		board["roads"] = board["roads"].([][3]int)[:10]
		progressFacts(board)["phase"] = "road"
		progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, {"progress-build", 17, 19}, {"progress-build", 9, 10}}, 2)
	})
	t.Run("Right of Way refuses to discard Scout's own route points", func(t *testing.T) {
		board := progressFixture()
		setRivalRoute(board)
		board["player"] = 2
		progressFacts(board)["phase"] = "remove-road"
		progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, {"progress-remove", 15, 18}}, 0)
	})
}

// specscore:verifies feature/scout#ac:routes
// specscore:verifies feature/scout#ac:progress
func TestLateProgressDecisionBudget(t *testing.T) {
	globals, oracle := progressScript(t)
	board := progressFixture()
	sites := make([][2]int, 54)
	income := make([][]command, len(sites))
	knights := make([][]command, len(sites))
	var roads [][3]int
	var edges [][2]int
	removals := []command{{"progress-pass"}}
	additions := []command{{"progress-pass"}}
	for i := range sites {
		income[i], knights[i] = []command{}, []command{}
	}
	for seat := 1; seat <= 3; seat++ {
		start := 18 * (seat - 1)
		sites[start] = [2]int{seat, 2}
		// Two loops joined by a bridge with an exposed branch. The third
		// edge at several corners can be built without exceeding valence.
		placed := [][2]int{{0, 1}, {1, 2}, {2, 3}, {3, 4}, {4, 5}, {0, 5},
			{6, 7}, {7, 8}, {8, 9}, {9, 10}, {10, 11}, {6, 11}, {2, 6}, {9, 12}, {12, 13}}
		for _, e := range placed {
			a, b := start+e[0], start+e[1]
			edges = append(edges, [2]int{a, b})
			roads = append(roads, [3]int{a, b, seat})
		}
		removals = append(removals, command{"progress-remove", start + 12, start + 13})
		for _, e := range [][2]int{{0, 14}, {1, 15}, {3, 16}, {4, 17}, {8, 14}, {10, 16}} {
			a, b := start+e[0], start+e[1]
			edges = append(edges, [2]int{a, b})
			if seat == 1 {
				additions = append(additions, command{"progress-build", a, b})
			}
		}
	}
	board["sites"], board["income"], board["edges"], board["roads"] = sites, income, edges, roads
	board["route"] = object{"holder": 2, "lengths": []int{0, 14, 14, 14}, "minimum": 5, "points": 2}
	facts := progressFacts(board)
	facts["knights"], facts["tiles"], facts["terrain"] = knights, [][]int{}, [][2]int{}
	facts["walls"] = make([]int, len(sites))
	board["stock"] = 0
	facts["phase"] = "remove-road"
	removeSteps := progressChoice(t, globals, oracle, board, true, removals, -1)
	// The active seat has just removed its branch end and can spend that piece.
	board["roads"] = slices.Delete(roads, 14, 15)
	board["route"].(object)["lengths"] = []int{0, 13, 14, 14}
	board["stock"] = 1
	facts["phase"] = "road"
	addSteps := progressChoice(t, globals, oracle, board, true, additions, -1)
	t.Logf("largest fixture calls were %d steps for removal and %d for the rebuilt road", removeSteps, addSteps)
}

// specscore:verifies feature/scout#ac:routes
func TestRightOfWayScoreTransfers(t *testing.T) {
	globals, oracle := progressScript(t)
	for _, tc := range []struct {
		name       string
		holder     int
		lengths    []int
		scores     []int
		productive bool
		want       int
	}{
		{"a vacant tie would award a third seat its winning points", 0, []int{0, 0, 5, 5, 4}, []int{0, 5, 9, 8, 5}, true, 0},
		{"a vacant tie can give Scout its winning points", 0, []int{0, 5, 5, 4, 0}, []int{0, 8, 9, 5, 4}, false, 1},
		{"a rival can gain points from a vacant tie without winning", 0, []int{0, 0, 5, 5, 4}, []int{0, 6, 9, 6, 5}, false, 1},
		{"all routes below five leave the title vacant", 0, []int{0, 4, 4, 4, 0}, []int{0, 8, 9, 8, 5}, false, 0},
		{"three qualifying ties still leave two tied after one removal", 0, []int{0, 5, 5, 5, 4}, []int{0, 8, 9, 8, 5}, false, 0},
		{"removing the incumbent gives Scout its winning points", 2, []int{0, 5, 5, 4, 0}, []int{0, 8, 9, 5, 4}, false, 1},
		{"removing the incumbent would instead hand the win to a rival", 2, []int{0, 0, 5, 5, 4}, []int{0, 5, 9, 8, 5}, true, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			board := progressFixture()
			sites := make([][2]int, 0, 24)
			income := make([][]command, 0, 24)
			edges := make([][2]int, 0, 20)
			roads := make([][3]int, 0, 20)
			var end [2]int
			for seat, length := range tc.lengths[1:] {
				owner, start := seat+1, len(sites)
				sites = append(sites, [2]int{owner, 1})
				income = append(income, []command{})
				for v := start + 1; v <= start+length; v++ {
					sites = append(sites, [2]int{})
					income = append(income, []command{})
					endpoints := [2]int{v - 1, v}
					edges = append(edges, endpoints)
					roads = append(roads, [3]int{v - 1, v, owner})
					if owner == 2 {
						end = endpoints
					}
				}
			}
			if tc.productive {
				income[end[1]] = []command{{4, 6, false}}
			}
			board["sites"], board["income"], board["edges"], board["roads"] = sites, income, edges, roads
			board["route"] = object{"holder": tc.holder, "lengths": tc.lengths, "minimum": 5, "points": 2}
			board["scores"], board["goal"] = tc.scores, 10
			progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"progress-play", "right-of-way"}}, tc.want)
			progressFacts(board)["phase"] = "remove-road"
			prompt := []command{{"progress-pass"}, {"progress-remove", end[0], end[1]}}
			progressChoice(t, globals, oracle, board, true, prompt, tc.want)
		})
	}
}

// specscore:verifies feature/scout#ac:progress
func TestMarketStewardScoreTransfers(t *testing.T) {
	globals, oracle := progressScript(t)
	for _, tc := range []struct {
		name   string
		owner  int
		scores []int
		want   int
	}{
		{"taking a tied leader's point would make the other rival win", 2, []int{0, 7, 10, 10}, 0},
		{"taking a tied leader's point is safe when Scout joins the remaining lead", 2, []int{0, 9, 10, 10}, 1},
		{"taking the merchant point from a rival can win the game", 2, []int{0, 9, 10, 7}, 1},
		{"claiming an unowned merchant point can win the game", 0, []int{0, 9, 8, 6}, 1},
		{"reassigning Scout's merchant can improve its rate in a tied race", 1, []int{0, 7, 10, 10}, 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			board := progressFixture()
			board["scores"], board["goal"] = tc.scores, 10
			facts := progressFacts(board)
			facts["merchantSeat"] = tc.owner
			if tc.owner != 0 {
				facts["merchant"] = 1
			}
			progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"progress-play", "market-steward"}}, tc.want)
			facts["phase"] = "merchant"
			progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, {"progress-merchant", 0}}, tc.want)
		})
	}
}

// specscore:verifies feature/scout#ac:routes
// specscore:verifies feature/scout#ac:progress
func TestKnightCardScoreTransfers(t *testing.T) {
	globals, oracle := progressScript(t)
	for _, tc := range []struct {
		card, phase string
		prompt      command
	}{
		{"border-writ", "intrigue", command{"progress-displace", 6, 61}},
		{"pledge-levy", "pledge-seat", command{"progress-seat", 3}},
	} {
		t.Run(tc.card, func(t *testing.T) {
			for _, outcome := range []struct {
				name        string
				beneficiary int
				want        int
			}{
				{"pass when freeing the junction would give a rival the win", 8, 0},
				{"take the knight when the beneficiary still falls short of a win", 6, 1},
			} {
				t.Run(outcome.name, func(t *testing.T) {
					board := progressFixture()
					sites := make([][2]int, 20)
					sites[0], sites[1], sites[6], sites[8], sites[14] = [2]int{1, 1}, [2]int{2, 1}, [2]int{3, 0}, [2]int{3, 1}, [2]int{2, 1}
					knights := make([][]command, len(sites))
					income := make([][]command, len(sites))
					for v := range sites {
						knights[v], income[v] = []command{}, []command{}
					}
					knights[6] = []command{{61, 2, true}}
					roads := [][3]int{{0, 6, 1}, {1, 2, 2}, {2, 3, 2}, {3, 4, 2}, {4, 5, 2}, {5, 6, 2}, {6, 7, 2},
						{8, 9, 3}, {9, 10, 3}, {10, 11, 3}, {11, 12, 3}, {12, 13, 3}, {6, 14, 3}}
					edges := make([][2]int, 0, len(roads))
					for _, road := range roads {
						edges = append(edges, [2]int{road[0], road[1]})
					}
					board["sites"], board["income"], board["edges"], board["roads"] = sites, income, edges, roads
					board["route"] = object{"holder": 0, "lengths": []int{0, 1, 5, 5}, "minimum": 5, "points": 2}
					board["scores"], board["goal"] = []int{0, 5, outcome.beneficiary, 7}, 10
					facts := progressFacts(board)
					facts["knights"] = knights
					progressChoice(t, globals, oracle, board, false, []command{{"wait"}, {"progress-play", tc.card}}, outcome.want)
					facts["phase"] = tc.phase
					progressChoice(t, globals, oracle, board, true, []command{{"progress-pass"}, tc.prompt}, outcome.want)
				})
			}
		})
	}
}

// specscore:verifies feature/scout#ac:routes
func TestKnightRouteCacheOnDecision(t *testing.T) {
	globals, oracle := progressScript(t)
	worker := &starlark.Thread{Name: t.Name()}
	worker.SetMaxExecutionSteps(100000)
	decode, _ := sj.Module.Attr("decode")
	call := func(fn starlark.Value, args ...starlark.Value) starlark.Value {
		t.Helper()
		out, err := starlark.Call(worker, fn, args, nil)
		if err != nil {
			t.Fatal(err)
		}
		return out
	}
	value := func(x any) starlark.Value {
		t.Helper()
		data, err := json.Marshal(x)
		if err != nil {
			t.Fatal(err)
		}
		return call(decode, starlark.String(data))
	}
	set := func(dict *starlark.Dict, key string, val starlark.Value) {
		t.Helper()
		if err := dict.SetKey(starlark.String(key), val); err != nil {
			t.Fatal(err)
		}
	}
	var exactCalls int
	counted := starlark.NewBuiltin("counted_route_length", func(th *starlark.Thread, _ *starlark.Builtin, args starlark.Tuple, kwargs []starlark.Tuple) (starlark.Value, error) {
		exactCalls++
		return starlark.Call(th, oracle, args, kwargs)
	})
	project := func(board object) (*starlark.Dict, *starlark.Dict) {
		projected := value(board).(*starlark.Dict)
		cache := starlark.NewDict(0)
		set(projected, "routeLength", counted)
		set(projected, "routeCache", cache)
		return projected, cache
	}

	board := progressFixture()
	board["roads"] = [][3]int{{0, 3, 1}, {3, 5, 1}, {5, 7, 1}, {5, 9, 1}, {9, 11, 1},
		{4, 7, 2}, {7, 11, 2}, {11, 12, 2}, {12, 13, 2}, {12, 15, 2}, {15, 18, 2}, {8, 13, 3}, {13, 14, 3}}
	edges := make([][2]int, 0, len(board["roads"].([][3]int)))
	for _, road := range board["roads"].([][3]int) {
		edges = append(edges, [2]int{road[0], road[1]})
	}
	board["edges"] = edges
	board["route"] = object{"holder": 2, "lengths": []int{0, 4, 5, 2}, "minimum": 5, "points": 2}
	sites, knights := board["sites"].([][2]int), progressFacts(board)["knights"].([][]command)
	sites[3], sites[10], sites[11] = [2]int{1, 0}, [2]int{}, [2]int{}
	knights[3], knights[9], knights[10], knights[11] = []command{{31, 1, true}}, []command{{91, 1, true}}, []command{}, []command{}
	menu := []command{{"wait"}, {"move", 3, 7, 31}, {"move", 9, 7, 91}, {"move", 9, 11, 91}}
	view := value(object{
		"seat": 1, "active": 1, "menu": menu, "partners": []int{2, 3}, "market": object{"offer": nil},
		"scores": board["scores"], "goal": board["goal"], "totals": board["totals"], "mine": board["mine"],
		"cost": board["cost"], "limits": board["limits"],
	}).(*starlark.Dict)
	projected, cache := project(board)
	set(view, "board", projected)
	setting := starlark.MakeInt(2)
	start := worker.ExecutionSteps()
	if got := call(globals["trade"], view, setting, setting, setting); got != starlark.None || exactCalls != 1 {
		t.Fatalf("trade chose %v with %d exact calls, want no offer and one call", got, exactCalls)
	}
	if got := call(globals["choose"], value(menu), setting, setting, setting, starlark.False, projected); got.String() != "3" || exactCalls != 2 {
		t.Fatalf("chooser chose %v with %d cumulative calls, want the stronger cut and two calls", got, exactCalls)
	}
	graphs, _, err := cache.Get(starlark.String("roadGraphs"))
	if err != nil || graphs.(*starlark.Dict).Len() != 1 {
		t.Fatalf("the two distinct blockers should share one rival road graph, got %v, %v", graphs, err)
	}
	t.Logf("trade and choice used %d exact calls and %d steps for two blocker positions", exactCalls, worker.ExecutionSteps()-start)

	// A later turn has a different occupied corner. The same move no longer
	// cuts a qualifying route, so the previous decision's result cannot apply.
	sites[7], knights[7] = [2]int{1, 0}, []command{{71, 2, true}}
	board["route"] = object{"holder": 0, "lengths": []int{0, 4, 4, 2}, "minimum": 5, "points": 2}
	board["scores"] = []int{0, 4, 6, 6}
	projected, _ = project(board)
	worker.SetMaxExecutionSteps(worker.ExecutionSteps() + 100000)
	if got := call(globals["choose"], value([]command{{"wait"}, {"move", 9, 11, 91}}), setting, setting, setting, starlark.False, projected); got.String() != "0" || exactCalls != 3 {
		t.Fatalf("changed blocker chose %v with %d cumulative calls, want wait and one fresh exact call", got, exactCalls)
	}
}

// specscore:verifies feature/scout#ac:routes
func TestManyKnightManeuversKeepTacticalChoice(t *testing.T) {
	globals, oracle := progressScript(t)
	board := progressFixture()
	roads := [][3]int{{0, 3, 1}, {3, 5, 1}, {5, 9, 1}, {9, 10, 1}, {10, 12, 1}, {12, 14, 1}, {14, 16, 1}, {16, 17, 1}, {17, 18, 1}, {18, 19, 1}, {3, 7, 1},
		{1, 4, 2}, {1, 7, 2}, {6, 7, 2}, {6, 11, 2}, {11, 15, 2}, {8, 13, 3}}
	edges := make([][2]int, 0, len(roads))
	for _, road := range roads {
		edges = append(edges, [2]int{road[0], road[1]})
	}
	board["roads"], board["edges"], board["stock"] = roads, edges, 4
	board["route"] = object{"holder": 1, "lengths": []int{0, 10, 5, 1}, "minimum": 5, "points": 2}
	sites, knights := board["sites"].([][2]int), progressFacts(board)["knights"].([][]command)
	progressFacts(board)["levels"].([][3]int)[1][1] = 3
	moves := []command{{"wait"}}
	sources, destinations := []int{3, 5, 9, 10, 12, 14}, []int{16, 17, 18, 19, 7}
	for i, v := range sources {
		id := i + 1
		sites[v], knights[v] = [2]int{1, 0}, []command{{id, 1 + i/2, true}}
		for _, dst := range destinations {
			moves = append(moves, command{"move", v, dst, id})
		}
	}
	cards := []command{{"progress-play", "right-of-way"}, {"progress-play", "paver-crews"},
		{"progress-play", "bastion-works"}, {"progress-play", "convoy-license"}}
	small := slices.Concat([]command{{"wait"}, {"move", sources[0], 7, 1}}, cards)
	base := progressChoice(t, globals, oracle, board, false, small, 1)
	dense := progressChoice(t, globals, oracle, board, false, slices.Concat(moves, cards), len(destinations))
	if dense > base+6000 {
		t.Fatalf("the larger menu used %d more steps than the same tactical choice in the small menu", dense-base)
	}
	t.Logf("adding 29 knight maneuvers used %d additional steps", dense-base)
}

// specscore:verifies feature/scout#ac:progress
func TestMenuOnlyProviderPendingChoice(t *testing.T) {
	globals, _ := progressScript(t)
	setting := starlark.MakeInt(2)
	menu := starlark.Tuple{starlark.None, starlark.String("opaque-provider-choice")}
	out, err := starlark.Call(&starlark.Thread{Name: t.Name()}, globals["choose"],
		starlark.Tuple{menu, setting, setting, setting, starlark.True}, nil)
	if err != nil || out.String() != "0" {
		t.Fatalf("legacy pending menu chose %v, %v", out, err)
	}
}

// specscore:verifies feature/scout#ac:routes
func TestRouteSectionReuseAcrossSplitJoinAndNewRoad(t *testing.T) {
	globals, oracle := progressScript(t)
	var scoredEdges []int
	counted := starlark.NewBuiltin("counted_route_length", func(th *starlark.Thread, _ *starlark.Builtin, args starlark.Tuple, kwargs []starlark.Tuple) (starlark.Value, error) {
		scoredEdges = append(scoredEdges, starlark.Len(args.Index(0)))
		return starlark.Call(th, oracle, args, kwargs)
	})
	const fixture = `
sites = [(2,1),(0,0),(1,0),(0,0),(0,0),(0,0),(0,0),(2,1),(0,0),(0,0),(0,0)]
roads = [[0,1,2],[1,2,2],[2,3,2],[3,4,2],[7,8,2],[8,9,2],[8,10,2]]
board = {"player":2,"sites":sites,"roads":roads,"opening":False,"routeLength":oracle,
         "route":{"holder":0,"lengths":[0,0,2],"minimum":5,"points":2}}
cache = _route_context(board)
base = _road_sections(board, cache, sites, 2)
original = _trial_length(board, cache, sites, 2, (), (), ())

def with_owner(v, owner):
    changed = list(sites)
    changed[v] = (owner, 0)
    return changed

def by_corner(sections, v):
    return [s for s in sections if v in s["corners"]][0]

blocked = with_owner(1, 1)
split = _road_sections(board, cache, blocked, 2, (1,))
shortened = _trial_length(board, cache, blocked, 2, (), (), (1,))
opened = with_owner(2, 0)
joined = _road_sections(board, cache, opened, 2, (2,))
lengthened = _trial_length(board, cache, opened, 2, (), (), (2,))
with_road = _added_road_sections(board, cache, 2, (4,7), ())
road_length = _trial_length(board, cache, sites, 2, (4,7), (), ())
unchanged_fork = (by_corner(base, 8), by_corner(split, 8), by_corner(joined, 8))
untouched_by_road = (by_corner(base, 0), with_road[0])
counts = (len(base), len(split), len(joined), len(with_road))
lengths = (original, shortened, lengthened, road_length)
`
	worker := &starlark.Thread{Name: t.Name()}
	worker.SetMaxExecutionSteps(100000)
	result, err := starlark.ExecFileOptions(&syntax.FileOptions{}, worker, "route_sections.star", fixture, starlark.StringDict{
		"oracle": counted, "_route_context": globals["_route_context"], "_road_sections": globals["_road_sections"],
		"_added_road_sections": globals["_added_road_sections"], "_trial_length": globals["_trial_length"],
	})
	if err != nil {
		t.Fatal(err)
	}
	if result["counts"].String() != "(3, 4, 2, 2)" || result["lengths"].String() != "(2, 2, 4, 5)" {
		t.Fatalf("section counts %v and route lengths %v", result["counts"], result["lengths"])
	}
	unchanged := result["unchanged_fork"].(starlark.Tuple)
	left := result["untouched_by_road"].(starlark.Tuple)
	if unchanged[0] != unchanged[1] || unchanged[0] != unchanged[2] || left[0] != left[1] {
		t.Fatal("an unaffected section was rebuilt")
	}
	if !slices.Equal(scoredEdges, []int{3, 6}) {
		t.Fatalf("sent sections of size %v to the exact scorer, want the unchanged fork once and the joined road section once", scoredEdges)
	}
	t.Logf("four projections shared their unaffected sections and scored only %v roads in their two exact calls", scoredEdges)
}
