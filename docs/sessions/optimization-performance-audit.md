# Session memory: optimization/performance-audit

Branch: optimization/performance-audit
Goal: Replace the Perya table's procedural static presentation with an editor-authored hybrid scene while preserving its existing gameplay, interaction, physics, and multiplayer contracts.
Status: IN PROGRESS
Last updated: 2026-11-30 by GPT-6
Base docs: PROJECT_OVERVIEW.md, PROJECT_STATE.md

## Current state
- [VERIFIED IN SOURCE] Godot project is under `fowl-play/`; Perya scene is `fowl-play/casino/tables/perya/perya_table.tscn`.
- [VERIFIED IN SOURCE] `PeryaTable.tscn` currently attaches `perya_visual_builder.gd` to `Visuals`; the builder procedurally constructs static table geometry, betting pads, dice station, collisions, and decorative elements.
- [VERIFIED IN SOURCE] `perya_table.gd` owns betting, round lifecycle, dice roll orchestration, host settlement, result presentation, and multiplayer RPCs.
- [VERIFIED IN SOURCE] Shared betting keypad is instanced from `casino/terminals/components/betting_keypad.tscn`; shared world screen and betting terminal display are also instanced.
- [UNVERIFIED] User reports current table visual layout is cluttered, visually inconsistent, and difficult to play.
- [UNVERIFIED] Current input failure status is unknown; previous feedback template contained placeholder wording. Do not assume input is broken.
- [UNVERIFIED] No Godot runtime/headless checks have been executed in this environment.
- [DECIDED] Use a hybrid architecture: editor-authored scene nodes for static geometry, materials, collision, and layout; typed GDScript for dynamic chips, dice physics, animations, betting, payout, and networking.
- [DECIDED] Preserve existing game rules and interaction/network authority. Visual redesign must not change gameplay contracts.

## Done
- [DONE] Restored this branch's session memory file and active-session index after detecting they referenced a different branch.
- [DONE] Audited `CLAUDE.md`, `SESSION_MEMORY_RULES.md`, `PROJECT_OVERVIEW.md`, Perya scene, builder, controller, and scene test source.
- [DONE] Identified procedural static-scene construction as the migration target; controller/gameplay responsibilities remain in `perya_table.gd`.

## In progress
- [PARTIAL] Hybrid scene migration — exact next work is an editor-authored Perya assembly scene, with static mesh/collision nodes owned by the editor and dynamic behavior exposed through stable node paths.
- [PARTIAL] Visual redesign — target is premium dark walnut, restrained brass, deep green felt, spacious six-color betting board, integrated keypad, compact visible dice mechanism, readable result display.

## Exact next step
Claude: prepare and hand off EDITOR TASK 1 to author the static Perya tabletop assembly as editable scene nodes. Do not generate complex node trees or meshes through scripts. Work one editor task or a small related group at a time and wait for the user to confirm completion before proceeding.

## Waiting on the user
- EDITOR TASK 1: create the editor-authored static tabletop assembly scene and confirm when saved/closed.
- User has not clarified whether any input is currently broken; treat interaction as presumed working unless they report otherwise.

## Decisions made
| # | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 1 | Hybrid scene: editor-authored static geometry/collisions, GDScript for dynamic systems | Makes layout inspectable and editable while retaining runtime physics and multiplayer logic | Fully procedural static model; fully code-driven table |
| 2 | Preserve gameplay contracts and existing interaction components | User says base idea and game are complete; request is visual revision | Rewriting gameplay while redesigning appearance |
| 3 | Use dark walnut, green felt, restrained brass, clean color board, integrated keypad | Clear casino visual hierarchy and readability | Saturated yellow industrial-looking assembly |

## Open questions
- Is any interaction actually broken in the current build? User has not specified a concrete failure.
- Final exact tabletop dimensions and camera-facing orientation should be confirmed during editor preview rather than guessed.

## Known bugs and gotchas
- `PeryaTable.tscn` currently references `PeryaVisualBuilder` on `Visuals`; replacing it without preserving expected child paths will break controller bindings and tests.
- `perya_table_scene_test.gd` expects builder-specific paths such as `Visuals/PeryaAssembly/ColorBoard/Color_RED` and `Visuals/PeryaAssembly/DiceCage/Die_1`. Update tests only after the replacement scene's node paths are established.
- Do not move or rename gameplay-critical nodes without updating exported NodePaths and tests.
- The scene must not be edited while open in the user's Godot editor.
- No Godot executable is available in this assistant environment; never claim parser, import, scene, or runtime tests passed without actual output.

## Files touched
- `docs/sessions/optimization-performance-audit.md` — this branch's working memory.
- `docs/sessions/_ACTIVE.md` — active branch index.
- `docs/PROJECT_STATE.md` — durable current project status.
- Existing Perya files audited but not modified in this documentation-restoration slice.

## How to verify
- User: open `fowl-play/casino/tables/perya/perya_table.tscn` in Godot and complete editor task 1.
- User: run `fowl-play/tests/run_perya_checks.bat` and `fowl-play/tests/run_casino_checks.bat` after integration.
- Playtest: solo and host/client; place multiple color bets, confirm keypad selections, roll once, verify dice remain settled, winning pads/results appear once, and payouts remain correct.

## Contracts to not break
- Host-authoritative financial wager reservation, locking, payout, and refund.
- Host-authoritative physical dice result and settlement.
- Client intents validated by host; clients do not authoritatively resolve dice.
- Existing FocusRay/Interactable and shared TerminalButton/keypad interaction contracts.
- Shared wallet and BaseTable lifecycle.

## Resume prompt
> Read CLAUDE.md, docs/PROJECT_OVERVIEW.md, docs/PROJECT_STATE.md and docs/sessions/optimization-performance-audit.md. Verify against the current branch and source. Continue the Perya hybrid-scene migration without generating complex scene trees or meshes through scripts. Preserve gameplay contracts, provide exact EDITOR TASK cards, and wait for user confirmation between editor tasks.

## Session log
### Session 1 — 2026-11-30 — GPT-6
- Audited project rules and Perya source after user approved the hybrid-scene direction.
- Restored missing branch session documentation; no gameplay or scene files changed.
- Next: hand off editor task to create the static tabletop assembly in Godot.
