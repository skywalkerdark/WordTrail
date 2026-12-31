extends "res://scripts/game/word_game.gd"
## Course play changes Romanian rules only; the original lesson remains available.
const SENTENCES = preload("res://data/words/romanian_sentences.gd")
const COURSE_BANK = preload("res://data/words/course_bank.gd")
@onready var _course_progress = get_node("/root/CourseProgress")
var course: Dictionary = {}
var _clock_started := false
var _expired := false


func is_course() -> bool:
	return not course.is_empty()


func is_bonus() -> bool:
	return course.get("bonus",false)


func sentence() -> Dictionary:
	return COURSE_BANK.sentence(_entry_id) if is_bonus() else {}


func expected_letter() -> String:
	return current_word if is_bonus() and state == State.PLAYING else super.expected_letter()


func make_letter_choices() -> Array[String]:
	if not is_bonus(): return super.make_letter_choices()
	var choices: Array[String] = []
	if state == State.PLAYING:
		for id in COURSE_BANK.MODULES[course.module].words: choices.append(COURSE_BANK.entry(id).answer)
		_shuffle(choices)
	return choices


func start_session() -> void:
	course = _course_progress.selection.duplicate(true)
	if not is_course():
		super.start_session()
		return
	study_mode = BANK.Mode.ROMANIAN
	if lesson_seed == 0: _rng.randomize()
	else: _rng.seed = lesson_seed
	var entry: Dictionary = COURSE_BANK.entry(course.entry_id)
	_entry_id = entry.id
	current_word = entry.answer
	prompt_word = COURSE_BANK.sentence(entry.id).uk if is_bonus() else entry.prompt
	speech_id = entry.id
	letter_index = 0
	letter_search_elapsed = 0.0
	word_errors = 0
	total_errors = 0
	word_score = 0
	total_score = _course_progress.module_total(course.module)
	word_number = course.bonus_index + 1 if is_bonus() else course.slot + 1
	completed_words.clear()
	for id in (_course_progress.profile.modules[course.module].bonus.solved if is_bonus() else _course_progress.profile.modules[course.module].scores):
		completed_words.append(COURSE_BANK.entry(id).answer)
	search_limit = COURSE_BANK.time_limit(course.module)
	seconds_left = search_limit
	_clock_started = false
	_expired = false
	search_active = false
	state = State.PLAYING
	word_started.emit()
	changed.emit()


func begin_search() -> void:
	if not is_course():
		super.begin_search()
		return
	_clock_started = true
	search_active = state == State.PLAYING
	timer_changed.emit()


func advance_time(delta: float) -> void:
	if not is_course():
		super.advance_time(delta)
		return
	if state != State.PLAYING or not _clock_started or not search_active or delta <= 0.0 or get_tree().paused:
		return
	letter_search_elapsed += delta
	if is_bonus(): return
	seconds_left = maxf(0.0, seconds_left - delta)
	timer_changed.emit()
	if seconds_left == 0.0 and not _expired:
		_expired = true
		# Time controls the reward, not whether the child can finish learning.
		letter_timed_out.emit()


func available_points() -> int:
	if not is_course(): return super.available_points()
	if is_bonus(): return 0
	return roundi(COURSE_BANK.max_points(course.module) * 100.0 * clampf(seconds_left / search_limit, 0.0, 1.0))


func score_multiplier() -> float:
	return 1.0 if is_course() else super.score_multiplier()


func next_penalty() -> int:
	return 0 if is_course() else super.next_penalty()


func _register_error() -> void:
	if not is_course():
		super._register_error()
		return
	word_errors += 1
	total_errors += 1
	score_penalized.emit(0)
	changed.emit()


