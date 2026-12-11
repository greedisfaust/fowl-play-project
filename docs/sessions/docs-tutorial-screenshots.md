# Session memory: docs/tutorial-screenshots

Branch: `docs/tutorial-screenshots`
Goal: Add actual tutorial screenshots to the existing documentation and push the update.
Status: READY FOR REVIEW
Last updated: 2026-12-11
Base: `main` at `1d76f0a` (tutorial PR #15 merged)

## Current state

- `fowl-play/docs/IN_GAME_TUTORIAL.md` has a Screenshots section with the invitation, movement practice, and Perya card.
- The images live in `docs/images/tutorial/`, outside the Godot resource directory.
- Existing document structure and wording are retained. No game scripts, scenes, settings, or assets are changed.

## Verification

- VERIFIED: captures come from the running project in Godot 4.7.2 at 1280×720 using X11 and Compatibility rendering.
- The capture fixture used normal tutorial navigation and positioned the player for readable views. It lives outside the repository and disabled saved tutorial preferences.
- Compatibility rendering was used because this environment has no Vulkan device. It does not show the project's Forward+ fog; lighting can differ from the default renderer.
- Full rendered keyboard/mouse and human host/client playtests remain unverified. Screenshots do not complete that checklist.

## Exact next action

Review and merge the documentation pull request from `docs/tutorial-screenshots`. The user authorized this documentation commit and push; merging remains a separate action.

## Files

- `fowl-play/docs/IN_GAME_TUTORIAL.md` — screenshots and captions.
- `docs/images/tutorial/` — three unedited PNG captures.
- `docs/sessions/_ACTIVE.md` and this file — documentation branch record.

## Session log

### 2026-12-11

- Read the existing docs, captured the actual tutorial, and added a small Screenshots section using relative Markdown image links.
