# Active session files

- **Tutorial screenshots:** `docs/tutorial-screenshots` → [session](docs-tutorial-screenshots.md). Adds in-game captures and short captions to the existing tutorial document.

- **Tutorial addition:** `features/in-game-tutorial` → [session](features-in-game-tutorial.md). Optional local walkthrough with four saved scenes and 20 editable lesson nodes; final verification and publication status are recorded in the session. Existing Perya work below is unchanged.

- **Active feature:** Perya hybrid visual redesign → [session](optimization-performance-audit.md). Branch `optimization/performance-audit`. Gameplay foundation is implemented. Static table geometry, collision, betting pads, ramp, tray, and retaining frame are now authored in `perya_table.tscn`; the visual controller binds the scene and retains dynamic dice/chip/effect presentation. Next: run Perya and casino checks, then visually verify solo and host/client behavior. Godot runtime verification is pending.
- **Archived feature:** Combat, Procedural Movement & Multiplayer Lifecycle → [session](features-combat-and-procedural-movement.md).
- **Archived feature:** Player Identity & World Kit → [session](features-player-identity-and-world-kit.md).
- Prior reference sessions for interaction, procedural character animation, carry/drop/throw, player rig/physics, multiplayer, and debug console remain available in their respective files.
