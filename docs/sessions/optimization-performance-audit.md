# Session memory: optimization/performance-audit

Branch: optimization/performance-audit
Goal: Move Perya's static table and mechanism into the authored scene while retaining runtime dice, chip presentation, and the host-authoritative betting lifecycle.
Status: AUTOMATED CHECKS PASS — 11 Godot 4.7.2 headless checks passed on commit `6b76a4e`; in-game visual and multiplayer playtest pending.
Last updated: 2026-11-30 by GPT-6
Base docs: PROJECT_OVERVIEW.md, PROJECT_STATE.md, CASINO_PERYA.md

## Current state
- [VERIFIED IN SOURCE] `perya_table.tscn` now owns the static tabletop, walnut/felt/brass meshes and materials, six color-pad nodes, interaction components, collision shapes, fixed ramp, landing tray, hinged retaining frame, and roll-control anchor.
- [VERIFIED IN SOURCE] The assembly path is `Visuals/PeryaAssembly`; the former empty `PeryaAssembly_New` placeholder is retired.
- [VERIFIED IN SOURCE] Existing scene `unique_id` values and exported `node_paths` metadata were preserved for the original table root, authored assembly nodes, proximity sensor, screen, keypad, and terminal display.
- [VERIFIED IN SOURCE] `perya_visual_builder.gd` binds named authored nodes. Its compatibility `build()` method is idempotent and no longer queues/free-deletes scene children.
- [VERIFIED IN SOURCE] Runtime-only responsibilities remain in the visual controller: three rigidbody dice and their colored faces, shared TerminalButton instance, pooled MultiMesh chip stacks, animations, and result badges.
- [VERIFIED IN SOURCE] `perya_table.gd` betting, wallet reservation, payout, host-authoritative dice settlement, RPCs, proximity and keypad wiring were not changed.
- [VERIFIED IN SOURCE] The felt surface is now at local Y=1.075 above the tabletop; the six rectangular pads use a three-column, two-row layout.
- [CI VERIFIED] Godot 4.7.2 project import and all 11 casino/Perya headless checks passed on commit `6b76a4e`; this includes a real rigidbody dice roll, tray contact validation, face-color resolution, and landed-transform preservation. Rendered in-game presentation has not been reviewed.

## Done
- [DONE] Replaced destructive procedural assembly construction with scene binding — `fowl-play/casino/tables/perya/perya_visual_builder.gd`.
- [DONE] Authored the static Perya assembly, material resources, collision structures, six color pads, ramp, tray and release holder in the scene — `fowl-play/casino/tables/perya/perya_table.tscn`.
- [DONE] Added regression checks for the authored assembly, felt placement, collision ownership, stable binding, runtime dice and roll-button anchor — `fowl-play/tests/perya_table_scene_test.gd`.
- [DONE] Fixed Perya's release-frame collision trapping the middle die by clearing the retaining-frame collision once the frame opens; deterministic physics regression now passes.
- [DONE] Fixed Cluckpot's cabinet readout so a confirmed saved wager remains visible and valid after the keypad draft clears.
- [DONE] Added CI coverage for Egg Plinko, Cluckpot, and Perya physical dice; all 11 checks passed on commit `6b76a4e`.
- [DONE] Updated local Perya and casino batch runners to include the physical dice test and expanded table coverage.
- [DONE] Updated Perya design documentation and branch session state — `docs/CASINO_PERYA.md`, `docs/PROJECT_STATE.md`, `docs/sessions/_ACTIVE.md`, this file.

## In progress
- [DONE] Godot validation — project import and 11 targeted casino/Perya headless checks passed in GitHub Actions using Godot 4.7.2.
- [PARTIAL] In-game presentation verification — confirm camera-facing layout, readability, the visual holder motion, and host/client presentation in the running casino. Physical dice landing is now covered by the headless Jolt physics test, but the scene still needs visual approval.

## Exact next step
User: pull the latest `optimization/performance-audit` branch in GitHub Desktop, then run `fowl-play/tests/run_perya_checks.bat` and `fowl-play/tests/run_casino_checks.bat` from the project checkout. Both local runners now include the physical dice regression; share the complete output if either fails. Then open the Perya table in the casino for the visual review.

## Waiting on the user
- Run the updated Perya/casino check scripts locally in Godot 4.7.2 and report results.
- Open the Perya table in the casino and assess the visual layout and dice mechanism; specifically confirm the retaining frame visibly clears the dice before the roll.
- No editor hierarchy task is outstanding; the scene is no longer waiting on manual assembly.

