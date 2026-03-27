# Character AI Context Reference

This file tracks the current agreed behavior for `scripts/char.gd` and related team config in `scripts/main.gd`.

## Core Behavior

- Character searches nearest enemy within `_detect_range`.
- If no target is found, character wanders using random nav points.
- Character only fires when:
  - target is in clear line of sight (`has_clear_shot`), and
  - aim is locked (`is_aim_locked_on_target`).
- Post-shot rotation lock uses `_shoot_lock_left` (hardcoded to `0.2` on each shot).
- Laser visibility in `scripts/muzzle.gd` is gated by LOS + aim lock.

## Evasion Module (Current)

- Hit reaction may trigger evasion by chance (`_evasion_chance`).
- During evasion, character moves away from incoming hit source with angle offset.
- Evasion controls:
  - `_evasion_time`
  - `_evasion_strength`
  - `_evasion_angle_deg`
  - `_evasion_chance`
- Evasion does not retrigger aggressively while active (`_evasion_left > 0.15` guard).

## Team Build Configuration

Defined in `scripts/main.gd` as `_team_builds` and applied in `spawn_char()` via:

- `new_char.apply_team_build(...)`
- `new_char.reset_stats()`

Per-team keys:

- `detect_range`
- `shoot_range`
- `evasion_chance`
- `move_speed`
- `health`
- `armor`

## Notes

- Old per-team `_team_evasion_strength` flow is removed.
- Health/armor reset now uses `_max_health` / `_max_armor` through `reset_stats()`.
