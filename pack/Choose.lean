-- specscore:formalizes feature/scout#req:choose
def score (k : String) (l r a : Nat) : Nat :=
  match k with
  | "wait" | "move" => 1
  | "timber" => 9
  | "road" => 5 + 2 * r
  | "farm" | "improve" => 10
  | "settle" => 11
  | "city" => 8 + 2 * l
  | "metropolis" => 9 + 2 * l
  | "recruit" => 3 + 2 * a
  | "promote" => 4 + 2 * a
  | "attack" => 9 + 4 * a
  | "capture" => 6 + 3 * a
  | "defeat" => 5 + 3 * a
  | _ => 0

theorem improveScore (l r a : Nat) : score "improve" l r a = 10 := by
  rfl

def pick (incumbent challenger : Nat) : Nat :=
  if challenger > incumbent then challenger else incumbent

theorem neverWorse (a b : Nat) : pick a b ≥ a ∧ pick a b ≥ b := by
  unfold pick
  split <;> omega
theorem keepTie (n : Nat) : ¬ (n > n) := by omega

def choose (xs : List Nat) : Nat :=
  let result := xs.zipIdx.foldl (fun (best : Nat × Nat) item =>
    if item.1 > best.1 then item else best) (0, 0)
  result.2

theorem firstTie (n : Nat) : choose [n,n] = 0 := by
  simp [choose, List.zipIdx]
  split <;> simp_all

theorem emergencyTimber (l r a : Nat) :
    choose [score "wait" l r a] = 0 ∧
    choose [score "wait" l r a, score "timber" l r a] = 1 := by
  constructor <;> rfl

def main : IO Unit := do
  for l in [1:4] do
    for r in [1:4] do
      for a in [1:4] do
        for k in ["wait","trade","remove","move","road","settle","city","metropolis",
                  "recruit","promote","attack","capture","defeat","farm","improve","timber"] do
          IO.println s!"{l} {r} {a} {k} {score k l r a}"

        for keys in [["attack","wait","road","attack"], ["wait","attack","road","wait"],
                     ["wait","road","attack","attack"], ["trade","wait","move","attack"],
                     ["settle","city","promote","capture"], ["wait","farm","road","farm"],
                     ["wait","improve","farm","improve"], ["wait","farm","improve","city"]] do
          IO.println s!"menu {choose (keys.map (fun k => score k l r a))}"
