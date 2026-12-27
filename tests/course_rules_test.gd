extends SceneTree
const BANK = preload("res://data/words/romanian_bank.gd")
const RULES = preload("res://scripts/game/module_lesson.gd")
var checks := 0
var failures := 0
var course: Node

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func fill(index: int, fraction: float) -> void:
	for slot in range(10):
		check(course.start_level(index, slot), "A module must unlock its next level.")
		check(course.finish_level(course.selection, roundi(BANK.max_points(index) * 100 * fraction)), "A completed word must be recorded.")

func quiz(index: int, correct: int) -> void:
	check(course.begin_quiz(index), "All ten words unlock the final test.")
	for number in range(10):
		var q: Dictionary = course.profile.modules[index].quiz
		var id: String = q.order[number]
		var answer := id
		if number >= correct:
			for other in q.choices[number]:
				if other != id: answer = other; break
		check(course.answer_quiz(index, answer), "The quiz must accept exactly one answer to each question.")

func _run() -> void:
	course = root.get_node("CourseProgress")
	check(not course.persist_enabled, "Tests must not write the player's real course.")
	course.storage_path = "res://.godot/verification/course-test.save"
	course.persist_enabled = true
	course.reset_all()
	var catalog := {}
	for i in range(10):
		check(BANK.MODULES[i].words.size() == 10, "Each of ten modules must contain exactly ten words.")
		for id in BANK.MODULES[i].words:
			check(not catalog.has(id) and not BANK.entry(id).is_empty(), "The course must contain 100 distinct stable word IDs.")
			catalog[id] = true
		check(is_equal_approx(BANK.time_limit(i), 300.0 - i * 240.0 / 9), "Word deadlines must be evenly spaced from 300 to 60 seconds.")
		check(is_equal_approx(BANK.max_points(i), 5.0 + i * 20.0 / 9), "Maximum rewards must be evenly spaced from 5 to 25 points.")
	check(catalog.size() == 100 and BANK.ENTRIES.size() == 100, "Exactly 100 words must be playable.")
	check(not course.start_level(1, 0) and course.can_start(0, 2) and course.can_start(0, 9), "Locked modules must reject requests while every word in the open module is available.")
	check(not course.begin_quiz(0), "The test must stay locked until every word is complete.")
	var order: Array = course.profile.modules[0].order.duplicate()
	check(course.start_level(0, 0), "The first word must be available.")
	var stale: Dictionary = course.selection.duplicate(true)
	var lesson = RULES.new()
	root.add_child(lesson)
	lesson.set_physics_process(false)
	lesson.start_session()
	check(lesson.is_course() and lesson.search_limit == 300 and lesson.total_score == 0, "Course context must select a single timed word.")
	lesson.begin_search()
	check(lesson.available_points() == 500, "A zero-second solve yields the full 5-point maximum, in cents.")
	lesson.advance_time(150)
	check(lesson.available_points() == 250, "Half the word time must leave half the reward.")
	var expected: String = lesson.expected_letter()
	lesson.submit_letter(expected)
	check(lesson.seconds_left == 150 and lesson.word_score == 0 and course.module_total(0) == 0, "Picking a letter must neither reset time nor award word points early.")
	lesson.begin_search()
	check(lesson.seconds_left == 150, "Rebuilding a wave must retain the word deadline.")
	lesson.advance_time(90)
	check(lesson.available_points() == 100, "Using 80 percent of the word time must leave 20 percent of its reward.")
	paused = true
	lesson.advance_time(30)
	check(lesson.seconds_left == 60, "Pausing must freeze the word deadline.")
	paused = false
	lesson.advance_time(60)
	var target: String = lesson.expected_letter()
	var wrong := "A" if target != "A" else "B"
	lesson.submit_letter(wrong)
	check(lesson.seconds_left == 0 and lesson.available_points() == 0 and lesson.state == RULES.State.PLAYING and lesson.word_errors == 1 and lesson.total_score == 0, "Timeouts and mistakes must allow continued play at zero reward without a negative balance.")
	while lesson.state == RULES.State.PLAYING: lesson.submit_letter(lesson.expected_letter())
	check(course.completed_count(0) == 1 and course.module_total(0) == 0, "A word finished after timeout must still complete its level.")
	check(RULES.validate_course(lesson.export_progress()), "A zero-reward completion must survive serialization.")
	check(course.profile.modules[0].order == order, "Completed words must keep their original slot.")
	var complete_snapshot: Dictionary = lesson.export_progress()
	course.profile.modules[0].scores.erase(lesson.course.entry_id)
	var restored = RULES.new()
	root.add_child(restored)
	restored.set_physics_process(false)
	check(restored.import_progress(complete_snapshot) and course.completed_count(0) == 1, "A completion snapshot must repair a profile write interrupted by process termination.")
	course.start_level(0, 0)
	restored.start_session()
	restored.begin_search()
	var playing_snapshot: Dictionary = restored.export_progress()
	course.finish_level(course.selection, 300)
	check(restored.import_progress(playing_snapshot) and restored.state == RULES.State.WORD_COMPLETE and restored.word_score == 300, "A completed profile record must win over an older matching in-progress world snapshot.")
	restored.free()

	check(course.start_level(0, 0), "A completed level can be replayed before settlement.")
	check(not course.finish_level(stale, 500), "An obsolete run token must not award a second result.")
	course.finish_level(course.selection, 400)
	check(course.module_total(0) == 400, "Replaying must replace, not add to, a level reward.")
	course.start_level(0, 0)
	check(course.module_total(0) == 0 and course.completed_count(0) == 0, "Launching a replay must immediately remove the old provisional award.")
	course.finish_level(course.selection, 500)
	for slot in range(1, 10):
		course.start_level(0, slot)
		course.finish_level(course.selection, 500)
	check(course.module_total(0) == 5000 and course.profile.wallet == 0, "The word awards must stay provisional until the test finishes.")
	course.begin_quiz(0)
	var q: Dictionary = course.profile.modules[0].quiz
	var question_order: Array = q.order.duplicate()
	for i in range(4): course.answer_quiz(0, q.order[i])
	course.flush()
	var saved: Dictionary = course.profile.duplicate(true)
	check(course.validate(saved), "A partially answered quiz must be valid persisted course data.")
	course.profile = course._empty_profile()
	check(course.reload_saved() and course.profile == saved, "Disk reload must preserve order, scores, answers, and the wallet exactly.")
	q = course.profile.modules[0].quiz
	check(q.order == question_order and q.answers.size() == 4, "Reopening a test must continue its original questions without duplicates.")
	for i in range(4, 10): course.answer_quiz(0, q.order[i])
	check(course.profile.wallet == 10000 and q.correct == 10 and q.award == 10000 and course.unlocked(1), "Ten correct answers must double the module reward and unlock the next module.")
	check(not course.answer_quiz(0, q.order[9]) and course.profile.wallet == 10000, "A settled quiz must never pay twice.")
	course.flush()
	course.reload_saved()
	course.begin_quiz(0)
	check(course.profile.wallet == 10000 and course.profile.modules[0].quiz.settled, "Reopening a settled test after a disk reload must not pay again.")
	var total: int = course.module_total(0)
	course.start_level(0, 0)
	check(course.selection.practice, "Settled modules must expose individual levels as training.")
	course.finish_level(course.selection, 0)
	check(course.module_total(0) == total and course.profile.wallet == 10000, "Training must not alter settled module points or the wallet.")
	course.restart_module(0)
	check(course.completed_count(0) == 0 and course.profile.wallet == 10000 and course.profile.modules[0].best_paid == 10000 and course.unlocked(1), "Resetting a module must clear its attempt while retaining paid history and unlocked modules.")
	fill(0, 0.5)
	quiz(0, 5)
	check(course.profile.modules[0].quiz.award == 2500 and course.profile.wallet == 10000, "A lower repeated result must not deduct or re-award wallet points.")
	course.restart_module(0)
	fill(0, 1.0)
	quiz(0, 0)
	check(course.profile.modules[0].quiz.award == 2500 and course.profile.wallet == 10000, "Zero correct answers must multiply the module points by one half.")
	# Complete each difficulty and verify cross-module payouts and profile invariants.
	for i in range(1, 10):
		fill(i, 0.8)
		quiz(i, 10)
		check(course.validate(course.profile), "Every settled module must satisfy the persisted invariants.")
	course.restart_module(1)
	var wallet: int = course.profile.wallet
	var best: int = course.profile.modules[1].best_paid
	fill(1, 1.0)
	quiz(1, 10)
	check(course.profile.wallet == wallet + course.profile.modules[1].quiz.award - best, "An improved repeat may pay only the positive difference over its paid record.")
	var broken: Dictionary = course.profile.duplicate(true)
	broken.modules[0].order[0] = broken.modules[0].order[1]
	check(not course.validate(broken), "Malformed duplicate word slots must be rejected.")
	course.reset_all()
	course.flush()
	check(course.reload_saved() and course.profile.wallet == 0 and course.completed_count(0) == 0 and not course.unlocked(1), "Full reset must also clear the wallet, records, and module unlocks.")
	lesson.free()
	print("COURSE RULE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
