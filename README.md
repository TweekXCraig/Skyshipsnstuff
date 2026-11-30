# Skyshipsnstuff

Press **Esc** during gameplay for the pause menu. Choose **Return to game**
or press **Esc** again to resume. **Settings** is a placeholder, and
**Exit game** closes the game. In inventory or the frame editor, **Esc**
closes that screen first.

The game starts in a 1280 × 720 window with a 60 FPS cap and VSync off.

Start with the [project handoff](PROJECT-HANDOFF.md) for the documentation
index, code entry points, and current roadmap priorities.

Open `project.godot` in Godot 4 and press F6 from the flight test scene or F5 from anywhere.

## Current playtest: shipyard frame editor

Aim at the teal cylinder and press **E**. Left-click a vertex on either side of the cyan frame.
The selected vertex turns gold and displays three arrows. Drag red for width,
green for height or blue for length. Click empty space to deselect.
Port and starboard points move as a mirrored pair. Right-drag to orbit and scroll
to zoom. Click an orange end handle to add a length bay, or the orange upper
handle to add a tier. Shift-click the same handle to remove its outer bay or tier.
The yard supports six length bays, four vertical tiers and one adjustable-width
bay across. A blocked edit leaves the last valid shape in place.
The cyan edges are slimmer than the vertex grips and orange add handles, so
the draggable points stand out when you orbit the frame.

**Ctrl+Z** undoes one drag or topology change. **Enter** keeps the draft at this
yard for the current run. **Esc** discards edits made since opening it. Reopen
with E. While editing, press **E** to create the physical frame. The preview
closes, character controls return and the yard stops accepting interactions.
The bare frame doubles the draft's dimensions while keeping its proportions.
It materializes at deck level beside the pedestal so you can approach it on foot.
Green preview faces are within 5 degrees
of horizontal and become solid decks. The frame and decks both have collision.

### Fly the finished frame

After creating the frame, attach the blue helm to a deck with **Move / Place**.
Aim at the fitted helm and press **E** to snap behind it and switch to
first-person steering.

Hold **W/S** to adjust the thrust lever and **Space/C** to adjust the lift
lever. Both levers retain their settings when you release the keys or leave
the helm. Settings from −10% to +10% count as neutral. Press **X** to center
both levers. Use **A/D** for yaw
and the **mouse** for pitch and roll. Press **E** to leave the helm.

### Player inventory

Press **I** in character mode to open the 6 × 5 inventory grid. Aim at a
material bundle on the launch platform and press **E** to collect it.
Timber takes 3 × 1 cells, iron ore 2 × 2, and sky crystals 1 × 2.
Left-click a stack to pick it up in the grid, right-click to rotate it,
then left-click to place or merge it. Shift-click picks up half a stack.
**I** or **Esc** closes the panel. Inventory is kept for the current run.

Aim at the stationary box beside the shipyard and press **E** to open its
empty **4 × 4** grid on the left, with your inventory on the right.
Use the same stack controls to transfer items between the two grids.
Box contents remain available when you close and reopen it during the run.

The green **cargo chest** has a **4 × 5** grid. Open it with **E**, then use
**Move / Place** to fit it to the ship. Its contents stay inside when you
move it, and **E** opens it again once fitted.
Saving the ship also saves each fitted chest's stacks, including their
positions and rotations. Restored contents are exempt from the lift budget.

### Learn a schematic

Open the stationary box by the shipyard with **E** and drag the **Small
Lamp Schematic** into your inventory. Schematics take **2 × 2** cells.
Right-click it in your inventory and choose **Learn**. The schematic is
consumed and the bench unlocks **Small Lamp**, which takes two wood and
two metal. Learned recipes and the player's integer knowledge balance
survive restarts in the player progression save. The knowledge balance
is available to gameplay code for future rewards and research.

To stock a stationary chest, set **Starting Items** in the Inspector
using catalog item IDs and quantities. A learned schematic is skipped
when the chest is stocked on launch.

### Ship mass and lift

The HUD shows total mass, the **1,000 kg** lift rating, and remaining
capacity. Beam mass uses volume at 200 kg/m³, and decking adds 3 kg/m².
The default bare frame weighs about **482 kg**. Each helm and engine
adds **100 kg**, so a helm and two engines leave about **218 kg** in reserve.

The frame's center of mass is calculated once when it is built. Fitting
or removing parts updates total mass. An overloaded ship cannot sustain
hover, even with upward engine thrust.

### Save and restore a ship

