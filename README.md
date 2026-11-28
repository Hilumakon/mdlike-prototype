# Emberdeep Delve — tiny prototype

An original fantasy medieval Mystery Dungeon-like roguelike in Godot 4.7.2.
Not Pokémon, not Nintendo IP, not based on any existing campaign. Original
setting, characters and names only.

## What it is

- One procedurally generated dungeon floor at a time (48x32 tile grid, rooms
  connected by corridors, stairs down). Descending the stairs generates a
  new, harder floor.
- Turn-based, tile-based movement. The hero moves one tile per turn; after
  every hero action the companion acts, then each enemy acts.
- Bump-to-attack combat. Two enemy types: Cave Rat (weak) and Dungeon Guard
  (tough). Simple HP and damage, with a one-line message log.
- Party: Aldric the hero plus Mira, a companion fighter who follows and
  attacks adjacent enemies. HP carries across floors, with a small heal on
  descending. A fallen companion recovers at camp.
- Minimal hub: a title screen, and a between-floor camp interstitial showing
  party HP with a Descend button. Game over screen with restart.
- Portrait viewport (720x1280) built for a phone browser: on-screen D-pad
  (Up/Down/Left/Right) plus a Wait button, and keyboard support (WASD /
  arrows, Space to wait). Camera follows the hero.
- Placeholder visuals only: coloured tiles and letter characters
  (`@` hero, `&` companion, `r` rat, `G` guard, `>` stairs). No art, no
  audio, no save system.

## Structure

- `project.godot` — project settings (portrait 720x1280, GL Compatibility
  renderer so the web export works).
- `main.tscn` / `main.gd` — everything: dungeon generation, turns, combat,
  party AI, drawing, HUD, screens, input.
- `entity.gd` — plain data class for hero / companion / enemies.
- `smoke_test.gd` — headless automated test (fixed seed, 50 random moves,
  combat / stairs / descend / game-over checks).
- `export_presets.cfg` — Web preset with thread support OFF, so the build
  runs on plain static hosting with no special headers.

## Run it

In the Godot editor: open the project and press Play. Or from a terminal:

```
<godot-binary> --path . 
```

Headless check (loads the title screen for 120 frames):

```
<godot-binary> --headless --path . --quit-after 120
```

Smoke test:

```
<godot-binary> --headless --path . -s res://smoke_test.gd
```

## Export for web

```
<godot-binary> --headless --path . --export-release "Web" web-export/index.html
```

Requires the 4.7.2 export templates installed. Serve `web-export/` over
plain static hosting; no COOP/COEP headers needed (threads off).

## Deliberately left out

Art, audio, save/load, items, skills, multiple dungeon themes, a full hub
town, animations, and any mobile app packaging (no iOS build — the web
export in a browser is the way to play it on a phone).
