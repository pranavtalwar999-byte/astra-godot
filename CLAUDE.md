# Astra (Godot 4.8) — notes for Claude

Godot version of Astra. The browser build (pranavtalwar999-byte/astra, live at astra-black.vercel.app) stays up until this one is better. The project lives on Pranav's Mac at ~/Documents/AstraGodot; Claude drives the editor through the godot-mcp plugin (tomyud1/godot-mcp 0.6.1, autoload `MCPRuntime`).

## Layout
- `scenes/village_test.tscn` (main scene) + `scripts/village.gd`: test village. Houses are scaled 1.35 and get trimesh collision from every mesh except roof tiles, so Veer can walk in; 2 relics per house are placed by raycasting down onto the interior floor.
- `scripts/game.gd` (autoload `Game`): inventory + HUD (count, pickup prompt, toast). `scripts/collectible.gd`: Area3D pickup (E to collect), `item_id`/`item_name`/`model` exports.
- `scenes/player.tscn` + `scripts/player.gd`: Veer's third-person controller (WASD, Shift sprint, Space jump, mouse look, left click = 3-hit combo).
- `assets/characters/veer/veer.glb`: Veer with the repaired leg rig and 30 mocap clips (built by `tools/pack_veer.mjs`). Textures veer_a/n/r.jpg are applied in code.
- `assets/models/houses/kerala_tharavadu.glb`, `chola_house.glb`: uncompressed (Godot cannot import EXT_meshopt_compression / KHR_mesh_quantization).

## The valley (scripts/world/)
- `tools/bake_world.py` (numpy) bakes everything heavy into `assets/world/*.bin`: 513x513 heights + normals (1 m grid, x,z = index - 256), the coarse 16 m mountain ring out to 1.5 km, grass batches (ready MultiMesh buffers, 32 m chunks) and tree/palm/banana cells (128 m). GDScript only loads them; never compute noise per vertex in GDScript (it took >60 s). Re-run the bake after changing the land: `python3 tools/bake_world.py <project dir>`.
- The river path, water levels and village/gate boxes are duplicated in `bake_world.py`, `landscape.gd` and `shaders/terrain.gdshader`; change all three together.
- Layout: village flat at y=0 (box 34x46 + 28 m blend). The big river flows east->west at `big_z(x)` (~z -135, half width ~30 m, level about -7) below a bluff; the tributary (`river_x(z)`) runs north past the village and joins it at `conf_z`. The raja gopuram (`gate.gd`, user's model `assets/models/temple/dravidian_raja_gopuram.glb`, scale 1.25) stands at z=-80 on the bluff; the temple complex site is on the north bank around z=-201 (`FAR_Z`). `temple_site.gd` lays three spans of the user's `god_of_war_temple_bridge.glb` (scale 1.2, deck at y 0.3, basalt piers down to the river bed) from z=-87 to -174, and the user's `dravidian_temple_complex.glb` (scale 1.4, its gateway facing the bridge) on the north bank with a stepped temple tank under its little bridge. Veer can walk village -> gopuram tunnel -> bridge -> temple (checked).
- `landscape.gd`: terrain chunks (64 m, auto LODs via ImporterMesh.generate_lods), skirt, ring, HeightMapShape3D collision, invisible walls at +-250.
- `water.gd`: river ribbons (UV.y = metres downstream) with `shaders/water.gdshader` (depth tint, refraction, foam), river sounds that follow the nearest bit of river.
- `flora.gd`: grass (`grass.gdshader`, wind gusts + bends away from Veer), procedural broadleaf trees, palms and banana plants (`foliage_leaf/bark.gdshader`, shared `wind.gdshaderinc`), drifting leaves/pollen, wind sound. Wind is set per material each frame (no global shader uniforms).
- `sky.gd` + `shaders/sky.gdshader`: golden-hour sky with drifting FastNoiseLite clouds, low sun from the south-west. Volumetric fog is off (washed colours out, cost ~3 ms).
- `temple.gd`: the procedural Dravidian temple ported from the browser build; kept but not placed (the user is supplying their own temple models).
- New textures must be imported with mipmaps + VRAM compression (edit the .import: compress/mode=2, mipmaps/generate=true, normal_map=1 for *_n). Without mipmaps the terrain ran at half the frame rate.
- The script editor overwrites files that are open in a tab when you run the game: edit open scripts through the MCP `edit_script` / `write_file` tools, not by copying files over them.
- Shots: `ShotCam` (a spare Camera3D in the village) + `look_at_from_position` and `make_current` for screenshots; switch back with the player's Camera3D `make_current`.

## Rules
- Jumps: `_flatten_hips` strips the clips' own hip rise (physics lifts the body), and the clip is stretched to the real airtime. `_step_up` climbs ledges up to 0.42 m.
- The current `sprint`/`run_jump` mocap runs low and lunging; better upright run/jump clips from Mixamo are wanted.
- Run speed 5.6 m/s plays the `sprint` clip at speed / 4.58; the model is lifted 0.22 m (`hip_lift`) because the clips were grounded at the old ankle height. Replace with foot IK later.
- Godot keeps a failed import as `valid=false` and won't retry: give a fixed file a new name to force a re-import.
- After work, sync the Mac project to this repo and push.

## Terrain3D, the MCP cache, syncing (Dec 20)
- Terrain3D 1.1.0 (`addons/terrain_3d`, not in git: unzip `Terrain3D_v1.1.0-stable.zip` from its GitHub releases into `addons/`) draws the valley floor when installed (`Landscape.USE_TERRAIN3D`); `tools/bake_terrain3d.py` writes its control/colour maps to `assets/world/t3d/`. Collision stays our HeightMapShape3D. API names: `Terrain3DAssets.set_texture_asset`, material `auto_shader_enabled`. Removing the addon while the editor runs crashes the editor.
- `addons/godot_mcp/cache/` must keep its `.gdignore`: the MCP undo snapshots hold old copies of our scripts, and without it `class_name Landscape` resolved to a stale copy.
- The Mac's VM can't overwrite files Godot saved (Permission denied): copy elsewhere and `mv -f` over them. `device_commit_files` reads at most ~25 MB per staged file, so split big tars.
- Never unpack anything inside the project except where it belongs (a second `terrain.gdextension` registers the classes twice).
