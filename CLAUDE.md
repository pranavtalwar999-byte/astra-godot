# Astra (Godot 4.8) — notes for Claude

Godot version of Astra. The browser build (pranavtalwar999-byte/astra, live at astra-black.vercel.app) stays up until this one is better. The project lives on Pranav's Mac at ~/Documents/AstraGodot; Claude drives the editor through the godot-mcp plugin (tomyud1/godot-mcp 0.6.1, autoload `MCPRuntime`).

## Layout
- `scenes/village_test.tscn` (main scene) + `scripts/village.gd`: test village. Houses are scaled 1.35 and get trimesh collision from every mesh except roof tiles, so Veer can walk in; 2 relics per house are placed by raycasting down onto the interior floor.
- `scripts/game.gd` (autoload `Game`): inventory + HUD (count, pickup prompt, toast). `scripts/collectible.gd`: Area3D pickup (E to collect), `item_id`/`item_name`/`model` exports.
- `scenes/player.tscn` + `scripts/player.gd`: Veer's third-person controller (WASD, Shift sprint, Space jump, mouse look, left click = 3-hit combo).
- `assets/characters/veer/veer.glb`: Veer with the repaired leg rig and 30 mocap clips (built by `tools/pack_veer.mjs`). Textures veer_a/n/r.jpg are applied in code.
- `assets/models/houses/kerala_tharavadu.glb`, `chola_house.glb`: uncompressed (Godot cannot import EXT_meshopt_compression / KHR_mesh_quantization).

## Rules
- Jumps: `_flatten_hips` strips the clips' own hip rise (physics lifts the body), and the clip is stretched to the real airtime. `_step_up` climbs ledges up to 0.42 m.
- The current `sprint`/`run_jump` mocap runs low and lunging; better upright run/jump clips from Mixamo are wanted.
- Run speed 5.6 m/s plays the `sprint` clip at speed / 4.58; the model is lifted 0.22 m (`hip_lift`) because the clips were grounded at the old ankle height. Replace with foot IK later.
- Godot keeps a failed import as `valid=false` and won't retry: give a fixed file a new name to force a re-import.
- After work, sync the Mac project to this repo and push.
