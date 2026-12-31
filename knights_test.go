package scout

import (
	"testing"

	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

// specscore:verifies feature/scout#ac:knights
func TestKnights(t *testing.T) {
	th := &starlark.Thread{Name: "knights"}
	policy, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "pack/choose.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	const check = `
# Our city is at 0. Roads lead through 1 to the free building site at 2, and
# to 3. A rival road touches 3. Its owner lives at 5.
def board(garrisons=False,army={},robber=-1,terrain=[[0,8],[-1,0],[1,5]]):
    sites = [[1,2],[0,0],[0,0],[0,0],[0,0],[2,1]]
    for v in army:
        sites[v][0] = 1
    facts = {"robber":robber,"terrain":terrain,"tiles":[[0,1],[0,4],[4,5]],
             "knights":[army.get(v,[]) for v in range(6)]}
    return {"player":1,"sites":sites,"income":[[(0,8,True)],[(0,8,True)],[(1,6,True)],[],[],[(1,5,True)]],
            "edges":[[0,1],[1,2],[0,3],[3,4],[4,5]],"roads":[[0,1,1],[1,2,1],[0,3,1],[3,4,2]],"stock":5,
            "opening":False,"mode":"expansion","garrisons":garrisons,"progress":facts}
def pick(menu,b):
    return menu[choose(menu,2,2,2,False,b)]
def expect(got,want):
    if got != want:
        fail("got",got,"want",want)
def check():
    recruits = [["wait"],["recruit",1],["recruit",2],["recruit",3]]
    expect(pick(recruits,board()),["recruit",3])
    expect(pick(recruits[:3],board()),["recruit",1])
    expect(pick([["wait"],["recruit",2]],board()),["wait"])
    expect(pick([["wait"],["recruit",2]],board(True)),["recruit",2])
    # With garrisons a corner beside a home with room counts for one more.
    expect(pick([["wait"],["recruit",2],["recruit",1]],board(True)),["recruit",1])
    full = {0:[(7,1,True),(8,1,True)]}
    expect(pick([["wait"],["recruit",2],["recruit",1]],board(True,full)),["recruit",2])

    # The own site stays open for a settlement only while a knight can stay.
    guest = {2:[(9,1,True)]}
    expect([2 in _map(board(g,guest))[6] for g in [False,True]],[False,True])
    expect(2 in _map(board(True,{2:[(9,1,True),(8,1,True)]}))[6],False)
    expect([_placement_value(board(),None,v) for v in [1,2]],[5,-5])

    army = {1:[(7,1,False),(8,2,False)]}
    menu = [["wait"],["activate",1,7],["move",1,0,7],["move",1,0,8],["move",1,2,8]]
    expect(pick(menu,board(True,army)),["move",1,0,8])
    expect(pick(menu+[["move",1,0,0]],board(True,army)),["move",1,0,0])
    # Without garrisons no move leads home. Nobody leaves a home either.
    expect(pick(menu[:2]+[["move",1,3,7]],board(False,army)),["activate",1,7])
    expect(pick([["wait"],["move",0,1,7]],board(True,full)),["wait"])
    expect(_shelter_rank(dict(board(True,army),progress={},knights=[[],[(7,1),(8,2)]]),["move",1,0,8]),4)

    # The knight at 1 cuts the trail 3-2-1-4-5-6 of a rival. Going home would
    # give the title back, and next turn the knight would cut it again.
    guard = {1:[(7,1,False)]}
    for rivals, want in [[4,["move",1,0,7]],[5,["wait"]]]:
        b = board(True,guard)
        trail = [[1,2],[2,3],[1,4],[4,5],[5,6]][:rivals]
        b.update({"sites":[[1,2],[1,0],[0,0],[2,1],[0,0],[0,0],[0,0]],"income":[[] for _ in range(7)],
                  "edges":[[0,1]]+trail,"roads":[[0,1,1]]+[e+[2] for e in trail],"scores":[0,5,5],"goal":13,"routeCache":{},"routeLength":len,
                  "route":{"holder":0,"lengths":[0,1,rivals-2],"minimum":5,"points":2}})
        b["progress"]["knights"] = [guard.get(v,[]) for v in range(7)]
        expect(pick([["wait"],["move",1,0,7]],b),want)
    expect(_shelter_rank(dict(board(True),progress={},knights=[]),["move",1,0,7]),0)
    # Between two such junctions it stays, also when it could displace a knight there.
    sites = [[1,0]]+[[0,0]]*10+[[2,1],[3,1]]
    for away in [["move",0,5,7],["displace",0,5,7]]:
        sites[5] = [0,0] if away[0] == "move" else [3,0]
        b = {"player":1,"opening":False,"mode":"expansion","sites":sites,"income":[[] for _ in sites],"stock":5,"scores":[0,5,5,5],"goal":13,
             "edges":[],"roads":[[1,2,2],[2,0,2],[0,3,2],[3,4,2],[4,11,2], [6,7,3],[7,5,3],[5,8,3],[8,9,3],[9,12,3]],
             "knights":[[(7,2)]]+[[] for _ in range(4)]+[[] if away[0] == "move" else [(9,1)]]+[[] for _ in range(7)],
             "routeCache":{},"routeLength":lambda roads,sites,seat: fail("no forks here"),
             "route":{"holder":3,"lengths":[0,0,3,5],"minimum":5,"points":2}}
        expect(_ordinary_route(b,_route_context(b),away),-1)

    chase = [["wait"],["settle",2],["chase",1,7]]
    expect(pick(chase,board(robber=0)),["chase",1,7])
    for robber in [-1,1,2]:
        expect(pick(chase,board(robber=robber)),["settle",2])
        expect(pick([["wait"],["chase",1,7]],board(robber=robber)),["wait"])
check()
`
	if _, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "knights.star", check, policy); err != nil {
		t.Fatal(err)
	}
}
