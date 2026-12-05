# Foxhold

A 2D tower defense strategy game built with Godot 4.5.

## Genre

Tower defense with real-time strategy and resource management elements.

## Overview

Protect your central Heart structure from waves of invading orcs. Build houses to spawn foxling defenders, construct walls for protection, and manage your gold economy to survive increasingly difficult waves.

## Core Mechanics

### The Heart

The Heart is the central structure you must protect. If it falls, the game is over. You can heal the Heart by spending gold.

### Buildings

**Houses** – Spawn points for your foxling units. Each house can hold up to 5 foxlings and can be upgraded to increase capacity.

**Walls** – Defensive barriers that block enemy movement. Enemies must destroy walls before reaching the Heart. Walls can be repaired or destroyed (for a partial refund based on remaining health).

**Towers** – (Planned) Ranged defensive structures.

### Foxlings

Units spawned from houses that defend your base:

- **Knight Foxlings** – Combat units that patrol and engage enemies
- **Collector Foxlings** – Gather gold dropped by defeated enemies and return it to the Heart

### Enemies

Orcs spawn in waves and march toward the Heart, attacking walls and the Heart on the way. Goblins and Orcs come first, Wolf Riders in pairs; later the Goblin Thief steals gold at the Heart (and drops it again when killed), the Orc Warrior blocks every 3rd click and the Axe Thrower throws axes from range. From wave 8 one elite per wave is possible: the Berserker enrages below half health, the Warg Rider is fast, the Veteran lands a heavy blow every 3rd attack. Every 10th wave brings the War Chief, whose war cry speeds up and strengthens the orcs around him. Defeating enemies drops gold coins.

### Economy

Gold is the single resource. Earn it by collecting coins from defeated enemies. Spend it on:

- Building structures (Houses, Walls, Towers)
- Recruiting foxlings
- Upgrading buildings
- Healing the Heart
- Repairing walls

### Wave-Based Cost Inflation

Costs increase with each wave (15% per wave by default). This incentivizes early investment over hoarding resources.

**Base Costs:**
| Item | Cost |
|------|------|
| House | 50 |
| Wall | 75 |
| Tower | 100 |
| Heal | 30 |
| Knight Foxling | 120 |
| Collector Foxling | 90 |
| House Upgrade | 80 |
| Wall Upgrade | 60 |
| Wall Repair | 40 |

### Refund System

Destroying a wall refunds gold based on the original cost paid and current health percentage. This prevents exploitation while rewarding careful resource management.

## Controls

- **A/D or Arrow Keys** – Cycle focus between structures
- **Left Click** – Select structures, click enemies to damage them, drag coins
- **Right Click** – Cancel building placement

## Technical Details

- **Engine:** Godot 4.5
- **Resolution:** 640×360 (pixel art viewport)
- **Rendering:** Forward Plus

### Physics Layers

1. Floor
2. Heart
3. Enemy
4. Item (coins)
5. House
6. Wall
7. Foxling

## Project Structure

```
foxhold/
├── assets/          # Sprites and visual assets
├── scenes/          # .tscn scene files
├── scripts/         # GDScript files
└── shaders/         # Visual effect shaders
```

## Development Status

Work in progress. Core gameplay loop is functional with building placement, foxling AI, enemy pathfinding, and economic mechanics implemented.

## Adding a New Enemy

Every enemy is data: an `EnemyStats` resource (`scripts/enemies/enemy_stats.gd`) plus a `SpriteFrames`. No new script is needed.

1. **Art**: the enemy art comes from the purchased MiniFolks orc pack by LYASeeK (`.aseprite` files on the Sweetie 16 palette in the gitignored `art/orcs/`, 32×32 cells). Pack files may not be redistributed, so everything exported lands in the gitignored `assets/enemies/<id>/`. Never commit it. (`tools/aseprite/index_all_orcs.sh` can map RGB sources to the Sweetie 16 palette.)
2. **Export** the sheet + JSON: add the file to `tools/export_enemies.sh` and run it (needs the Aseprite CLI). The `.aseprite` sources are never changed.
3. **SpriteFrames + icon**: add the id to `ENEMIES` in `scripts/editor/build_enemy_frames.gd` (tag overrides if a tag needs another animation name, e.g. the Axe Thrower's `attack2` → `throw`) and run
   `godot --headless --path . -s res://scripts/editor/build_enemy_frames.gd`
   (open the editor once before, so the new PNG is imported). The cell size is read from the JSON. It writes `<id>_frames.tres` (animations `idle`, `walk`, `jump`, `attack`, `attack2`, `throw`, `block`, `rage`, `warcry`, `hurt` (not played: hits only flash), `death`, as far as the sheet has them) and `<id>_icon.tres`.
4. **Stats**: create `Resources/enemies/<id>.tres` (New Resource → EnemyStats, or copy an existing one). Set `scene` to `scenes/enemies/ground_enemy.tscn` or `ranged_enemy.tscn` (with `ranged_range`, `ranged_range_spread`, `ranged_animation`, `muzzle_offset` and `projectile_scene`, e.g. `axe_projectile.tscn`), the frames, the icon, the values, `attack_hit_frame` / `attack2_hit_frame` (frame that deals the damage) and the body box (`body_size`: the enemy's origin is its feet, the box stands on it; check with Debug → Visible Collision Shapes). `sprite_offset.y` puts the lowest foot row on the ground: for a 32 px cell with feet in row 30 it is -15. Abilities are fields too: `block_every_n_clicks`, `heavy_attack_every`, `heart_attack_animation` + `steal_gold_per_hit` (thief), `rage_*`, `warcry_*`.
5. **Spawn**: add the resource to `enemy_pool` (or `boss_pool` for bosses) of `scenes/enemy_spawner.tscn`. The wave preview groups enemies by tier (simple = BASIC, strong = MEDIUM, elite, boss); its icons are cut from idle frames by the build script into `assets/ui/tier_icons/`. `min_wave`, `spawn_weight` and `group_size` control when and how often it comes.

Debug mode: `E` spawns the next enemy type on the left, `Shift+E` on the right.
