# Mecha Arena 5v5 – Progression & Upgrade Design

## Overview
This document describes the **gameplay progression system** for a top-down **5v5 mecha shooting deathmatch arena** with fixed obstacles and large reserve forces.

The core combat simulation already exists. This system adds **meaningful long-term progression** without breaking balance or turning the game into a stat-inflated RPG.

The player is positioned as a **Commander**, not an individual mech pilot.

---

## Design Goals
- Preserve autonomous AI-driven combat
- Make repeated matches feel different
- Reward tactical decisions, not grind
- Avoid linear stat inflation
- Fit large-scale, disposable unit warfare

---

## Core Progression Philosophy

> **You do not upgrade mechs.  
> You upgrade how war is fought.**

Progression is split into:
- **Permanent progression** (between matches)
- **Temporary progression** (within a match)

---

## Progression Pillars

### 1. Commander Progression (Permanent)

The player gains **Commander XP** across matches.

**XP Sources**
- Enemy units destroyed
- Match victory
- Enemy surrender
- Units surviving the match
- Tactical bonuses (flanking, kill streaks, etc.)

**Commander Level Unlocks**
- New upgrade categories
- Additional upgrade slots
- New mech classes
- Doctrines (global AI behavior modifiers)
- Higher stat caps (not raw stats)

**Example**
- Level 3: Unlock Mobility Tech
- Level 6: Unlock Sensor Specialization
- Level 10: Unlock Elite Units
- Level 15: Unlock Advanced Doctrines

Commander level never directly increases combat stats.

---

### 2. Mech Blueprint Tech Tree (Permanent)

Mechs are spawned from **blueprints**.  
Upgrades apply to all future units spawned from that blueprint.

#### Tech Categories

##### Sensors
- Increased detect range
- Faster target acquisition
- Shared enemy vision with nearby allies
- Partial detection through obstacles

##### Mobility
- Increased move speed
- Improved obstacle navigation
- Evasion bonuses while moving
- Cooldown-based dodge behavior

##### Weapons
- Engagement distance profiles
- Accuracy scaling by distance
- Suppression mechanics
- Burst vs sustained fire behavior

##### Defense
- Armor efficiency
- Damage-type resistance
- Temporary armor plating
- Armor regeneration out of combat

> Upgrades should favor **new behavior** over raw numbers.

---

### 3. Unit Experience (Per Match, Temporary)

Units gain **experience during a match only**.

**Effects**
- Small stat bonuses
- Smarter decision-making
- Reduced surrender chance
- Better positioning behavior

**Unit Ranks (Example)**
- Green
- Trained
- Veteran
- Elite

When a unit dies, its experience is lost.

This creates:
- Emergent elite units
- Risk vs reward decisions
- Emotional attachment without save-scumming

---

### 4. Resource Economy (Between Matches)

Matches reward resources used for progression.

**Resource Types**
- **Credits** – Unit deployment & reserve expansion
- **Salvage** – Defensive and armor tech
- **Tech Points** – Unlock new mechanics and behaviors

**Usage**
- Unlock tech tree nodes
- Increase reserve size
- Unlock new mech blueprints
- Enable elite unit deployment

---

## Attribute Progression Rules

Avoid linear scaling.

### Bad
- +100% health
- +50% armor

### Good
- Conditional bonuses
- Cooldowns
- Behavioral changes
- Tactical trade-offs

#### Attribute Examples

**Detect Range**
- Small percentage increases
- Conditional detection through cover
- Shared detection with squad members

**Min Desired Distance**
- Multiple engagement profiles:
  - Aggressive (close-range)
  - Standard
  - Sniper

**Evasion Chance**
- Directional evasion
- Evasion only while moving
- Cooldown-based dodge

**Armor**
- Damage-type resistance
- Temporary shields
- Regen only outside combat

---

## Match-to-Match Gameplay Loop

1. Select doctrine and loadout
2. Enter match
3. Units fight autonomously
4. Units gain temporary experience
5. Match ends via elimination or surrender
6. Earn:
   - Commander XP
   - Resources
7. Spend resources on upgrades
8. Unlock new mechanics
9. Next match plays differently

---

## Doctrines (Pre-Match Modifiers)

The player selects **one doctrine per match**.

**Examples**
- Aggressive Rush
- Defensive Formation
- Guerilla Hit & Run
- Elite Small Squad

Doctrines modify:
- AI behavior priorities
- Formation logic
- Retreat and surrender thresholds

---

## Morale & Surrender System

Victory is not only HP-based.

**Morale Drops When**
- Nearby allies die
- Outnumbered significantly
- Commander unit destroyed

**Morale Boosted By**
- Veteran units nearby
- Commander upgrades
- Tactical advantages

Low morale can trigger:
- Retreat behavior
- Full team surrender

---

## Implementation Order (Recommended)

### Phase 1 (Minimum Viable Progression)
- Commander XP & levels
- Blueprint tech tree
- Resource rewards

### Phase 2
- Per-match unit experience
- Doctrines

### Phase 3
- Advanced AI behavior unlocks
- Morale and surrender tuning

---

## Summary

- Units are disposable
- Progression is strategic, not grindy
- Behavior > raw stats
- Matches evolve as systems unlock

This system ensures that **every upgrade changes how battles unfold**, not just how long units survive.
