# Fowl Play — GDD AI Handoff

**Purpose:** This is the source pack for an AI helping the project owner write the Game Design Document (GDD). It describes the current implementation on `feature/day-end-performance-report-v2`, not every historical plan.

**Audit basis:** Read-only source inspection of the branch at commit `148d3873c37bc7ae7c2e2d15361451fc07d1b7e7`. This is a code-trace/simulation, not a Godot runtime test. The owner reports the current game works after recent fixes; no fresh end-to-end test was run as part of this audit.

## 1. Source-of-truth order

For statements about the current build, use this order:

1. Latest explicit decision from the project owner.
2. Current branch code and scene resources.
3. This handoff and the updated `docs/PROJECT_STATE.md`.
4. Focused technical documents linked below.
5. Older session logs and design proposals, which may describe superseded states.

If a GDD detail cannot be established from code or a source document, label it **OWNER CONFIRMATION REQUIRED**. Do not invent visual details, balancing, narrative, UX, or platform behavior.

## 2. Game identity and premise

Fowl Play is a first-person, 1–4 player cooperative/competitive physics party game set around a chicken-themed casino called The House. The group shares one wallet and is bound by a wings-for-life contract. The team must gamble its way through a maximum of ten casino days and meet escalating wallet quotas to nullify the contract. Players can physically interfere with one another through punches, charged attacks, parries, ragdoll knockdowns, carrying, dropping, and throwing.

The game's central social tension is the shared wallet: an individual wager affects the whole team. The game supports local-network multiplayer through ENet; it is not a Steam relay/online matchmaking implementation.

## 3. Player count, platform and technology

- Maximum players: 4 (host plus up to 3 clients).
- Engine/config: Godot 4.7, typed GDScript, Jolt Physics, Forward+ renderer, Windows target.
- Multiplayer: ENet; host is peer ID 1; default port 7777. Host startup tries the configured port and up to four consecutive alternatives. The actual selected port is shown to the host; Join accepts an IPv4 address with optional `:port`.
- Solo/offline play uses `OfflineMultiplayerPeer`.
- Project folder: `fowl-play/`; Godot resource root: `res://`.
- Main startup scene: `res://world/main.tscn` (verify UID in project settings if needed).

## 4. Launch, lobby and controls

The production Main scene contains a title-screen CanvasLayer. Player spawning is gated until the player chooses to enter the game.

Title screen flow:
- Host Game: creates a local ENet host; the host can copy a LAN IPv4 address and port, then enter the game.
- Join Game: enter host IPv4, optionally with port; the client enters after the network reports connected.
- How to Play: in-game guide to the current controls and loop.
- Settings: master volume, mouse sensitivity, fullscreen, VSync; saved through SettingsManager to user settings.
- Quit: exits the game.
- In game, Escape opens the pause overlay. Resume restores mouse capture; Settings and How to Play return to the pause menu; Leave Session shuts down the local network session and reloads Main/title screen. The pause overlay is local; it does not pause other peers.

Controls confirmed by the current InputMap and player/title code:
- WASD: movement.
- Mouse: look.
- Space: jump.
- Shift: sprint.
- E: interact/use.
- Left mouse: primary/focused-object use (context depends on the interactable).
- Q: quick punch on a short press; holding for 1 second triggers charged punch/lunge.
- F: parry.
- Escape: pause/resume menu.

Do not infer gamepad support or additional bindings unless the InputMap and in-game behavior are checked.

## 5. Core world and day loop

There are two physical world scenes:
- **Apartment** — start/lobby and between-day Rest space.
- **Casino** — casino floor and six daily table locations.

There is no separate Rest world scene. Rest is a RunManager phase while the Apartment scene is loaded.

