extends RefCounted
## Validate data before it becomes playable; file names never come from course titles.
const MAX_FILE_BYTES := 64 * 1024 * 1024
const MAX_COURSE_BYTES := 512 * 1024 * 1024

static func valid_id(value: Variant) -> bool:
	if not value is String or value.length() > 64: return false
	var pattern := RegEx.create_from_string("^[a-z0-9]+(?:[-_][a-z0-9]+)*$")
	return pattern.search(value) != null

static func descriptor(value: Variant, origin: String) -> bool:
	if not value is Dictionary: return false
	if not value.get("url", "") is String or not value.url.begins_with(origin + "/wordtrail/content/"): return false
	if value.url.contains("..") or value.url.contains("%") or value.url.contains("\\"): return false
	if not value.get("sha256", "") is String or RegEx.create_from_string("^[a-f0-9]{64}$").search(value.sha256) == null: return false
	var size = value.get("size_bytes", 0)
	return (size is int or size is float) and size == int(size) and size > 0 and size <= MAX_FILE_BYTES

static func version_supported(minimum: String) -> bool:
	var current: PackedStringArray = str(ProjectSettings.get_setting("application/config/version")).split(".")
	var required := minimum.split(".")
	if required.size() != 3: return false
	for i in range(3):
		if not required[i].is_valid_int(): return false
		if int(current[i]) != int(required[i]): return int(current[i]) > int(required[i])
	return true

static func validate(value: Variant, origin: String, check_client_version: bool = true) -> String:
	if not value is Dictionary or value.get("schema_version") != 1: return "Непідтримуваний формат курсу"
	var course = value.get("course")
	if not course is Dictionary or not valid_id(course.get("id")): return "Некоректний ID курсу"
	if RegEx.create_from_string("^[0-9]+\\.[0-9]+\\.[0-9]+$").search(str(course.get("min_client_version", "3.0.0"))) == null: return "Некоректна версія гри"
	if check_client_version and not version_supported(str(course.get("min_client_version", "3.0.0"))): return "Для цього курсу потрібно оновити гру"
	var modules = course.get("modules")
	if not modules is Array or modules.is_empty() or modules.size() > 100: return "Курс не містить доступних модулів"
	if not value.get("modules") is Array or value.modules.size() != modules.size(): return "Неповний список пакетів курсу"
	if not value.get("assets") is Dictionary or value.assets.size() > 30100: return "Некоректні ресурси курсу"
	var alphabet = value.get("alphabet", {}).get("document", {})
	if not alphabet is Dictionary or not alphabet.get("glyphs") is Array or alphabet.glyphs.size() < 10 or alphabet.glyphs.size() > 300: return "Немає алфавіту курсу"
	var letters := ""
	for glyph in alphabet.glyphs:
		if not glyph is Dictionary or not glyph.get("symbol") is String or glyph.symbol.length() != 1: return "Некоректна буква"
		if letters.contains(glyph.symbol): return "Повторення в алфавіті"
		letters += glyph.symbol
	var required: Array = [alphabet.get("mesh_asset_id")]
	var seen := {}
	var rules = course.get("rules")
	if not rules is Dictionary or not rules.get("quiz_multipliers") is Array: return "Некоректні правила курсу"
	var previous := -1.0
	for multiplier in rules.quiz_multipliers:
		if not (multiplier is float or multiplier is int) or not is_finite(multiplier) or multiplier < previous or multiplier < 0 or multiplier > 10: return "Некоректні множники тесту"
		previous = float(multiplier)
	for key in ["hint_delay_seconds", "sniff_seconds", "wrong_letter_penalty_cents"]:
		if not (rules.get(key) is float or rules.get(key) is int) or not is_finite(rules[key]) or rules[key] < 0: return "Некоректні правила підказок"
	if rules.sniff_seconds < 1 or rules.sniff_seconds > 60 or rules.hint_delay_seconds > 300: return "Некоректна тривалість підказки"
	for i in range(modules.size()):
		var module = modules[i]
		if not module is Dictionary or not valid_id(module.get("id")) or seen.has(module.id): return "Некоректні модулі"
		seen[module.id] = true
		if not module.get("words") is Array or module.words.size() < 4 or module.words.size() > 100: return "Модуль має містити від 4 до 100 слів"
		if not descriptor(value.modules[i], origin) or value.modules[i].get("id") != module.id: return "Некоректний пакет модуля"
		var module_revision = value.modules[i].get("revision", 0)
		var required_revision = value.modules[i].get("required_revision", 0)
		if not _revision(module_revision) or not _revision(required_revision) or required_revision > module_revision: return "Некоректна обов’язкова версія модуля"
		if float(module.get("time_limit_seconds", 0)) < 10 or float(module.get("time_limit_seconds", 0)) > 7200: return "Некоректний час"
		if float(module.get("max_points_cents", -1)) < 0 or float(module.get("max_points_cents", 0)) > 1000000: return "Некоректні очки"
		if rules.quiz_multipliers.size() != module.words.size() + 1: return "Правила тесту не відповідають модулю"
		if not module.get("title") is String or not module.get("description") is String: return "Некоректна назва модуля"
		if module.get("unlock") not in ["open", "previous"] or not module.get("bonus_enabled") is bool: return "Некоректний доступ до модуля"
		var words := {}
		var translations := {}
		for word in module.words:
			if not word is Dictionary or not valid_id(word.get("id")) or words.has(word.id): return "Некоректні слова"
			words[word.id] = true
			if not word.get("bonus", {}) is Dictionary: return "Некоректне речення"
			if not word.get("answer") is String or word.answer.is_empty() or word.answer.length() > 80 or not word.get("prompt") is String: return "Некоректний переклад"
			translations[word.answer] = true
			for letter in word.answer:
				if not letters.contains(letter): return "Слово містить букви поза алфавітом"
			for key in ["illustration_asset_id", "pronunciation_asset_id"]:
				if word.get(key) != null: required.append(word[key])
			if word.get("bonus", {}).get("pronunciation_asset_id") != null: required.append(word.bonus.pronunciation_asset_id)
		if translations.size() < 4: return "Для тесту потрібно чотири різні переклади"
		if module.get("word_mesh_asset_id") != null: required.append(module.word_mesh_asset_id)
	for id in required:
		if not id is String or not value.assets.has(id): return "Бракує ресурсів курсу"
	var total := 0
	for asset in value.assets.values():
		if not descriptor(asset, origin): return "Некоректне посилання на ресурс"
		if asset.get("kind") not in ["image", "audio", "mesh_library", "model"]: return "Невідомий тип ресурсу"
		var extensions := {"image": ["png", "jpg", "jpeg", "webp"], "audio": ["wav", "ogg", "mp3"], "mesh_library": ["res"], "model": ["glb"]}
		if asset.url.get_extension() not in extensions[asset.kind]: return "Непідтримуваний файл"
		total += int(asset.size_bytes)
	if total > MAX_COURSE_BYTES: return "Курс завеликий для завантаження"
	return ""

static func _revision(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value == int(value)
