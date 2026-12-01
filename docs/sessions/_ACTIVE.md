# Active session files

- **Current checkout:** Wheel of Fortune + casino capsule vault + six-table daily spawning/rotation → [session](feature-wheel-of-fortune-table.md). Branch `feature/wheel-of-fortune-table`. Six-game catalog and deterministic daily table facing are implemented; Godot/runtime verification is pending.

- **Active feature:** Perya hybrid visual redesign → [session](optimization-performance-audit.md). Branch `optimization/performance-audit`. Gameplay foundation is implemented. Static table geometry, collision, betting pads, ramp, tray, and retaining frame are now authored in `perya_table.tscn`; the visual controller binds the scene and retains dynamic dice/chip/effect presentation. Next: run Perya and casino checks, then visually verify solo and host/client behavior. Godot runtime verification is pending.
- **Archived feature:** Combat, Procedural Movement & Multiplayer Lifecycle → [session](features-combat-and-procedural-movement.md).
- **Archived feature:** Player Identity & World Kit → [session](features-player-identity-and-world-kit.md).
- Prior reference sessions for interaction, procedural character animation, carry/drop/throw, player rig/physics, multiplayer, and debug console remain available in their respective files.