Simulated happy path:
1. Game opens at title screen; no player is spawned until Host/Join/entry flow calls MainController.start_game().
2. Offline player, host, or connected client enters the Apartment.
3. Players gather in the Apartment elevator. A valid departure requires the requesting actor and every expected connected player to be inside. A carried player is counted by the elevator occupancy system.
4. The host starts a new run on the first valid Apartment departure if no run is active. RunManager initializes the shared wallet to 1,000 and sets Day 1 / APARTMENT phase.
5. Elevator closes its doors, prepares the team, drops carried props/players, forces limp players into recovery, waits for recovery, then MainController performs the faded world swap to Casino. RunManager commits the phase after MainController emits `world_changed`.
6. On Casino arrival, the Casino day is armed but the timer is not yet active. The first player to leave the destination elevator starts the 300-second timer and snapshots the actual available wallet.
7. Players use casino tables. Wallet/quota are shared. Meeting quota unlocks return but does not end the day; the team may continue gambling. If the wallet drops below quota, the early-return gate closes again. A fully bankrupt available wallet with no reserved funds permits a failed-day return.
8. When the team is eligible to return, all expected players gather in the Casino elevator. The host validates again, closes doors, drops carries, recovers ragdolls, resolves any remaining transition preparation, then commits early-day result and transitions to Apartment.
9. On Casino → Apartment, DayEndReportManager presents the daily report during the black transition. The Apartment is revealed after the report closes (or the report watchdog/timeout completes).
10. In Rest, players are placed beside the Apartment elevator. The Rest departure gate requires each expected player to be observed inside the elevator and then disembark once before the team can regroup and depart. The next Casino arrival advances the day (except the Day 10 replay case).

## 6. Shared wallet and quota

- One shared wallet is initialized to 1,000 at the beginning of a fresh run, not every day.
- CasinoWallet owns all balance mutations and the wager ledger.
- Wagers reserve funds immediately. The ledger attributes each wager to the bettor peer ID and records stake, payload, status, return, and net result.
- Before a round starts, a reserved wager can be edited or withdrawn; an unstarted round cancellation refunds reserved stakes.
- Starting a round locks accepted wagers. A participant leaving after the round starts is marked as having left and the game-specific table logic must auto-resolve that participation.
- Day quota formula: `ceil(W * (1.50 + M))`, where W is available shared wallet at day start and M is the day multiplier.

| Day | M | Day | M |
|---:|---:|---:|---:|
| 1 | 0.25 | 6 | 0.45 |
| 2 | 0.28 | 7 | 0.50 |
| 3 | 0.32 | 8 | 0.55 |
| 4 | 0.36 | 9 | 0.62 |
| 5 | 0.40 | 10 | 0.70 |

Example: Day 1 begins with 1,000, quota is 1,750. If the team carries 2,000 into Day 2, Day 2 quota is 3,560. Quota is a threshold, not a cap. The five-minute timer continues after quota is met.

## 7. Casino game catalog and table behavior

The current CasinoManager registers exactly six production game definitions:
1. Chicken Cross
2. Egg Plinko
3. Cluckpot
4. Perya Color Game
5. Eggsweeper
6. Wheel of Fortune

The manager selects six unique game IDs from the registered catalog with a partial Fisher–Yates shuffle. Since exactly six are registered now, all six are selected each day; selection order may vary. The catalog supports expansion to nine definitions without changing the six daily slots.

CasinoTableSpawner maps the six selected definitions to six editor-authored Marker3D table slots. Each peer loads the Casino scene locally and instantiates the same table scenes from the synchronized selection; these are static world scene instances, not MultiplayerSpawner network entities. A deterministic day/slot facing offset keeps the layout consistent across peers.

**Roulette:** scripts and a scene remain in the repository, but Roulette is deliberately excluded from the active production CasinoManager catalog and daily spawner roster. Do not describe it as a currently spawned production table. Blackjack and Poker are not registered production games in this audited branch.

**Development fallback:** CasinoTableSpawner has a single-table development fallback when the catalog is incomplete; this is not the normal six-table production run.

## Current minigame summaries

