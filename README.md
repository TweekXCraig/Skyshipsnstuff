# Skyshipsnstuff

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
Its origin is 4 m above the pedestal top. Green preview faces are within 5 degrees
of horizontal and become solid decks. The frame and decks both have collision.

### Fly the finished frame

After creating the frame, aim at one of its beams or decks and press **E**.
The player snaps to the highest finished deck and the camera switches to a ship
chase view. A frame needs at least one finished deck to board.

Use **W/S** for thrust, **A/D** for yaw, the **mouse** for pitch and roll, and
**Space/C** to climb or descend. The existing flight controller supplies hover,
thrust and stabilization during this test. Press **E** again to leave the helm
and return to floating controls.

### Move and place parts

Use **1-4** or the mouse wheel to select a tool while floating. **2** is
**Move / Place**. Survey, Repair, and Salvage are placeholders. Aim at the
orange test part on the launch platform and left-click to pick it up.
The original stays visible at its current location while a translucent red
preview follows your aim up to 4 m ahead. The preview retracts against solid
obstacles and turns green when it contacts a ship. Left-click while green to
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
The helm and engine are placement props with no flight effects.

### Build and placement performance

Materialization builds colliders in batches across frames. Beams use box
colliders, and planar deck quads share one collider across both triangles.
The placement preview uses one translucent material from pickup onward.
Ship contact changes its tint while keeping the same material.

### Boarding regression check

Create the default frame, attach the orange box, and wait at the yard
before boarding with E. The ship should hold its spawn altitude until
you command movement. The flight controller skips applying forces while
the frame is frozen, and any flight keys held on boarding must be
released before they control the ship.

### Character camera

The third-person camera rides on a 4.5 m spring arm in
`player/float_player.tscn`. The arm pulls in around solid beams and decks
and extends again when clear. The capsule hides at close range to keep the
view clear. The editor uses its own orbit camera and hands control back to
the character camera when you close the draft or create the frame.

To check the camera, float into the finished frame and turn with a beam or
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
create the frame. Check that the edited shape appears above the yard and that
the green faces become decks while steep bays stay open. Float down onto a
deck to check its collision, then
aim back at the cylinder and press E again to verify that the yard is locked.
