# 3D assets

Use `source/` for editable Blender files and `game/` for Godot-ready exports. Both trees use the same paths and base names. `.gdignore` keeps Godot from importing the Blender sources.

The first asset set includes four engines, five wings, three boxes, a loot
sack, three lamps, a sky core, and four core upgrades. These are available
for integration into gameplay scenes. See the [core assembly notes](source/ships/sky_cores/README.md)
for upgrade attachment markers.

| Path under either tree | Contents |
| --- | --- |
| `ships/engines/` | Engines and variants including Kestrel. |
| `ships/wings/` | Wings, mounts, and interchangeable profiles. |
| `ships/helms/` | Steering stations and visible controls. |
| `ships/hull/` | Reusable hull and deck details for generated frames. |
| `environment/islands/` | Floating landforms, rock kits, and terrain landmarks. |
| `environment/vegetation/` | Trees, shrubs, and other foliage. |
| `environment/ruins/` | Ruined architecture and reusable fragments. |
| `environment/wrecks/` | Wreck meshes for salvage sites and set dressing. |
| `props/containers/` | Storage boxes, cargo chests, and delivery chests. |
| `props/stations/` | Shipyard fixtures, crafting benches, and reusable landing platforms. |
| `props/pickups/` | Material bundles, reward drops, and loose salvage. |
| `props/markers/` | Delivery signs, route beacons, and other physical markers. |

A cargo chest belongs in `props/containers/` whether it sits on a platform or fits to a deck. Put the wreck mesh in `environment/wrecks/` and the material bundle it yields in `props/pickups/`.

Use lowercase names with underscores, for example `source/ships/wings/basic_canvas_wing.blend` and `game/ships/wings/basic_canvas_wing.glb`. Keep the mount pivot consistent across interchangeable variants. Add an asset-specific folder when multiple files need to travel together. Reference the GLB from the existing Godot scene and keep collision and interactions with that scene.
