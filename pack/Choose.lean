import Lean.Data.Json

-- specscore:formalizes feature/scout#req:choose
def score (k : String) (l r a : Nat) : Nat :=
  match k with
  | "wait" | "move" | "discard" => 1
  | "timber" | "wall" => 9
  | "road" => 5 + 2 * r
  | "farm" | "improve" => 10
  | "settle" => 11
  | "chase" => 12
  | "city" => 8 + 2 * l
  | "metropolis" => 9 + 2 * l
  | "recruit" => 3 + 2 * a
  | "promote" | "activate" => 4 + 2 * a
  | "progress-play" | "development-play" => 8
  | "development-buy" => 6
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

theorem defense (l r a : Nat) :
    choose [score "discard" l r a, score "discard" l r a] = 0 ∧
    choose [score "wait" l r a, score "wall" l r a] = 1 := by
  constructor <;> rfl

theorem emergencyTimber (l r a : Nat) :
    choose [score "wait" l r a] = 0 ∧
    choose [score "wait" l r a, score "timber" l r a] = 1 := by
  constructor <;> rfl

def choosePending (xs : List String) : Option Nat :=
  if xs.isEmpty then none else some 0

theorem firstPending (kind : String) (rest : List String) :
    choosePending (kind :: rest) = some 0 := by
  rfl

theorem progressScores (l r a : Nat) :
    choose [score "wait" l r a, score "progress-play" l r a] = 1 ∧
    score "activate" l r a = score "promote" l r a := by
  constructor <;> rfl

-- A yield is a productive resource, its roll and commodity eligibility.
-- Model the utility of a site and of one first edge given the reachable
-- destinations. The host supplies public information only.
namespace Board
abbrev Yield := Nat × Nat × Bool

def value (covered : List Yield) (city : Bool) (xs : List Yield) : Nat :=
  let fresh := fun (f : Yield → Nat) =>
    ((xs.map f).eraseDups.filter fun n => !(covered.map f).contains n).length
  let income := xs.map fun (_, roll, guild) =>
    min (roll - 1) (13 - roll) * (if city && guild then 6 else 4)
  income.sum + 7 * fresh Prod.fst + 3 * fresh (fun x => x.2.1)

def route (pieces : Nat) (destinations : List (Nat × Nat)) : Nat :=
  destinations.foldl (fun best item =>
    if 0 < item.1 && item.1 ≤ min 3 pieces then max best (item.2 / item.1) else best) 0

theorem deadEnd (pieces : Nat) : route pieces [] = 0 := rfl
theorem noStock (xs : List (Nat × Nat)) : route 0 xs = 0 := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    have h : ¬ (0 < a.1 ∧ a.1 ≤ min 3 0) := by omega
    simpa only [route, List.foldl_cons, Bool.and_eq_true, decide_eq_true_eq, ite_eq_right h] using ih

theorem diverse :
    value [] false [(0,6,true),(1,8,true)] > value [] false [(0,6,true),(0,6,true)] := by decide
theorem highYield :
    value [] false [(0,8,true)] > value [] false [(0,2,true)] := by decide
theorem cityBonus :
    value [] true [(0,6,true)] > value [] true [(2,6,false)] := by decide

def developmentValue (covered : List Yield) (upgrade contested : Bool) (xs : List Yield) : Nat :=
  value covered upgrade xs + if !upgrade && contested then 8 else 0

theorem contestedValue (covered xs : List Yield) :
    developmentValue covered false true xs = developmentValue covered false false xs + 8 := by
  simp [developmentValue]

theorem upgradeIgnoresThreat (covered xs : List Yield) :
    developmentValue covered true true xs = developmentValue covered true false xs := by
  simp [developmentValue]

def ownMetropolisAvailable (expansion unlocked : Bool) (base : Nat) : Bool :=
  expansion && unlocked && base == 2

theorem lockedMetropolisUnavailable (expansion : Bool) (base : Nat) :
    ownMetropolisAvailable expansion false base = false := by
  simp [ownMetropolisAvailable]

def examples : List Nat :=
  [value [] false [(2,2,false)], value [] false [(0,8,true)],
   value [] false [(0,6,true),(0,6,true)], value [] false [(0,6,true),(1,8,true)],
   value [(0,8,true)] true [(0,8,true)], value [(0,8,true)] true [(5,6,true)],
   route 3 [], route 1 [(2,30)], route 2 [(2,30)], route 3 [(2,30)]]
end Board