Use the dedicated game documents and current rule scripts for exact GDD tables. The following summaries are intentionally brief and code-grounded:

- **Chicken Cross:** Up to four participants share a twelve-tile lane, but each chicken advances independently. Each tile entry has a host-generated failure chance. Players may cash out from Tile 1 onward; surviving Tile 12 auto-cashes out at 90x. A player leaving/disconnecting after start is auto-resolved at their current safe tile, or loses if they have not reached Tile 1. See `docs/CASINO_CHICKEN_CROSS.md`.
- **Egg Plinko:** Each PLINKO press launches a separate egg wager using the latest confirmed shared team/table stake. The host resolves a path through pegs and a landing pocket; the thirteen-pocket schedule is symmetric from 24x at the outside to 0.4x at the center. Eggs already in flight retain their own stakes/outcomes. See `docs/CASINO_EGG_PLINKO.md`.
- **Cluckpot:** One active slot-machine cabinet. Three reels show a single active center-row payline; Golden Chicken is wild. A confirmed wager starts the spin, and the host selects the outcome and settles the wager. Reel spin animation runs for approximately 4–6 seconds in the documented presentation. See `docs/CASINO_CLUCKPOT.md`.
- **Perya Color Game:** Players select a chip amount, then place independent wagers on one or more of six colors (red, blue, yellow, green, white, pink). Three physical dice are rolled by host-authoritative physics. Payouts are gross: 0 matching dice = 0x, 1 = 2x, 2 = 3x, 3 = 4x. See `docs/CASINO_PERYA.md`.
- **Eggsweeper:** Solo table round: one wager owner reveals tiles on a 6×5 board containing 12 golden eggs and 18 bombs. Each golden egg increases the gross-return multiplier; the owner may cash out after at least one egg. A bomb loses the wager and triggers the player's ragdoll lifecycle. Finding all 12 eggs auto-settles the maximum round return. See `fowl-play/casino/tables/eggsweeper/README.md`.
- **Wheel of Fortune:** Multiple players can confirm individual stakes; one shared host-selected spin resolves all locked wagers. The rules script defines 32 segments with multipliers including 20x, 5x, 3x, 2x, 1.5x, 1x, 0.8x, 0.5x and 0x. Gross return includes stake. Read `fowl-play/casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd` for the exact per-segment array; do not copy old session-note multiplier summaries over the live source.

The game-specific summaries above do not establish that all six games have passed a fresh full multiplayer playtest. Use their dedicated test runners and record observed results. Visual descriptions require screenshots or owner confirmation.

## 8. Table/wager lifecycle

BaseTable is the common host-authoritative lifecycle controller. It handles proximity, participants, open/started round state, wallet calls, and cleanup integration. Game-specific scripts own each game's rules, outcome and presentation.

Common behavior:
- IDLE → OPEN when a nearby eligible player opens a round.
- Players join while OPEN and submit/edit/withdraw wagers.
- An open round expires after its inactivity timer (default 45 seconds) and cancels/refunds reserved wagers.
- Starting locks reserved wagers; a round cannot start without an active wager.
- Leaving before start refunds that participant's reserved wagers.
- Leaving after start marks participation as left-after-start and signals game-specific auto-resolution.
- Deadline/early-departure cleanup asks tables to cancel open rounds and resolve started rounds. The deadline result is snapshotted before cleanup; later settlements do not rewrite that recorded result.

## 9. Day failure, continuation and endings

RunManager contains the current one-time continuation logic:
- If a day is passed before Day 10, the team returns to Apartment Rest; the full final wallet carries forward and the next day increments when leaving Rest.
- On the first failed day, The House grants a one-time continuation loan equal to 50% of that day's starting wallet (rounded up). The run proceeds to Rest and continues.
- If the first failure occurs on Day 10, the one-time loan is granted and Day 10 is replayed after Rest; the day number does not increment.
- If a later day fails after the continuation has already been used, the run enters RUN_FAILED.
- Passing Day 10 enters CONTRACT_FULFILLED.
- DayEndReportManager reads the RunManager outcome and includes the appropriate report highlights. It has Game Over presentation and Play Again / Exit actions for terminal outcomes.

