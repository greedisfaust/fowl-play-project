# In-game tutorial

## Player flow

Run the normal `world/main.tscn` scene. New players see a small tutorial invitation in the upper-right corner. Press **Esc** to release the mouse, then choose **Start tutorial**. Click the game outside the guide to resume mouse look and practice.

Practice cards advance automatically after the requested action is observed. Reading cards use **Continue**. **Skip step** moves forward, **Back** revisits a card, and **Hide** closes the guide. The bottom-right **Tutorial / Resume tutorial** button reopens it; press Esc to reach that button. After the final card, **Replay tutorial** starts again.

The game and casino timer keep running while the guide is open. The betting exercise uses the team's normal in-game wallet; players can skip it. No opponent is needed for the combat control exercises, and an unavailable prop or table never prevents using Skip.

Only this device's tutorial preferences are saved in `user://tutorial_progress.cfg`: dismissed, started, finished, and the current lesson ID. Relaunching offers **Resume tutorial** at that card. An unfinished practice card restarts its observation. The controller's exported `remember_progress` can be disabled for isolated previews/tests.

## Screenshots

Captured in Godot 4.7.2 at 1280×720 using the Compatibility renderer.

![Tutorial invitation in the apartment](../../docs/images/tutorial/tutorial-welcome.png)

The invitation introduces the guide. Press **Esc**, then choose **Start tutorial** or **Later**.

![Movement practice card showing WASD controls](../../docs/images/tutorial/tutorial-practice.png)

The movement card shows the controls and the current step. Walk with **W, A, S, D** to complete it, or use **Skip step** to continue.

![Perya tutorial card beside the casino table](../../docs/images/tutorial/tutorial-casino.png)

The Perya card explains the keypad, color pads, and **ROLL** button while the table is visible. **Continue** opens the next card.

## Saved scenes and nodes

All tutorial presentation and lesson nodes are saved in these scenes and can be inspected in Godot:

| Scene | Authored contents |
|---|---|
| `ui/tutorial/tutorial.tscn` | `Tutorial` CanvasLayer; `Lessons` Node with three chapter instances; `AdvanceTimer` Timer; full-screen Control containing a MarginContainer, ScrollContainer, PanelContainer, VBox/HBox containers, Labels, ProgressBar, and Buttons |
| `ui/tutorial/movement_lessons.tscn` | Five Node children with `TutorialLesson` scripts |
| `ui/tutorial/interaction_lessons.tscn` | Six Node children with `TutorialLesson` scripts |
| `ui/tutorial/casino_lessons.tscn` | Nine Node children with `TutorialLesson` scripts |

`tutorial_controller.gd` reads these existing nodes and observes gameplay. It does not construct the UI hierarchy at runtime. `tutorial_lesson.gd` defines the editable lesson fields; it does not change game state.

The only integration change to existing gameplay is one PackedScene reference and one `Tutorial` instance in `world/main.tscn` (three added lines including the separator). Existing Player, Network, movement, combat, casino tables, wallet, worlds, and input mappings are unchanged. The guide sends no gameplay intents or RPCs, moves no players, performs no wagers, and does not pause the scene tree. Each peer progresses through its own guide.

## The 20 cards

| Cards | Chapter | What players learn |
|---|---|---|
| 1–5 | Movement | Mouse look; WASD movement; Shift sprint; Space jump; aiming at a reachable interaction target |
| 6–11 | Interaction | E grab; Q tap to drop; Q hold to throw; empty-handed Q jab; Q charged lunge; F parry |
| 12–14 | Casino setup | Optional host/join and identity terminals; shared wallet and HUD; all-player elevator departure |
| 15–18 | Casino games | Perya; Chicken Cross; Egg Plinko; Cluckpot |
| 19–20 | Casino objective | A locally accepted wager; daily quota, return, rest, and contract goal |

The controls above are the current defaults. Lesson text resolves action tokens from InputMap and timing/day-count tokens from existing tuning constants.

The four casino cards preserve the actual differences between their controls:

| Game | Meaning of CONFIRM and the next action |
|---|---|
| Perya | CONFIRM selects a chip value. Each color-pad press reserves another wager; ROLL locks the bets. |
| Chicken Cross | CONFIRM reserves the wager. CROSS starts/advances the chicken; later CROSS or CASH OUT chooses the next risk. |
| Egg Plinko | CONFIRM selects the board's shared launch value. Each PLINKO press pays for and launches an egg. |
| Cluckpot | CONFIRM immediately pays for a spin. With an empty draft, another confirmation repeats the saved amount. |

