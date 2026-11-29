# IRON FRONT faction and frontier art

The kit contains 42 original glTF exports. Meridian uses chamfered armor, swept roof fins and teal running lights. Forge uses heavier rectangular bodies, ribbed armor and amber markings. Foot silhouettes, vehicle profiles and roof equipment distinguish gameplay roles from an overhead camera.

| Contents | Exports | Triangles per export |
| --- | ---: | ---: |
| Infantry, both factions | 6 | 952–1,108 |
| Vehicles, both factions | 8 | 1,148–1,436 |
| Buildings, both factions | 18 | 1,206–1,492 |
| Terrain and props | 5 | 78–448 |
| Indicators and effects | 5 | 48–552 |

The GLBs total 2,758,048 bytes. Each group uses a compact shared PBR palette with no texture downloads. The generator consolidates geometry by transform pivot while keeping wheel, leg, turret and roof equipment controls separate. Armored pieces use geometric surface detail so their silhouettes stay crisp without texture atlases.

## Generate or edit

From the repository root, run Blender 4.3.2.

```sh
blender -b --factory-startup --python-exit-code 1 \
  --python art_source/blender/faction_kits/build_kits.py
```

The generator writes the three editable `*_kit.blend` files, GLBs under `assets/models` and `assets/effects`, and the corresponding asset manifest entries. Change the procedural generator to regenerate repeatably. Each editable file contains one collection per export. The collections are arranged in a grid for inspection. Their NLA tracks are muted in the review layout so all assets display in their rest pose. When exporting individual edits, move the collection root to the origin, enable its desired NLA tracks, and export the selected root and descendants using glTF's NLA Tracks animation mode.

## Integrate in Godot

Load the GLBs as `PackedScene` visuals under gameplay entities. Unit and building pivots are at ground level, one Blender meter equals one Godot world unit, and local `-Z` is forward after export. Moving nodes carry stable asset-prefixed names, with suffixes such as `_Turret`, `_Collector` and `_LeftFrontWheel`. Animation affects local visual pivots. Gameplay owns actor transforms and decides when to play clips.

- Infantry use `idle`, `move`, `fire` and `death`. The non-combat engineer has `work` in place of `fire`.
- Combat vehicles use `movement`, `turret_rotation`, `fire` and `destruction`. Harvesters use `movement`, `harvest` and `destruction`.
- Buildings use `construction`, `idle`, `damage` and `destruction`.
- Transient effects use `burst` or `drift`. The selection indicator is static.

## Verify imports

After regeneration, use the pinned Godot 4.7.2 engine to import and check the complete asset set.

```sh
godot --headless --path . --import
godot --headless --path . --script art_source/blender/faction_kits/verify_godot.gd
```

The verifier checks mesh instances, origin and meter-scale bounds, turret and wheel pivots, provenance, and sampled motion in 130 clips.
