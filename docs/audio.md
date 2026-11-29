# IRON FRONT audio cue pack

The game has eight original mono feedback cues and two original stereo battlefield beds under `res://assets/audio/`. Every cue was synthesized from oscillators, envelopes, and seeded noise. The pack uses no external recordings, samples, or music. Provenance is listed in [the asset manifest](../assets/manifest.csv). The Ogg Vorbis files use 32 kHz audio and total about 0.36 MB.

## Playback cues

| Cue file | Trigger | Suggested route |
|---|---|---|
| `ui_confirm.ogg` | Accepted menu action or settings change | Interface |
| `ui_cancel.ogg` | Explicit cancel or escape | Interface |
| `ui_alert.ogg` | New high-priority warning | Interface |
| `flux_delivered.ogg` | Local harvester deposits Flux | Effects |
| `construction_complete.ogg` | Local building completes | Effects |
| `unit_ready.ogg` | Local production queue releases a unit | Effects |
| `combat_pulse.ogg` | Visible ranged discharge | Effects, positioned at source |
| `combat_impact.ogg` | Visible hit or environmental impact | Effects, positioned at impact |
| `dustline_ambience.ogg` | Active Dustline Basin match | Ambience |
| `frozen_relay_ambience.ogg` | Active Frozen Relay match | Ambience |

Interface and economy cues use different rhythms and pitches so common actions are recognizable. The Dustline bed uses a low industrial hum under wind. Frozen Relay has brighter air and a higher oscillating relay tone. Both beds loop from the start in their Godot import metadata. The oscillators, modulation, and filtered noise are continuous through the seam.

Task #11 owns playback and audio unlock. Start playback after a deliberate click or keypress, and keep separate controls for interface, effects, and ambience. The cue masters peak at −10 to −13 dBFS before encoding, with the beds at −17 dBFS. Keep ambience below effects and limit simultaneous combat voices during large engagements. Pair warnings and game events with their existing visual feedback. Play friendly completion cues for the local player and avoid playing world-space cues from unrevealed enemies because audio can reveal fogged positions.

## Regenerate and verify

From the repository root, use Python 3.10 or newer, FFmpeg with `libvorbis`, and the [pinned Godot editor and Web template](toolchain.md).

```sh
python3 art_source/audio/build_audio.py
godot --headless --path . --import
godot --headless --path . --script art_source/audio/verify_audio.gd
bash web/ci/check-web.sh
```

The validator prints `IRON_FRONT_AUDIO_READY one_shots=8 ambience=2` after checking the imported stream types, durations, and loop metadata. Keep the committed `.ogg.import` files to preserve the loop settings on clean imports. The standard Web gate verifies the exported foundation. When wiring the cues, verify actual audibility and volume controls in the exported game after the first input gesture.
