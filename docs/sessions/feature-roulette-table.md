# Session memory: feature/roulette-table

Branch: `feature/roulette-table`
Base: `feature/wheel-of-fortune-table` at `25440b141fde1553745bea5af93020917abdaffc`
Goal: Add a full European Roulette table with independent player bets, a shared locked round, and a host-authoritative physics-driven wheel.
Status: IN PROGRESS — implementation and automated verification are complete; visual playtesting and statistical calibration remain.
Last updated: 2026-12-01
Base docs: `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, `docs/PROJECT_STATE.md`, `docs/CASINO_FOUNDATION_DESIGN.md`, `docs/CASINO_BASE_TABLE.md`, `docs/CASINO_PERYA.md`

## Current state
- [DONE] European rules, full inside/outside bet coverage, gross-return payout math, validation, and wallet settlement.
- [DONE] Host-authoritative table controller with separate wagers per player, shared round locking, proximity validation, departure refunds, and day-end void refunds.
- [DONE] Editor-authored `roulette_table.tscn` with 37 numbered pockets, the complete 157-position betting layout, six deflectors, outer containment rails, pocket dividers, shared terminal/keypad, result plaque, and collision.
- [DONE] CasinoManager registration as the seventh catalog entry; daily selection remains six tables from the seven-game catalog.
- [DONE] Batched player-colored chips, host-only physical ball/rotor simulation, client transform interpolation, and reliable final-result replication.
- [VERIFIED IN GODOT 4.7.2 CI] Full casino regression suite, scene contract, three seeded physics spins, and a two-process ENet host/client replication test.
- [NOT YET PLAYTESTED LOCALLY] Rendered eye-level presentation, player interaction feel, and large-sample statistical distribution/fairness.
- Current branch: `feature/roulette-table`; keep changes on this branch until the user reviews and merges it.

## Done (this branch)
- European rules and settlement math — `fowl-play/casino/tables/roulette/roulette_rules.gd`.
- Host-authoritative table lifecycle and wallet integration — `fowl-play/casino/tables/roulette/roulette_table.gd`.
- Editor-scene binder, physical ball, rotor motion, chip MultiMesh, and client snapshot interpolation — `fowl-play/casino/tables/roulette/roulette_visual_builder.gd`.
- Roulette terminal profile — `fowl-play/casino/tables/roulette/roulette_terminal_profile.tres`.
- Rules and table lifecycle tests — `fowl-play/tests/roulette_rules_test.gd`, `fowl-play/tests/roulette_table_test.gd`.
- Casino check runner integration — `fowl-play/tests/run_casino_checks.bat`.
- Scene and physics contract — `docs/CASINO_ROULETTE.md`.
- Debug category and watches — `docs/DEBUG.md`.

## In progress
- Inspect the wheel in the user's actual Godot viewport and casino lighting; adjust presentation only where the rendered result warrants it.
- Run a larger host-side result histogram and review pocket frequency, rotor/ball behavior, and any collision bias. Do not claim statistical fairness from the three seeded regression spins.
- Expand the two-process test to cover multiple clients placing independent wagers on the same round, plus disconnect and day-end cleanup over a real ENet session.
- Verify daily six-of-seven table selection and test the table in a normal casino day.

## Exact next step
Pull `feature/roulette-table`, open the project in Godot 4.7.2, and inspect the assembled Roulette table in the actual casino scene. Then run an extended host-side spin sample before making any fairness claims. Do not ask the user to repeat the confirmed European/full-bets/physics decisions.

## Waiting on the user
- No editor scene assembly is required; the complete Roulette scene and CasinoManager registration are already in the branch.
- The user can review the rendered table when ready. Automated Godot and ENet checks have already passed in GitHub Actions.

## Decisions made
| # | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 1 | European wheel: 0–36, one green zero | User selected European roulette | American double-zero |
| 2 | Full standard betting coverage | User selected full options | Basic-only initial bet set |
| 3 | Host-authoritative physical ball/rotor simulation | User selected physics spin system | Preselected random result with cosmetic animation |
| 4 | Players place wagers independently; any eligible nearby player may start and lock the shared round | User's multiplayer interaction requirement and BaseTable contract | Per-player isolated spins |
| 5 | Roulette rules remain separate from BaseTable and wallet | Project casino architecture contract | Game-specific logic in shared framework |
| 6 | Use gross-return multipliers (stake included) | Matches CasinoWallet settlement contract | Net-only payout values |

## Open questions
- Does the assembled wheel read clearly from the player's actual camera height under casino lighting?
- Do larger spin samples show meaningful pocket-frequency bias that needs physical tuning?
- Does a multi-client live round preserve independent wagers, disconnect refunds, and day-end void behavior?

## Known bugs and gotchas
- Physical outcome distribution is not yet statistically calibrated; the three-spin CI check is a stability regression, not a fairness proof.
- The automated ENet test currently covers one host bettor and one client observer. Multiple independent human bettors and day-end cleanup over ENet still need broader validation.
- The rules API uses `bet_type` and `selection` in each wallet wager payload. Keep this contract stable when implementing the table controller.
- Split selections are arrays of two numbers; trio selections are arrays of three numbers. Outside bets and first-four do not need a selection.
- European zero combinations included: 0–1, 0–2, 0–3 splits; 0–1–2 and 0–2–3 trios; 0–1–2–3 first-four.
- No American-only five-number bet is supported.

## How to verify
- GitHub Actions Godot 4.7.2: `Godot Headless Checks` and `Godot Casino Checks` passed on `fe9a4d6`.
- The casino runner includes rules, wallet lifecycle, scene contract, and three seeded physical spins with per-frame containment checks.
- The casino workflow launches separate host/client Godot processes over ENet and verifies live snapshots plus reliable final-result replication.
- Remaining manual work: rendered in-game review, larger fairness histogram, and multiple human bettors over ENet.

## Contracts to not break
- Host owns the shared wallet and wager transactions.
- Client requests are intents; host validates identity, proximity, state, stake, and game-specific selection.
- Confirmed bets reserve shared funds immediately; starting locks all reserved wagers; settlement returns gross amounts.
- BaseTable owns generic table lifecycle only; Roulette owns its bet types, payout rules, and physical presentation.
- User authors physical scene hierarchies, meshes, and collision structures in the Godot editor.

## Resume prompt
> Read `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, `docs/PROJECT_STATE.md`, `docs/sessions/_ACTIVE.md`, and this session file. Verify the current branch and source. Recap in 8 lines and wait for my go.

