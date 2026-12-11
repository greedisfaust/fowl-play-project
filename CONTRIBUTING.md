# Contributing to Fowl Play

These rules apply to human contributors and coding AIs. The project owner has final authority over design decisions and repository history.

## Before changing anything

1. Read `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, `docs/PROJECT_STATE.md`, `docs/sessions/_ACTIVE.md`, and the active branch session file.
2. Verify the actual checked-out branch and inspect the working tree before edits. Do not assume the branch from chat history.
3. Confirm that the branch is the intended working branch. Current project handoff is on `feature/day-end-performance-report-v2`; do not switch to or borrow from `main` without explicit permission.
4. Read the relevant current code and scene before proposing a change. Search for existing systems before creating a parallel one.

## Scope and ownership

- Make only the requested change. Do not refactor unrelated minigames or world scenes.
- The owner authors complex scene hierarchies, meshes, skeletons, physical bones and collision layouts in the Godot editor. Do not generate these through scripts or replace editor-authored scenes without explicit approval.
- Do not use Blender unless the owner approves it.
- Preserve existing scene node paths, MultiplayerSpawner paths, RPC contracts, resource UIDs and stable player node paths unless the owner explicitly approves a change.
- Prefer reusable node/scene components over generated mesh-builder scripts for physical props.
- Do not invent gameplay rules, payout tables, UI behavior or art details. Mark unknowns and ask the owner.

## GDScript and architecture

- Godot 4.7, typed GDScript, Jolt Physics, Forward+ and ENet.
- Use explicit types for variables, parameters, return values and important intermediates.
- Networked gameplay outcomes, wallet mutations, run/day progression, ragdoll and carry state must follow existing host-authoritative contracts.
- Clients send requests/intents; host validates sender, ownership, state, reach, cooldown and funds before authoritative mutation.
- Keep Network as the sole ENet session owner; CasinoWallet as the sole wallet mutation owner; RunManager as outer-loop phase owner; CasinoDayManager as timer/quota/result owner; MainController as persistent world/player owner.
- Use InputMap actions rather than raw keycodes for gameplay input.
- Use DebugHub for logs, watches and commands; do not add noisy per-frame logging or game-code `print()`.
- Keep weak-laptop constraints in mind: four players, target budget of 70 awake rigid bodies, and no claim of measured performance without profiling.

## Testing and evidence

Use the narrowest relevant tests first, then broader suites. Existing test scripts are under `fowl-play/tests/`; use the runner that actually covers the changed system.

Useful runners:
- `run_checks.ps1` — broad player, interaction, camera, identity and foundation stages.
- `run_game_loop_checks.bat` — wallet, BaseTable, Chicken Cross, day/run progression, table spawner and elevator checks.
- `run_casino_checks.bat` — casino framework and game checks (inspect the runner for its exact current contents).
- Dedicated runners exist for CasinoDayManager, CasinoManager, table spawner, Chicken Cross, Egg Plinko, Cluckpot, Eggsweeper, Perya, Wheel of Fortune, Day End Report, elevator and lobby host/join.
- `run_multiplayer_local_checks.bat` is a manual multi-process ENet launcher/check workflow.

Do not claim a runner passed unless its output/exit code was observed. Static source inspection is not a runtime test. Headless tests do not prove rendered visuals, real input, physical feel or full multiplayer behavior. Report evidence as one of:
- **CODE-TRACED** — source path followed, no execution.
- **AUTOMATED PASS** — named test executed and passed.
- **OWNER-VERIFIED** — owner reports the in-game scenario passed.
- **UNVERIFIED** — not executed or not visually checked.

## Documentation

For each completed feature:
- Update the relevant technical document under `fowl-play/docs/` or `docs/`.
- Update `docs/PROJECT_STATE.md` for durable status changes.
- Update the active session file and `docs/sessions/_ACTIVE.md`.
- Keep historical session logs historical; do not present old branch state as current.
- Update the AI handoff when gameplay rules, actual catalog, scene flow, input, endings or GDD-relevant facts change.
- Label implemented behavior, design intent, known limitations and unverified details separately.

## Git and delivery

- Use a feature branch and inspect the final diff before delivery.
- Never force-push, reset, delete branches, or overwrite user work without explicit permission.
- Use commit prefixes: `feat:`, `fix:`, `docs:`, `test:`.
- Prefer GitHub Desktop for the owner's pull workflow. Do not ask the owner to apply PowerShell patches.
- Report exact files changed, verification performed, verification not performed, and the suggested next step.
