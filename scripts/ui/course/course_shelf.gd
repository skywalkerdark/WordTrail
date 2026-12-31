extends ScrollContainer
## Axis-locked touch/mouse dragging and vertical snapping for the course shelves.
signal population_progress(completed: int, total: int)
signal population_finished
signal module_selected(index: int)
signal level_requested(module: int, slot: int)
signal bonus_requested(module: int)
signal quiz_requested(module: int)
signal restart_requested(module: int)
const UI = preload("res://scripts/ui/menu_theme.gd")
const BANK = preload("res://data/words/course_bank.gd")
const ROW = preload("res://scripts/ui/course/module_row.gd")
const BUILD_BUDGET_USEC := 4000
const MAX_TILES_PER_FRAME := 4
const GAP := 16.0
const WHEEL_BURST_GAP := 0.22
var rows: Array[PanelContainer] = []
var selected_module := 0
var _population_revision := 0
var _building := false
var _next_row := 0
var _next_slot := 0
var _focus_after_frames := -1
var _center_after_frames := -1
var _list: VBoxContainer
var _tail: Control
var _snap: Tween
var _snapping := false
var _settle_left := -1.0
var _pointer := -2
var _bar_pointer := -2
var _origin := Vector2.ZERO
var _axis := 0
var _start_vertical := 0
var _start_horizontal := 0
var _drag_row := -1
var _gesture_module := 0
var _wheel_idle_left := 0.0
var _wheel_direction := 0


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	follow_focus = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	UI.balance_scrollbar(self)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", int(GAP))
	add_child(_list)
	resized.connect(_resize_rows)
	get_v_scroll_bar().value_changed.connect(func(_value):
		if not _snapping: _settle_left = 0.22
	)


func populate(focus_index: int = 0) -> void:
	_begin_population(focus_index)
	for index in range(BANK.MODULES.size()): _append_row(index)
	_finish_population()


func start_population(focus_index: int = 0) -> void:
	_begin_population(focus_index)


func _build_batch() -> void:
	var revision := _population_revision
	var started := Time.get_ticks_usec()
	var count := 0
	while _building:
		if _next_slot == 0: _append_row(_next_row, false)
		var row := rows[_next_row]
		row.append_level(_next_slot)
		_next_slot += 1
		count += 1
		population_progress.emit(_completed_tiles() + _next_slot, _total_tiles())
		if not _building or revision != _population_revision: return
		if _next_slot == BANK.word_count(_next_row):
			row.finish_levels()
			_next_row += 1
			_next_slot = 0
		if _next_row == BANK.MODULES.size():
			_finish_population()
			return
		if count >= MAX_TILES_PER_FRAME or Time.get_ticks_usec() - started >= BUILD_BUDGET_USEC: return


func cancel_population() -> void:
	_population_revision += 1
	_building = false
	_next_row = 0
	_next_slot = 0
	_focus_after_frames = -1
	_center_after_frames = -1
	_cancel_snap()


func _begin_population(focus_index: int) -> void:
	cancel_population()
	_building = true
	_cancel_snap()
	_pointer = -2
	_bar_pointer = -2
	_axis = 0
	_wheel_idle_left = 0.0
	_tail = null
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	rows.clear()
	selected_module = clampi(focus_index, 0, BANK.MODULES.size() - 1)


func _append_row(index: int, create_levels: bool = true) -> PanelContainer:
	var row := ROW.new()
	row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_list.add_child(row)
	row.configure(index, create_levels)
	row.level_requested.connect(func(module, slot): level_requested.emit(module, slot))
	row.bonus_requested.connect(func(module): bonus_requested.emit(module))
	row.quiz_requested.connect(func(module): quiz_requested.emit(module))
	row.restart_requested.connect(func(module): restart_requested.emit(module))
	row.tile_focused.connect(_focus_tile)
	rows.append(row)
	return row


func _finish_population() -> void:
	_tail = Control.new()
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(_tail)
	_building = false
	_resize_rows.call_deferred()
	_focus_after_frames = 2
	population_finished.emit()


func _initial_focus(revision: int) -> void:
	# Called after two layout frames; no global-signal coroutine survives teardown.
	if not is_inside_tree() or revision != _population_revision or _building or rows.size() != BANK.MODULES.size(): return
	focus_module(selected_module, false)
	if CourseProgress.profile.modules[selected_module].get("bonus",{}).get("active",false):
		rows[selected_module].horizontal.ensure_control_visible(rows[selected_module].bonus_button)
		return
	var slot: int = CourseProgress.next_slot(selected_module)
	if slot < 0: slot = maxi(0, CourseProgress.profile.modules[selected_module].active_slot)
	rows[selected_module].horizontal.ensure_control_visible(rows[selected_module].level_buttons[slot])


func _resize_rows() -> void:
	if _building or rows.is_empty() or not is_instance_valid(_tail): return
	var height := floorf((size.y - GAP) / 1.5)
	for row in rows: row.set_row_height(maxf(232, height))
	_tail.custom_minimum_size.y = maxf(0, (size.y - rows[0].custom_minimum_size.y) * 0.5 - GAP)
	_center_after_frames = 2


func _restore_center(revision: int) -> void:
	if revision == _population_revision and not _building and is_visible_in_tree() and _pointer == -2:
		focus_module(selected_module, false)


func target_scroll(index: int) -> float:
	if index == 0: return 0
	var row := rows[clampi(index, 0, rows.size() - 1)]
	return maxf(0, row.position.y + row.size.y * 0.5 - size.y * 0.5)