func submit_letter(glyph: String) -> bool:
	if not is_course(): return super.submit_letter(glyph)
	if state != State.PLAYING: return false
	glyph = glyph.to_upper()
	if is_bonus():
		var valid_word := false
		for id in COURSE_BANK.MODULES[course.module].words:
			if COURSE_BANK.entry(id).answer == glyph: valid_word = true; break
		if not valid_word: return false
		if glyph != current_word:
			_register_error()
			return false
		letter_index = current_word.length()
		letter_search_elapsed = 0.0
		word_score = 0
		_course_progress.finish_level(course,0)
		completed_words.append(current_word)
		state = State.SESSION_COMPLETE if word_number == word_count() else State.WORD_COMPLETE
		search_active = false
		letter_scored.emit(0,seconds_left)
		changed.emit()
		word_finished.emit()
		return true
	if glyph.length() != 1 or not alphabet().contains(glyph): return false
	if glyph != expected_letter():
		_register_error()
		return false
	letter_search_elapsed = 0.0
	letter_index += 1
	var complete := letter_index == current_word.length()
	if complete:
		word_score = available_points()
		_course_progress.finish_level(course, word_score)
		total_score = _course_progress.module_total(course.module)
		if not completed_words.has(current_word): completed_words.append(current_word)
		state = State.SESSION_COMPLETE if _course_progress.completed_count(course.module) == COURSE_BANK.word_count(course.module) else State.WORD_COMPLETE
		search_active = false
	# Existing animation/audio hooks remain; points are awarded only for a word.
	letter_scored.emit(word_score if complete else 0, seconds_left)
	changed.emit()
	if complete: word_finished.emit()
	return true


func word_count() -> int:
	return course.bonus_queue.size() if is_bonus() else COURSE_BANK.word_count(course.module) if is_course() else super.word_count()


func next_word() -> void:
	if not is_course():
		super.next_word()
		return
	if is_bonus():
		if state == State.WORD_COMPLETE and _course_progress.advance_bonus(course):
			var errors := total_errors
			start_session()
			total_errors = errors
			changed.emit()
		return
	if course.practice or state not in [State.WORD_COMPLETE, State.SESSION_COMPLETE]: return
	var slot: int = _course_progress.next_slot(course.module, course.slot)
	if slot >= 0 and _course_progress.start_level(course.module, slot):
		start_session()


func export_progress() -> Dictionary:
	if not is_course(): return super.export_progress()
	return {"course": course.duplicate(true), "state": state, "study_mode": study_mode,
		"entry_id": _entry_id, "letter_index": letter_index, "word_errors": word_errors,
		"total_errors": total_errors, "word_score": word_score, "total_score": total_score,
		"seconds_left": seconds_left, "search_active": search_active,
		"letter_search_elapsed": letter_search_elapsed, "clock_started": _clock_started, "expired": _expired,
		"rng_seed": _rng.seed, "rng_state": _rng.state}


