extends Node
## Lesson rules are independent of terrain, pickups and presentation.

signal word_started
signal changed
signal word_finished
signal timer_changed
signal letter_scored(points: int, seconds_left: float)
signal letter_timed_out
signal score_penalized(amount: int)
signal game_over
signal penalty_warning

const BANK = preload("res://data/words/word_bank.gd")
const LETTERS_PER_WAVE := 10
const INITIAL_SEARCH_SECONDS := 300.0
const WORD_TIME_DECREASE := 10.0
const SECONDS_PER_POINT := 10.0
const SCORE_GROWTH := 1.10
const ERROR_PENALTY := 6
const PROGRESS_FIELDS := ["state", "study_mode", "letter_index", "word_errors", "total_errors", "total_score", "word_score", "seconds_left", "search_active", "word_number", "last_penalty", "_last_penalized_word", "_penalties_acknowledged"]
enum State { PLAYING, WORD_COMPLETE, SESSION_COMPLETE, GAME_OVER, PENALTY_WARNING }

@export var lesson_seed: int = 0
@export var study_mode: int = BANK.Mode.UKRAINIAN
@export var child_mode := true
var prompt_word := ""
var speech_id := ""
var _entry_id := ""

var state := State.SESSION_COMPLETE
var current_word := ""
var letter_index := 0
var word_errors := 0
var total_errors := 0
var completed_words: Array[String] = []
var total_score := 0
var word_score := 0
var search_limit := INITIAL_SEARCH_SECONDS
var seconds_left := INITIAL_SEARCH_SECONDS
var search_active := false
## Active time spent on the current letter; also used by the scent hint gate.
var letter_search_elapsed := 0.0
var word_number := 1
var last_penalty := 0
var _last_penalized_word := -1
var _penalties_acknowledged := false
var _deck: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func start_session() -> void:
	if lesson_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = lesson_seed
	study_mode = clampi(study_mode, BANK.Mode.UKRAINIAN, BANK.Mode.ROMANIAN)
	_deck = BANK.entries_for(study_mode)
	_shuffle(_deck)
	completed_words.clear()
	total_errors = 0
	total_score = 0
	last_penalty = 0
	_last_penalized_word = -1
	_penalties_acknowledged = false
	_start_word()


func _shuffle(values: Array) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var value = values[i]
		values[i] = values[j]
		values[j] = value


func _start_word() -> void:
	word_number = completed_words.size() + 1
	var entry: Dictionary = _deck.pop_back()
	_entry_id = entry.id
	current_word = entry.answer
	prompt_word = entry.prompt
	speech_id = entry.id if is_translation_mode() else ""
	letter_index = 0
	letter_search_elapsed = 0.0
	word_errors = 0
	word_score = 0
	search_limit = maxf(10.0, INITIAL_SEARCH_SECONDS - completed_words.size() * WORD_TIME_DECREASE)
	begin_search()
	state = State.PLAYING
	word_started.emit()
	changed.emit()


func _physics_process(delta: float) -> void:
	advance_time(delta)


func begin_search() -> void:
	seconds_left = search_limit
	search_active = true
	timer_changed.emit()


func advance_time(delta: float) -> void:
	if state != State.PLAYING or not search_active or delta <= 0.0 or get_tree().paused:
		return
	letter_search_elapsed += delta
	seconds_left = maxf(0.0, seconds_left - delta)
	timer_changed.emit()
	if seconds_left <= 0.0:
		search_active = false
		_register_error()
		if state == State.PLAYING:
			letter_timed_out.emit()


func available_points() -> int:
	# Compensate for the shorter deadline before applying the growing reward.
	# Equal search durations therefore have the same base at every difficulty.
	var elapsed := search_limit - seconds_left
	var base := floori((maxf(0.0, INITIAL_SEARCH_SECONDS - elapsed) + 0.000001) / SECONDS_PER_POINT)
	return floori(base * score_multiplier() + 0.000001)


func score_multiplier() -> float:
	return pow(SCORE_GROWTH, word_number - 1)


func next_penalty() -> int:
	if word_number == 1:
		return 0
	if last_penalty == 0:
		return ERROR_PENALTY
	return last_penalty + (2 if _last_penalized_word == word_number else 1)


func _register_error() -> void:
	var penalty := next_penalty()
	word_errors += 1
	total_errors += 1
	total_score -= penalty
	word_score -= penalty
	if penalty > 0:
		last_penalty = penalty
		_last_penalized_word = word_number
	score_penalized.emit(penalty)
	if total_score < 0:
		state = State.GAME_OVER
		search_active = false
	changed.emit()
	if state == State.GAME_OVER:
		game_over.emit()


func next_word() -> void:
	if state == State.WORD_COMPLETE and not _deck.is_empty():
		if completed_words.size() == 1 and not _penalties_acknowledged and not child_mode:
			state = State.PENALTY_WARNING
			changed.emit()
			penalty_warning.emit()
		else:
			_start_word()


func acknowledge_penalties() -> void:
	if state != State.PENALTY_WARNING:
		return
	_penalties_acknowledged = true
	_start_word()


func expected_letter() -> String:
	if state != State.PLAYING:
		return ""
	return current_word.substr(letter_index, 1)


func make_letter_choices() -> Array[String]:
	var choices: Array[String] = []
	if state != State.PLAYING:
		return choices
	var target := expected_letter()
	var distractors: Array[String] = []
	for glyph in alphabet():
		if glyph != target:
			distractors.append(glyph)
	_shuffle(distractors)
	for i in range(LETTERS_PER_WAVE - 1):
		choices.append(distractors[i])
	choices.append(target)
	_shuffle(choices)
	return choices


