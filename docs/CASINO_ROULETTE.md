# European Roulette

Status: The 46-button betting board, wager settlement, and host/client replication remain based on the established implementation. The wheel presentation is being redone as a classic European wheel. The new bowl, track, apron, eight deflectors, numbered wheelhead, frets, and turret are in source; Godot runtime validation and in-game inspection are still required.

## Decisions

- European wheel: exactly 37 pockets, one green zero, numbers 0–36.
- Simplified physical board: 37 straight-number buttons, three dozen buttons, and six outside-bet buttons (RED, BLACK, ODD, EVEN, 1–18, 19–36). The rules engine retains its complete European bet catalogue, but the physical board deliberately omits split/intersection bets, columns, and other extra placements.
- Each player may place multiple separate wagers on the same shared spin.
- The keypad confirms a chip value only. Each click on a physical betting position reserves one separate wager immediately.
- Any nearby player may start the round. Starting locks every reserved wager.
- The host alone simulates the physical ball and rotor. Clients receive transform snapshots and interpolate; the host's final physical pocket is the only settlement result.
- The ball must physically settle in a numbered pocket. The code does not preselect a winning number.
- If the ball does not settle close enough to a pocket anchor before the bounded timeout, the round is voided and every locked stake is returned.

## Scene ownership and exact hierarchy

The scene is authored at fowl-play/casino/tables/roulette/roulette_table.tscn. Treat its geometry and hierarchy as the starting implementation; refine it in the Godot editor after importing the branch. Do not replace the authored scene with a runtime-generated mesh hierarchy.

Required root:

- RouletteTable — Node3D, script res://casino/tables/roulette/roulette_table.gd.
- Set table_id to a temporary test ID such as roulette_editor_test; the CasinoTableSpawner replaces it when it spawns the production scene.
- Set game_id to roulette.
- Set proximity_area to ProximityArea.
- Set visuals to Visuals.
- Set terminal_display to BettingTerminalDisplay.
- Assign BettingTerminalDisplay.table to the RouletteTable root.
- Assign BettingTerminalDisplay.screen_text to SlimWorldScreen/WorldScreen/SubViewport/ScreenText.
- Assign res://casino/tables/roulette/roulette_terminal_profile.tres to BettingTerminalDisplay.profile.
- `spin_interactable` is bound to `Visuals/WheelAssembly/SpinControl/TerminalButton/Interactable`; the visual builder also resolves and validates the shared button. Do not add a BettingKeypadController manually; RouletteTable creates it under BettingKeypad at runtime.

Required children:

    RouletteTable
    ├── Visuals                         [roulette_visual_builder.gd]
    │   ├── TableCollision              [StaticBody3D: body, tabletop, four legs]
    │   ├── WheelAssembly
    │   │   ├── WheelSupport            [pedestal beneath the wheel]
    │   │   ├── OuterTrack              [StaticBody3D: segmented track, visible rails, apron support, eight deflectors]
    │   │   ├── WheelRotor              [AnimatableBody3D, sync_to_physics=true]
    │   │   │   ├── rotating pocket disc and hub
    │   │   │   ├── 37 recessed pocket floors and colored surfaces
    │   │   │   ├── pocket entry lips and separators
    │   │   │   └── PocketAnchors
    │   │   │       ├── Pocket_00        [Marker3D, metadata roulette_number=0]
    │   │   │       ├── Pocket_01        [Marker3D, metadata roulette_number=1]
    │   │   │       └── ... through Pocket_36
    │   │   ├── BallSpawn               [Marker3D]
    │   │   ├── WheelGlow               [OmniLight3D]
    │   │   ├── ResultPlaque
    │   │   │   └── ResultText          [MeshInstance3D with TextMesh]
    │   │   └── SpinControl
    │   │       └── TerminalButton      [shared terminal_button.tscn, button_id=SPIN]
    │   └── BettingLayout               [46 shared TerminalButton instances: 37 numbers, 3 dozens, 6 outside bets]
    ├── ProximityArea                   [Area3D, collision_mask=16]
    │   └── CollisionShape3D
    ├── SlimWorldScreen                 [slim_world_screen.tscn]
    ├── BettingKeypad                   [betting_keypad.tscn]
    └── BettingTerminalDisplay          [betting_terminal_display.gd]

The hierarchy above is a required binding contract. Decorative mesh names are your choice. The named nodes and metadata are not. Each physical bet is a shared `terminal_button.tscn` instance; the `Interactable` child carries `roulette_bet_type`, optional `roulette_selection`, and `roulette_spot_id` metadata.

### Classic European wheel presentation redo

The previous generated wire/ring experiment is discarded. The redo uses the authored scene's fixed stator and rotating rotor, with the following visual structure:

