# Session memory: feature/day-end-performance-report-v2

Branch: `feature/day-end-performance-report-v2`  
Goal: Stabilize the production title/session flow and maintain a source-verified project handoff for future development and GDD writing.  
Status: IN PROGRESS  
Last updated: 2026-12-12  
Audited head before documentation commit: `148d3873c37bc7ae7c2e2d15361451fc07d1b7e7`

## Current state

- Owner reports the game now works after title screen, Host/Join, Escape pause menu and disconnect-recovery fixes.
- Startup scene is Main; TitleScreen is instanced under Main and MainController gates player spawn until entry.
- Host creation retries default port 7777 plus four alternatives; Join accepts IPv4 with optional port.
- Escape opens a local overlay; it does not pause the network session or other peers.
- Core loop is Apartment → Casino → Apartment(Rest) → Casino, up to Day 10.
- Casino catalog has six registered games and six daily slots; Roulette is excluded.
- First failed day grants one 50% starting-wallet continuation; Day 10 first failure replays Day 10; subsequent failure ends the run.
- Documentation had stale branch/catalog/startup/endings claims. A new AI GDD handoff and contribution guide are being added.

## Code-trace findings

- MainController persists players and swaps only the world child. RunManager commits progression from MainController.world_changed.
- The first Apartment elevator departure starts a new run and initializes the shared wallet to 1,000.
- CasinoDayManager arms on Casino phase and starts 300-second timer on first player disembark.
- Quota formula is `ceil(W * (1.50 + M))`; reaching quota unlocks early departure but does not stop timer; falling below quota relocks it.
- Deadline captures wallet before table cleanup. Early departure revalidates wallet after table cleanup.
- CasinoManager registers Chicken Cross, Egg Plinko, Cluckpot, Perya, Eggsweeper and Wheel of Fortune. CasinoTableSpawner locally instantiates the six synchronized selections into editor-authored slots.
- DayEndReportManager attributes settled wager net results to bettor peer ID; report is shown during Casino → Apartment transition.
- Session shutdown clears session player nodes and run/wallet mirrors; MainController restores offline local player only if still inside the scene tree and not in a session-switch operation.

## Evidence labels

- CODE-TRACED: confirmed by reading source and following call/signal flow; not executed.
- OWNER-VERIFIED: owner reports an in-game result.
- AUTOMATED PASS: only use when a named test was actually executed and its pass output/exit code observed.
- UNVERIFIED: no direct runtime evidence.

No Godot test or complete playthrough was executed during the 2026-12-12 documentation audit.

## Files / systems to keep aligned

- `docs/GDD_AI_HANDOFF.md` — GDD-oriented factual source pack and screenshot protocol.
- `CONTRIBUTING.md` — coding/documentation contribution rules.
- `docs/PROJECT_STATE.md` — durable current state.
- `docs/PROJECT_OVERVIEW.md` — approved design contracts plus current implementation note.
- `docs/NETWORK_MULTIPLAYER_VERIFICATION.md` — current title-screen host/join test instructions.
- `fowl-play/docs/RUN_MANAGER.md`, `CASINO_DAY_MANAGER.md`, `CASINO_GAME_SELECTION.md`, `DAY_END_REPORT.md`, `ELEVATOR_DEPARTURE_SETUP.md`.

## Exact next step

Owner: Pull the documentation commit on this branch and review the GDD handoff for narrative/visual details that require confirmation. The GDD-writing AI should ask for screenshots only when a visual section needs evidence.

## Known limitations

- Code inspection is not a full Godot run. No complete ten-day playthrough or fresh multi-process test was executed in this audit.
- Existing test runners cover different subsets; `run_game_loop_checks.bat` is not a complete game validation.
- Visual presentation, audio, player onboarding, balancing, and screenshot-dependent art descriptions need owner confirmation.
