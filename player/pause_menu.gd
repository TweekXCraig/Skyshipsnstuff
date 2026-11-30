extends Control

var previous_mouse_mode: Input.MouseMode

@onready var return_button: Button = %ReturnToGame


func _ready() -> void:
	return_button.pressed.connect(resume_game)
	%ExitGame.pressed.connect(get_tree().quit)


func open() -> void:
	# Restore the cursor mode from before pausing, including captured mouse look.
	previous_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	return_button.grab_focus()


func resume_game() -> void:
	hide()
	Input.mouse_mode = previous_mouse_mode
	get_tree().paused = false


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume_game()