While in character mode, press **Ctrl+K** to save the current ship to **Yard
Layout**, the single local save slot. Press **Ctrl+L** to restore it, including
after restarting the game. Restoring replaces the current ship with the
saved frame and fitted parts at the shipyard and returns you to the launch
platform. Loose props return to their starting positions.

### Move aboard a flying ship

Leave the helm with **E** to inherit the ship's velocity at the helm,
including climb, descent, and turning motion. The deck carries the
character while walking, and jumps inherit the deck's velocity at takeoff.
Landing clears residual vertical motion. The player collides with the deck
without applying force to the ship or using any of its lift capacity.

### Grappling hook

The rope renderer reuses mesh segments and submits a sample draw offscreen
at startup. This moves the first draw out of the first grapple attempt.

In grounded character mode, aim at solid scenery or a ship within 50 m
and **right-click** to attach or release. Hold **Shift** to reel in and **Ctrl** to pay out.
If the crosshair misses, the grapple checks within 2 degrees of it.
Left-click can also trigger the near-miss assist when the placement tool
has no part to pick up or place.
Use **WASD** to steer a swing. Press **Space** while airborne and attached
to release and boost. The launch direction blends 50% toward the active
rope pivot, 30% along your current travel direction, and 20% upward.
Release with right-click to carry your momentum into a jump
or landing. Two posts on the far-left side of the launch platform let
you hook the farther post from the side and swing behind the nearer one.

### Reusable islands

The three separate scenes under `world/islands/` can be dropped into a
Godot level independently. Each has terrain collision and an arrival
marker. They are currently standalone scenes.

| Scene | Landmark |
| --- | --- |
| [Mossbell Hollow](world/islands/mossbell_hollow.tscn) | Woodland trail and ruined courtyard |
| [Cinderhook Reach](world/islands/cinderhook_reach.tscn) | Twin outcrops and a walkable timber bridge |
| [Silverwake Crown](world/islands/silverwake_crown.tscn) | Rising trail to a sky-core shrine |

Keep each terrain OBJ and MTL together. When moving a referenced GLB, use
Godot's FileSystem dock and reopen the affected scene to check its references.

### First cargo route

Fly about 400 m straight ahead from the shipyard toward the **DELIVERY**
marker. Use **E** to open the empty stationary chest and transfer any
item from your inventory. The first successful deposit shows **SUCCESS**
and spawns Pine, usable Iron, and Sky Crystal bundles in front of the chest.
Rewards spawn once per run. Aim at the **CRAFTING BENCH** on the west side of
the launch platform and press **E**. Choose **Storage Box**, **Helm**, **Engine**, or **Wing** from the left-hand schematic list. For a box, drag Pine or Cedar from your inventory onto **Panels**. Dropping wood into the slot sets aside six units immediately,
and the preview shows the empty box weight: 3.6 kg in Pine or 4.2 kg in Cedar.
A Cedar bundle is available near the bench. Click the slot to clear it, or
drop another wood onto it to replace the selection.

Clearing the slot, switching woods, or closing the bench returns any unspent wood.
**Craft storage box** uses the slotted wood and creates a box on the
adjacent output pad. Clear the pad before crafting again. Press **I** or
**Esc** to close the bench, then open the box with **E** or fit it to the
ship with **Move / Place**. Fitted boxes contribute their empty weight to
ship mass. Yard Layout saves each fitted box's wood, weight, placement,
and 4 x 4 contents.

The helm takes wood for its housing and metal for its controls. The engine
takes wood for its propeller and metal for its casing, internals, and heat
sink. A Steel bundle near the bench gives you a second metal to compare
with Iron. The engine preview shows the resulting mass and maximum thrust.
Switching schematics returns any materials in the old slots.

The wing takes eight wood for its spar, six wood for its ribs, and four
Canvas. Canvas is available near the bench. Fit wings to the hull exterior
with **Move / Place**. To remove a wing, pick it up and set it down on a
clear patch of the launch platform. Each wing adds to the ship's maximum
pitch and roll angles and maximum yaw rate, independent of ship speed. The
bench previews each wing's contribution and the helm HUD shows the resulting
ship limits. Multiple wings add together up to 45° pitch and roll and
approximately 229°/s yaw. Wings also contribute their normal fitted mass.

### Move and place parts

