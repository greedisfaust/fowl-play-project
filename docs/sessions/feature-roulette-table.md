# Session memory: feature/roulette-table

Branch: `feature/roulette-table`
Base: `feature/wheel-of-fortune-table` at `25440b141fde1553745bea5af93020917abdaffc`
Goal: Add a full European Roulette table with independent player bets, a shared locked round, and a host-authoritative physics-driven wheel.
Status: IN PROGRESS
Last updated: 2026-12-01
Base docs: `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, `docs/PROJECT_STATE.md`, `docs/CASINO_FOUNDATION_DESIGN.md`, `docs/CASINO_BASE_TABLE.md`, `docs/CASINO_PERYA.md`

## Current state
- [DONE / UNTESTED] User approved European Roulette (single zero, pockets 0–36), full standard inside/outside bets, and an actual host-authoritative physics spin.
- [DONE / UNTESTED] `roulette_rules.gd` implements pocket colors, all standard bet coverage, validation, gross-return payout multipliers, and locked-wager payout mapping.
- [DONE / UNTESTED] `roulette_table.gd` implements selection-only keypad chip values, multiple separate wallet wagers per player, host-validated physical bet spot IDs, shared round locking, any-nearby-player start, settlement, proximity refunds, failed-physics refunds, and synchronous day-end void refunds.
- [DONE / UNTESTED] `roulette_visual_builder.gd` binds the editor-authored wheel and betting positions, batches player-colored chips in MultiMesh, creates one physical ball, randomizes launch conditions, runs the rotor, interpolates host snapshots on clients, and resolves only against the 37 physical pocket anchors.
- [DONE / UNTESTED] `roulette_terminal_profile.tres` added.
- [DONE / UNTESTED] `roulette_rules_test.gd` and `roulette_table_test.gd` added to `run_casino_checks.bat`.
- [DONE] `docs/CASINO_ROULETTE.md` documents exact scene hierarchy, metadata contracts, European pocket order, payout rules, physics, and remaining scene work.
- [DONE] Roulette diagnostics added: spin state/timers, last number, 37-pocket result histogram, and `casino_roulette` log category.
- [NOT DONE] The editor-authored `roulette_table.tscn`, physical wheel, collision assembly, 37 pocket anchors, and complete betting layout do not exist yet.
- [NOT DONE] CasinoManager registration and development-test fallback are intentionally deferred until the scene exists and passes a scene smoke test.
- No Godot executable is available to this assistant. All Roulette code remains UNTESTED; no parser, headless, physics, or multiplayer test has been run.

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
- [BLOCKED ON EDITOR-AUTHORED SCENE] Build `roulette_table.tscn` to the exact binding contract in `docs/CASINO_ROULETTE.md`. Static geometry, collisions, wheel appearance, betting-board layout, and transforms remain editor-authored by the user.
- After the scene exists: add a Roulette scene smoke test; register Roulette in CasinoManager's catalog and development fallback; verify the six-table daily selection still behaves correctly.
- Then run the full casino checks and host/client playtests. Tune physical ball distribution from a large result histogram before calling the wheel fair.

## Exact next step
The only missing implementation dependency is the editor-authored physical Roulette scene. Build it in Godot following `docs/CASINO_ROULETTE.md`. Once the scene exists, continue with its scene smoke test, CasinoManager registration, and fallback integration. Do not ask the user to repeat the confirmed gameplay decisions.

## Waiting on the user
- The user needs to assemble the editor-authored physical wheel and betting layout; all required node names, metadata, and physics setup are documented in `docs/CASINO_ROULETTE.md`.
- The user explicitly said not to stop for an intermediate test run; proceed with all source/doc work possible before handing back the scene assembly dependency. Tests remain unrun and must be run before declaring the feature verified.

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
- Physical table dimensions, exact board orientation, and terminal/keypad placement — decide during editor-authored scene task; do not invent transforms.
- Wheel dimensions, rotor speed profile, ball mass/radius, deflector geometry, pocket geometry, and spin timeout — tune after the user authors the physical assembly.
- Client visual replication strategy — host snapshots + client interpolation are implemented; validate in host/client playtest.

## Known bugs and gotchas
- All Roulette scripts and tests are UNTESTED in Godot; the editor scene does not exist yet.
- The rules API uses `bet_type` and `selection` in each wallet wager payload. Keep this contract stable when implementing the table controller.
- Split selections are arrays of two numbers; trio selections are arrays of three numbers. Outside bets and first-four do not need a selection.
- European zero combinations included: 0–1, 0–2, 0–3 splits; 0–1–2 and 0–2–3 trios; 0–1–2–3 first-four.
- No American-only five-number bet is supported.

## How to verify
- Run: `fowl-play/tests/run_casino_checks.bat` after the scene is assembled.
- Expect: existing casino checks pass, then Roulette rules and table lifecycle checks pass.
- Add a scene smoke test before catalog registration; then host/client playtest ball replication, refunds, settlement, and the result histogram.
- No Godot runtime verification has been performed by the assistant.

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
- Scene, parser, physics, and multiplayer tests remain unexecuted because this environment has no Godot runtime. The first in-engine pass must verify the scene imports and calibrate the physical ball's pocket capture behavior.


## Final scene refinement

- The wheel now has a stationary segmented ball track, outer rail, six deflectors, a physics-synchronized rotating pocket disc, 37 recessed pocket floors, colored pocket surfaces, dividers, entry lips, and a compact rotating inner core. The ball is host-physics driven and can physically drop into a pocket rather than stopping on a flat disc.
- The full scene is compacted to approximately 2.04 m × 2.4 m so it fits the existing casino table-slot footprint. The felt layout has all 157 unique betting zones, 75 visible number/bet labels, and non-overlapping collision hit zones.
- The table frame, top, and four legs have collision. The shared terminal button, SlimWorldScreen, and BettingKeypad are connected in the authored scene.
- Added headless scene-contract checks for wheel order, track/pocket geometry, all bet positions, non-overlapping hit zones, visible labels, and terminal references. A Godot 4.7.2 GitHub Actions workflow now runs the casino regression batch when triggered by a branch push/PR.
- These checks and real multiplayer physics calibration have not yet been executed in this environment because no Godot runtime or multiplayer clients are available here.