- **Stationary bowl:** low-profile dark hardwood base and outer lip with restrained brass inlay. It must remain visually separate from the rotor.
- **Ball track:** continuous dark-metal annular surface over the authored segmented floor, with a clearly visible inner guide and raised outer rim. The original 37 floor tiles and 37 outer rail colliders remain in the fixed stator.
- **Apron:** a narrow green sloped transition between the ball track and numbered wheelhead. It must not cover or obscure the pocket mouths.
- **Deflectors:** eight small polished metal diamonds/canoes on the apron. Retire the old six oversized blocks; keep the eight visual and collision pieces in matching positions.
- **Wheelhead:** 37 individual red/black/green radial pocket compartments in the standard European sequence, each separated by a visible brass fret. Keep all 37 number plaques legible around the pocket ring.
- **Turret:** a tapered central cone with a metal stem, collar and cap.
- **Motion:** only WheelRotor and its pocket cups/frets/numbers/turret rotate. Bowl, ball track, apron and deflectors remain fixed. The ball circles the fixed outer track opposite the rotor, then descends onto the apron, scatters off the diamonds and enters one of the numbered pockets.

Do not add duplicate number rings, oversized upright hoops, decorative wire cages, extra side panels, or a second result screen. The existing betting terminal and 46 shared TerminalButton placements are outside the redesign scope.

### Wheel and physics requirements

1. WheelRotor must be an AnimatableBody3D, not a plain Node3D. Its local Y axis is the wheel's rotation axis. Enable Sync to Physics. Put the rotating pocket floor, pocket separators, and any collision geometry that must rotate under this body. The host moves it gradually through physics ticks.
2. The stationary outer ball track and its collision belong under WheelAssembly, outside WheelRotor. Set the outer track StaticBody3D and WheelRotor collision layers to 1; the runtime ball uses collision layer 1 and mask 1.
3. Place BallSpawn on the outer track where the ball begins its run. Its origin is the ball centre at rest; the runtime sphere radius defaults to 0.022 m in world space.
4. PocketAnchors must be a direct child of WheelRotor. Create exactly 37 Marker3D children. Each marker must be at the centre position where the ball centre should rest when that numbered pocket wins.
5. Add integer metadata named roulette_number to every pocket marker, covering each number exactly once from 0 through 36. The marker node names do not determine the result; the metadata does.
6. The physical wheel must use the standard European pocket order, clockwise as viewed from above:

   0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26

   Arrange the pocket meshes and anchors in that physical order. The anchor array is indexed by number, so do not name the physical sequence Pocket_00, Pocket_01, etc. in circular order unless the numbers happen to match.
7. Ensure the ball can leave the outer track, pass the deflectors, and fall into the pockets. The physical separators must keep the ball inside one pocket after it drops. Do not use a hidden trigger or random number to decide the outcome.
8. The runtime creates one small RigidBody3D ball. Do not add 37 rigid bodies or a script-generated wheel. Keep static collision shapes simple and the moving rotor collision assembly to the minimum needed.

The current CI-verified starting values exposed on RouletteVisualBuilder are: world-space ball radius 0.022 m, mass 0.045 kg, initial ball speed 5.2 m/s, initial lift 0.18 m/s, rotor speed 6.4 rad/s, rotor deceleration 0.62 rad/s², launch-speed variation 8%, rotor-speed variation 8%, spawn-angle variation ±0.2 rad, and pocket capture distance 0.055 m. The wheel assembly scale is 0.64; the smaller ball diameter is required to pass between the 37 pocket separators. The stationary outer track uses friction 0.06 and bounce 0.02; the runtime ball uses friction 0.08, bounce 0.02, linear damping 0.12, and angular damping 0.65. Outer retaining rails and the rotating inner core are 0.42 m high in wheel-local space; pocket entry lips are 0.025 m high. The capture distance is measured from the ball centre to the matching pocket anchor; do not increase this tolerance to hide a geometry problem.

### Betting layout and metadata

Each physical betting position is an instance of the shared `terminal_button.tscn` prefab with its own `Interactable` child. Put the following metadata on that child:

- roulette_bet_type — String, one of the types below.
- roulette_selection — Integer or integer Array for the bet types that require one. Omit it for outside bets and first_four.
- roulette_spot_id — optional unique String. If omitted, the parent betting-position node's name is used. IDs must be unique across the entire board.

The physical board contains exactly 46 buttons: 37 straight-number buttons (0–36), three dozen buttons (1ST 12, 2ND 12, 3RD 12), and six outside buttons (RED, BLACK, ODD, EVEN, 1–18, 19–36). The board deliberately does not expose split, street, trio, corner, first-four, six-line, or column buttons. The rules engine retains its complete standard European bet catalogue, but those additional bet types are not presented on this simplified physical board. The visual builder validates that each of the 46 supported positions exists exactly once before enabling bets. Parent names are `Spot_straight_00` through `Spot_straight_36`, `Spot_dozen_1` through `Spot_dozen_3`, and `Spot_red`, `Spot_black`, `Spot_odd`, `Spot_even`, `Spot_low`, and `Spot_high`.

Each prefab supplies its own physical key, bezel, housing, collision volume, press animation, sound, and focus outline. Keep the collision volume aligned with its button and avoid overlapping button hit zones. The host receives only the spot ID from a client and resolves its bet type and selection from the scene. A client cannot submit an arbitrary payout or winning result.

