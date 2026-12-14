# Pumba's Industrial Infrastructure v0.60
**Author:** Pumba2k25 · **Status:** Public beta · **Game:** Data Center Tycoon

Expand your data center without filling the entire floor with utility equipment. Purchase permanent capacity upgrades instead of receiving free capacity. Mainframes are unchanged.

## Requirements and installation
- Windows PC game with UE4SS v4.0.0 already installed and working.
- Close the game and back up your saves and any existing PumbaInfrastructure folder outside Mods.
- Download the repository ZIP or a release archive, extract it, and copy the included `Mods/PumbaInfrastructure` folder into your `ue4ss/Mods` directory.
- Typical Steam path: steamapps/common/DataCenter Tycoon/AITycoon/Binaries/Win64/ue4ss
- Verify Mods/PumbaInfrastructure/Scripts/main.lua and Mods/PumbaInfrastructure/enabled.txt exist. If your UE4SS configuration uses mods.txt, enable PumbaInfrastructure there as well.
- Start the game and load a test save. Distribution settings initialize automatically.

## Controls
- **F7:** aim at supported utility equipment, press once to preview and again within 15 seconds to purchase.
- **U:** native upgrades for junctions and compatible distributors.
- **F6 or F9:** infrastructure report in UE4SS.log. Reports also run every 60 seconds.

## Equipment tiers
Supported: mini/micro reactors, substations, large/standard transformers, cryo plants, cooling towers, water main.

| Tier | Capacity multiplier | Incremental cost (base purchase price) |
| --- | --- | --- |
| 1 | 1x | stock |
| 2 | 2x | 2x |
| 3 | 5x | 5x |
| 4 | 10x | 15x |
| 5 | 25x | 50x |
| 6 | 50x | 150x |
| 7 | 100x | 500x |

Water main uses a $5 million pricing base and facility-specific stock flow. Custom equipment resale adds 50% of upgrade spending to the native refund; water main excluded. Distribution uses native resale instead.

## Native distribution
Vanilla classes: 20, 50, 200, 400 kW. Added classes (capacity / incremental price):
| Capacity | Incremental price |
| --- | ---: |
| 800 kW | $250,000 |
| 2,000 kW | $1,000,000 |
| 4,000 kW | $5,000,000 |
| 10,000 kW | $15,000,000 |
| 20,000 kW | $50,000,000 |
| 40,000 kW | $150,000,000 |

Industrial distribution requires level 12. Maximum chain length is 11 in this tested release.

## Configuration
Edit `Mods/PumbaInfrastructure/Scripts/main.lua` with the game closed. The distribution table at the top contains capacities, costs, requiredLevel and maxChainStages. Keep six added entries and their order; existing saves depend on tier indices. Equipment multipliers and prices are separate local tables. Changing prices can change calculated resale for previous purchases. Keep defaults for existing saves and back up before experimenting.

## Compatibility and known limitations
Single-player developer testing passed 11 checks; multiplayer and other game versions are untested. Other mods modifying the same cable settings or keybinds may conflict. Only junction and 12-port distributor compatibility specifically confirmed. Equipment tier recovery uses custom names; do not rename upgraded equipment. Name-based tier spoofing has not been hardened. The custom HUD resale estimate may differ from native refunds in unusual circumstances. Do not remove the mod and continue an upgraded save without a backup: expanded native class indices may be unsupported without the mod. Restore a pre-mod save for safe removal. No UE4SS binaries or game assets included.

## Troubleshooting
Check UE4SS.log for [PumbaIndustrial], [PumbaLiveHUD] and distribution initialization messages. Report game version, UE4SS version, reproduction steps and relevant logs; remove personal information before sharing.
