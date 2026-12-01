# Eggsweeper

Eggsweeper is a solo casino game. One player owns the round, wager, reveals and cash-out; no other player can join the active round or interact with its board.

## Locked game rules

- One 6 × 5 board (30 tiles) per round.
- Exactly 12 golden eggs and 18 bombs, placed by the host.
- Only the wager owner may reveal an unrevealed tile.
- A golden egg advances the shared count and raises the gross-return multiplier.
- Only the wager owner may cash out after at least one golden egg.
- The wager and payout belong only to the player who confirmed the wager.
- A bomb settles the owner's wager at zero and triggers the existing network ragdoll lifecycle on the player who revealed the bomb.
- Finding all 12 eggs automatically settles the maximum round return.

## Physical controls

- **MIN / 1/2 / MAX** choose a wager draft.
- **CONFIRM** saves the selected wager as a draft; it does not deduct the wager or start the round.
- **START** reserves the saved wager and begins the round.
- **CASH OUT** is available only to the player who started the round, after at least one golden egg is revealed.
- The 30 tile faces are individually interactable. Unrevealed faces stay blank; only revealed tiles display their GOLD or BOMB result.

The control deck uses high-contrast status, multiplier and wager-owner readouts. Unrevealed tiles remain blank with a neutral amber finish; golden eggs reveal in warm gold; bombs reveal in dark crimson. The physical tile face and the persistent round readout both communicate the outcome.

## Payout model

Multiplier is derived from the probability of finding the first k golden eggs without replacement:

`P(k) = product((12 - i) / (30 - i)) for i = 0..k-1`

Gross return is `floor(stake × min(500, floor(0.96 / P(k) × 100) / 100))`. The 0.96 factor applies a 4% theoretical house edge; the 500× cap protects the shared wallet from extreme tail payouts. The original stake is included in gross return.

## Authority and multiplayer

The host generates the board, validates every reveal, serializes reveal/cash-out actions, calculates payouts and settles the single wallet wager. Clients request actions; they never receive the hidden board. Reliable host RPCs publish only the revealed tile outcome and public round state. The bomb reaction uses `Network.start_ragdoll_spike` so the existing limp epoch and initial pose are replicated before the host applies the impulse.

## Performance

The board is 30 static interactable tile bodies, not 30 rigid bodies. Egg/bomb reveal meshes are created only when their tile is revealed. The cabinet and tile presentation are procedural and share a small set of materials.