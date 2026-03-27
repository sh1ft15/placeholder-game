# Placeholder Game

Top-down 3D mecha arena prototype built in Godot 4.5.

This project focuses on autonomous 5v5 combat, reserve-based reinforcements, and progression systems (blueprints, upgrades, and commander-style match flow).

## Current Features

- Autonomous AI characters for both teams.
- 5 active units per team with reserve reinforcements.
- Deploy-pod spawn flow for incoming units.
- Detection and visibility mechanics (outline when detected).
- Blueprint-based stat profiles loaded from `resources/blueprints` and `doc/blueprint_kd*.json`.
- Upgrade effect loading from `doc/upgrades.json`.
- Match setup/autoload systems via `MatchSetup` and `PlayerWallet`.

## Tech Stack

- Engine: Godot 4.5 (`GL Compatibility` renderer)
- Language: GDScript

## Getting Started

1. Install Godot 4.5.
2. Open this folder as a project in Godot.
3. Run the project (`F5`) from the editor.

Main scene is configured in `project.godot`.

## Controls

- `W` move forward
- `A` move left
- `S` move backward
- `D` move right

## Project Structure

- `scenes/` gameplay scenes (main, character, bullets, UI, deploy pod)
- `scripts/` gameplay logic (AI, spawning, upgrades, menu/setup)
- `resources/` runtime data assets (blueprints)
- `doc/` design and progression docs
- `models/`, `sprites/`, `shaders/` visual assets

## Design Notes

Progression direction and balancing philosophy are documented in:

- `doc/overview.md`
- `doc/char.md`

## Status

Active prototype / placeholder implementation.

## License

No project license file is currently included.