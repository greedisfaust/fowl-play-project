# CasinoManager — Game Catalog and Daily Selection

CasinoManager is an Autoload at /root/CasinoManager. It owns the selectable game catalog and the daily game draw. It does not own game rules, table round state, wagers, or wallet settlement.

## Approved selection rules

- The catalog supports up to 9 game types; 7 are currently registered, including European Roulette.
- Exactly 6 unique game types are selected for each casino day.
- Every registered game has equal inclusion probability.
- A game may appear on consecutive days; yesterday's selection does not affect today's odds.
- A game type cannot appear twice in the same day's selection.
- All registered game types are eligible from Day 1; there are no progressive unlocks.
- The host performs the draw and sends the selected IDs to every client using a reliable authority RPC.
- A day's selection is stable and cannot be rerolled by requesting selection again.
- Starting a fresh run clears the previous run's selection.

## Current catalog status

Seven game scenes are currently registered: Chicken Cross, Egg Plinko, Cluckpot, Perya, Eggsweeper, Wheel of Fortune, and European Roulette. CasinoManager selects six unique games from this seven-game catalog each day, so Roulette participates in the same random daily rotation as the existing tables. The catalog can expand to nine game types without changing the six-table daily requirement.

All registered definitions must provide an instantiable table scene before the catalog can be used. The manager refuses incomplete or invalid definitions rather than creating placeholder IDs.

## Game definition contract

CasinoGameDefinition is a Resource with:

- game_id: StringName — stable, unique machine-readable identifier.
- display_name: String — player-facing game name.
- table_scene: PackedScene — instantiable scene for the game/table.

Register definitions with CasinoManager.register_game(definition).

Registration rejects empty IDs/names, missing or non-instantiable scenes, and duplicate IDs. Every peer must load the same production catalog before the host selection RPC arrives.

## Selection algorithm

CasinoManager sorts the registered IDs to provide a stable input roster, then performs a partial Fisher-Yates shuffle for the first six positions. Each draw step chooses uniformly from the remaining unselected entries. This yields a uniform six-item subset without replacement.

The host selects on the RunManager transition into CASINO. The selection is sent to peers with a reliable authority RPC. Clients validate the day number, exact selection count, registration of every ID, and uniqueness before applying it.

The same day cannot be rerolled. Consecutive days are independent draws, so repeats are naturally possible.

## Autoload and integration

- CasinoGameDefinition: Resource contract, not an Autoload.
- CasinoManager: catalog, draw, and selection synchronization.
- RunManager: supplies current run/day/phase and signals Casino arrival.
- CasinoDayManager: independent quota and timer lifecycle.

CasinoTableSpawner maps the six selected game definitions to the six editor-authored casino table locations. The catalog contains seven available games, but only six tables are spawned each day.

## DebugHub watches

- casino/games/registered_count
- casino/games/roster_complete
- casino/games/selected_day
- casino/games/selected_count
- casino/games/selected_ids

Logs use the casino_games category.

## Tests

Run tests/casino_manager_test.gd through tests/run_casino_checks.bat. It tests the seven built-in registrations including Roulette, catalog expansion to nine, duplicate-ID rejection, exactly six unique daily selections, stable same-day selection, fresh-run reset, seeded draw eligibility, and invalid draw inputs.
