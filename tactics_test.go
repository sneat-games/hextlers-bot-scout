package scout

import (
	"fmt"
	"os/exec"
	"strings"
	"testing"

	"go.starlark.net/starlark"
)

// specscore:verifies feature/scout#ac:progress
// specscore:verifies feature/scout#ac:routes
func TestTacticsModel(t *testing.T) {
	globals, _ := progressScript(t)
	model, err := exec.Command("lean", "-DwarningAsError=true", "--run", "pack/Choose.lean", "tactics").CombinedOutput()
	if err != nil {
		t.Fatalf("%v: %s", err, model)
	}
	call := func(name string, args ...starlark.Value) starlark.Value {
		t.Helper()
		out, err := starlark.Call(&starlark.Thread{Name: name}, globals[name], args, nil)
		if err != nil {
			t.Fatal(err)
		}
		return out
	}
	var got []string
	for _, priority := range []int{8, 12, 100} {
		for _, benefit := range []int{-4, 0, 1, 9} {
			pair := call("_timed_card", starlark.MakeInt(priority), starlark.MakeInt(benefit)).(starlark.Tuple)
			got = append(got, fmt.Sprintf("%s:%s", pair[0], pair[1]))
		}
	}
	for a := 3; a <= 6; a++ {
		for b := 3; b <= 6; b++ {
			for c := 3; c <= 6; c++ {
				lengths := starlark.Tuple{starlark.MakeInt(0), starlark.MakeInt(a), starlark.MakeInt(b), starlark.MakeInt(c)}
				for incumbent := 0; incumbent <= 3; incumbent++ {
					got = append(got, call("_route_holder", lengths, starlark.MakeInt(incumbent), starlark.MakeInt(5)).String())
				}
			}
		}
	}
	want := strings.Fields(string(model))
	if len(got) != len(want) {
		t.Fatalf("Starlark returned %d rows, Lean returned %d", len(got), len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("row %d: Starlark %s, Lean %s", i, got[i], want[i])
		}
	}
}
