extends PanelContainer
## A lightweight reward invitation on the completed module's result screen.
signal requested
const UI = preload("res://scripts/ui/menu_theme.gd")
var reward_id := ""
var _picture: TextureRect
var _reward: Label
var _description: Label
var _action: Button

func configure(module: int) -> void:
	name = "BonusInvitation"
	add_theme_stylebox_override("panel", UI.style(Color("204c43"), UI.GOLD, 22))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var completed: bool = CourseProgress.bonus_completed(module)
	var title := UI.label("Ще одна бонусна пригода?" if completed else "Бонусну пригоду відкрито!", 28, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(128, 128)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_picture)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation", 8)
	row.add_child(details)
	reward_id = CourseProgress.bonus_companion(module)
	_reward = UI.label("", 24, UI.GOLD)
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_reward)
	_description = UI.label("", 20)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_description)
	if not reward_id.is_empty():
		var companion: Dictionary = CourseProgress.COMPANIONS.entry(reward_id)
		_picture.texture = load(CourseProgress.COMPANIONS.portrait_path(reward_id))
		var owned: bool = CourseProgress.owns_companion(reward_id)
		_reward.text = ("Твій друг: " if owned else "Нагорода: ") + str(companion.name)
		_description.text = "Цей друг уже у твоїй колекції. Пограй за нього та закріпи слова!" if owned else "Пройди всі бонусні речення — і цей друг стане твоїм!"
	else:
		_picture.texture = load("res://assets/illustrations/bonus_sentence.svg")
		_reward.text = "Склади речення зі знайомих слів"
		_description.text = "На тебе чекає ще одна пригода: знайди слова та доповни речення!"
	var targets: Array = CourseProgress.bonus_targets(module)
	var count := maxi(1, targets.size())
	var practice := UI.label("Тест без помилок! Одне випадкове слово модуля." if targets.is_empty() else "Закріпимо слова з тесту · Речень: %d" % count, 18)
	practice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	practice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(practice)
	_action = UI.button("Зіграти ще" if completed else "Пройти бонус", true, "next")
	_action.custom_minimum_size.y = 62
	_action.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(_action)
	UI.center_half_width(_action, true)
	_action.pressed.connect(func(): requested.emit())
