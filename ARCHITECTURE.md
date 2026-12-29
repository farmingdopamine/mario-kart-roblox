# Mario Kart Roblox architecture

Single-player kart racing with deterministic steering, drifting, items, and AI rivals. Pure shared modules own gameplay; client modules own presentation and input.

## Modules

- `src/shared/Config.luau`: tuning constants.
- `src/shared/LevelData.luau`: tracks, checkpoints, items, and karts.
- `src/shared/Physics.luau`: racing movement and collision helpers.
- `src/shared/Simulation.luau`: deterministic race state machine.
- `src/client/Game.client.luau`: composition root.
- `src/client/WorldView.luau`: track, lighting, camera, effects.
- `src/client/EntityView.luau`: karts, rivals, items, effects.
- `src/client/HudView.luau`: speed, position, items, pause, results UI.
- `src/client/Input.luau`: keyboard, touch, gamepad.
- `src/client/Audio.luau`: music and sound cues.

Agents must only edit assigned files and run targeted checks where possible.
