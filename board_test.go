package scout

import (
	"encoding/json"
	"fmt"
	"os/exec"
	"strings"
	"testing"

	sj "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

// specscore:verifies feature/scout#ac:score
func TestBoard(t *testing.T) {
	g, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	model, err := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean", "board").CombinedOutput()
	if err != nil {
		t.Fatalf("%v: %s", err, model)
	}
	decode, _ := sj.Module.Attr("decode")
	th := &starlark.Thread{Name: "board"}
	call := func(fn starlark.Value, args ...starlark.Value) starlark.Value {
		t.Helper()
		v, err := starlark.Call(th, fn, starlark.Tuple(args), nil)
		if err != nil {
			t.Fatal(err)
		}
		return v
	}
	input := func(v any) starlark.Value {
		data, err := json.Marshal(v)
		if err != nil {
			t.Fatal(err)
		}
		x := call(decode, starlark.String(data))
		x.Freeze()
		return x
	}
	check := func(board object, menu []command, want int) []string {
		t.Helper()
		view, m := input(board), input(menu)
		ranks := call(g["_rank"], m, view).(*starlark.List)
		for n := 0; n < 27; n++ {
			th.SetMaxExecutionSteps(th.ExecutionSteps() + 100000)
			got := call(g["choose"], m, starlark.MakeInt(1+n/9), starlark.MakeInt(1+n/3%3), starlark.MakeInt(1+n%3), starlark.False, view)
			if got.String() != fmt.Sprint(want) {
				t.Fatalf("menu %v ranks %s got %s want %d", menu, ranks, got, want)
			}
		}
		out := []string{}
		for i := 0; i < ranks.Len(); i++ {
			out = append(out, ranks.Index(i).String())
		}
		return out
	}
	none := []command{}
	wood, grain, wool := command{0, 8, true}, command{4, 6, false}, command{5, 6, true}
	sites := make([][2]int, 6)
	income := [][]command{{{2, 2, false}}, {wood}, {{0, 6, true}, {0, 6, true}}, {{0, 6, true}, {1, 8, true}}, {wood}, {wool}}
	board := object{"player": 1, "sites": sites, "income": income, "stock": 3, "edges": [][2]int{}, "roads": [][3]int{}, "opening": false}
	got := check(board, []command{{"settle", 0}, {"settle", 1}, {"settle", 2}, {"settle", 3}}, 3)
	sites[1], sites[4], sites[5] = [2]int{1, 1}, [2]int{1, 1}, [2]int{1, 1}
	got = append(got, check(board, []command{{"city", 4}, {"city", 5}}, 1)...)
	// The first branch is a dead end. The second reaches grain in two
	// edges. Do not count the stronger site beyond that first destination.
	sites[4], sites[5] = [2]int{}, [2]int{}
	sites[1], sites[0] = [2]int{}, [2]int{1, 1}
	board["edges"] = [][2]int{{0, 1}, {0, 2}, {2, 3}, {3, 4}}
	board["income"] = [][]command{none, none, none, {grain}, {wood, wool}, none}
	roads := []command{{"wait"}, {"road", 0, 1}, {"road", 0, 2}}
	got = append(got, check(board, roads, 2)[1])
	for stock := 1; stock <= 3; stock++ {
		board["stock"] = stock
		want := 2
		if stock == 1 {
			want = 0
		}
		got = append(got, check(board, roads, want)[2])
	}
	if strings.Join(got, " ") != strings.Join(strings.Fields(string(model)), " ") {
		t.Fatalf("Starlark %v Lean %s", got, model)
	}
	// An optional free road prefers the useful edge to either pass or a dead end.
	free := input([]command{{"progress-pass"}, {"progress-build", 0, 1}, {"progress-build", 0, 2}})
	chooseFree := func(want string) {
		v := call(g["choose"], free, starlark.MakeInt(1), starlark.MakeInt(2), starlark.MakeInt(3), starlark.True, input(board))
		if v.String() != want {
			t.Fatalf("free road %s want %s", v, want)
		}
	}
	chooseFree("2")
	board["opening"] = true
	check(board, roads[1:], 1)
	board["opening"] = false
	for _, owner := range []int{1, 2} {
		board["roads"] = [][3]int{{2, 3, owner}}
		check(board, roads, 0)
	}
	board["roads"] = [][3]int{}
	sites[3] = [2]int{2, 0}
	chooseFree("0")
	check(board, roads, 0)
	sites[3] = [2]int{2, 1}
	check(board, roads, 0)
	sites[3] = [2]int{}
	board["roads"] = [][3]int{{0, 2, 1}}
	check(board, []command{{"wait"}, {"road", 2, 3}}, 1)

	// Once connected, wait for materials or settle now, even on Bold.
	board["roads"] = [][3]int{{0, 2, 1}, {2, 3, 1}}
	check(board, []command{{"wait"}, {"road", 3, 4}}, 0)
	check(board, []command{{"wait"}, {"road", 3, 4}, {"settle", 3}}, 2)

	free = input([]command{{"progress-pass"}, {"progress-build", 3, 4}})
	chooseFree("0")

	// A rival road across the shared edge still makes the two
	// destinations neighbours. The alternate path cannot target site 4.
	board["edges"] = [][2]int{{0, 1}, {1, 2}, {2, 3}, {3, 4}, {4, 5}, {0, 5}}
	board["roads"] = [][3]int{{0, 1, 1}, {1, 2, 1}, {2, 3, 1}, {3, 4, 2}}
	free = input([]command{{"progress-pass"}, {"progress-build", 0, 5}})
	chooseFree("0")

	// Exercise the full opening menu and step budget at degree three.
	full := make([][]command, 54)
	edges := make([][2]int, 0, 72)
	menu := make([]command, 54)
	for i := range full {
		full[i] = []command{wood, grain, wool}
		edges = append(edges, [2]int{i, (i + 1) % 54})
		if i < 18 {
			edges = append(edges, [2]int{i, i + 27})
		}
		menu[i] = command{"settle", i}
	}
	check(object{"income": full, "player": 1, "sites": make([][2]int, 54), "stock": 15, "edges": edges, "roads": [][3]int{}, "opening": true}, menu, 0)
}

// specscore:verifies feature/scout#ac:score
func TestContestedSites(t *testing.T) {
	th := &starlark.Thread{Name: "contested sites"}
	policy, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	// Multiple owners share 0. The claim at 1 competes, the one at 2
	// must not propagate across two edges. Army 4 blocks everyone, and its own
	// seat too unless homes take garrisons.
	const check = `
def check():
    board = {"player": 1, "sites": [[0,0],[0,0],[0,0],[0,0],[4,0],[1,1],[2,2],[0,0]],
        "edges": [[0,1],[1,2],[0,3],[0,4],[1,4],[2,4],[3,5],[5,6],[4,7]],
        "roads": [[0,3,1],[0,4,2],[0,1,3],[1,4,4],[2,4,50],[4,7,1]],
        "mode": "expansion","routeCache": {}}
    villages, upgrades, rivals, builds = _build_sites(board)
    if villages != [0,7] or rivals != {0:{2:True,3:True,4:True},7:{}}:
        fail("bad rivals or blocked site", villages, rivals)
    if upgrades != {"city":[5], "metropolis":[]} or builds != {1:{"city":True,"settle":True},2:{"metropolis":True,"settle":True},3:{"settle":True},4:{"settle":True},50:{"settle":True}}:
        fail("wrong eligible builders", builds, upgrades)
    board.update({"garrisons":True, "knights":[[] for _ in range(4)]+[[[1,1]]]+[[]]*3, "routeCache":{}})
    if _build_sites(board)[2][7] != {4:True}:
        fail("one knight can stay when its owner settles")
    board["knights"][4].append([2,1])
    board["routeCache"] = {}
    if _build_sites(board)[2][7]:
        fail("two knights do not fit into a settlement")
    board["routeCache"] = {}
    _build_sites(board)
    if board["routeCache"]["buildSites"] != _build_sites(board):
        fail("unstable cache")
    board["roads"] = []
    board["routeCache"] = {}
    if _build_sites(board)[0] or _build_sites(board)[2]:
        fail("invented a road")
check()
`
	if _, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "sites.star", check, policy); err != nil {
		t.Fatal(err)
	}
}
