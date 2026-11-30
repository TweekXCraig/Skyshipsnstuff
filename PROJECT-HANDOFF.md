# Skyshipsnstuff project handoff

Skyshipsnstuff is an original Godot 4.7.2 skyship sandbox inspired by Worlds
Adrift. The current playable loop is build a frame, fit parts, fly to the
delivery platform, and refit at the yard.

## Start here

| Document | Use it for |
| --- | --- |
| [README](README.md) | Running the game, controls, and subsystem playtests. |
| [Skyship Project Documentation](Skyship-Project-Documentation.docx) | Design decisions, historical research, implementation status, and completion criteria. Find **Roadmap for the next playable build** near the end. |
| [Worlds Adrift Art Style](research_background/Worlds-Adrift-Art-Style.docx) | Illustrated research with artbook page references and visual tests for the cargo route, helm, and wings. |
| [3D assets](assets_3d/README.md) | Blender source and Godot export paths for ship parts, destinations, and props. |
| This handoff | Entry points, current priorities, and the status of references mentioned in earlier project chats. |

Open `project.godot` and press **F5**. The main scene is
[`flight_test/flight_test.tscn`](flight_test/flight_test.tscn).
For a quick runtime check, run Godot with
`--headless --path . --quit-after 10` from the repository root.
Use an interactive playtest for camera feel, grapple contacts, and flight handling.

## Current priorities

The Small Lamp schematic is the first working recipe unlock. The
progression save stores learned recipes and an integer knowledge balance.

1. Add knowledge acquisition. Give a clear reward for a discovery and track
   which sources have already awarded knowledge.
2. Add a knowledge tree as a second route to recipe unlocks. Start with a
   small branch and share unlock state with learned schematics.
3. Add placeable revivers. Set a fitted reviver as the active respawn point
   and use the launch platform if it becomes unavailable.
4. Support creating multiple ships. Build and fly two independent frames
   in one session, with interactions targeting the ship under the crosshair.

Wing handling and deliveries are on hold. The design document retains
the delivery and refit plans, plus the later recovery and checkpoint work.

## Code entry points

| Area | Start with |
| --- | --- |
| Scene flow, interactions, delivery, and Yard Layout save/restore | [flight_test.gd](flight_test/flight_test.gd) |
| Mirrored draft and generated hull geometry | [frame_editor.gd](hull_editor/frame_editor.gd) |
| Flight, engine trim, wing steering limits, and lift | [skyship.gd](skyship/skyship.gd) |
| Character movement and moving decks | [float_player.gd](player/float_player.gd) |
| Grapple range, routing, and tension | [grapple.gd](player/grapple.gd) |
| Packing grids and transfers | [inventory_slots.gd](player/inventory_slots.gd), [inventory_panel.gd](player/inventory_panel.gd) |
| Recipe unlocks and knowledge balance | [player_progression.gd](player/player_progression.gd) |
| Reusable islands and terrain meshes | [world/islands](world/islands) |
| Crafting and material stats | [crafting_bench.gd](crafting/crafting_bench.gd), [recipes.gd](crafting/recipes.gd), [item_catalog.gd](crafting/item_catalog.gd) |
| Fitting and moving physical ship parts | [part_tools.gd](tools/part_tools.gd), [placeable_part.gd](tools/placeable_part.gd) |

## Decisions to carry forward

- The frame sets the center of mass at materialization. Fitted parts contribute
  to total mass. Chest contents are exempt from the lift budget, and the player
  applies no collision force to the ship.
- Wings adjust maximum pitch, yaw, and roll only. Their bonuses are independent
  of airspeed. Engines use forgiving alignment and yaw trim.
- Yard Layout version 5 stores fitted wings and chest contents. Versions 1–4
  remain readable. Broader session progress belongs to the future checkpoint.
- Inventory holds small items and materials in rotatable footprints. Engines,
  wings, and other large parts remain physical objects handled with Move / Place.

## References from other project chats

| File | Local status |
| --- | --- |
| `Crafting-and-Materials.md` | Mentioned in the crafting conversation. Attach the original to this chat or copy it into the repository to archive it. |
| [Worlds-Adrift-Art-Style.docx](research_background/Worlds-Adrift-Art-Style.docx) | Includes credited artbook excerpts and page references. |
| [Worlds Adrift artbook](research_background/Worlds_Adrift_Artbook.pdf) | Third-party source for the art style report. |

When a design decision is made in a chat, record it in the repository alongside
the affected feature. Use the README for controls, the design document for
research and roadmap decisions, and this index for orientation.
