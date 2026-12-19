# Astra (Godot 4.8)

The Godot version of Astra. The browser version stays live at https://astra-black.vercel.app until this one is better.

- Engine: Godot 4.8, Forward+, Jolt physics.
- `addons/godot_mcp` is tomyud1/godot-mcp 0.6.1 (MIT): lets Claude drive the editor.
- `assets/` will hold Veer's rig, mocap clips, the houses, props, textures, music and voices from the browser build.

## Tools
- `tools/fix_legs.mjs` repairs Veer's Mixamo leg rig (crossed shin weights, high ankles, missing left toe).
- `tools/pack_veer.mjs` packs the repaired rig and the 30 mocap clips (from the browser repo's `anim/mx/`) into `assets/characters/veer/veer.glb`.
Both run with Node and three.js (see the browser repo pranavtalwar999-byte/astra).