Use **1-4** or the mouse wheel to select a tool in character mode. **2** is
**Move / Place**. Survey and Repair are placeholders. Select **4** and hold
left-click to fire a red Salvage pulse every half-second. It splashes
against solid surfaces or breaks into sparks after 4 m. Aim at the
orange test part on the launch platform and left-click to pick it up.
The original stays visible at its current location while a translucent red
preview follows the crosshair up to 4 m ahead. The preview retracts against
solid obstacles and turns green when the mount is valid and clear. A placement
that would overlap the player or another solid prop stays red and shows
**Placement blocked**. The original stays solid and the preview is collision-free.
Left-click while green to
move the original onto the ship. Right-click, switching tools, or entering
the editor or helm cancels the move.

The launch platform has three props for testing placement:

| Prop | Mount mode | Playtest |
| --- | --- | --- |
| Orange box | Surface | Attach to a beam or deck and check that the box follows the surface angle. |
| Blue helm | Upright Deck | Check that the preview stays red at a beam and turns green on top of a deck. |
| Purple engine | Exterior | Approach from outside and aim through an open bay. The preview can turn green across the gap. |

Set **Mount** in the Inspector on a `PlaceablePart` to choose a mode.
The exterior mount uses an invisible convex wrap around the frame.
Three purple engines are available, two rated at 100 N and one at 120 N.
An engine preview aligns with the ship's forward direction where the mounting
face allows it. Press **R** to rotate it in 15-degree steps before attachment.
Compare a matched pair, a 100 N and 120 N pair, and one far-outboard engine.
Mount pairs on opposite sides at the same distance from the ship's center.
Hold **W** to compare straight flight and deliberate yaw pull. The Engine Trim
Inspector group controls how much misalignment and yaw imbalance the controller
filters out.

### Build and placement performance

Materialization builds colliders in batches across frames. Beams use box
colliders, and planar deck quads share one collider across both triangles.
The placement preview uses one translucent material from pickup onward.
Ship contact changes its tint while keeping the same material.

### Boarding regression check

Create the default frame, attach the blue helm, and wait at the yard
before using the helm with E. The ship should hold its spawn altitude until
you command movement. The flight controller skips applying forces while
the frame is frozen, and any flight keys held on boarding must be
released before they control the ship.

### Character movement and camera

Use **WASD** to walk, **Space** to jump, and **C** to roll in your movement
direction. Gravity defaults to 0.85g, with a short window to jump after
leaving an edge and a short input buffer before landing. The controller
accepts slopes up to 55 degrees and steps up ledges up to 0.42 m. Falling
118 m below the starting position returns you to the launch platform.

Press **F** in character mode to toggle free float. Use **WASD** to move,
**Space** to rise, and **C** to descend. Press **F** again to return to
grounded movement.

The third-person camera rides on a 4.5 m spring arm offset 0.75 m to the right in
`player/float_player.tscn`. The arm pulls in around solid beams and decks
and extends again when clear. The capsule hides at close range to keep the
view clear. The editor uses its own orbit camera and hands control back to
the character camera when you close the draft or create the frame.

To check the camera, walk into the finished frame and turn with a beam or
deck behind you. The view should pull in before hitting the obstruction
and move back out once clear.

### Editor implementation and checks

The cylinder and preview origin live in `shipyard/shipyard.tscn`.
`flight_test/flight_test.gd` handles the 12 m interaction ray, player and camera
handoff, FPS display and editor HUD. `hull_editor/frame_editor.gd` owns the draft,
vertex selection, arrow picking, mirrored dragging, wireframe, undo history,
limits and session state. The arrow-based controls passed an interactive playtest.
The frame editor starts with two bays and one tier.

To check the editor, select a port vertex, drag its red arrow, and undo once. Extend to six bays and
four tiers, then try a seventh bay. A rejected edit should preserve the shape.
Keep the draft with Enter, reopen it, remove a tier, and cancel. Reopen again to
confirm the kept tier is still present. The upper-right FPS counter should remain
visible when entering and leaving the editor. Edit a vertex and press E to
create the frame. Check that the edited shape appears beside the yard and that
the green faces become decks while steep bays stay open. Jump onto a
deck to check its collision, then
aim back at the cylinder and press E again to verify that the yard is locked.

### Crafting data and save compatibility

The item catalog assigns stable integer IDs and readable keys. Recipe slots
accept a material category or a specific item. The preview totals requirements
by ID and calculates output mass from the selected materials.
Yard Layout version 5 also saves fitted wings and their steering bonuses. Versions 1–3 still load.
Old Timber becomes Pine, old Sky Crystal keeps its identity, and old Iron Ore
remains a legacy stack distinct from usable Iron.
