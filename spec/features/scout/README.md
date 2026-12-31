---
format: https://specscore.org/feature-specification
status: Implementing
---

# Feature: Scout bot

> [SpecsCore.**Studio**](https://specscore.studio): | [Explore](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=explore) | [Edit](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=edit) | [Ask question](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=ask) | [Request change](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=request-change) |
**Status:** Implementing
**Source Ideas:** —

## Summary

Choose legal actions, including scored route tactics and Cities & Knights progress cards, and negotiate exchanges with other seats or the bank.

## Problem

Players need reproducible decisions without secret information or an extra turn.

## Behavior

#### REQ: choose

Choose the highest scored legal move. Resolve equal scores by board value when supplied, then by first position in menu order. Return the index without mutating the list. Give farms and city improvements 10 points each, just below settlements at 11. Rank every legal improvement equally regardless of its track, target level or bot settings. Take the earliest top-scoring offer, including ties between improvements and farms. Weight city and metropolis upgrades by difficulty, roads by risk and combat by aggression. At Bold risk, a road scores 11 and outranks a city improvement. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

In Standard, score a legal development purchase at 6 and playing an available card at 8. Use the existing free-road ranking for Roadworks and the robber policy for Patrol. Choose each Harvest resource from the current hand and outstanding build costs. For Levy, estimate the yield from public production and hand sizes. The deck order and opponents’ card identities remain private.

Before the roll, score Emergency Timber (`timber`) at 9 and keeping it (`wait`) at 1. Play the card whenever offered. The host supplies the permitted choices and handles the private eligibility check. The ordinary chooser receives its own menu, settings and optionally the public board described below. After the roll, `wait` ends the turn. Use a fresh menu for each decision.

For placed games the host can pass a sixth argument with the active player, public site owners and building levels, incident productive tiles per corner (resource, roll, commodity eligibility), edges, road owners, remaining road stock and opening status. Never include hands or future rolls. Count four points per way to roll a tile number, or six for a city commodity tile. Add seven per distinct new resource and three per distinct new number compared with owned homes. Prefer opening sites with a productive two-edge exit, adding 100 and one sixth of the best exit value rounded down. Rank upgrades against the other owned homes, excluding the upgraded site from existing coverage.

Consider only unused edges leading out of the existing network through empty corners. Target a productive corner outside the network with no adjacent building. Stop each path at its first productive destination. Look ahead up to three new roads within stock and divide target value by distance, rounding down. Skip paid roads without a destination and save for a settlement once a productive site on the existing network can be settled. The host limits road pieces and does not have a separate settlement stock. On a compulsory opening menu with no viable route take the first legal road. Recompute after each move. A later opponent may block a previously viable plan.

After setup, when the public board includes the applicable build costs and both a settlement and a city upgrade are legal, compare the production added by each move. Use current unblocked pips and retain the coverage weights for new resources and roll numbers. Add eight points for a settlement a rival could claim or exclude from their existing roads. A rival corner must pass the occupancy, connectivity and home spacing rules. If the public score and goal indicate a legal build will win the game, choose it before ordinary actions. Opening and dedicated progress menus use their existing rankings.

Score a wall at 9. On a seven, the host may instead offer only mandatory discards. Score each discard at 1 and take the first menu entry each time, so the provider can put the most plentiful kind first. Never infer the contents of other hands.

With a legacy menu, score progress card play at 8 and score activation at `4 + 2 × aggression`, the same as promotion. A dedicated menu requires at least one entry. Use its first entry in the legacy format, with the established public board ranking for optional free roads. The host samples any required randomness when committing the selected move.

#### REQ: knights

A knight stays where it is recruited, and its owner cannot settle on that corner before it leaves. Skip a recruit on a corner where Scout can already settle, unless it takes or cuts the Longest Route. Among the other corners prefer one that rival roads touch as well. When a card makes a knight retreat or places a new one, avoid the own building sites too.

When the host sets `garrisons`, homes hold knights and one knight can stay on a corner that its owner settles. Then no corner is closed to recruits, and a corner beside an own home with room is worth one point more. Score the move of a knight from outside into a home one point above activation, because a knight at home is ready without grain. Take the strongest first. Leave knights at home there.

Score `chase` at 12, above a settlement and below an attack. Use it only when the robber stands on a productive tile beside an own building. Choose the new tile and the victim as after a seven.

#### REQ: routes

For placed matches with scored routes, the host may include public `route` with `holder`, seat-indexed `lengths`, `minimum` and `points`. Zero represents no holder. The public `routeLength(roads, sites, seat)` function computes the applicable route rule on a projected board. Its inputs describe roads and site owners. An optional `routeCache` is allocated by the host for one deciding seat and board snapshot. Scout reuses public road topology, connected groups, normalized route projections and board valuations across trade and ordinary choice in that operation. A blocking move rebuilds only the sections touching its changed corners. When a road joins sections, the other sections retain their exact scores. The host starts a fresh cache for the next operation. Keep the board facts and menu read-only. Read the current knight count at a source to determine whether moving one leaves it occupied.

Compare legal recruitment, knight movement, settling and road construction with the current title. Prefer a move that wins the game or claims the title, or blocks the incumbent at a junction. Consider the underlying production and road goals when scores are close. Never move a knight off a junction when that alone gives a rival the title. Preserve an owned title and avoid awarding a rival a sole win. The scoring forecast retains a qualifying incumbent tied for longest, awards a sole leader, and otherwise leaves the title vacant. During market decisions, defer a new proposal when a legal tactical move would secure or break the award.

Right of Way uses only legal open road choices and values an opponent's lost title or shortened qualifying route. If a qualifying tie leaves the title vacant, a removal can award its points to the remaining sole qualifying leader. A field entirely below the minimum leaves the title vacant. Moving an owned road requires a better replacement, such as a productive new branch or a path to the title. Preserve already connected productive sites. Check the two least damaging candidate removals and up to four plausible replacement edges each for a title opportunity, then rank the legal replacement again from the board after removal. Paver Crews also values a legal free road that claims the title. Bound additions by connected road capacity and cache equivalent affected-seat graphs. A road group without a fork uses all its edges. For other groups, reserve work before calling the exact scorer. Conserve optional cuts and relocations when the reserve cannot establish that they are safe.

#### REQ: progress

The host can supply `progress` on the board for placed matches. It gives the deciding seat the current phase and public terrain, tiles, robber, wall, knight and readiness, improvement, merchant, threat and progress-hand-count facts. The host can include that seat's own applicable improvement prices, market rates, and the authorized prior choice or public unit facts relevant to its current response. Exact cards in another hand enter a decision only through the menu granted to the deciding seat in a legally revealed prompt. Do not query opponent holdings, private progress decks, future samples, or server queues. Use the existing score and first-entry fallback when a provider omits the projection or uses an unknown card.

For each playable card, check whether its effect helps in this position. Conserve it if its useful targets, economic value or safety conditions are absent. Let an immediate winning build or action lead. Resolve useful card and route opportunities before speculative offers, while respecting the roles and consent rules for an outstanding offer. Choose an authorized optional pass over a wasteful effect. When a response is required, minimize damage to the deciding seat's protected plans or select the strongest gain from the legal menu.

| Card | Play and response policy |
| --- | --- |
| Dialwright | In the pre-roll window, compare expected dice with a chosen sum. Favor relevant production, account for the known red-die eligibility rules, and price the risk of a seven using the public discard limit and own hand. |
| Hoistwright | Discount a reachable improvement when an owned city and current commodity hand can use it this turn. |
| Bastion Works | Use a free wall on a legal unwalled city. Favor protection when the hand is large and rank candidate buildings by production. |
| Contour Survey | Favor a swap that improves relative production, considering pip counts, reach and the robber. Confirm improvement again at the second prompt. |
| Catchment | Value two grain per distinct touched grain tile. Use the deciding hand to bound available supply and let the engine apply the actual bank supply. |
| Ward Clinic | Save materials or enable an immediate city upgrade with its discounted cost. |
| Quarry Charter | Value two stone per distinct touched stone tile, using the same supply and reserve checks as Catchment. |
| Paver Crews | Build only a useful legal free road. Re-evaluate the exact legal second road after the first. |
| Forge Tutors | Prefer legal promotions and stronger ready defenders when an invasion approaches. Re-evaluate the second prompt. |
| Right of Way | Prefer a safe rival cut or move a disposable owned road to a better connection. |
| Mustering Call | Ready knights when combined defence or the defending award can improve. Conserve the card when readiness already meets the need. |
| Quiet Inquiry | Use public progress-card counts to choose a target. Rank stolen cards from the authorized menu, never from a preview. |
| Border Writ | Consider the rival's best legal retreat before displacing its knight. On retreat, protect route standing and prefer a stronger new junction. |
| Seizure Order | Consider the eligible rivals' public wallet totals and score. On required disposal, protect materials for the next build or improvement. |
| Roving Levy | Target useful rival production and more collectible victims while protecting own income. Blind transfers use host randomness. |
| Pledge Levy | Target a rival whose weakest possible surrender still produces value. Surrender the least useful eligible knight when targeted. Rank legal replacements by strength and route effect. |
| Tribute Feast | Play when higher-scoring rivals can pay. For a required gift, protect materials for the next build or improvement. |
| Quayside Barter | Offer spare resources when a safe rival could pay a commodity. On a required reply, give the least harmful commodity. |
| Tithe Audit | Target a higher-scoring rival with cards. At each authorized prompt, prefer a card advancing an actual shortage. |
| Market Steward | Claim or retain a merchant point with a usable trading resource. Account for the previous holder losing the point. Prefer securing a sole win and pass if the transfer gives a rival the win. |
| Convoy License | Use the temporary better rate for genuine surplus after preserving near-term builds. |
| Bulk Requisition | Estimate useful resource demand from own shortages and probable supply from rival wallet sizes and public production. |
| Guild Requisition | Apply the same approach to commodities and the public city production that could supply them. |

Public Archive and Civic Charter award points automatically on draw. Neither card requires a bot play choice. For other mandatory interruptions, choose a low-value progress discard, protect a productive city during pillage, use the public levels to select a defence reward deck, and apply the robber and victim valuations to ordinary robber prompts.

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

#### REQ: classic

The board of a classic game has `classic: true`. Everything in this section depends on that field, on a new menu kind or on a new market fact, so the choices of earlier games do not change.

Only the player on turn wins, at the goal or above, whatever the others have. So a build or a trade that reaches the goal wins, also in a tie or behind a rival. A move that brings a rival to the goal counts as a loss, because that rival wins on its turn.

A seat has five settlements and four cities. Count them from the public sites. Do not plan, trade or build roads for a settlement when no piece is left, nor for a city. The same count tells which rivals can still take a corner. `lostCities` lists the pillaged cities that keep their city piece. Their owner can raise only these.

Score `displace` at 1 like `move`, and rate it by its effect on the Longest Route: the knight leaves its corner and takes the corner of the weaker knight. Displace a knight that has no corner to go to as well, one point above activation, unless the barbarians have four steps or more behind them. Never leave a junction, also not for another one, when that gives a rival the title. Recruit last on corners of a rival that has a ready knight of a higher rank outside its homes. The owner of a displaced knight chooses the retreat as with Border Writ, also when no card was played.

Scout answers Quayside Barter at once and never postpones the remaining offers (`progress-later`). When the turn menu offers to go on (`progress-barter`), it does so at the score of a card if a good offer exists, and otherwise not.

In the phase `relief` Scout takes one free resource, chosen like a card of Harvest from its hand and the missing build costs. Pass when nothing is left.

The market of the active seat has `supply`: how many cards of each kind the bank can still sell, up to three. A player learns the same by asking the bank. Never pass the exact number, because it would show what the other hands hold. Skip kinds that ran out, buy no more than is left, and count the price of the bank only when it can sell everything that Scout needs.

An improvement costs commodities only. It wins a metropolis at level four on a free track and at level five while the holder has only four (`metropolises` names the sites, `levels` the levels). Score an improvement with a site at 27, below a claim of the Longest Route and above every build, because it brings two points. Choose the city with the highest production, which can no longer be pillaged. Choose it before anything else when two points win the game.

Compare the plans by points per round: `48 × points ÷ (4 + quarters of a round until the hand pays)`, points in fifths. A settlement or a city brings five, a metropolis ten. A development card and any other improvement bring about two: one development card in five is a point and more than half are patrols for the Largest Army, and a level brings card chances. When no corner is reached, the first road of the way to one is a plan at the points of a settlement, with the time that all its roads and the settlement take. Without these plans a player who is boxed in never trades and loses a full hand to every seven. Among equal plans keep the value of the site.

Forecast the time from the own homes: each roll pays a tile by its number of ways, a round has one roll per living player, and the bank turns what is left over into missing cards at the own rates. Add the free cards of the roller only when the host switched them on (`bonusCards`), never by the version. The forecast ignores sevens, trades with players and shortages. It ranks plans and does not predict a turn.

The forecasts cost steps on every turn, so a classic game halves the reserve for exact route lengths. Offer only for the three best plans, and only for the best one when half of that reserve is used. A seat that answers an offer does not plan roads.

Commodities that the next level of their track does not need can pay the bank and other players. A commodity that a plan lacks can be bought like any other card. Discard the card that the plans need least instead of the most plentiful one.

A proposal of another player arrives as an offer with `proposed: true` and one reply per proposer. Judge each reply on its own, accept the cheapest good one or cancel all.

The merchant on the desert brings its point and no rate.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road and improvements competing with a city or farm. Check real improvement tuples on each pair of distinct tracks. Vary both target levels independently from one to five. Changing only those fields must preserve the earliest winning position.

**Given** any bot settings, **when** the pre-roll menu contains only `wait`, **then** choose index 0. With `timber` appended, choose index 1. In discard-only menus choose the first entry. Prefer walls to waiting and suppress proposals for either new kind. Confirm that at Bold risk a road beats an earlier city improvement.

**Given** any bot settings and a legacy menu, **when** a legal `progress-play` or `activate` is offered, **then** choose according to its score and retain first position on a tie. Preserve the legacy dedicated-menu fallback and its optional free-road ranking. Reject an empty dedicated menu and reject an unrecognized action in ordinary mode.

**Given** a public position, **when** two sites tie on action score, **then** prefer higher production, fresh resources and roll diversity and account for city commodities. Compare examples against the Lean utility and distance model. Lean covers utility and distance examples. The graph traversal, road suppression and tie ordering are exercised by executable tests. Check the graph search independently with frozen menus, blocked and occupied paths, a dead end before a viable opening road, exhausted reach and newly connected sites. Refuse a pointless paid road at every setting.

**Given** a legal city upgrade and a reachable settlement, **when** the yield advantages swap, **then** the action order swaps as well. With similar yields, check an unrepresented resource, a rival on the same site, a rival on a legal adjacent site and a rival at an adjacent corner where spacing forbids a settlement.

### AC: knights

**Given** a corner that Scout can settle and one beside its home, **when** recruiting without garrisons, **then** it takes the second and prefers waiting to blocking the first. With garrisons it can use both. **Given** knights outside a city with room, **then** it moves the strongest in before it pays grain, and it does not move one out. **Given** the robber beside an own building, **then** it chases before it settles. It keeps its knight when the robber stands on a desert or beside rivals only.

### AC: routes

**Given** a rival holding Longest Route, **when** legal recruitment, movement or settlement can block its junction safely, **then** choose the tactical action over ordinary alternatives. Exercise a road taking the title, a queued legal free road taking it after an owned relocation, an opposing open road removal, own title protection and a cut that would hand a third seat the winning points. Compare incumbent and vacancy handling with Lean. Exercise exact scoring within the host's decision budget. Check that knight moves sharing a projected blocker reuse its score, different blockers get separate scores, and the next board snapshot starts fresh. Check that splitting or joining one part of a player’s network leaves other sections and their exact scores intact. Exercise a large legal movement menu alongside several playable cards.

### AC: progress

**Given** each playable card, **when** the legal menu and visible facts offer a useful effect, **then** exercise one named play and one named conservation case. Compare the scenario catalogue with the strategy catalogue and exclude the two automatic draw awards. Check authorized subchoices, mandatory responses, optional passes and conflicting incentives with concrete menu orders. Compare timing thresholds with Lean and exercise the real decisions under a 100,000-step limit.

### AC: classic

**Given** a knight that could displace another without an effect on a route, **then** Scout prefers any useful action and does not displace. **Given** the free resource of the relief phase, **then** it takes the missing one and passes when the menu has nothing else. **Given** a displaced knight without a free corner, **then** it takes the only choice. **Given** a bank that ran out of a kind, **then** Scout buys another missing kind or nothing. Compare the bank purchases with Lean.

**Given** hands, incomes and prices of the bank, **then** Lean and Starlark agree on the time to pay for a build, on the points per round, on the winner at the goal and on the pieces that are left.

**Given** a track one level below a metropolis, **then** that improvement is the best plan when its cards are close, it goes before a city, it takes the better city, and it wins from two points below the goal also behind a rival. A holder at level four can lose the metropolis and one at level five cannot. **Given** no city without a metropolis, five settlements, a lost city, an empty deck or no road pieces, **then** the plan in question is absent. **Given** the free cards of the host, **then** the income has them.

**Given** a rival knight without a retreat, **then** Scout displaces it unless the barbarians are near or a road offers a retreat. **Given** proposals of several players, **then** it accepts the cheapest useful one and declines useless ones. **Given** an open barter, **then** it goes on only for a good offer.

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
