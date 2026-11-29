# Frozen Relay

Frozen Relay is a 160 × 160 battlefield built around the remnant of an industrial relay. Three continuous east–west roads provide 10-, 14-, and 10-cell approaches. Each side has two expansion pads on the outer approaches, one nearby starting Flux field, and access to two contested fields on the central road. The starts, ruins, pads, and Flux quantities are paired by 180-degree rotation.

## Match integration

Instantiate `res://scenes/maps/frozen_relay/frozen_relay.tscn` for the terrain. Read `data/maps/frozen_relay/layout.gd` for the camera, home footprints, starters, deposits, and minimap metadata. Coordinates are integer X/Z cell centers. `opposite()` rotates a cell, while `opposing_footprint()` rotates a rectangle including its full area.

Pass `blocked_cells()` to ground navigation and use `placement_blocked_cells()` for static construction exclusions. Both exclude ruins. The construction mask also reserves roads and a 3 × 3 apron at each deposit. The terrain expects match setup to supply the camera, lighting, and live objects. Task #7 connects the map to skirmish and AI.

## Verification

From the repository root with Godot 4.7.2:

```sh
godot --headless --path . --import
godot --headless --path . --script tests/maps/frozen_relay/check_layout.gd
godot --audio-driver Dummy --path . --script tests/maps/frozen_relay/render_preview.gd -- /tmp/frozen-relay.png
```

The layout check uses the match pathfinder to verify every row of each approach, detours around every ruin, reachable pads, and mirrored routes. It reports 22,148 connected ground cells, seven moves to early Flux from either harvester, and 52 moves to the matched contested Flux. The final command uses a graphical Godot session to capture a 1280 × 720 Compatibility-renderer preview of the map.