func submit_letter(glyph: String) -> bool:
	if state != State.PLAYING:
		return false
	glyph = glyph.to_upper()
	if glyph.length() != 1 or not alphabet().contains(glyph):
		return false
	if glyph != expected_letter():
		_register_error()
		return false
	var earned := available_points()
	var saved_seconds := seconds_left
	total_score += earned
	word_score += earned
	search_active = false
	letter_search_elapsed = 0.0
	letter_index += 1
	letter_scored.emit(earned, saved_seconds)
	if letter_index < current_word.length():
		seconds_left = search_limit
	if letter_index == current_word.length():
		completed_words.append(current_word)
		state = State.SESSION_COMPLETE if _deck.is_empty() else State.WORD_COMPLETE
		changed.emit()
		word_finished.emit()
	else:
		changed.emit()
	return true


func is_translation_mode() -> bool:
	return study_mode == BANK.Mode.ROMANIAN


func alphabet() -> String:
	return BANK.alphabet_for(study_mode)


func word_count() -> int:
	return BANK.count_for(study_mode)


func set_child_mode(enabled: bool) -> void:
	child_mode = enabled
	if enabled and state == State.PENALTY_WARNING:
		acknowledge_penalties()
	else:
		changed.emit()



func export_progress() -> Dictionary:
	var snapshot := {"letter_search_elapsed": letter_search_elapsed, "entry_id": _entry_id, "deck": [], "completed": completed_words.duplicate(), "rng_seed": _rng.seed, "rng_state": _rng.state}
	for entry in _deck:
		snapshot.deck.append(entry.id)
	for key in PROGRESS_FIELDS:
		snapshot[key] = get(key)
	return snapshot


static func validate_search_elapsed(data: Dictionary) -> bool:
	# Optional for saves made before the hint delay was introduced.
	var value = data.get("letter_search_elapsed", 0.0)
	return (value is float or value is int) and is_finite(float(value)) and value >= 0.0 and value <= 1e12


static func validate_progress(data: Dictionary) -> bool:
	if not validate_search_elapsed(data): return false
	for key in ["state", "study_mode", "letter_index", "word_errors", "total_errors", "total_score", "word_score", "word_number", "last_penalty", "_last_penalized_word", "rng_seed", "rng_state"]:
		if not (data.get(key) is int):
			return false
	if data.study_mode not in [BANK.Mode.UKRAINIAN, BANK.Mode.ROMANIAN] or data.state < State.PLAYING or data.state > State.PENALTY_WARNING:
		return false
	if not (data.get("search_active") is bool) or not (data.get("_penalties_acknowledged") is bool) or not (data.get("deck") is Array) or not (data.get("completed") is Array):
		return false
	if not (data.get("seconds_left") is float or data.get("seconds_left") is int) or not is_finite(float(data.seconds_left)):
		return false
	var catalog := {}
	var answers := {}
	for entry in BANK.entries_for(data.study_mode):
		catalog[entry.id] = entry
		answers[entry.answer] = true
	if not (data.get("entry_id") is String) or not catalog.has(data.entry_id):
		return false
	var current: String = catalog[data.entry_id].answer
	var finished: bool = data.state in [State.WORD_COMPLETE, State.SESSION_COMPLETE, State.PENALTY_WARNING]
	if data.letter_index < 0 or data.letter_index > current.length() or (finished != (data.letter_index == current.length())):
		return false
	if data.word_errors < 0 or data.total_errors < data.word_errors or data.last_penalty < 0 or (data.state == State.GAME_OVER) != (data.total_score < 0):
		return false
	if data.search_active != (data.state == State.PLAYING):
		return false
	var used := {}
	for word in data.completed:
		if not (word is String) or not answers.has(word) or used.has(word):
			return false
		used[word] = true
	if finished:
		if data.completed.is_empty() or data.completed[-1] != current:
			return false
	else:
		if used.has(current):
			return false
		used[current] = true
	for id in data.deck:
		if not (id is String) or not catalog.has(id) or used.has(catalog[id].answer):
			return false
		used[catalog[id].answer] = true
	if used.size() != catalog.size():
		return false
	var number: int = data.completed.size() if finished else data.completed.size() + 1
	if data.word_number != number:
		return false
	var limit := maxf(10.0, INITIAL_SEARCH_SECONDS - (number - 1) * WORD_TIME_DECREASE)
	if data.seconds_left < 0.0 or data.seconds_left > limit or (data.state == State.PLAYING and data.seconds_left <= 0.0):
		return false
	if data.last_penalty == 0:
		if data._last_penalized_word != -1:
			return false
	elif data.last_penalty < ERROR_PENALTY or data._last_penalized_word < 2 or data._last_penalized_word > number:
		return false
	if data.state == State.SESSION_COMPLETE and not data.deck.is_empty():
		return false
	if data.state == State.WORD_COMPLETE and data.deck.is_empty():
		return false
	if data.state == State.PENALTY_WARNING and (number != 1 or data._penalties_acknowledged):
		return false
	return true


func import_progress(data: Dictionary) -> bool:
	if not validate_progress(data):
		return false
	letter_search_elapsed = data.get("letter_search_elapsed", 0.0)
	for key in PROGRESS_FIELDS:
		set(key, data[key])
	var catalog := {}
	for entry in BANK.entries_for(study_mode):
		catalog[entry.id] = entry
	_entry_id = data.entry_id
	current_word = catalog[_entry_id].answer
	prompt_word = catalog[_entry_id].prompt
	speech_id = _entry_id if is_translation_mode() else ""
	completed_words.assign(data.completed)
	_deck.clear()
	for id in data.deck:
		_deck.append(catalog[id])
	_rng.seed = data.rng_seed
	_rng.state = data.rng_state
	search_limit = maxf(10.0, INITIAL_SEARCH_SECONDS - (word_number - 1) * WORD_TIME_DECREASE)
	return true