-- specscore:formalizes feature/scout#req:market
namespace Market
open Lean
abbrev Basket := List Nat
structure Offer where
  give : Basket
  take : Basket
  peers : List Nat
  replies : Json
  flex : Option (Nat × Nat) := none
  deriving FromJson
structure Quotes where
  rev : Nat
  kinds : List Nat
  rates : List Nat
  sent : Nat
  offer : Option Offer
  deriving FromJson
structure View where
  seat : Nat
  active : Nat
  mine : Basket
  market : Quotes
  partners : List Nat
  menu : List (List Json)
  deriving FromJson

def target : Basket := [2,3,2,1,2,1]
def cards := List.range 9
def priorities : List Nat := [0,1,4,5,2,3]
def lot (i n : Nat) : Basket := cards.map fun j => if i = j then n else 0
def canPost (partners : List Nat) (sent : Nat) : Bool := !partners.isEmpty && sent == 0
def canPay (stock cost reserve : Nat) : Bool := stock >= cost + reserve

theorem lotWidth (i n : Nat) : (lot i n).length = 9 := by
  simp [lot, cards]

-- The reserve covers either a road plus a settlement or an Iron World city.
theorem supplies :
    target = List.zipWith max (List.zipWith Nat.add [1,0,1,0,0,0] [1,0,1,0,1,1])
      [0,3,0,1,2,0] := by decide

theorem once (partners : List Nat) (sent : Nat) (h : 0 < sent) :
    canPost partners sent = false := by simp [canPost, Nat.ne_of_gt h]

theorem keepSupply (stock cost reserve : Nat) (h : canPay stock cost reserve = true) :
    stock - cost ≥ reserve := by
  simp [canPay] at h
  omega

def peerPrice (wanted ours theirs : Nat) : Nat :=
  let adjusted := if theirs + 3 ≤ ours then wanted + 1
    else if ours + 3 ≤ theirs then wanted - 1 else wanted
  max 1 (min 3 adjusted)

theorem peerPriceBounds (wanted ours theirs : Nat) :
    1 ≤ peerPrice wanted ours theirs ∧ peerPrice wanted ours theirs ≤ 3 := by
  exact ⟨Nat.le_max_left _ _, Nat.max_le.mpr ⟨by decide, Nat.min_le_left _ _⟩⟩

theorem wealthOrdering (wanted ours a b : Nat) (h : a ≤ b) :
    peerPrice wanted ours b ≤ peerPrice wanted ours a := by
  by_cases ha : a + 3 ≤ ours <;> by_cases hb : b + 3 ≤ ours <;>
    by_cases hc : ours + 3 ≤ a <;> by_cases hd : ours + 3 ≤ b <;>
    simp [peerPrice, ha, hb, hc, hd] <;> omega

def stagePrice (wanted sent : Nat) : Nat := max 1 (wanted - 1) + sent

def canRaise (wanted sent ceiling reserve bank : Nat) : Bool :=
  sent < 3 && stagePrice wanted sent ≤ ceiling && stagePrice wanted sent ≤ reserve &&
    (bank == 0 || stagePrice wanted sent < bank)

theorem nextStageImproves (wanted sent : Nat) :
    stagePrice wanted sent < stagePrice wanted (sent + 1) := by
  simp [stagePrice]

theorem priceRespectsCaps (wanted sent ceiling reserve bank : Nat)
    (allowed : canRaise wanted sent ceiling reserve bank = true) :
    sent < 3 ∧ stagePrice wanted sent ≤ ceiling ∧ stagePrice wanted sent ≤ reserve := by
  simp [canRaise] at allowed
  omega

def discardPremium (wanted received wallet limit : Nat) : Bool :=
  wanted == 2 && received == 2 && 0 < limit && wallet - 1 == limit

theorem premiumRemovesExposure (wanted received wallet limit : Nat)
    (allows : discardPremium wanted received wallet limit = true) :
    wallet > limit ∧ wallet + received - 3 = limit := by
  simp [discardPremium] at allows
  omega

def soleBuildWin (goal own : Nat) (opponents : List Nat) : Bool :=
  0 < goal && goal ≤ own + 1 && opponents.all (fun n => n < own + 1)

theorem rejectsTiedWin (goal own : Nat) (opponents : List Nat) (tied : own + 1 ∈ opponents) :
    soleBuildWin goal own opponents = false := by
  simp only [soleBuildWin, Bool.and_eq_false_imp]
  intro _
  cases h : opponents.all (fun n => decide (n < own + 1))
  · rfl
  · have impossible := List.all_eq_true.mp h (own + 1) tied
    simp at impossible

