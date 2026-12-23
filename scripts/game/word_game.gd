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
enum State { PLAYING, WORD_COMPLETE, SESSION_COMPLETE, GAME_OVER, PENALTY_WARNING }

@export var lesson_seed: int = 0
@export var study_mode: int = BANK.Mode.UKRAINIAN
@export var child_mode := true
var prompt_word := ""
var speech_id := ""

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
	current_word = entry.answer
	prompt_word = entry.prompt
	speech_id = entry.id if is_translation_mode() else ""
	letter_index = 0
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
