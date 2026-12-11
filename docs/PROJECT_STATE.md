# Fowl Play — Current Project State

> Recovery note (2026-12-12): This document restores the last audited V2 project-state snapshot. The current `main` also retains later tutorial and scene edits from the pre-repair tree; those have not been runtime-verified as part of this recovery.

**Last audited:** 2026-12-12  
**Restored branch:** `main` (V2 baseline restored; see recovery note below)  
**Baseline source commit:** `27a97365de40f6d30a533b3a02eb6d41f093fd71`  
**Current status:** Owner reports the current game is working after the title/host/join, Escape menu, and disconnect recovery fixes. This is owner-reported runtime status, not a fresh full test run by the auditor.

## Current build summary

Fowl Play is a 1–4 player first-person multiplayer physics party game set in The House, a chicken-themed casino. Players share one wallet and must meet escalating daily quotas over up to ten days to nullify a contract. Players can punch, charge/lunge, parry, knock down, carry, drop and throw limp players.

### Startup and session flow

- Godot project: `fowl-play/`; startup scene: `res://world/main.tscn`.
- Main scene starts with the title screen; player spawning is gated until the player enters the game.
- Title menu supports Host Game, Join Game, How to Play, Settings and Quit.
- Host startup tries the configured ENet port (default 7777) and up to four consecutive alternatives; the actual port is displayed to the host.
- Join accepts an IPv4 address with optional `:port`.
- In-game Escape opens a local pause overlay: Resume, Settings, How to Play, Leave Session. It does not pause other players.
- Settings currently expose master volume, mouse sensitivity, fullscreen and VSync, persisted by SettingsManager.

### World and progression

- Physical worlds: Apartment and Casino. Rest is a RunManager phase using the Apartment scene; there is no separate Rest world.
- Fresh run begins when the team makes its first valid Apartment elevator departure. Shared wallet initializes to 1,000; run starts Day 1.
- Casino timer is 300 seconds and starts only after the first player exits the destination Casino elevator.
- Quota formula: `ceil(W * (1.50 + M))`, where W is available shared wallet at day start and M is the daily multiplier.
- Multipliers Days 1–10: 0.25, 0.28, 0.32, 0.36, 0.40, 0.45, 0.50, 0.55, 0.62, 0.70.
- Meeting quota unlocks early return but does not stop the timer. Falling below quota relocks early return. Bankruptcy permits return only when available funds and reserved wager total are both empty.
- The full wallet carries forward; it is not reset daily.

### Active casino catalog

Exactly six game definitions are registered and selected each day:
1. Chicken Cross
2. Egg Plinko
3. Cluckpot
4. Perya Color Game
5. Eggsweeper
6. Wheel of Fortune

Six editor-authored table slots are populated from the daily selection. Roulette files remain in the repository but Roulette is excluded from the production catalog/spawner. Blackjack and Poker are not registered in the audited branch. CasinoManager supports catalog growth to nine while selecting six.

### Failure, continuation and ending rules

- First failed casino day grants one continuation loan equal to 50% of that day's starting wallet (rounded up).
- If first failure occurs on Day 10, Day 10 is replayed after Rest with the loan.
- A later failure after the one-time continuation has been used enters RUN_FAILED / Game Over.
- Passing Day 10 enters CONTRACT_FULFILLED / contract-ending presentation.
- `CONTRACT_EXTENDED` exists in the enum but is not reached by the audited RunManager logic.
- Daily report is presented during Casino → Apartment transition. It shows final wallet/quota, player-attributed settled wager net results, graph, House commentary, combat knockdowns, and continuation/ending highlights. Game Over offers Play Again / Exit.

## Architecture ownership

| System | Owner / source |
|---|---|
| ENet session, peer roster, identity, network RPCs | `core/network.gd` / Network autoload |
| Persistent Main, world swap, player spawning | `world/main_controller.gd` |
| Run phase, day number, continuation, terminal outcome | `core/run_manager.gd` |
| Shared funds and wager ledger | `casino/shared_wallet.gd` / CasinoWallet |
| Casino timer, quota, result snapshot, table cleanup | `casino/casino_day_manager.gd` |
| Game catalog and six-game draw | `casino/casino_manager.gd` |
| Shared table lifecycle | `casino/base_table.gd` |
| Elevator occupancy/choreography/departure | `world/elevator/` |
| Daily report and Game Over presentation | `core/day_end_report_manager.gd` |
| Title/pause UI and connection screens | `ui/title_screen.gd` |

## Code-trace audit (2026-12-12)

**Method:** read-only tracing of the current branch source and documentation. No Godot executable was run; no automated suite or fresh multiplayer run was executed by the auditor.

- [CODE-TRACED] Title → Host/Join → player-spawn gate in MainController.
- [CODE-TRACED] ENet host port fallback and optional port parsing in Join flow.
- [CODE-TRACED] Fresh run, Day 1 start, Apartment → Casino → Rest → next day transitions.
- [CODE-TRACED] First-player-disembark timer start, dynamic quota unlock/relock, deadline snapshot and early departure validation.
- [CODE-TRACED] Six-game catalog and local per-peer table instantiation.
- [CODE-TRACED] First failure continuation, Day 10 replay, contract fulfilled and run failed states.
- [CODE-TRACED] Daily report data attribution and transition presentation.
- [OWNER-VERIFIED] Owner reports title hosting, Escape menu and disconnect recovery now work in-game.
- [OWNER-VERIFIED] Owner reports current overall game is working.
- [UNVERIFIED IN THIS AUDIT] Full 10-day playthrough, all six games' complete multiplayer/disconnect matrix, fresh 2–4 instance soak, visual review of every screen/table, and current performance measurements.

## Test entry points

Run only after confirming the Godot executable is available and the project is pulled:
- `tests/run_checks.ps1` — broad player, interaction, camera, identity and foundation stages.
- `tests/run_game_loop_checks.bat` — wallet, BaseTable, Chicken Cross, day/run progression, table spawner and elevator subset.
- `tests/run_casino_checks.bat`, `run_casino_day_checks.bat`, `run_casino_manager_checks.bat`, `run_casino_table_spawner_checks.bat`.
- Dedicated runners exist for Chicken Cross, Egg Plinko, Cluckpot, Eggsweeper, Perya, Day End Report, elevator and lobby host/join.
- `tests/run_multiplayer_local_checks.bat` — local multi-process ENet checks.

Important: `run_game_loop_checks.bat` is not a complete game test. It does not by itself prove every minigame, the full report/ending sequence, title/pause UI, or a ten-day run. Do not report a test as passed without observed output and exit code.

## Current authoritative documents

- GDD source pack: [GDD_AI_HANDOFF.md](GDD_AI_HANDOFF.md)
- Contribution rules: [CONTRIBUTING.md](../CONTRIBUTING.md)
- Vision and design contracts: [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md)
- Active branch memory: [sessions/feature-day-end-performance-report-v2.md](sessions/feature-day-end-performance-report-v2.md)
- Casino technical docs: `fowl-play/docs/`
- Network manual verification: [NETWORK_MULTIPLAYER_VERIFICATION.md](NETWORK_MULTIPLAYER_VERIFICATION.md)

Older session files and early casino design documents are historical. Where they describe a different catalog, startup scene, run policy or feature status, follow current source and this state document.
