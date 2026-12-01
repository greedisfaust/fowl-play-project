# Session memory: feature/roulette-table

Branch: `feature/roulette-table`
Base: `feature/wheel-of-fortune-table` at `25440b141fde1553745bea5af93020917abdaffc`
Goal: Add a full European Roulette table with independent player bets, a shared locked round, and a host-authoritative physics-driven wheel.
Status: IN PROGRESS
Last updated: 2026-12-01
Base docs: `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, `docs/PROJECT_STATE.md`, `docs/CASINO_FOUNDATION_DESIGN.md`, `docs/CASINO_BASE_TABLE.md`, `docs/CASINO_PERYA.md`

## Current state
- [DONE / UNTESTED] User approved European Roulette (single zero, pockets 0–36), full standard inside/outside bets, and an actual host-authoritative physics spin.
- [DONE / UNTESTED] `roulette_rules.gd` implements pocket colors, all agreed standard bet coverage, validation, gross-return payout multipliers, and locked-wager payout mapping.
- [DONE / UNTESTED] `roulette_rules_test.gd` covers pocket classification, bet coverage, invalid placements, payouts, independent wagers, malformed records, and duplicate IDs.
- [DONE / UNTESTED] Casino check runner includes the new Roulette rules test.
- No Roulette scene, table controller, betting interaction adapter, chip visuals, or wheel physics have been created yet.
- No Godot executable is available to this assistant; all Roulette code remains UNTESTED until the user runs the project checks.

## Done (this branch)
- European Roulette rules and settlement math — `fowl-play/casino/tables/roulette/roulette_rules.gd`.
- Rules test — `fowl-play/tests/roulette_rules_test.gd`.
- Casino runner registration — `fowl-play/tests/run_casino_checks.bat`.

## In progress
- [PARTIAL] Rules engine first slice — source and test authored; needs Godot import/test run and any parser/type corrections.

## Exact next step
User fetches and checks out `feature/roulette-table`, runs `fowl-play/tests/run_casino_checks.bat`, and shares the output. After the rules test passes, implement the Roulette table controller around `BaseTable` and `CasinoWallet`, preserving the Perya patterns for selected chip value, separate per-placement wagers, player attribution, host validation, and chip snapshots.

## Waiting on the user
- Fetch origin and check out `feature/roulette-table` in GitHub Desktop.
- Run `fowl-play/tests/run_casino_checks.bat`; report any failures exactly.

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
- Client visual replication strategy — target host snapshots + client interpolation, to be validated against the existing Perya physical dice approach.

## Known bugs and gotchas
- Rules and tests are UNTESTED in Godot.
- The rules API uses `bet_type` and `selection` in each wallet wager payload. Keep this contract stable when implementing the table controller.
- Split selections are arrays of two numbers; trio selections are arrays of three numbers. Outside bets and first-four do not need a selection.
- European zero combinations included: 0–1, 0–2, 0–3 splits; 0–1–2 and 0–2–3 trios; 0–1–2–3 first-four.
- No American-only five-number bet is supported.

## How to verify
- Run: `fowl-play/tests/run_casino_checks.bat`
- Expect: existing casino checks pass and the new test prints `ROULETTE RULES PASS`.
- No in-game playtest applies to the rules-only slice.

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
- Did: created `feature/roulette-table` from the working six-table Wheel of Fortune branch; implemented European Roulette rule coverage, payout mapping, tests, and casino runner registration.
- Stopped at: waiting for user to run Godot checks before implementing table controller and physical scene integration.
