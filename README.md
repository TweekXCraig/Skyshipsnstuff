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
The starting two-bay, one-tier frame uses dimensions from
`hull_editor/hull_geometry.gd`. Hull mesh generation, collision rebuilding and
stern mount movement from the earlier docked prototype remain in the project.

To check the editor, select a port vertex, drag its red arrow, and undo once. Extend to six bays and
four tiers, then try a seventh bay. A rejected edit should preserve the shape.
Keep the draft with Enter, reopen it, remove a tier, and cancel. Reopen again to
confirm the kept tier is still present. The upper-right FPS counter should remain
visible when entering and leaving the editor. Edit a vertex and press E to
create the frame. Check that the edited shape appears above the yard and that
the green faces become decks while steep bays stay open. Float down onto a
deck to check its collision, then
aim back at the cylinder and press E again to verify that the yard is locked.

## Earlier flight prototype reference

The sections below describe the previous ship-spawning and piloting workflow.

| Input | Floating | At the helm |
| --- | --- | --- |
| Mouse | Look around | Pitch and roll |
| W / S | Move forward / back | Apply forward / reverse thrust |
| A / D | Strafe left / right | Yaw left / right |
| Space / C | Float up / down | Climb / descend |
| E | Spawn at the shipyard or steer the ship under the crosshair | Leave the helm |
| R | Reset the scene | Reset the scene |

Press Esc to release the mouse and click to capture it again.

Aim at the teal shipyard cylinder and press E to spawn the test ship. Aim up at its hull and press E again to board. Climb about 8 m, then release Space and check that altitude settles. Fly toward the orange platform and release W early to let the ship slow. Turn with A or D and hold C to land. Press E again to return to floating controls.

Open `skyship/skyship.tscn` and select its root node to tune **Lift**, **Thrust**, and **Damping**. Lift sets how much force the controller can add or remove around hover. Thrust sets the forward engine force. Damping sets how quickly the ship loses horizontal speed when you release the throttle.

## Player and helm implementation

- `player/float_player.tscn` defines the visible capsule and its collision shape. The floating controller uses camera-relative horizontal movement and world-relative vertical movement. There is no gravity in player mode.
- `flight_test/flight_test.gd` casts a ray through the crosshair. The ship must be the first collider hit, and the hit must be within 12 m of the player. With the helm occupied, E leaves the helm regardless of aim.
- Boarding parents the capsule to the ship at the helm, disables player movement and capsule collision, and switches the camera to the ship chase view. Leaving places the player above the deck and restores movement, collision, and the third-person view.
- `skyship/skyship.gd` reads flight input only while piloted. Its hover and damping logic continue to run when the pilot leaves.

## Ship attitude

Use A and D to yaw. Move the mouse up or down to pitch the nose and left or right to bank. When the mouse stops moving, the ship eases back to level. Releasing yaw stops the turn at the new heading. The ship also levels during landing and with the helm empty. W thrusts along the nose, so pitching changes the direction of travel. Space/C still provide direct altitude control. Hover resumes near the new altitude when angled thrust stops. The chase camera follows heading and altitude with a level horizon.

The Skyship Inspector's **Attitude** group exposes **Max Pitch Degrees**, **Max Roll Degrees**, **Mouse Tilt Sensitivity**, **Mouse Centering Speed**, **Yaw Speed**, **Leveling Strength**, **Leveling Damping**, and **Yaw Response**. These values are read every physics tick and can be changed during play.

### Regression playtest

1. Start the scene and press E while aiming at the teal cylinder. Confirm one ship appears above it. Space should still move the capsule while the ship stays docked.
2. Look away and press E, then aim at the ship and press E again. Only the second press should board.
3. Climb and turn. Confirm the pill stays attached and the chase camera follows the ship.
4. Gain clearance with Space, then hold W while moving the mouse up. Check that the ship climbs while moving forward. Move the mouse down with W held and check that it descends.
5. Move the mouse sideways to bank. Let go of W and stop moving the mouse. Check that the ship levels out and settles near its new altitude.
6. Press E in flight. Confirm the capsule appears above the deck and Space moves the player again.

## Engine placement test

Open the Skyship scene and select its root node. Set **Engine Placement > Engine Mount**
to **Center** or **Starboard** before the run. The same engine moves between the stern
markers at runtime, so mass, collider and thrust stay fixed. Thrust acts along the
engine's forward axis at the selected mount. Damping and lift still act centrally.

For each mount, start a fresh run, spawn the ship at the yard, board, climb to about 8 m, and let the ship settle.
Hold W for three seconds with no yaw or mouse input. Center should track straight.
Starboard should pull the bow to port. Try the same pair with **Attitude > Yaw Response**
set to 16 for a clearer comparison. The normal value of 32 resists the turn more strongly.

The interactive engine placement test is confirmed. In the three-second headless
comparison at yaw response 16, Center produced no measurable turn or lateral
drift. Starboard turned about 151 degrees to port and drifted 17.4 m to port.
This completes the engine placement milestone in the shipbuilding roadmap.

## Editable hull prototype

Board the ship and let it settle on either landing pad. Press **H** to open the
hull editor. Choose **1** for bow, **2** for midship or **3** for stern. The selected
section is outlined in orange. **Left/Right** change width and **Up/Down** change
keel depth. Press **H** to apply the layout or **Esc** to cancel.

Section edits generate a new hull mesh and update the position of the starboard
engine mount when the stern width changes. Applying the draft rebuilds the
collision shapes and keeps the hull clear of the pad. Climb and land with the new
shape, then reopen the editor to check that your edits remain for the current run.
Reset reloads the original ship. Part fitting, derived mass and layout saving
are later roadmap steps.
