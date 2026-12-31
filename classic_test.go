package scout

import (
	"os/exec"
	"strings"
	"testing"

	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

// specscore:verifies feature/scout#ac:classic
func TestClassicPrompts(t *testing.T) {
	globals, oracle := progressScript(t)
	for _, tc := range []struct {
		name, phase string
		context     any
		mine        hand
		menu        []command
		want        int
	}{
		{"free card fills the shortage", "relief", nil, hand{0: 4}, []command{{"progress-kind", 0}, {"progress-kind", 4}}, 1},
		{"free card with an empty supply", "relief", nil, hand{}, []command{{"progress-pass"}}, 0},
		{"no postponed barter", "harbor", nil, hand{}, []command{{"progress-pass"}, {"progress-later"}}, 0},
		{"displaced knight without a corner", "retreat", []any{11, []int{111, 1}}, hand{}, []command{{"progress-retreat", -1}}, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			board := progressFixture()
			board["mine"], board["classic"] = tc.mine, true
			facts := progressFacts(board)
			facts["phase"], facts["context"] = tc.phase, tc.context
			progressChoice(t, globals, oracle, board, true, tc.menu, tc.want)
		})
	}
}

// specscore:verifies feature/scout#ac:classic
func TestClassicProposals(t *testing.T) {
	run := publicScript(t)
	// Scout lacks one wool for a settlement and has wood to spare.
	mine := hand{5, 0, 1, 0, 1}
	good, dear, useless := []hand{{0: 1}, {5: 1}}, []hand{{0: 2}, {5: 1}}, []hand{{4: 1}, {0: 1}}
	for _, tc := range []struct {
		name    string
		peers   []int
		replies map[string][]hand
		want    command
	}{
		{"accepts a useful one", []int{3}, map[string][]hand{"3": good}, command{"accept", 31, 3}},
		{"declines a useless one", []int{3}, map[string][]hand{"3": useless}, command{"cancel", 31}},
		{"takes the cheapest of three", []int{2, 3, 4}, map[string][]hand{"2": useless, "3": dear, "4": good}, command{"accept", 31, 4}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			board := marketBoard(1, 2, true)
			board["classic"] = true
			view := publicView(board, mine, []int{0, 7, 5, 5, 5}, []int{2, 3, 4})
			replies := object{}
			for seat, terms := range tc.replies {
				replies[seat] = terms
			}
			first := tc.replies[string(rune('0'+tc.peers[0]))]
			publicOffer(view, first[0], first[1], tc.peers, replies)
			view["market"].(object)["offer"].(object)["proposed"] = true
			checkPublicTrade(t, run, view, tc.want)
		})
	}
}

