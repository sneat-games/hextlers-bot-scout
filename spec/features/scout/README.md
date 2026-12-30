---
format: https://specscore.org/feature-specification
status: Implementing
---

# Feature: Scout bot

> [SpecsCore.**Studio**](https://specscore.studio): | [Explore](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=explore) | [Edit](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=edit) | [Ask question](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=ask) | [Request change](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=request-change) |
**Status:** Implementing
**Source Ideas:** —

## Summary

Choose an ordinary action from a visible menu and negotiate exchanges with other seats or the bank.

## Problem

Players need reproducible decisions without secret information or an extra turn.

## Behavior

#### REQ: choose

Choose the highest scored legal move. Resolve equal scores by board value when supplied, then by first position in menu order. Return the index without mutating the list. Give farms and city improvements 10 points each, just below settlements at 11. Rank every legal improvement equally regardless of its track, target level or bot settings. Take the earliest top-scoring offer, including ties between improvements and farms. Weight city and metropolis upgrades by difficulty, roads by risk and combat by aggression. At Bold risk, a road scores 11 and outranks a city improvement. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

Before the roll, score Emergency Timber (`timber`) at 9 and keeping it (`wait`) at 1. Play the card whenever offered. The host supplies the permitted choices and handles the private eligibility check. The ordinary chooser receives its own menu, settings and optionally the public board described below. After the roll, `wait` ends the turn. Use a fresh menu for each decision.

For placed games the host can pass a sixth argument with the active player, public site owners and building levels, incident productive tiles per corner (resource, roll, commodity eligibility), edges, road owners, remaining road stock and opening status. Never include hands or future rolls. Count four points per way to roll a tile number, or six for a city commodity tile. Add seven per distinct new resource and three per distinct new number compared with owned homes. Prefer opening sites with a productive two-edge exit, adding 100 and one sixth of the best exit value rounded down. Rank upgrades against the other owned homes, excluding the upgraded site from existing coverage.

Consider only unused edges leading out of the existing network through empty corners. Target a productive corner outside the network with no adjacent building. Stop each path at its first productive destination. Look ahead up to three new roads within stock and divide target value by distance, rounding down. Skip paid roads without a destination and save for a settlement once a productive site on the existing network can be settled. The host limits road pieces and does not have a separate settlement stock. On a compulsory opening menu with no viable route take the first legal road. Recompute after each move. A later opponent may block a previously viable plan.

After setup, when the public board includes the applicable build costs and both a settlement and a city upgrade are legal, compare the production added by each move. Use current unblocked pips and retain the coverage weights for new resources and roll numbers. Add eight points for a settlement a rival could claim or exclude from their existing roads. A rival corner must pass the occupancy, connectivity and home spacing rules. If the public score and goal indicate a legal build will win the game, choose it before ordinary actions. Opening and dedicated progress menus use their existing rankings.

Score a wall at 9. On a seven, the host may instead offer only mandatory discards. Score each discard at 1 and take the first menu entry each time, so the provider can put the most plentiful kind first. Never infer the contents of other hands.

Score a legal progress card play (`progress-play`) at 8, including before the roll. Score knight activation (`activate`) at `4 + 2 × aggression`, the same as promotion. Score by action kind, independent of the card ID or knight location.

A provider may interrupt a turn with a dedicated progress choice, including one for another seat. For optional free roads call `choose(menu,level,risk,aggression,pending=True,board=board)` with pass at index zero. Use the same path scoring, exclude destinations adjacent to an already reached productive settlement site, and pass if no path qualifies. Otherwise the host calls `choose(menu,level,risk,aggression,pending=True)` with only the responder's fresh legal menu. Require at least one choice and select index zero. The provider orders that menu, so Scout does not need to understand its choice names, private payloads or randomness. The host supplies any required samples when committing the selected choice.

#### REQ: market

Use the same script and `trade(view,level,risk,aggression)` policy across settings. After rolling, the host supplies a read-only projection of Scout’s seat, active seat, own hand, eligible partners, own ordinary menu, enabled kinds, rates, revision, offer count and any addressed offer. Only the active proposer needs other players’ responses. Only voluntary replies reveal terms. Exclude other hands, private menus and future draws. Standard checks offer validity and settlement. The host enforces roles, turn timing, a fresh decision after at least one second per operation and the settings bounds.

The host calls `trade` by convention alongside the manifest's `choose` action. Use nine counts for hands, rates and trade baskets in wood, stone, brick, iron, grain, wool, paper, coin and cloth order. Zero rates indicate disabled kinds. Grain and wool are enabled in both modes, iron requires Iron World and the last three slots hold Cities & Knights commodities. Both baskets always describe what the active seat gives and takes. Return one command with the current market revision or no command. With no offer, no command allows the ordinary chooser to act. With outstanding replies it means wait.

Defer a new trade if a settlement, city, metropolis, farm, improvement, wall, compulsory discard or attack, including capture or defeat, is available. Exclude commodities from Scout's own proposals. Each bank purchase reduces the total cards.

For placed games the host can supply `board`, `cost` and `totals` in the view to enable build-directed trading. The board uses the choosing projection for Scout's seat, with the current robber tile excluded from income. `board.mode` identifies expansion games so Scout can account for a rival's possible metropolis upgrade. An own metropolis plan also requires the host's `board.metropolisUnlocked` flag for the viewing seat. A missing flag leaves this plan unavailable. The per-kind `cost` map supplies current ordinary build prices. Vectors may omit trailing commodity slots. `totals` lists each seat's public wallet size, including goods. Optional `scores` and `goal` give public victory points and the winning target. Optional `limits` gives each seat's discard-on-seven threshold. All seat-indexed lists include an unused seat zero. A responder needs its own hand and addressed offer. Bank rates and legal menus may be absent from responder views.

1. Look for a legal settlement or upgrade with one to three missing cards. Request every missing card, reserving the rest of the build cost. Start by offering one card for a one- or two-card shortage, or two cards for three. After a cancellation, add exactly one card for the same shortage and stop when the payment cannot improve within the reserve and budget. Use the host's sent count and the list of peers from successful trades. Post at most three times and stop peer offers after a successful exchange. Apply the same payment ceiling to raises and counters. The usual ceiling is two cards, rising to three for a larger shortage when Scout's hand supports a premium or when the exchange would fund an immediate sole win. A three-for-two that funds a build may also qualify by taking Scout down from one above its actual discard limit to that limit. Judge discard relief from the complete counter, including any extra cards received. Decline a raise at or above the price of an affordable bank alternative. Only invite eligible seats whose public wallet could supply the request. If there is no immediate target, the legacy one-card gathering offer stays single-attempt.
2. Answer only an addressed pending offer and use only concrete reply terms. Protect every already funded reachable settlement and city upgrade. Favor trades that newly fund a build. When a fair exchange would leave the build unfunded, Scout can request a different enabled resource that immediately funds it. Consider the discard threshold when increasing the hand. Accept a generous exchange if it adds at least two cards and the net gain exceeds the extra expected discard on the next roll. Accept a one-card disadvantage when a richer Scout advances toward a build. For flexible terms, resolve the unspecified basket with spare cards in enabled order or a compatible requested kind. Check those terms against the same reserve and safety rules. When necessary, propose a smaller counter from the given kinds or pass.
3. Wait for every addressed response before resolving a proposal. A valid reply covers the full shortage and all originally requested amounts, pays only held cards, and preserves the selected build's materials. Refuse trades with a player at or within one point of the goal. The exception requires an active Scout to immediately afford a legal build that reaches the goal and gives it the sole highest score. Rank other late-game leaders by how far ahead they are of Scout and the field. Avoid a commanding leader within two points, and avoid giving a late leader a basket that could immediately fund a legal build. Count only useful received cards toward that cost, then use the public wallet size to bound their unknown remainder. Use `opponentCost` for this check when supplied and reserve `cost` for Scout's own plans. If a riskier leader is the only acceptable respondent and a better offer to safer peers is possible, cancel and retry. Among other qualified replies, consider build value, price, noncompetition and lower absolute points, with seat number breaking remaining ties. The host validates both wallets again before transferring cards.

When choosing which surplus to pay, assign ordinary cards four units and wool three. Give expansion grain two extra units. An ordinary resource with zero or low unblocked yield is dearer when Scout has unblocked production of at least two kinds. An affordable port rate can increase a card's value. Discount excess copies by up to two units. Reject a raise or counter that trades a scarce or valuable card when its basket costs materially more than the needed cards. A responder applies the same value guard to any exchange that leaves its build unfunded, even when the exchange reduces the shortage. Immediate winning builds and safe trades newly funding a responder's development may justify an exception. The weights express Scout's priorities.

With a legacy view, or with an empty partner list when opening a market decision, use the original reserve and bank behavior. Reserve for a road plus a settlement or a city. Aim for two wood, three stone, two grain, one wool, two brick and one iron when enabled. Choose the first shortage in that order and the largest surplus. With no placed build target, this reserve can also supply a generic proposal. The legacy policy offers one card for one and buys one card at the bank if the quoted rate is affordable. A legacy responder holds back one of each paid kind, takes at least as many cards as it pays, or offers a smaller counter. Legacy resolutions prioritize the lowest acceptable price and preserve invitation order when prices tie. Public resolutions of generic proposals use the same noncompetition and score preferences as build-directed proposals.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road and improvements competing with a city or farm. Check real improvement tuples on each pair of distinct tracks. Vary both target levels independently from one to five. Changing only those fields must preserve the earliest winning position.

**Given** any bot settings, **when** the pre-roll menu contains only `wait`, **then** choose index 0. With `timber` appended, choose index 1. In discard-only menus choose the first entry. Prefer walls to waiting and suppress proposals for either new kind. Confirm that at Bold risk a road beats an earlier city improvement.

**Given** any bot settings, **when** a legal `progress-play` or `activate` is offered, **then** choose according to its score, retain first position on a tie and ignore the move payload when scoring. With a dedicated progress menu, take the first choice except when ranking free roads with board information. Reject an empty dedicated menu and reject an unrecognized action in ordinary mode.

**Given** a public position, **when** two sites tie on action score, **then** prefer higher production, fresh resources and roll diversity and account for city commodities. Compare examples against the Lean utility and distance model. Lean covers utility and distance examples. The graph traversal, road suppression and tie ordering are exercised by executable tests. Check the graph search independently with frozen menus, blocked and occupied paths, a dead end before a viable opening road, exhausted reach and newly connected sites. Refuse a pointless paid road at every setting.

**Given** a legal city upgrade and a reachable settlement, **when** the yield advantages swap, **then** the action order swaps as well. With similar yields, check an unrepresented resource, a rival on the same site, a rival on a legal adjacent site and a rival at an adjacent corner where spacing forbids a settlement.

### AC: market

**Given** a fresh, valid legacy market projection, **when** Scout negotiates, **then** Lean and Starlark must match the expected complete command at all settings. Use frozen inputs and a 100,000-step script limit. Check rates 2, 3 and 4, missing and disabled kinds, reserve boundaries, competing moves, equal surpluses and no second publication in one turn. Exercise grain and wool with every combination of Iron World and Cities & Knights. Audit Lean proofs for posting and payment, nine-slot lots and projected building costs.

Check mixed commodities, the last card, smaller counteroffers, declined and unanswered invitations, an unaffordable counter, a changed ask and a price equal to the bank. Accept a generous two-for-one offer as a responder and a counter delivering an extra requested card as proposer. With equally priced replies, favor invitation order even if the first invited seat has the higher number.

**Given** public build context, exercise complete autonomous 1:1, 2:1, 1:2, 2:2, 2:3 and 3:2 offers, including requests and payments that mix resources. Vary only the public hand size to adjust the same offer's price. Replay equivalent acceptances with a competing recipient, a lower-scoring recipient and reversed invitation order. Compare a winning 3:1 acceptance to affordable port alternatives. A responder must pass on trading the last wool needed by its funded settlement and accept the same terms with spare wool and room under its discard threshold. Verify addressed replies without bank rates or a menu. Change data outside Scout's view without changing its offer. Compare price boundaries with Lean, and run a dense 54-corner case inside the decision budget.

**Given** declined offers, check ascending prices with one, two or three requested cards and a mix of payment kinds. Stop after a success, against an equal bank quote or after the publication limit. At goals four, ten and thirteen, check near-winning peers, severe leaders, early leaders, ties and the immediate sole-win exception. Verify discounted opponent costs in an otherwise identical pair. Compare common wool with scarce wool, standard grain with expansion grain and a cheap raise with a scarce raise that should stop.

**Given** an expansion city one point from victory, check the same metropolis offer and acceptance with the viewing seat's unlock missing, locked and unlocked. Keep the scarce grain when receiving brick only reduces a shortage and take the brick when it funds the settlement. With equal wallets, check that a third-card payment for two cards requires discard relief for both a raise and a counter. Change only the wall-adjusted limit and check that the exception disappears.

## Open Questions

How should these parameters change after balance trials?

---
*This document follows the https://specscore.org/feature-specification*
