# CasinoDayManager — Daily Wallet, Quota, and Timer

CasinoDayManager is an Autoload at /root/CasinoDayManager. It persists across world swaps and coordinates one casino day at a time. RunManager still owns the run/day progression phase; CasinoWallet still owns all money mutations.

## Ownership

- RunManager: starts a run, tracks the day/phase, and gates the Casino → Apartment (Rest phase) departure.
- CasinoWallet: authoritative shared wallet and wager ledger.
- CasinoDayManager: starting-wallet snapshot, dynamic quota, five-minute timer, early quota unlock, deadline result snapshot, and table cleanup request.
- CasinoManager: game-definition catalog, six-of-twelve daily draw, and host-to-client selection synchronization.
- BaseTable: owns each table's open/started round lifecycle and responds to day-end cleanup.
- ElevatorDepartureController: asks the day manager to complete an early casino departure after the physical elevator preparation sequence.

## Starting a run

RunManager.begin_new_run() initializes CasinoWallet to the starting run wallet of **1,000**. This happens once at the start of a fresh run, not at the beginning of every day.

When the Network session ends, MainController tells RunManager to clear the local run state after Network has switched to OfflineMultiplayerPeer. RunManager clears the wallet ledger, and the run-state notification resets CasinoDayManager and CasinoManager on that peer. This is a session teardown, not a day transition: any outstanding wagers are discarded because the disconnected run cannot continue.

When RunManager commits arrival into the Casino, CasinoDayManager arms the day start but does not begin counting down yet. The destination ElevatorDepartureController listens to the existing ElevatorOccupancy signal; when the first player physically leaves the elevator, the host snapshots the actual available shared wallet and starts that day. This avoids spending the opening seconds during world loading and player disembarkation. The full remaining wallet carries forward; the wallet is never reset to 1,000 between successful days.

## Dynamic quota formula

Let W be the shared wallet at the beginning of the current casino day and M be that day's additional multiplier:

    daily_quota = W + (W * 0.50) + (W * M)

Equivalent: W * (1.50 + M). The result is rounded up to a whole wallet unit.

| Day | Additional multiplier |
|---:|---:|
| 1 | 0.25 |
| 2 | 0.28 |
| 3 | 0.32 |
| 4 | 0.36 |
| 5 | 0.40 |
| 6 | 0.45 |
| 7 | 0.50 |
| 8 | 0.55 |
| 9 | 0.62 |
| 10 | 0.70 |

Example:

- Day 1 begins at 1,000: 1000 + 500 + 250 = **1,750**.
- The team finishes at 2,000. The whole 2,000 carries into Day 2.
- Day 2 begins at 2,000: 2000 + 1000 + 560 = **3,560**.

The quota is a threshold, not a cap. Reaching it unlocks early departure, but does not automatically end the casino day. The team may continue playing and earn more.

## Timer and deadline rules

- Each casino day starts with **300 seconds (five minutes)**, but only after the first player exits the destination Casino elevator.
- The host advances the timer and publishes its state to clients.
- When the available wallet first reaches the quota, the quota flag becomes true and RunManager unlocks Casino departure. The timer continues.
- At the hard deadline, the manager snapshots the available wallet and determines success/failure **before** asking tables to clean up.
- Reserved/locked wagers are excluded from available_balance. Therefore a locked unresolved wager can leave the team below quota at the deadline.
- After the snapshot, BaseTable.request_day_end_cleanup("casino_deadline") cancels/refunds unstarted rounds and asks started rounds to auto-resolve. Later settlements cannot change the already-recorded result.
- Early departure is permitted only while the current available wallet meets or exceeds the daily quota. This is a live condition: later losses or wagers that reduce the wallet below quota immediately relock departure and restore the normal wallet/quota HUD colors. The elevator sequence calls finish_early_departure() once players are prepared; the manager revalidates the live wallet before and after table cleanup, then snapshots the final wallet, records the result, and stops the timer.

A failed day still unlocks departure to the Apartment. RunManager resolves the current continuation policy after the world transition: the first failed day grants a one-time loan equal to 50% of that day's starting wallet (rounded up); if the first failure is Day 10, Day 10 is replayed after Rest. A later failure after the continuation has been used enters RUN_FAILED. Passing Day 10 enters CONTRACT_FULFILLED. See RUN_MANAGER.md.

## BaseTable integration

BaseTable adds itself to the casino_tables group. The day manager uses that group for deadline and early-departure cleanup. No table scene hierarchy changes are required.

## DebugHub watches

- casino_day/active
- casino_day/day
- casino_day/starting_wallet
- casino_day/quota
- casino_day/wallet
- casino_day/seconds_remaining
- casino_day/quota_reached

## Tests

Run tests/run_casino_day_checks.bat. It checks the Day 1 and Day 2 examples, schedule bounds, early quota unlock without automatic day end, early departure result capture, and deadline failure at one unit below quota.

## Daily game selection

CasinoManager is a separate Autoload. It currently registers six production game definitions, selects six unique game types from the registered catalog, and synchronizes the host's selection to clients. Selection uses a partial Fisher-Yates shuffle, so every game has equal inclusion probability. A game's selection does not exclude it from the following day, and a day cannot be rerolled once selected.

The selector infrastructure is implemented, but the production catalog currently contains only Chicken Cross. The other eleven game names/IDs have not been finalized, so the manager deliberately refuses to select from an incomplete roster rather than inventing game entries. Once the remaining definitions are registered, the selection happens automatically on Casino arrival. See CASINO_GAME_SELECTION.md.

## Not included yet

- The other eleven production game definitions and their finalized names/IDs.
- One-time House continuation/loan and terminal run outcomes.
- Casino screen/status UI displaying timer, wallet, quota, and selected games.
- End-to-end multiplayer verification of wallet replication and full casino-day gameplay.