// specscore:verifies feature/scout#ac:classic
func TestClassic(t *testing.T) {
	th := &starlark.Thread{Name: "classic"}
	policy, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	const check = `
def expect(got,want):
    if got != want:
        fail("got",got,"want",want)

# Our city is at 0 and a settlement at 2. A road leads from 0 to 1, and the next
# free corner with income is 5.
def board(**facts):
    sites = [(1,2),(0,0),(1,1),(2,2),(0,0),(0,0)]
    progress = {"levels":[[],[3,2,0],[3,0,0]],"metropolises":[-1,-1,-1],"improvePrices":[4,3,1],"rates":[4,4,4,0,4,4,4,4,4],
                "kinds":[0,1,2,4,5,6,7,8],"knights":[[] for _ in sites],"tiles":[[0],[2],[3]],"terrain":[[0,8],[1,6],[4,5]]}
    progress.update(facts)
    return {"player":1,"classic":True,"mode":"expansion","opening":False,"sites":sites,"stock":13,
            "income":[[(0,8,True)],[(4,4,False)],[(1,6,True)],[(4,5,False)],[],[(2,9,False)]],
            "edges":[[0,1],[1,4],[4,5],[2,3]],"roads":[[0,1,1]],"progress":progress,
            "scores":[0,4,3],"goal":13,"mine":[0,0,0,0,0,0,4,0,0],"totals":[0,4,3],"limits":[0,7,7],
            "cost":{"road":[1,0,1,0,0,0],"settle":[1,0,1,0,1,1],"city":[0,3,0,0,2,0]}}
def plans(b,mine):
    view = {"board":b,"cost":b["cost"],"mine":mine,"scores":b["scores"]}
    return _plans(view)[0]

def check_plans():
    empty = [0]*9
    # A track that can win a metropolis comes first when it is close.
    best = max(plans(board(),[0,0,0,0,0,0,3,0,0]))
    expect(best[1:],([0]*6+[4,0,0],[0]*6+[1,0,0],1))
    expect(_improvements(board()),[(10,_lot(6,4)),(2,_lot(7,3)),(2,_lot(8,1))])
    # A holder at level four can lose it, one at level five cannot.
    for level,points in [(4,10),(5,2)]:
        b = board(levels=[[],[4,0,0],[level,0,0]],metropolises=[3,-1,-1])
        b["sites"][3] = (2,3)
        expect(_improvements(b)[0][0],points)
    # Without a city for the metropolis level four is closed.
    b = board(metropolises=[-1,0,-1])
    b["sites"][0] = (1,3)
    expect([points for points,_ in _improvements(b)],[2,2])
    b["sites"][0] = (1,1)
    expect(_improvements(b),[])
    # No corner is reached: the plan is the first road of the way to one.
    b = board()
    expect(_roads_to_site(b),2)
    expect([p[1] for p in plans(b,empty) if p[1][0] and not p[1][5]],[[1,0,1]+[0]*6])
    b["stock"] = 1
    expect(_roads_to_site(b),0)
    # With five settlements there is neither a site nor a road to one.
    b["stock"],b["sites"] = 13,b["sites"]+[(1,1)]*4
    b["income"] += [[]]*4
    expect(_pieces(b,1),[0,3])
    expect([p for p in plans(b,empty) if p[1][0]],[])
    # A lost city keeps its city piece and is the only home to raise.
    b["lostCities"] = [6]
    expect(_pieces(b,1),[1,2])
    expect(_build_sites(b)[1]["city"],[6])
    # Standard: the deck gives a plan while it lasts.
    b = board()
    b.update({"mode":"standard","progress":{},"deck":3})
    card = [0,1,0,0,1,1,0,0,0]
    expect([p[1] for p in plans(b,empty) if p[1] == card],[card])
    b["deck"] = 0
    expect([p[1] for p in plans(b,empty) if p[1] == card],[])
    # The free cards of the host count as income.
    b["bonusCards"] = True
    view = {"board":b,"scores":b["scores"]}
    with_bonus = _rates(view)
    b["bonusCards"] = False
    expect([n-m for n,m in zip(with_bonus,_rates(view))],[54,54]+[0]*7)

def check_choices():
    b = board()
    claims = [["wait"],["city",2],["improve",0,4,0]]
    expect(pick(claims,b),["improve",0,4,0])
    # The better city gets the metropolis.
    b["sites"][2] = (1,2)
    expect(pick([["wait"],["improve",0,4,2],["improve",0,4,0]],b),["improve",0,4,2])
    # Two points win from two below the goal, also behind a rival.
    b.update({"scores":[0,11,14]})
    expect(pick([["city",2],["improve",0,4,0]],b),["improve",0,4,0])
    # Discard what no plan needs, not simply what we have most of.
    b = board()
    b["mine"] = [2,3,0,0,2,0,0,0,0]
    expect(pick([["discard",1],["discard",0],["discard",4]],b),["discard",0])
    # An open barter is taken up only for a good offer.
    b["mine"] = [6,0,0,0,0,0,0,0,0]
    expect(pick([["wait"],["progress-barter"]],b),["progress-barter"])
    b["totals"] = [0,6,0]
    expect(pick([["wait"],["progress-barter"]],b),["wait"])

def check_knights():
    # The rival knight at 4 has no road of its own, so it goes home.
    b = board(barbarians=1)
    b["sites"][1],b["sites"][4] = (1,0),(2,0)
    b["progress"]["knights"][1],b["progress"]["knights"][4] = [(1,2,True)],[(9,1,True)]
    menu = [["wait"],["activate",1,1],["displace",1,4,1]]
    expect(pick(menu,b),menu[2])
    b["progress"]["barbarians"] = 5
    expect(pick(menu,b),menu[1])
    b["progress"]["barbarians"] = 1
    b["roads"].append([4,5,2])
    expect(pick(menu,b),menu[1])
    # A stronger ready rival keeps recruits off the corners of its roads.
    b["progress"]["knights"][4] = [(9,2,True)]
    expect([_recruit_rank(b,v,{}) for v in [4,1]],[0,1])
    b["progress"]["knights"][4] = [(9,2,False)]
    expect(_recruit_rank(b,4,{}),3)

def pick(menu,b):
    return menu[choose(menu,2,2,2,False,b)]

def check():
    check_plans()
    check_choices()
    check_knights()
    expect(choose([["wait"],["displace",1,2,7],["improve",0,4,5]],2,2,2),2)
    expect(choose([["wait"],["displace",1,2,7]],2,2,2),0)
    # The merchant on the desert is worth its point only.
    facts = {"terrain":[[-1,0],[0,6]],"tiles":[[],[0]],"rates":[4]*9,"merchant":-1,"merchantSeat":0}
    b = {"player":1,"sites":[(1,1)],"mine":[0]*8+[9],"scores":[0,3,3],"cost":{},"progress":facts}
    context = {"p":1,"facts":facts,"mine":b["mine"],"plans":[],"yield":[(0,0),(1,0)]}
    expect(_merchant_value(b,context,0),22)
    facts.update({"merchant":0,"merchantSeat":1})
    expect([_merchant_value(b,context,i) for i in [0,1]],[0,0])
    # A kind that ran out is skipped. The bank price counts only for the whole want.
    market = {"rev":3,"rates":[4,4,4,0,4,4]}
    spare,want = [9,0,0,0,0,0,0,0,0],[0,1,2,0,0,0,0,0,0]
    lot = lambda i,n: _lot(i,n)
    expect(_bank_plan(market,spare,want,3),(0,["bank",3,lot(0,4),lot(1,1)]))
    expect(_bank_plan(dict(market,supply=[3,0,1,0,3,3,0,0,0]),spare,want,3),(0,["bank",3,lot(0,4),lot(2,1)]))
    expect(_bank_plan(dict(market,supply=[3,0,0,0,3,3,0,0,0]),spare,want,3),(0,None))
    one = [0,0,2,0,0,0,0,0,0]
    expect(_bank_plan(dict(market,supply=[3]*9),spare,one,2),(8,["bank",3,lot(0,8),lot(2,2)]))
    expect(_bank_plan(dict(market,supply=[1]*9),spare,one,2),(0,["bank",3,lot(0,4),lot(2,1)]))
check()
`
	if _, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "classic.star", check, policy); err != nil {
		t.Fatal(err)
	}
}

