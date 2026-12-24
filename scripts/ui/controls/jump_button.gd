extends "res://scripts/ui/action_button.gd"


func _ready():
	super._ready()
	set_action("Стрибок", icon)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)


func _on_button_down():
	Input.action_press("ui_accept")


func _on_button_up():
	Input.action_release("ui_accept")


func _exit_tree():
	Input.action_release("ui_accept")