The enum also contains CONTRACT_EXTENDED, but the audited RunManager path does not currently transition into that phase. Do not describe it as a reachable ending without further code verification.

## 10. Player physics, combat and interaction

- First-person movement uses typed GDScript and a local owner camera.
- Quick punch is a short Q press; holding Q to the 1.0-second threshold triggers charged punch/lunge.
- F triggers parry with a 1.25-second grace window and 1.5-second cooldown (see `core/tuning.gd`).
- Charged hits can put standing players into limp/ragdoll. The ragdoll is physically simulated by the host and its pose is replicated; remote clients render the replicated state.
- Limp players recover after the configured minimum/settled conditions or hard cap; recovery placement includes wall-clearance search.
- Another player can carry, drop, or throw a limp player. Carry/throw has host-authoritative validation and cleanup paths.
- Player nameplates show nickname; identity color is used for player presentation.
- Elevator preparation force-drops carried objects/players and waits for players to recover before world transition.
- Network/session shutdown removes session player instances, resets run/wallet mirrors after offline peer replacement, then restores a local offline player if MainController remains alive.

The current tuning constants include 4 max players, 70 max awake rigid bodies, ragdoll send rate 30 Hz, and kill planes at Y=-10. Treat these as code constants, not measured performance guarantees.

## 11. Daily report

DayEndReportManager is an autoload CanvasLayer. It tracks settled wager net results by bettor peer ID, player color/name, table announcements, and combat knockdown stats. It builds a shared report snapshot after RunManager has resolved the day outcome and presents it during Casino → Apartment.

Report presentation includes:
- Day number and quota result.
- Final wallet vs quota.
- Player cumulative net results and graph samples.
- House commentary based on table announcements, best win/loss, streaks, and combat knockdowns.
- Day 10 contract/continuation/failure highlights.
- E or Space skip voting after a short opening delay, plus automatic close timer/watchdog.
- Game Over presentation for terminal run outcomes; Play Again or Exit.

A player's plotted contribution is that player's settled wager net result; it is not a division of the shared wallet. Refunds and unsettled wagers are not counted as settled results.

## 12. Evidence and simulated run findings

### Code-trace outcomes

| Scenario | Expected result from source trace | Evidence status |
|---|---|---|
| Fresh solo run | Title → Apartment → elevator → Day 1 Casino; timer begins on first disembark | CODE-TRACED |
| Host/client run | Host owns run/day/wallet/table outcomes; clients receive authoritative state | CODE-TRACED; user reports host/join works |
| Quota reached then wallet falls below | Early departure relocks | CODE-TRACED |
| Deadline | Wallet snapshot recorded before table cleanup; forced return path gathers/recover players | CODE-TRACED |
| Player leaves table before round start | Reserved wager refund | CODE-TRACED |
| Player leaves table after round starts | Game-specific auto-resolution signal | CODE-TRACED; each game needs focused test |
| All players inside elevator | Host accepts only if requesting actor is inside and full expected roster is present | CODE-TRACED; historical focused tests exist |
| Carried player in elevator | Occupancy includes carried-player synthetic occupancy; transition preparation drops carry and waits for recovery | CODE-TRACED |
| Player disconnects / host leaves | Session teardown and local offline recovery paths exist | CODE-TRACED; recent owner playtest reports working |
| First failure | One-time 50% opening-wallet continuation | CODE-TRACED |
| Day 10 first failure | Same Day 10 replay after continuation | CODE-TRACED |
| Day 10 pass | CONTRACT_FULFILLED and contract-ending report | CODE-TRACED |
| Failure after continuation | RUN_FAILED / Game Over path | CODE-TRACED |

### Items not proven by this code-only audit

