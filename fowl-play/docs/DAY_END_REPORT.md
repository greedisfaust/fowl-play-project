# Daily Performance Report

The report is a persistent `DayEndReportManager` autoload. It is shown only for the Casino → Apartment transition. MainController first fades to black and installs the Apartment behind the overlay; the report then plays above the black transition layer, and the fade-out reveals the Apartment only after the report finishes. It does not add a world, alter RunManager phases, or mutate CasinoWallet.

## Accounting

Each player's plotted value is the cumulative sum of their settled wager `net_result` (gross return minus stake), attributed by the wallet ledger's `peer_id`. A shared-wallet balance is not divided or attributed to individual players. The chart samples every player after each settled wager so all lines share one horizontal event timeline. Refunded or still-open wagers do not count as gambling results.

The final wallet and quota come from CasinoDayManager's recorded day result. The deadline path preserves the existing pre-cleanup wallet snapshot; early departure uses the post-cleanup final wallet.

## Presentation

- JetBrains Mono typography, restrained dark panel, gold report accent.
- Day number fades in and moves into the header.
- House commentary uses compact player-colored event cards, with green net gains and red net losses. It selects the largest settled win and largest settled loss, plus the quota verdict.
- The report animates in with staggered card movement and a compact player-colored graph.
- Day 10 distinguishes contract completion, the first failed attempt with its real 50% House continuation advance, and a final failure after that continuation has already been used.
- Player lines use the current PlayerIdentity palette, draw left-to-right, share a zero baseline, and show their final net result.
- All peers receive the same host-built report snapshot.
- Players can vote with E or Space after a short opening delay. A visible countdown automatically closes the report after 15 seconds; unanimous team votes can close it earlier. The report replaces the normal 3-second arrival hold only on this Casino → Apartment transition.

## Verification

Run `tests/run_day_end_report_checks.bat` from Windows with Godot installed. It checks settled-wager attribution, cumulative player samples, real-event commentary, and report reset behavior.

The headless check does not replace an in-game multiplayer visual check. Verify a two-player Casino day, a successful early return, a deadline return, a failed quota, and the Day 10 result. Confirm every peer sees the same report and the Apartment arrives only after the report closes.

## Current implementation verification boundary

The report manager is an autoload CanvasLayer and also owns the terminal Game Over / contract-ending presentation. RunManager resolves the day result and continuation phase before MainController presents the Casino → Apartment report. Player graph totals are cumulative settled wager net results attributed by bettor peer ID; they are not shares of the team wallet.

Code inspection confirms the data and transition path, but does not prove the rendered graph, announcement layout, vote timing, Game Over visuals or all multiplayer peers' presentation. Use `tests/run_day_end_report_checks.bat` for the focused automated contract and separately perform the visual two-player and Day 10 playtests. Mark results only from observed output.
