# Scout · a Hextlers bot

One [Starlark script](pack/choose.star) for all levels. Scout selects the first highest-scoring legal move. It has no clock, private state or network. A human can change the [declared settings](pack/manifest.json) before play. The game host owns the timer, selection validation and recheck. This first strategy does no lookahead. It may miss tactical opportunities or prefer a new road over saving for a city or a tied settlement. Reserved still values attacks. Difficulty labels describe weights and have no measured strength guarantee.

Use Go 1.27.3, the pinned Lean toolchain and Specs Core CLI 0.68.1. Run `bash check.sh` to compare [Lean](pack/Choose.lean) with the script over 432 scores and 216 four-entry menus. Go independently checks 6,912 action pairs against the scores. See [the contract](spec/features/scout/README.md). Contribute policy, proof, examples and revised manifest together in a reviewed change. The [game](https://github.com/sneat-games/hextlers) pins reviewed releases separately. AGPL-3.0-only.

Before rolling, Scout plays Emergency Timber when offered. It scores the card at 9 and keeping it at 1. The host controls eligibility. After the roll the same wait option ends the turn.

Scout scores city improvements and farms at 10 and settlements at 11. When improvements tie for the highest score, it takes the earliest offer regardless of track or level. At Bold risk a road scores 11, so building roads can delay an improvement. With Iron World enabled, the game only offers affordable moves.

All four winning positions, late ties and setting-dependent selections are exercised. The model proves a two-entry tie, not general optimality. The example prefers waiting over trades or destroying roads. Movement ties with waiting, so menu order matters.
