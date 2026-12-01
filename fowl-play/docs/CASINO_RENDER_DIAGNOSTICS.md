# Casino Render Diagnostics

A debug-only overlay is available to help identify view-dependent rendering bottlenecks.

- Run the game in a debug build.
- Press **F8** to show or hide the overlay.
- Compare the counters while looking at the sky/empty wall and while facing the casino tables.
- Record FPS, visible objects, primitives, draw calls, and video/texture/buffer memory for each view.

The overlay only reads Godot's Performance monitors. It does not change render settings, table scenes, lighting, materials, or collision.
