# Scout · a Hextlers bot

One [Starlark script](pack/choose.star) for all levels. Scout ranks legal moves and negotiates trades from a fresh projection of its own hand and visible terms. It has no clock, persistent memory or network. A human can change the [declared settings](pack/manifest.json) before play. The game host owns the timer, selection validation and recheck. Scout counts productive rolls, looks for resources and numbers it lacks, and values commodity production at cities. It plans up to three road pieces ahead, using the public position at decision time. Opponents may still cut off a route before the next turn. Reserved still values attacks. Difficulty labels describe weights and have no measured strength guarantee.

Use Go 1.27.3, the pinned Lean toolchain and Specs Core CLI 0.68.1. Run `bash check.sh` to compare [Lean](pack/Choose.lean) with the script over 540 scores, 324 four-entry menus and 54 dedicated progress menus. Go independently checks 10,800 action pairs against the scores. See [the contract](spec/features/scout/README.md). Contribute policy, proof, examples and revised manifest together in a reviewed change. The [game](https://github.com/sneat-games/hextlers) pins reviewed releases separately. AGPL-3.0-only.

Scout builds a wall in preference to waiting. When discarding, it takes the first legal option, which Standard orders by the number of cards held. Scout rechecks after each card and never proposes a trade during discards.

Before rolling, Scout plays Emergency Timber when offered. It scores the card at 9 and keeping it at 1. The host controls eligibility. After the roll the same wait option ends the turn.

Scout revision 9 scores legal progress card plays at 8 and activating a knight the same as promoting one. When the game asks Scout to resolve a dedicated progress choice, it takes the provider's first legal option from its own menu except when ranking free roads with a public board.

Scout scores city improvements and farms at 10 and settlements at 11. When improvements tie for the highest score, it takes the earliest offer regardless of track or level. At Bold risk a road scores 11, so building roads can delay an improvement. With Iron World enabled, the game only offers affordable moves.

All four winning positions, late ties and setting-dependent selections are exercised. The model proves a two-entry tie. Movement ties with waiting, so menu order matters. Waiting outranks destroying roads.

## Trading

Scout revision 8 supports grain and wool in both game modes. The host calls `trade` by convention alongside the manifest's `choose` action. All difficulties use the same trading policy. When short of materials, Scout offers one spare card for one missing card. If nobody agrees, Scout can use the bank at the price supplied by Standard, including port discounts.

Scout initiates trades only for ordinary resources. It protects supplies for a road plus a settlement or a city, including iron when enabled. When responding, it accepts mixed offers or suggests a smaller exchange. For flexible offers Scout spends spare cards in enabled order and requests the first compatible kind. It values incoming cards equally by count, so it can miss a good long-term deal or help a rival.

The [market tests](trade_test.go) compare 165 examples with Lean and run each through all 27 Scout settings. Lean proves properties of the posting and payment checks, the reserve calculation and the width of single-kind baskets. The tests check complete decisions against the model. The host enforces consent, legality, time limits and the one-second decision interval.
