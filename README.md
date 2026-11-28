# Skyship Flight Test

Open `project.godot` in Godot 4 and press F6 from the flight test scene or F5 from anywhere.

| Control | Action |
| --- | --- |
| Space | Climb. Release to hold altitude. |
| C | Descend. Keep holding until the skids touch down. |
| W / S | Forward / reverse thrust. |
| A / D | Turn left / right. |
| R | Reset to the launch platform. |

Climb about 8 m. Release Space and check that altitude settles. Fly toward the orange platform, then release W early to let the ship slow. Turn with A or D and use C to land. The HUD reads altitude relative to the launch deck and shows LANDED when the ship settles.

Open `skyship/skyship.tscn` and select its root node to tune **Lift**, **Thrust**, and **Damping**. Lift sets how much force the controller can add or remove around hover. Thrust sets the forward engine force. Damping sets how quickly the ship loses horizontal speed when you release the throttle.