| Physical position | roulette_bet_type | roulette_selection |
|---|---|---|
| One number | straight | Integer 0–36 |
| Two adjacent numbers horizontally or vertically | split | Array of two integers |
| Three numbers in one row | street | First number in the row: 1, 4, 7, …, 34 |
| Zero plus 1 and 2, or zero plus 2 and 3 | trio | [0, 1, 2] or [0, 2, 3] |
| Four-number 2×2 block | corner | Top-left number of the block |
| 0, 1, 2, 3 | first_four | Omit |
| Two adjacent rows / six numbers | six_line | First number of the upper row: 1, 4, …, 31 |
| First / second / third dozen | dozen | Integer 1, 2, or 3 |
| First / second / third column | column | Integer 1, 2, or 3 |
| Red, black, odd, even, low, high | red, black, odd, even, low, high | Omit |

European zero combinations are supported: splits 0–1, 0–2, 0–3; trios 0–1–2 and 0–2–3; first four 0–1–2–3. American five-number bets are not supported.

The rules engine rejects invalid or non-adjacent split selections, invalid corner/street/six-line starts, duplicate numbers, and invalid dozen/column values. It also caps each stake against its bet type's maximum 64-bit gross return and voids/refunds a round if the combined winning returns would overflow the shared wallet. The rules engine retains validation for all these bet types; only the 46 positions listed above are exposed by the physical board.

## Betting and round behavior

1. Player enters a chip value on the shared keypad and presses CONFIRM. This changes only that player's selected chip value; it does not reserve money.
2. Player clicks one or more physical bet positions. Every click creates a distinct wallet wager with bettor peer ID, stake, bet type, selection, and spot ID. The shared wallet reserves each stake immediately.
3. Players can change their selected chip value at any time before the spin and place more bets. Different players can bet on the same position.
4. Any nearby player can press SPIN, including a player who did not place a bet. BaseTable.start_round() locks every reserved wager together.
5. The host launches the ball and spins the rotor. The ball's actual settled position determines the number. The host sends transform snapshots at approximately 12.5 Hz; clients interpolate the ball and rotor.
6. Every locked wager is settled independently against the same winning number. Gross returns include the original stake. Losing bets return zero.
7. If the ball fails to settle within the maximum 24-second spin window or is not close enough to a pocket anchor, the round is voided and each locked stake is returned. If CasinoDayManager requests day-end cleanup while the ball is still moving, the spin is also voided and every locked stake is synchronously refunded before the manager takes its final early-departure wallet snapshot. The hard-deadline result remains based on the wallet snapshot taken before cleanup, as required by the shared day-manager contract.
8. Leaving the table before the spin refunds that player's reserved bets. Leaving after the spin starts does not cancel or refund a locked wager.

### Gross payout multipliers

- Straight: 36×
- Split: 18×
- Street / trio: 12×
- Corner / first four: 9×
- Six-line: 6×
- Dozen / column: 3×
- Red / black / odd / even / low / high: 2×

These are gross returns, including the original stake, not net-profit multipliers.

## Multiplayer and performance

- Only the host simulates the physical ball and rotor. Clients do not run an independent physics result.
- The host validates peer identity, table proximity, round state, selected chip amount, and the bet type/selection looked up from the authored scene.
- Reliable RPCs carry bet records, spin start, final result, and refunds. Unreliable-ordered snapshots carry continuous ball and rotor transforms.
- Chips are rendered through three batched MultiMesh instances (base, rim, centre), with player identity colors. They do not create one node per wager.
- The physical ball is the only additional awake rigid body during the spin.
- Debug watches: casino_roulette/<table_id>/spinning, spin_elapsed_s, stable_s, last_number, and result_histogram (37 counters). Enable the casino_roulette log category to inspect accepted bets, rejected requests, spin starts, physical results, and void refunds.

## Verification

Previous baseline verification: Godot 4.7.2 GitHub Actions passed on commit `fe9a4d6` (2026-12-01). The simplified board revision still requires a fresh run:

- Full casino regression batch passed, including the existing casino, Perya, Roulette rules, wallet lifecycle, and scene checks.
- `roulette_table_scene_test.gd` checks all 37 numbered pockets, 46 TerminalButton betting positions, non-overlapping button hit zones, collision coverage, terminal/keypad/spin connections, scaled ball-to-divider clearance, and client snapshot/final-result handlers.
- `roulette_physics_test.gd` completes three seeded physical spins. It checks wheel containment on every physics frame, pocket capture, one result per round, and exact wallet settlement.
- `roulette_multiplayer_test.gd` runs two separate Godot processes over ENet. The host starts and simulates the wheel; the client receives changing ball/rotor snapshots, does not simulate its own ball, and receives the reliable final result and transform.
- Both the Godot Headless Checks and Godot Casino Checks workflows passed.

Still required before calling the wheel fully playtested:

- Rendered in-game inspection at player eye level, including table footprint, label readability, hit-zone comfort, lighting, and collision feel.
- A large outcome histogram across many physical spins. Three seeded spins verify that the ball settles; they do not prove the wheel is statistically unbiased.
- A live session with multiple human clients placing independent bets on the same spin, followed by disconnect and day-end refund checks.
- Final confirmation that the seven-game catalog continues selecting six tables per day as intended.

