# Skyship Flight Test

Open `project.godot` in Godot 4 and press F6 from the flight test scene or F5 from anywhere.

| Input | Floating | At the helm |
| --- | --- | --- |
| Mouse | Look around | Pitch and roll |
| W / S | Move forward / back | Apply forward / reverse thrust |
| A / D | Strafe left / right | Yaw left / right |
| Space / C | Float up / down | Climb / descend |
| E | Steer the ship when the crosshair is on it and you are within reach | Leave the helm |
| R | Reset the scene | Reset the scene |

Press Esc to release the mouse and click to capture it again.

Aim the crosshair at the ship and press E. Climb about 8 m, then release Space and check that altitude settles. Fly toward the orange platform and release W early to let the ship slow. Turn with A or D and hold C to land. Press E again to return to floating controls.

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

1. Start the scene and confirm that Space moves the capsule while the ship stays on the pad.
2. Look away and press E, then aim at the ship and press E again. Only the second press should board.
3. Climb and turn. Confirm the pill stays attached and the chase camera follows the ship.
4. Gain clearance with Space, then hold W while moving the mouse up. Check that the ship climbs while moving forward. Move the mouse down with W held and check that it descends.
5. Move the mouse sideways to bank. Let go of W and stop moving the mouse. Check that the ship levels out and settles near its new altitude.
6. Press E in flight. Confirm the capsule appears above the deck and Space moves the player again.
