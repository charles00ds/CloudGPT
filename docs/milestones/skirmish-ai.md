# Skirmish maps and opponents

From the command console, select a faction, Dustline Basin or Frozen Relay, and an opponent difficulty. Enter a seed to reproduce the AI's follow-up scouting sector order, or leave it blank for a new seed. Rematches retain the setup.

| Difficulty | Decision interval | First advance | Advance group limit |
| --- | ---: | ---: | ---: |
| Easy | 2 seconds | 35 seconds | 3 |
| Normal | 1 second | 22 seconds | 6 |
| Hard | 0.5 seconds | 16 seconds | 10 |

All opponents spend the same credits, harvest discovered Flux, build on visible valid cells, and engage visible targets. Elevated difficulties prioritize useful vehicles and Tech upgrades, balance refinery expansion, and adjust unit choices to visible pressure. Hard leads reconnaissance with high-sight units. The opponent reevaluates a harvester after loss of movement and can rebuild a refinery, factory, and its harvesters through the standard economy.

## Verification

From the repository root:

```sh
godot --headless --path . --import
godot --headless --path . --script tests/maps/integration/check_battlefields.gd
godot --headless --path . --script tests/ai/utility_opponent.gd
```

In a running Web export, use Playwright to verify the six map and difficulty combinations through the command console, including a preset seed and a live harvest order:

```sh
python tests/maps/integration/browser_skirmish.py https://127.0.0.1:8060/ --self-signed
```
