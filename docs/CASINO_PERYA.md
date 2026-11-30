# Perya — Filipino Color Game

Status: table scene, controller, visual builder, terminal profile, casino registration, and payout checks implemented; Godot runtime verification remains pending.

## Physical table and interaction
- Six large square betting pads—red, blue, yellow, green, white, and pink—are arranged in two columns and three rows on the left side of the table.
- A transparent-sided dice-drop tower sits above the landing tray. Three actual RigidBody3D dice fall from the top, strike three alternating zigzag ramps, collide with one another, and tumble into the tray. The six upward-facing colors determine the result.
- Players enter an amount on the physical betting keypad and press CONFIRM. This only selects their chip value; it does not reserve money or place a bet.
- After selecting an amount, players click any color space to place a separate wager of that amount on that color. Repeated clicks create additional independent wagers. Players may change the selected amount and bet on any color again.
- A placed wager reserves its stake immediately. The only amount restriction is the player's remaining shared-wallet balance; Perya does not impose a profile maximum or extra per-color wager cap.
- The felt shows compact physical chip stacks with the player's identity-color rims. Decorative labels are removed to keep the betting surface clear. Individual bets remain separate in the shared wallet for attribution and settlement.
- The shared rectangular TerminalButton ROLL control locks every wager and begins the three-die physics roll. The keypad selection and all color spaces are locked until settlement.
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
- The shared terminal button uses its standard physical press animation. On roll, all three six-color rigidbody dice drop through the tower, hit the staggered ramps, then bounce and settle in the landing tray. The host reads the upward-facing color on each die to determine the round result. Decorative table headings and accent strips are omitted; color pads lock during the roll and reopen after settlement. Winning colors receive a short pulse.
- The terminal retains the latest dice result and explains the wager flow and gross-return multipliers.

## Multiplayer and authority
- The host runs the authoritative dice physics simulation and reads the three upward-facing colors only after the dice settle. It also validates every bet.
- Every bet is a separate shared-wallet wager with bettor peer ID, color index, and selected stake.
- The host locks the single table round before rolling and settles every locked wager exactly once from the same authoritative dice result.
- Keypad chip-value selections, color bets, and roll requests are sent to the host for validation; accepted selections, the settled host dice result, and chip-stack presentation records are replicated to clients. Clients may run their own local physics for visual motion, but their local dice results never determine payouts.
- Pre-start departure refunds are reflected in the physical chip stacks. An in-progress physics roll is allowed to finish and then settles from the host's actual upward-facing dice colors.

## Performance
- Chip cylinder/rim meshes and materials are reused; each player/color stack uses two MultiMesh instances and is aggregated rather than spawning one node per bet. Player stacks are laid out from actual peer IDs rather than assuming network IDs are consecutive.
- Static table geometry is built once. Only three rigidbody dice, selected color surfaces, and active chip stacks animate.
- Dice settling is checked only during a roll and stops after all three bodies remain below low linear/angular velocity thresholds for a short stable window (with a bounded timeout). Tower walls and ramp colliders are static and built once.
- Repeated color clicks coalesce to one active animation per color; completed chip-stack tweens are released.
- No per-frame polling is used for betting, terminal, or chip state.