// specscore:verifies feature/scout#ac:classic
func TestClassicModel(t *testing.T) {
	model, err := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean", "classic").CombinedOutput()
	if err != nil {
		t.Fatalf("%v: %s", err, model)
	}
	th := &starlark.Thread{Name: "classic"}
	policy, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	const examples = `
def pad(row):
    return row + [0]*(9-len(row))
def examples():
    out = [_wait_for(pad([1,3]),pad([wood,stone]),pad([gain,gain,2*gain]),pad([price,4,price]))
           for wood in [0,1,6] for stone in [0,2,9] for gain in [0,5,30] for price in [0,2,4]]
    out += [_points_rate(points,wait) for points in [2,5,10] for wait in [0,1,7,64]]
    out += [_projected_winner({"classic":True,"goal":10,"player":1,"scores":[0,8,10]},[0,own,rival]) for own in [8,10,12] for rival in [9,10,11]]
    for lost in [0,1]:
        for ones in range(5):
            for twos in range(4):
                # The model counts a lost city among the settlements.
                homes = [1]*ones+[2]*twos
                left = _pieces({"classic":True,"player":1,"sites":[(1,n) for n in homes],"roads":[],"lostCities":[0] if lost and ones else []},1)
                if lost and not ones:
                    left = [6,3-twos]
                out.append("%d:%d" % tuple(left))
    return out
result = examples()
`
	globals, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "examples.star", examples, policy)
	if err != nil {
		t.Fatal(err)
	}
	want, got := strings.Fields(string(model)), globals["result"].(*starlark.List)
	if len(want) != 142 || got.Len() != len(want) {
		t.Fatal(len(want), got.Len())
	}
	for i := range want {
		text, ok := starlark.AsString(got.Index(i))
		if !ok {
			text = got.Index(i).String()
		}
		if text != want[i] {
			t.Fatalf("row %d: Starlark %s, Lean %s", i, text, want[i])
		}
	}
}
