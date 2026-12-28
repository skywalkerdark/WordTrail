extends SceneTree
## Deferred layout must tolerate a screen/scrollbar disappearing in the same frame.
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func frames(count: int = 3) -> void:
	for i in range(count): await process_frame
func run() -> void:
	var ui = load("res://scripts/ui/menu_theme.gd")
	for mode in range(3):
		var panel := VBoxContainer.new()
		root.add_child(panel)
		var button: Button = ui.button("Назад",false,"back")
		panel.add_child(button)
		ui.center_half_width(button)
		var scroll := ScrollContainer.new()
		panel.add_child(scroll)
		ui.balance_scrollbar(scroll)
		if mode == 0:
			panel.free()
		elif mode == 1:
			button.free()
			scroll.free()
			panel.resized.emit()
		else:
			panel.remove_child(button)
			panel.free()
			button.free()
		await frames()
		check(not is_instance_valid(button) and not is_instance_valid(scroll),"Disposed controls must be released before their queued layout callbacks run.")
		if is_instance_valid(panel): panel.free()
	var parent := Control.new()
	root.add_child(parent)
	parent.size = Vector2(600,300)
	var action: Button = ui.button("Назад",false,"back")
	parent.add_child(action)
	ui.center_half_width(action)
	await frames()
	check(action.custom_minimum_size.x == 300,"Live layout must still size an action to half its parent.")
	parent.size.x = 800
	await frames()
	check(action.custom_minimum_size.x == 400,"The surviving resize callback must follow a parent resize.")
	var live_scroll := ScrollContainer.new()
	parent.add_child(live_scroll)
	live_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	ui.balance_scrollbar(live_scroll)
	await frames()
	check(live_scroll.get_theme_stylebox("panel").content_margin_left == live_scroll.get_v_scroll_bar().get_combined_minimum_size().x,"A live scrollbar must retain its balancing gutter.")
	live_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	await frames()
	check(live_scroll.get_theme_stylebox("panel").content_margin_left == 0,"Hiding the live scrollbar must remove its balancing gutter.")
	parent.free()
	await frames()
	print("MENU THEME LIFECYCLE TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