Movement practice measures the local player, and carry/wager observations filter for that player. Combat cards teach the controls and observable presentation; they do not claim that a punch landed on an opponent. Changing worlds or replacing the local player resets observation baselines so a teleport is not counted as walking.

## Editing in Godot

1. Open `ui/tutorial/tutorial.tscn` to inspect the complete tutorial scene. Select `Tutorial` to edit `remember_progress`, `AdvanceTimer` to adjust the completion delay, or the named UI nodes to edit their styling/layout.
2. Open a chapter scene to change its cards. Select a lesson Node and edit **Lesson Id**, **Title**, **Instruction**, **Tip**, **Goal**, **Target Amount**, and **Completion Text** in the Inspector.
3. Keep lesson IDs unique and stable because saved progress uses them. Child order sets card order; chapter-instance order under `Tutorial/Lessons` sets chapter order.
4. Use tokens such as `{jump}`, `{interact}`, `{punch}`, `{primary}`, `{ui_cancel}`, `{charge_seconds}`, `{throw_seconds}`, and `{max_days}` instead of duplicating bindings or tuning values. A new completion-goal type also needs observer logic in `tutorial_controller.gd`.
5. Preserve the unique node names used by the controller and the authored button/timer signal connections. Noninteractive Controls ignore mouse events. Buttons have keyboard focus disabled and ignore clicks while gameplay has captured the mouse.

The upper-right frame is 380 virtual pixels wide. Its ScrollContainer handles longer cards. The existing project stretch settings keep the camera centre outside the guide at the checked window sizes.

## Debugging and automated checks

The existing DebugHub exposes the read-only `tutorial_status` command and `tutorial/state` watch. The returned status includes open/started/finished, lesson ID, index, total, and whether the current step is complete. Meaningful transitions log under the `tutorial` category. No tutorial debug command changes gameplay authority.

From the repository root:

```sh
godot --headless --editor --path fowl-play --import
godot --headless --path fowl-play --script res://tests/tutorial_test.gd
```

The separate-process host/client check uses two terminals with the same port. Start the host first, then the client:

```sh
godot --headless --max-fps 60 --path fowl-play --script res://tests/tutorial_multiplayer_test.gd -- --test-role=host --port=24789
```

```sh
godot --headless --max-fps 60 --path fowl-play --script res://tests/tutorial_multiplayer_test.gd -- --test-role=client --port=24789
```

Verified on Godot 4.7.2: project import, normal startup, and the focused observer test pass without script/resource errors. The observer test includes real mapped keyboard input through Player/Network/Hand for jab, parry, and charged-lunge practice. Both separate ENet host/client processes pass with exit code 0 and zero error output, covering local-only carry/wager progression, replicated client actions, world transitions, and disconnect/offline rebinding. Their headless fixtures substitute only the display server's unavailable mouse-capture observation; they do not establish rendered input feel or visual quality.

Verified UI geometry: all 20 cards fit the 560-pixel-high frame at a 1152×648 window; the tallest card is 552 pixels. A 640×480 window uses a 1152×864 effective UI viewport under the existing stretch settings. No tested button/label was undersized, and the camera centre remained clear. This was a headless sizing check, not a rendered playthrough.

The existing `main_controller_test.gd` fails its mouse-capture assertion under the dummy headless display on both the original baseline and the tutorial version. Do not report that regression suite as passing on this basis.

## Manual playtest checklist

- Start the normal game, open the invitation with Esc, then click the world. Confirm mouse look, movement, and the centre interaction cursor remain usable.
- Complete movement, focus, grab, drop, throw, jab, charged-lunge, and parry cards through normal input. Confirm practice success advances once; a menu click, terminal typing, or debug-console input does not complete a practice card.
- Try Back, Skip step, Hide, Resume, and the final Replay tutorial button. Relaunch and confirm the current card resumes without changing run state or shared money.
- Host and join from separate game instances. Complete an action as one peer and confirm only that peer's relevant card completes. Repeat with a client carry and accepted wager.
- Enter the casino and return through the normal elevator flow. Confirm the tutorial remains available, the game timer continues, and each table's card matches its controls.
- Open the debug console during a card, close it, then resume. Check the guide at the intended classroom window/full-screen sizes, including text readability and scrolling.

Rendered keyboard/mouse playthrough and human host/client visual review remain pending.