theorem coverShortfall (stock paid cost received : Nat)
    (held : paid ≤ stock) (reserve : paid ≤ stock - cost) (fills : cost - stock ≤ received) :
    cost ≤ stock - paid + received := by omega

def keepsFunded (stock paid cost received : Nat) : Bool :=
  paid ≤ stock && (stock < cost || cost ≤ stock - paid + received)

theorem keepFunded (stock paid cost received : Nat) (funded : cost ≤ stock)
    (safe : keepsFunded stock paid cost received = true) :
    cost ≤ stock - paid + received := by
  simp [keepsFunded] at safe
  omega

def betterReply (price altPrice : Nat) (rival altRival : Bool) (points altPoints : Nat) : Bool :=
  price < altPrice || (price == altPrice &&
    ((!rival && altRival) || (rival == altRival && points < altPoints)))

theorem preferLowerScore (price low high : Nat) (rival : Bool) (h : low < high) :
    betterReply price price rival rival low high = true := by simp [betterReply, h]

theorem preferNonrival (price ours theirs : Nat) :
    betterReply price price false true ours theirs = true := by simp [betterReply]

theorem preferCheaper (price altPrice ours theirs : Nat) (rival altRival : Bool) (h : price < altPrice) :
    betterReply price altPrice rival altRival ours theirs = true := by simp [betterReply, h]

def propose (v : View) : Json := Id.run do
  let actions := ["settle","city","metropolis","farm","improve","wall","discard","attack","defeat","capture"]
  if v.menu.any (fun m => actions.contains ((m[0]?.getD Json.null).getStr?.toOption.getD "")) then
    return .null
  let enabled := priorities.filter v.market.kinds.contains
  let some want := enabled.find? (fun i => (v.mine[i]?.getD 0) < (target[i]?.getD 0)) | return .null
  let surplus := fun i => (v.mine[i]?.getD 0) - (target[i]?.getD 0)
  let pay := choose (enabled.map surplus)
  let some i := enabled[pay]? | return .null
  if surplus i == 0 then return .null
  if canPost v.partners v.market.sent then
    return Json.arr #[toJson "offer", toJson v.market.rev, toJson (lot i 1), toJson (lot want 1), toJson v.partners]
  let rate := v.market.rates[i]?.getD 0
  if [2,3,4].contains rate && canPay (v.mine[i]?.getD 0) rate (target[i]?.getD 0) then
    return Json.arr #[toJson "bank", toJson v.market.rev, toJson (lot i rate), toJson (lot want 1)]
  return .null

def respond (v : View) (o : Offer) : Json := Id.run do
  let decline := Json.arr #[toJson "pass", toJson v.market.rev, toJson v.seat]
  let reply := fun (give take : Basket) =>
    Json.arr #[toJson "reply", toJson v.market.rev, toJson v.seat, toJson give, toJson take]
  let mut give := o.give
  let mut take := o.take
  if let some (receive, pay) := o.flex then
    if pay > 0 then
      take := List.replicate 9 0
      let mut remaining := pay
      for i in v.market.kinds do
        if give[i]?.getD 0 == 0 then
          let n := min remaining ((v.mine[i]?.getD 0) - 1)
          take := take.set i n
          remaining := remaining - n
      if remaining > 0 then return decline
    if receive > 0 then
      let some i := v.market.kinds.find? (fun i => (take[i]?.getD 0) == 0) | return decline
      give := lot i receive
  let some benefit := cards.find? (fun i => (give[i]?.getD 0) > 0) | return decline
  let some payment := cards.find? (fun i => (take[i]?.getD 0) > 0 && (v.mine[i]?.getD 0) > 1) | return decline
  if give.sum ≥ take.sum && cards.all (fun i =>
      (take[i]?.getD 0) == 0 || canPay (v.mine[i]?.getD 0) (take[i]?.getD 0) 1) then
    return reply give take
  return reply (lot benefit 1) (lot payment 1)

def resolve (v : View) (o : Offer) : Json := Id.run do
  let mut best := 5
  let mut winner := Json.arr #[toJson "cancel", toJson v.market.rev]
  for seat in o.peers do
    let .ok reply := o.replies.getObjVal? (toString seat) | return .null
    let .ok (give, take) := (fromJson? reply : Except String (Basket × Basket)) | continue
    let valid := cards.all fun i =>
      let payment := give[i]?.getD 0
      (take[i]?.getD 0) ≥ (o.take[i]?.getD 0) &&
        (payment == 0 || ((o.give[i]?.getD 0) > 0 && i < target.length &&
        payment < (v.market.rates[i]?.getD 0) && canPay (v.mine[i]?.getD 0) payment (target[i]?.getD 0)))
    if valid && 0 < give.sum && give.sum < best then
      best := give.sum
      winner := Json.arr #[toJson "accept", toJson v.market.rev, toJson seat]
  return winner