## Decisions made
| # | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 1 | Static table meshes, materials, collision and interaction pad structure live in `perya_table.tscn` | Editable, inspectable scene ownership; prevents runtime builder from deleting editor work | Rebuilding the static assembly procedurally at runtime |
| 2 | Runtime dice actors/faces, chips, roll button instance, tweens and result badges remain in `PeryaVisualBuilder` | These are live presentation/physics actors rather than fixed layout | Baking dynamic objects into static scene geometry |
| 3 | Preserve the established `Visuals/PeryaAssembly/ColorBoard` and `DiceCage` paths | Keeps controller and test contracts stable | Renaming gameplay-facing node paths |
| 4 | Keep the fixed diagonal ramp and hinged square release frame; only the frame moves | Matches the requested traditional gravity-release mechanism | Tilting the whole ramp, enclosed tower or long chute |

## Open questions
- Does the revised authored layout read clearly from the player's actual camera position? Confirm during playtest; do not guess.
- Does the existing physical dice tuning reliably settle all three dice in the tray under Jolt? Existing bounded retry/refund behavior remains unchanged; verify in-game.
- No concrete input failure has been identified. Do not treat input as broken unless the user reports a specific failure.

## Known bugs and gotchas
- Automated project import, casino integration, Perya scene, and physical dice checks passed in CI. Do not mistake headless success for visual or multiplayer playtest approval.
- The dice meshes and rigidbody nodes are still created at runtime by design; the static ramp, tray, holder and all their collision shapes are scene-authored.
- The shared `Interactable` nodes are children of each color tile; the corresponding `ColorZone_*` StaticBody3D is a sibling under the tile and uses collision layer 2.
- The ROLL TerminalButton prefab is instanced under `Visuals/PeryaAssembly/RollControl` by the visual controller.
- Do not reintroduce `queue_free()` over the Visuals root or a static assembly rebuild. Dynamic chip/result cleanup must remain scoped to its own runtime nodes.
- The scene was confirmed closed before its text was edited. Do not overwrite later editor changes without checking scene ownership again.

## Files touched
- `fowl-play/casino/tables/perya/perya_table.tscn` — authored static table, betting board, collision, ramp, tray, retaining frame, and roll anchor.
- `fowl-play/casino/tables/perya/perya_visual_builder.gd` — scene binding plus runtime-only dice/chip/result presentation.
- `fowl-play/tests/perya_table_scene_test.gd` — regression coverage for authored-scene persistence and expected node paths.
- `fowl-play/tests/perya_physics_test.gd` — deterministic physical dice release, tray contact, face-color, and transform-preservation test.
- `fowl-play/tests/cluckpot_table_test.gd` — cabinet readout regression coverage.
- `fowl-play/tests/run_perya_checks.bat` and `fowl-play/tests/run_casino_checks.bat` — local runners aligned with CI coverage.
- `docs/CASINO_PERYA.md` — current scene ownership and layout description.
- `docs/PROJECT_STATE.md` — durable branch status.
- `docs/sessions/_ACTIVE.md` — active session index.
- `docs/sessions/optimization-performance-audit.md` — this handoff.

## How to verify
- Run from `fowl-play/`: `.\tests/run_perya_checks.bat` — expect the Perya rules and table-scene checks to pass.
- Run from `fowl-play/`: `.\tests/run_casino_checks.bat` — expect existing wallet/BaseTable checks to pass.
- Playtest solo and host/client: select a wager on the shared keypad, place multiple bets on multiple colors, roll once, confirm the holder lifts while the ramp stays fixed, verify dice settle in the tray, verify winning badges/payouts appear once, and confirm the dice remain at their landed positions.
- If the scene fails to load, capture the first parser/resource error and the full stack trace before changing anything.

## Contracts to not break
- Host-authoritative wager validation, wallet reservation, round locking, settlement and refunds.
- Host-authoritative physical dice result; clients only preview and apply the host's final result.
- Shared FocusRay/Interactable and TerminalButton/keypad interaction contracts.
- Fixed ramp and moving square retaining frame; tray remains open at the ramp entry.
- Stable node paths used by `perya_table.gd` and the scene test.

## Resume prompt
> Read CLAUDE.md, docs/PROJECT_OVERVIEW.md, docs/PROJECT_STATE.md and docs/sessions/optimization-performance-audit.md. Verify the current branch and source. The Perya static assembly is now authored in perya_table.tscn and PeryaVisualBuilder binds it; runtime dice/chips/effects remain scripted. First inspect the user's Godot check output, fix any parser or runtime errors in small slices, and do not claim tests passed without evidence.

## Session log
### Session 2 — 2026-11-30 — GPT-6
- Migrated Perya's static assembly from destructive runtime generation into the closed scene file; retained dynamic dice, chip stacks, animations, and result presentation.
- Added scene regression assertions and updated Perya/project/session documentation.
- Committed implementation directly to the authorized branch. Godot tests and rendered verification remain pending.