static func validate_course(data: Dictionary) -> bool:
	if not validate_search_elapsed(data): return false
	var context_value = data.get("course")
	if not (context_value is Dictionary): return false
	if not context_value.get("module") is int or context_value.module < 0 or context_value.module >= COURSE_BANK.MODULES.size(): return false
	if not context_value.get("slot") is int or context_value.slot < 0 or context_value.slot >= COURSE_BANK.word_count(context_value.module): return false
	if context_value.has("course_id") and context_value.course_id != COURSE_BANK.service().active_id: return false
	for key in ["entry_id", "run", "attempt"]:
		if not (context_value.get(key) is String) or context_value[key].is_empty(): return false
	if not (context_value.get("practice") is bool) or not COURSE_BANK.MODULES[context_value.module].words.has(context_value.entry_id): return false
	var bonus = context_value.get("bonus",false)
	if not (bonus is bool): return false
	if bonus:
		var queue = context_value.get("bonus_queue")
		var cursor = context_value.get("bonus_index")
		if not (queue is Array) or queue.is_empty() or queue.size() > COURSE_BANK.word_count(context_value.module) or not (cursor is int) or cursor < 0 or cursor >= queue.size(): return false
		var seen := {}
		for id in queue:
			if not (id is String) or not COURSE_BANK.MODULES[context_value.module].words.has(id) or seen.has(id): return false
			seen[id] = true
		if queue[cursor] != context_value.entry_id or not context_value.practice: return false
	if data.get("study_mode") != BANK.Mode.ROMANIAN or data.get("entry_id") != context_value.entry_id: return false
	for key in ["state", "letter_index", "word_errors", "total_errors", "word_score", "total_score", "rng_seed", "rng_state"]:
		if not (data.get(key) is int): return false
	if data.state not in [State.PLAYING, State.WORD_COMPLETE, State.SESSION_COMPLETE]: return false
	var length: int = COURSE_BANK.entry(context_value.entry_id).answer.length()
	if bonus and data.letter_index not in [0,length]: return false
	if data.letter_index < 0 or data.letter_index > length or (data.state != State.PLAYING) != (data.letter_index == length): return false
	for key in ["search_active", "clock_started", "expired"]:
		if not (data.get(key) is bool): return false
	var seconds = data.get("seconds_left")
	if not (seconds is float or seconds is int) or not is_finite(float(seconds)) or seconds < 0.0 or seconds > COURSE_BANK.time_limit(context_value.module): return false
	if data.word_errors < 0 or data.total_errors < data.word_errors or data.total_score < 0 or data.word_score < 0 or data.word_score > roundi(COURSE_BANK.max_points(context_value.module) * 100): return false
	if data.search_active != (data.state == State.PLAYING) or not data.clock_started or data.expired != (seconds == 0.0): return false
	if bonus:
		if data.word_score != 0: return false
		if data.state != State.PLAYING and data.state != (State.SESSION_COMPLETE if context_value.bonus_index+1 == context_value.bonus_queue.size() else State.WORD_COMPLETE): return false
	if data.state == State.PLAYING and data.word_score != 0: return false
	return true


func import_progress(data: Dictionary) -> bool:
	if not data.has("course"):
		course = {}
		return super.import_progress(data)
	if not validate_course(data) or not _course_progress.matches(data.course): return false
	course = data.course.duplicate(true)
	letter_search_elapsed = data.get("letter_search_elapsed", 0.0)
	for key in ["state", "study_mode", "letter_index", "word_errors", "total_errors", "word_score", "seconds_left", "search_active"]:
		set(key, data[key])
	_entry_id = data.entry_id
	var entry: Dictionary = COURSE_BANK.entry(_entry_id)
	current_word = entry.answer
	prompt_word = COURSE_BANK.sentence(entry.id).uk if is_bonus() else entry.prompt
	speech_id = entry.id
	search_limit = COURSE_BANK.time_limit(course.module)
	word_number = course.bonus_index + 1 if is_bonus() else course.slot + 1
	# Reconcile the two asynchronous files after a process kill between writes.
	# A completed word in either matching record wins; settlement is idempotent.
	var record: Dictionary = _course_progress.profile.modules[course.module]
	if state != State.PLAYING:
		_course_progress.finish_level(course, word_score)
	elif is_bonus() and record.bonus.solved.has(_entry_id):
		letter_index = current_word.length()
		state = State.SESSION_COMPLETE if word_number == word_count() else State.WORD_COMPLETE
		search_active = false
	elif not course.practice and record.scores.has(_entry_id):
		letter_index = current_word.length()
		word_score = record.scores[_entry_id]
		state = State.SESSION_COMPLETE if record.scores.size() == COURSE_BANK.word_count(course.module) else State.WORD_COMPLETE
		search_active = false
	total_score = _course_progress.module_total(course.module)
	completed_words.clear()
	for id in (_course_progress.profile.modules[course.module].bonus.solved if is_bonus() else _course_progress.profile.modules[course.module].scores):
		completed_words.append(COURSE_BANK.entry(id).answer)
	_clock_started = data.clock_started
	_expired = data.expired
	_rng.seed = data.rng_seed
	_rng.state = data.rng_state
	return true