- No full Godot runtime test was run during this audit.
- No complete ten-day end-to-end run was played.
- No fresh 2–4 process ENet soak test was run.
- Visual layout, animation timing, table physics feel, sound, performance under load, and player comprehension require in-game observation.
- Each minigame needs its own rules, payout, multiplayer, disconnect and visual verification; a shared BaseTable test does not prove every game.
- Screenshot-dependent visual descriptions must be confirmed by the owner.

## 13. GDD screenshot request protocol

The AI writing the GDD must not invent visual descriptions. First inspect the available screenshots and ask the owner for only the missing evidence, with a precise request describing the scene, camera angle, UI state and purpose.

Suggested screenshot set (request only where the GDD needs visual evidence):
- Title screen and Host/Join screens.
- Apartment overview and elevator/lobby.
- Casino overview showing the six tables.
- One clear table screenshot per minigame (six total), including relevant wager controls.
- Casino HUD showing wallet, quota, timer and day.
- Elevator departure/transition.
- Combat/limp/ragdoll and carrying/throwing.
- Daily report (graph, announcements and quota result).
- Day 10 contract fulfilled screen.
- Game Over / continuation screen.

Do not require every screenshot if a section is adequately described by source and the GDD does not need art/layout detail. The AI should ask one focused request at a time or present a short prioritized screenshot list for owner approval.

## 14. Key source files and technical documents

- Startup/menu: `fowl-play/project.godot`, `fowl-play/world/main.tscn`, `fowl-play/ui/title_screen.gd`, `fowl-play/core/settings_manager.gd`.
- Persistent worlds/player spawning: `fowl-play/world/main_controller.gd`, Apartment/Casino scenes.
- Networking: `fowl-play/core/network.gd`, `fowl-play/core/player_identity.gd`.
- Movement/combat/carry: `fowl-play/player/player.gd`, `fowl-play/combat/`, `fowl-play/player/carrier.gd`, `fowl-play/ragdoll/`.
- Run/day progression: `fowl-play/core/run_manager.gd`, `fowl-play/casino/casino_day_manager.gd`.
- Wallet/table framework: `fowl-play/casino/shared_wallet.gd`, `fowl-play/casino/base_table.gd`.
- Game catalog/spawner: `fowl-play/casino/casino_manager.gd`, `fowl-play/world/casino/casino_table_spawner.gd`.
- Minigames: `fowl-play/casino/tables/<game>/`.
- Elevator: `fowl-play/world/elevator/elevator_departure_controller.gd`, occupancy/door scripts.
- Report/endings: `fowl-play/core/day_end_report_manager.gd`.
- Debug: `fowl-play/core/debug_hub.gd`, `fowl-play/ui/debug/debug_console.gd`.
- Focused tests: `fowl-play/tests/`; runners are listed in `PROJECT_STATE.md`.

Technical documents: `fowl-play/docs/RUN_MANAGER.md`, `CASINO_DAY_MANAGER.md`, `CASINO_GAME_SELECTION.md`, `DAY_END_REPORT.md`, `ELEVATOR_DEPARTURE_SETUP.md`, `casino_table_spawning.md`, and `docs/NETWORK_MULTIPLAYER_VERIFICATION.md`.

## 15. Instructions to the GDD-writing AI

1. Read this file first, then read the source documents relevant to the GDD chapter.
2. Verify any important claim against current source; this handoff is a guide, not a replacement for code.
3. Preserve the game's established names: The House, Apartment, Casino, Rest phase, shared wallet, daily quota, continuation, Day End Report.
4. Clearly separate implemented mechanics from proposed GDD ideas.
5. Ask the owner when a visual, narrative, balancing, audience, monetization, audio or platform detail is missing.
6. Request screenshots when visual evidence is needed; do not guess what the environment or UI looks like.
7. Do not modify game code as part of GDD writing unless the owner explicitly requests it.
8. At the end, provide a list of claims that remain owner-confirmation-required.
