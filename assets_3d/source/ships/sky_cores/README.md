# Sky Core and lift upgrades

The Atlas Sky Core in *Worlds Adrift* was a cylindrical ship-mounted antigravity device. It provided a baseline 1,000 kg of lift. The original game had one upgradeable core per ship and documented eight extensions. The four modeled here represent the early progression. Metal choices could increase lift beyond the listed base values.

The Korean game reference captions an installed assembly with the Enhancer to the left, the Generator to the right, and the Air Filter above the core. The local artbook’s ship interior on page 83 shows cyan energy behind dark metal bars, which informs the new exposed chamber. The new module casings and forward coolant socket are original design choices.

| Upgrade | Original game role | Base extra lift | Asset silhouette |
| --- | --- | ---: | --- |
| Generator | Strengthens the core's generator | 400 kg | Finned cylindrical side pod |
| Enhancer | Boosts the Atlas Shards | 400 kg | Open-sided crystal cartridge |
| Air Filter | Purifies incoming air | 600 kg | Top-mounted intake grille |
| Coolant System | Prevents overheating | 600 kg | Low copper radiator |

## Assembly

The files use a deck-level origin on the base core. Each separate upgrade starts at its connector face. In Godot, attach the upgrade scene root to the matching imported marker and set its local transform to identity. The marker provides position and orientation in the imported scene, so Blender coordinates do not need to be remapped manually. The four modules can be installed simultaneously.

| Asset stem | Core marker | Blender marker position |
| --- | --- | --- |
| `sky_core_generator` | `Dock_Generator` | (0.565, 0, 0.49) |
| `sky_core_enhancer` | `Dock_Enhancer` | (-0.565, 0, 0.49) |
| `sky_core_air_filter` | `Dock_Filter` | (0, 0, 1.355) |
| `sky_core_coolant` | `Dock_Coolant` | (0, -0.496, 0.29) |

These are visual assets. The table records the historical game's lift values. This set adds no flight rules, crafting costs, or in-game attachment behavior.

## References

- [Atlas Sky Core wiki entry and tooltip transcriptions](https://worldsadrift.fandom.com/wiki/Atlas_Sky_Core)
- [Comprehensive community guide, including an upgraded-core screenshot](https://steamcommunity.com/sharedfiles/filedetails/?id=932986882)
- [Korean game reference, section 3.7.2.1 and its image caption](https://seore.org/w/Worlds%20Adrift)
- [Closed beta patch notes on material-dependent lift](https://store.steampowered.com/news/posts/?appids=322780&enddate=1502906362&feed=steam_community_announcements)
- `research_background/Worlds_Adrift_Artbook.pdf`, page 83.
