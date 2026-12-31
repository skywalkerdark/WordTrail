extends RefCounted
## Runtime course facade; the bundled bank remains available for legacy/offline tests.
const LOCAL = preload("res://data/words/romanian_bank.gd")
static var MODULES: Array = LOCAL.MODULES
static var ENTRIES: Array = LOCAL.ENTRIES
static var ALPHABET: String = LOCAL.ALPHABET
static var _content: WeakRef
static var _remote := false
const LEGACY_IDS = LOCAL.LEGACY_IDS

static func bind(content: Node) -> void:
	_content = weakref(content)
	_remote = content.enabled and not content.active.is_empty()
	MODULES = content.modules if _remote else LOCAL.MODULES
	ENTRIES = content.entries if _remote else LOCAL.ENTRIES
	ALPHABET = LOCAL.ALPHABET
	if _remote:
		ALPHABET = ""
		for glyph in content.active.alphabet.document.glyphs: ALPHABET += glyph.symbol

static func service() -> Node:
	return _content.get_ref() if _content != null else null

static func remote() -> bool:
	return _remote

static func entry(id: String) -> Dictionary:
	return service().entry(id) if remote() else LOCAL.entry(id)

static func time_limit(index: int) -> float:
	return float(MODULES[index].time_limit_seconds) if remote() else LOCAL.time_limit(index)

static func max_points(index: int) -> float:
	return float(MODULES[index].max_points_cents) / 100.0 if remote() else LOCAL.max_points(index)

static func test_multiplier(correct: int, count: int = 10) -> float:
	if remote():
		var values: Array = service().active.course.rules.quiz_multipliers
		return float(values[clampi(correct, 0, values.size() - 1)])
	return LOCAL.test_multiplier(correct) if count == 10 else (0.5 + correct * 0.5 / (count / 2.0) if correct <= count / 2.0 else 1.0 + (correct - count / 2.0) / (count / 2.0))

static func word_count(index: int) -> int:
	return MODULES[index].words.size()

static func module_id(index: int) -> String:
	return MODULES[index].get("id", "m%02d" % (index + 1))

static func sentence(id: String) -> Dictionary:
	if not remote(): return load("res://data/words/romanian_sentences.gd").entry(id)
	var word := entry(id)
	var bonus: Dictionary = word.get("bonus", {})
	return {"uk": bonus.get("prompt", ""), "ro": bonus.get("template", "")}
