# Session memory: features/in-game-tutorial

Branch: `features/in-game-tutorial`
Goal: Add an optional in-game tutorial using saved Godot scenes and nodes without changing other gameplay.
Status: READY FOR REVIEW — implementation verified; feature-branch publication authorized
Last updated: 2026-12-11
Base: `main` at `8cd3a89` (Perya visual overhaul merge)

## Current state

- Four new authored scenes live under `fowl-play/ui/tutorial/`: the CanvasLayer UI and three curriculum scenes containing 20 TutorialLesson nodes.
- A typed observer controller reads these nodes, follows the local Player across session/world changes, and observes real movement, carry, combat presentation, and accepted wagers.
- Normal Main instances the tutorial. This is the only existing gameplay-file change: three added lines in `fowl-play/world/main.tscn`.
- Start, automatic practice advancement, Continue, Back, Skip, Hide, Resume, and Replay are implemented. Only local tutorial preferences are saved.
- The guide sends no gameplay intents/RPCs, changes no shared ledger or run state, creates no runtime UI tree, and never changes mouse capture.
- Tutorial buttons ignore gameplay clicks while captured; visible-cursor buttons own only their UI clicks. Debug-console opening hides the guide and suspends its advancement.
- Existing project documentation about Perya was not revised as part of this request.

## Decisions

| Decision | Reason |
|---|---|
| Persistent local CanvasLayer with authored chapter instances | Teaches the existing game while preserving its multiplayer/world architecture. |
| Editable text, goals, thresholds, and order in lesson scenes | The teacher can inspect real scenes/nodes in Godot; no procedural UI builder is introduced. |
| Optional invitation and skippable practice | No unavailable prop, opponent, or casino table can prevent continuing normal play. |
| Shared-wallet exercise uses ordinary gameplay and is skippable | The tutorial does not create a second economy or place a wager on the player's behalf. |
| Controls resolve from InputMap; timing resolves from existing tuning | Instructions follow the implemented controls and avoid changing mappings. |
| Combat practice observes controls/presentation, not landed hits | Existing public APIs support local practice without changing combat/network contracts. |

## Verification

- VERIFIED: Godot 4.7.2 headless import has no parse/resource errors.
- VERIFIED: normal project startup runs for 90 frames without script/resource errors.
- VERIFIED: `tests/tutorial_test.gd` passes scene, navigation, observer, wallet/run/day isolation, console, cursor-filtering, rebinding, and actual jab/parry/charged-punch input-path checks.
- VERIFIED: headless Control layout at 1152×648 and a 640×480 window under the current stretch settings fits all cards and leaves the view centre clear.
- VERIFIED: both separate ENet host/client processes pass with exit code 0 and no errors. Tests cover local-only accepted carry/wager progression, real client intents and mirrored state, world-transition persistence, and disconnect/offline rebinding.
- UNVERIFIED: rendered keyboard/mouse playthrough and visual host/client review.
- Known environment limit: Godot's dummy display cannot capture the mouse. Focused tests override only the display observation. The existing `main_controller_test.gd` fails its capture assertion identically on baseline `8cd3a89` and this branch; it is not reported as a passing regression test.
- Existing Player/Jolt cone-twist bias/softness warnings remain unchanged.

## Exact next action

The user explicitly authorized committing and pushing `features/in-game-tutorial` and opening a pull request on 2026-12-11. Implementation and focused verification are complete. Publish the prepared feature branch for review, then perform the rendered playtest checklist in the tutorial handoff. Merging is outside this publication approval.

## Environment notes

- In the assistant environment, launch the host/client test as two subprocesses of one shell command; separate tool-command sessions have isolated loopback networking.
- Normal user machines can run the documented host/client commands in two terminals.
- Do not change existing gameplay to suppress the baseline dummy-display capture failure or the existing Jolt warnings.

## Files

- `fowl-play/ui/tutorial/` — saved HUD/curriculum scenes, typed lesson data, and local observer controller.
- `fowl-play/world/main.tscn` — one tutorial scene reference and instance.
- `fowl-play/tests/tutorial_test.gd` — focused observer/navigation/input/isolation coverage.
- `fowl-play/tests/tutorial_multiplayer_test.gd` — actual Main/Player/ENet integration coverage.
- `fowl-play/docs/IN_GAME_TUTORIAL.md` — player flow, teacher/editor instructions, and verification.
- `docs/DEBUG.md`, `docs/PROJECT_STATE.md`, `docs/sessions/_ACTIVE.md`, and this file — tutorial-only debugging and handoff records.

## Resume

Read the repository instructions and this session, inspect the current branch/diff, and read `fowl-play/docs/IN_GAME_TUTORIAL.md`. Preserve the user's tutorial-only scope. Do not redesign the game or alter controls/economy. Verify the latest user authorization before committing or pushing.