## Session log
### Session 1 — 2026-12-01 — GPT-6
- Did: created `feature/roulette-table` from the working six-table Wheel of Fortune branch; implemented European rules, table/wallet integration, separate player bets, batched colored chips, host-only physics ball/rotor controller, client transform interpolation, terminal profile, rules/table tests, debug watches, and scene documentation.
- Stopped at: editor-authored physical Roulette scene is the remaining dependency. CasinoManager registration is intentionally deferred until that scene exists.

### Session 2 — 2026-12-01 — Multiplayer replication review
- Reviewed Roulette RPC paths against the existing BaseTable, Network, SharedWallet, Interactable, and shared keypad contracts.
- Fixed client presentation refresh after replicated bet records and full chip-snapshot replacements. Clients now recalculate the local Spin control, betting hit zones, and terminal state whenever those wager visuals change; previously the replicated count changed without refreshing those controls.
- Expanded maximum-safe-stake coverage across all 15 bet types. Confirmed GDScript integer/integer division is integer division; no floating-point payout-limit defect was present, so no unnecessary arithmetic workaround was introduced.
- Confirmed selected-chip confirmation feedback already flows through BettingKeypadController._on_button_activated() and BaseTable.report_player_feedback(); did not add duplicate feedback.
- Godot parser, casino test runner, physical wheel, and host/client runtime tests remain unrun in this environment.

- Follow-up: the replicated spin-start handler now clears each client's cached chip selection at the same moment the host clears its selections; added a table regression check for this state transition.


## Physical scene and catalog integration

- Added `fowl-play/casino/tables/roulette/roulette_table.tscn` with the RouletteTable root, RouletteVisualBuilder, wheel rotor, stationary outer rail, 37 numbered pocket anchors in standard European wheel order, pocket dividers, result plaque, shared terminal button, proximity area, SlimWorldScreen, BettingKeypad, and BettingTerminalDisplay.
- Authored all 157 unique standard betting positions with individually sized collision hit zones and canonical roulette metadata.
- Registered `roulette` as the seventh catalog entry; the daily roster still selects six of the available seven games. Added Roulette to the table spawner's development selection enum.
- Updated CasinoManager roster checks and added `roulette_table_scene_test.gd` to the casino runner.
- The scene, parser/import, physics, and one-client ENet replication tests were subsequently run in Godot 4.7.2 CI and passed. The physical outcome histogram and rendered in-game review remain open.


## Final scene refinement

- The wheel now has a stationary segmented ball track, outer rail, six deflectors, a physics-synchronized rotating pocket disc, 37 recessed pocket floors, colored pocket surfaces, dividers, entry lips, and a compact rotating inner core. The ball is host-physics driven and can physically drop into a pocket rather than stopping on a flat disc.
- The full scene is compacted to approximately 2.04 m × 2.4 m so it fits the existing casino table-slot footprint. The felt layout has all 157 unique betting zones, 75 visible number/bet labels, and non-overlapping collision hit zones.
- The table frame, top, and four legs have collision. The shared terminal button, SlimWorldScreen, and BettingKeypad are connected in the authored scene.
- Added headless scene-contract checks for wheel order, track/pocket geometry, all bet positions, non-overlapping hit zones, visible labels, and terminal references. A Godot 4.7.2 GitHub Actions workflow now runs the casino regression batch when triggered by a branch push/PR.
- Those checks were subsequently executed in Godot 4.7.2 CI. The wheel now passes three seeded physical spins and a two-process ENet host/client replication test; statistical fairness and local rendered presentation remain open.


### Session 3 — 2026-12-01 — Physical containment and multiplayer verification
- Corrected the ball's physical escape path: reduced outer-track friction and bounce, raised the outer containment rails and inner core, lowered the pocket entry lips, and reduced the ball radius so it can pass between the 37 separators at the wheel's 0.64 scale.
- Tuned the launch profile and residual damping. The current defaults are a 0.022 m world-space ball radius, 5.2 m/s launch speed, 0.18 m/s lift, 6.4 rad/s rotor speed, 0.12 linear damping, and 0.65 angular damping.
- Added a per-physics-frame containment assertion and a three-seed physical regression. All three spins reached physical pocket anchors and settled their wagers.
- Added client replication-handler checks for host snapshots and final transforms.
- Added `roulette_multiplayer_test.gd` and a CI step that launches separate Godot host/client processes over ENet. The host simulated the spin and settled the wager; the client received changing snapshots and the reliable final result without running its own physics.
- Verified: both Godot Headless Checks and Godot Casino Checks passed on commit `fe9a4d6`.
- Remaining: inspect the table in the user's rendered casino scene, run a large result histogram, and expand the ENet test to multiple independent bettors and day-end/disconnect cases.
