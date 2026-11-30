# Perya — Filipino Color Game

Status: the static table, betting board, dice ramp/tray/release-holder geometry, and collision structures are authored in `perya_table.tscn`; `PeryaVisualBuilder` binds that scene and owns runtime dice actors, chips, animations, and result effects. Betting, settlement, terminal profile, casino registration, and payout checks are implemented in source. Godot runtime verification remains pending.

## Physical table and interaction
- Six wide rectangular betting pads—red, blue, yellow, green, white, and pink—are arranged in three columns and two rows on the left side of the table.
- A fixed, diagonal lacquered wooden ramp with raised side rails feeds into a deep, enclosed landing tray. Three dice sit side by side in three shallow lanes inside a square hinged retaining frame at the top. Pressing ROLL lifts only that frame; the fixed ramp stays still while gravity carries the dice down into the open-entry landing tray. This is a gravity-release frame, not a tilting ramp, enclosed tower, or narrow chute.
- Players enter an amount on the physical betting keypad and press CONFIRM. This only selects their chip value; it does not reserve money or place a bet.
- After selecting an amount, players click any color space to place a separate wager of that amount on that color. Repeated clicks create additional independent wagers. Players may change the selected amount and bet on any color again.
- A placed wager reserves its stake immediately. The only amount restriction is the player's remaining shared-wallet balance; Perya does not impose a profile maximum or extra per-color wager cap.
- The felt shows compact physical chip stacks with the player's identity-color rims. Decorative labels are removed to keep the betting surface clear. Individual bets remain separate in the shared wallet for attribution and settlement.
- The shared rectangular TerminalButton ROLL control locks every wager and lifts the square retaining frame to release the three dice. The keypad selection and all color spaces are locked until settlement.
- Losing-color wagers receive 0x and are not refunded. Winning-color wagers settle independently.

## Payouts
Payouts are gross returns, including the original stake:
- 0 matching dice: 0x
- 1 matching die: 2x
- 2 matching dice: 3x
- 3 matching dice: 4x

For one selected color, each die independently has a 1/6 chance of matching. The exact return rate is:
(75*2 + 15*3 + 1*4) / 216 = 199/216 = 92.1296%.
The theoretical house edge is 17/216 = 7.8704%.

## Presentation
- Color pads use the shared Interactable focus outline and animate on selection.
- Chip stacks pop into place and update in place rather than spawning an unbounded object per wager.
- The shared terminal button uses its standard physical press animation. On roll, the square holder frame lifts clear of the dice while the fixed diagonal wooden ramp stays still. All three six-color rigidbody dice slide and tumble down the ramp into the deep collection tray. Dice are validated in tray-local coordinates; one bounded recovery attempt is allowed, then the round is voided and all locked wagers are refunded if a valid physical landing still cannot be produced.
- After settlement, the three dice remain frozen at their actual landing positions until the next roll. Remote clients receive the host's final die transforms and colors, rather than snapping to a staging point.
- Every color that appears on the dice receives a bright pulse and a small count badge (for example, x2). Colors absent from the dice are not marked. The terminal retains the latest dice result, and each bettor receives a clear win/loss message with matching colors, gross return, and net gain or loss.

## Multiplayer and authority
- The host runs the authoritative dice physics simulation and reads the three upward-facing colors only after the dice settle. Round settlement, result presentation, and the global result announcement are guarded by the roll serial so a repeated callback cannot pay or announce the same result more than once. It also validates every bet.
- Every bet is a separate shared-wallet wager with bettor peer ID, color index, and selected stake.
- The host locks the single table round before rolling and settles every locked wager exactly once from the same authoritative dice result.
- Keypad chip-value selections, color bets, and roll requests are sent to the host for validation; accepted selections, the settled host dice result, and chip-stack presentation records are replicated to clients. Remote clients play a visual-only local physics preview, then apply the host's final die transforms. Only the host waits for settling, validates tray contact and orientation, and chooses the official result; client simulations never determine payouts.
- Pre-start departure refunds are reflected in the physical chip stacks. An in-progress physics roll is allowed to finish and then settles from the host's actual upward-facing dice colors.

## Performance
- Chip cylinder/rim meshes and materials are reused; each player/color stack uses two MultiMesh instances and is aggregated rather than spawning one node per bet. Player stacks are laid out from actual peer IDs rather than assuming network IDs are consecutive.
- Static table geometry and collision structures are authored in `perya_table.tscn`; the visual controller binds named scene nodes and does not clear or rebuild the assembly. Only three runtime rigidbody dice, selected color surfaces, active chip stacks, and result indicators animate.
- Dice settling is checked only during a roll and stops after all three bodies remain below low linear/angular velocity thresholds for a short stable window with a bounded timeout. The fixed ramp, hinged retaining-frame colliders, and catch-tray colliders are built once. Both physics settle time and recovery attempts are bounded; there is no recursive infinite roll loop.
- Repeated color clicks coalesce to one active animation per color; completed chip-stack tweens are released.
- No per-frame polling is used for betting, terminal, or chip state.