def trade (v : View) : Json :=
  match v.market.offer with
  | none => if v.seat == v.active then propose v else .null
  | some o =>
    if v.seat == v.active then resolve v o
    else if o.peers.contains v.seat && (o.replies.getObjVal? (toString v.seat)).isOk == false then respond v o
    else .null

def compareViews : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok v := (Json.parse line >>= fromJson? : Except String View) | throw (IO.userError "bad trade view")
    IO.println (trade v).compress
end Market

-- specscore:formalizes feature/scout#req:progress
namespace Progress

def timing (priority : Int) (benefit : Int) : Int × Int :=
  if benefit > 0 then (priority, benefit) else (-1, 0)

theorem conserve (priority benefit : Int) (unhelpful : benefit ≤ 0) :
    timing priority benefit = (-1, 0) := by
  have noGain : ¬ benefit > 0 := by omega
  simp [timing, noGain]

theorem play (priority benefit : Int) (helpful : benefit > 0) :
    timing priority benefit = (priority, benefit) := by
  simp [timing, helpful]

end Progress

-- specscore:formalizes feature/scout#req:routes
namespace ScoredRoute

def holder (lengths : List Nat) (incumbent minimum : Nat) : Nat :=
  let high := lengths.foldl max 0
  let leaders := lengths.zipIdx.filterMap (fun entry =>
    if entry.2 > 0 && entry.1 == high then some entry.2 else none)
  if high < minimum then 0
  else if leaders.contains incumbent then incumbent
  else match leaders with
    | [leader] => leader
    | _ => 0

theorem belowMinimum : holder [0, 4, 4, 0] 2 5 = 0 := by decide
theorem incumbentTie : holder [0, 5, 5, 0] 2 5 = 2 := by decide
theorem tiedWithoutIncumbent : holder [0, 5, 3, 5] 2 5 = 0 := by decide
theorem uniqueAfterCut : holder [0, 5, 4, 3] 2 5 = 1 := by decide

end ScoredRoute

def main (args : List String) : IO Unit := do
  if args == ["board"] then
    for n in Board.examples do IO.println n
    return
  if args == ["market"] then return ← Market.compareViews
  if args == ["tactics"] then
    for priority in [8, 12, 100] do
      for benefit in [-4, 0, 1, 9] do
        let (points, rank) := Progress.timing priority benefit
        IO.println s!"{points}:{rank}"
    for first in [3:7] do
      for second in [3:7] do
        for third in [3:7] do
          for incumbent in [0:4] do
            IO.println (ScoredRoute.holder [0, first, second, third] incumbent 5)
    return
  if args == ["public-prices"] then
    for wanted in [1:4] do
      for ours in [0:11] do
        for theirs in [0:11] do
          IO.println (Market.peerPrice wanted ours theirs)
    return
  for l in [1:4] do
    for r in [1:4] do
      for a in [1:4] do
        for k in ["wait","trade","remove","move","road","settle","city","metropolis",
                  "recruit","promote","attack","capture","defeat","farm","improve","timber","wall","discard",
                  "activate","progress-play","development-buy","development-play","chase"] do
          IO.println s!"{l} {r} {a} {k} {score k l r a}"

        for keys in [["attack","wait","road","attack"], ["wait","attack","road","wait"],
                     ["wait","road","attack","attack"], ["trade","wait","move","attack"],
                     ["settle","city","promote","capture"], ["wait","farm","road","farm"],
                     ["wait","improve","farm","improve"], ["wait","farm","improve","city"],
                     ["discard","discard","discard","discard"], ["wait","wall","road","wall"],
                     ["wait","progress-play","progress-play","trade"], ["trade","activate","promote","wait"],
                     ["wait","development-buy","trade","wait"], ["wait","development-buy","development-play","wait"],
                     ["development-buy","city","development-play","wait"], ["wait","settle","chase","city"]] do
          IO.println s!"menu {choose (keys.map (fun k => score k l r a))}"
        for keys in [["provider-choice","progress-pass"], []] do
          IO.println s!"pending {(choosePending keys).map toString |>.getD "empty"}"