func focus_module(index: int, animated: bool = true) -> void:
	if rows.is_empty(): return
	_cancel_snap()
	selected_module = clampi(index, 0, rows.size() - 1)
	module_selected.emit(selected_module)
	var target := target_scroll(selected_module)
	_settle_left = -1
	if animated:
		_snapping = true
		_snap = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_snap.tween_property(self, "scroll_vertical", int(roundf(target)), 0.24)
		_snap.finished.connect(func(): _snapping = false; _settle_left = -1)
	else:
		_snapping = true
		scroll_vertical = roundi(target)
		_snapping = false
		_settle_left = -1


func _focus_tile(module: int, slot: int) -> void:
	if _pointer != -2:
		selected_module = module
		module_selected.emit(module)
		return
	focus_module(module)
	rows[module].horizontal.ensure_control_visible(rows[module].bonus_button if slot == BANK.word_count(module) else rows[module].level_buttons[slot])


func _cancel_snap() -> void:
	if is_instance_valid(_snap): _snap.kill()
	_snapping = false
	_settle_left = -1


func _nearest(value: float) -> int:
	var closest := 0
	for i in range(1, rows.size()):
		if absf(target_scroll(i) - value) < absf(target_scroll(closest) - value): closest = i
	return closest


func _process(delta: float) -> void:
	if _building:
		_build_batch()
		return
	_wheel_idle_left = maxf(0, _wheel_idle_left - delta)
	if _building or not is_visible_in_tree():
		_pointer = -2
		_bar_pointer = -2
		_axis = 0
		return
	if _focus_after_frames > 0:
		_focus_after_frames -= 1
		if _focus_after_frames == 0: _initial_focus(_population_revision)
	if _center_after_frames > 0:
		_center_after_frames -= 1
		if _center_after_frames == 0: _restore_center(_population_revision)
	if _pointer == -2 and _bar_pointer == -2 and _settle_left >= 0 and not _snapping:
		_settle_left -= delta
		if _settle_left < 0: focus_module(_nearest(scroll_vertical))


func _begin_pointer(position_value: Vector2, pointer: int) -> void:
	if _pointer != -2 or not get_global_rect().has_point(position_value): return
	if get_v_scroll_bar().get_global_rect().has_point(position_value): return
	_drag_row = -1
	for i in range(rows.size()):
		if rows[i].horizontal.get_global_rect().has_point(position_value):
			if rows[i].horizontal.get_h_scroll_bar().get_global_rect().has_point(position_value): return
			_drag_row = i
			break
	_cancel_snap()
	_pointer = pointer
	_origin = position_value
	_axis = 0
	_start_vertical = scroll_vertical
	_gesture_module = _nearest(scroll_vertical)
	_start_horizontal = rows[_drag_row].horizontal.scroll_horizontal if _drag_row >= 0 else 0


func _move_pointer(position_value: Vector2) -> void:
	if _pointer == -2: return
	var travel := position_value - _origin
	if _axis == 0 and travel.length() >= 10:
		_axis = 1 if absf(travel.x) > absf(travel.y) and _drag_row >= 0 else 2
	if _axis == 1:
		rows[_drag_row].horizontal.scroll_horizontal = roundi(_start_horizontal - travel.x)
	elif _axis == 2:
		var minimum := target_scroll(maxi(0, _gesture_module - 1))
		var maximum := target_scroll(mini(rows.size() - 1, _gesture_module + 1))
		scroll_vertical = roundi(clampf(_start_vertical - travel.y, minimum, maximum))
	if _axis != 0: get_viewport().set_input_as_handled()


func _end_pointer() -> void:
	if _pointer == -2: return
	var moved := _axis != 0
	var vertical := _axis == 2
	_pointer = -2
	_axis = 0
	if moved:
		# Clear Godot's GUI mouse capture with a cancelled release, never a click.
		var cancel := InputEventMouseButton.new()
		cancel.button_index = MOUSE_BUTTON_LEFT
		cancel.pressed = false
		cancel.canceled = true
		get_viewport().push_input(cancel, true)
		get_viewport().set_input_as_handled()
		if vertical: focus_module(_nearest(scroll_vertical))


func _input(event: InputEvent) -> void:
	if _building or not is_visible_in_tree(): return
	if event is InputEventScreenTouch:
		if event.pressed:
			if get_v_scroll_bar().get_global_rect().has_point(event.position):
				_bar_pointer = event.index
				_cancel_snap()
			else: _begin_pointer(event.position, event.index)
		elif _bar_pointer == event.index:
			_bar_pointer = -2
			_settle_left = 0.1
		elif _pointer == event.index: _end_pointer()
	elif event is InputEventScreenDrag and event.index == _pointer:
		_move_pointer(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if get_v_scroll_bar().get_global_rect().has_point(event.position):
					_bar_pointer = -1
					_cancel_snap()
				else: _begin_pointer(event.position, -1)
			elif _bar_pointer == -1:
				_bar_pointer = -2
				_settle_left = 0.1
			elif _pointer == -1: _end_pointer()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not event.shift_pressed and get_global_rect().has_point(event.position):
			var direction := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			# High-resolution wheels can emit several packets for one physical gesture.
			if _wheel_idle_left <= 0 or direction != _wheel_direction:
				focus_module(clampi(selected_module + direction, 0, rows.size() - 1))
			_wheel_direction = direction
			_wheel_idle_left = WHEEL_BURST_GAP
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pointer == -1:
		_move_pointer(event.position)


func _exit_tree() -> void:
	_cancel_snap()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer = -2
		_bar_pointer = -2
		_axis = 0
		_cancel_snap()


func _total_tiles() -> int:
	var total := 0
	for module in BANK.MODULES: total += module.words.size()
	return total

func _completed_tiles() -> int:
	var total := 0
	for i in range(_next_row): total += BANK.word_count(i)
	return total
