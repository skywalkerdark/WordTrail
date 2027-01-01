extends Node
const CONTENT_BANK = preload("res://data/words/course_bank.gd")
## Course records and wallet share one atomic save; all amounts are integer cents.
signal changed
signal save_failed(error: int)
const BANK = preload("res://data/words/course_bank.gd")
const FILE_JOB = preload("res://scripts/progress/progress_file_job.gd")
const VERSION := 1
const SHOP_INVENTORY_REVISION := 1
# TEMPORARY playtest access. Set false to restore purchases without a save migration.
const SHOP_TEST_ACCESS_ENABLED := true
const BONUS_COMPANIONS := ["rabbit","fawn","stag","arctic_fox","pink_rabbit","moon_fawn","golden_stag"]
const LOCATIONS = preload("res://data/locations/location_catalog.gd")
const COMPANIONS = preload("res://data/characters/companion_catalog.gd")
var shop_test_access_enabled := SHOP_TEST_ACCESS_ENABLED
var storage_path := "user://course.save"
var persist_enabled := not OS.get_cmdline_args().has("--script")
var profile: Dictionary = {}
var selection: Dictionary = {}
var browser_module := -1
var open_quiz_on_return := false
var _pending: Dictionary = {}
var _task := -1
var _job: RefCounted
var _write_failed := false
var _profile_migrated := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	profile = _empty_profile()
	if persist_enabled:
		_adopt_experimental_profile()
		reload_saved()


func _adopt_experimental_profile(previous: String = "user://server-course.save") -> void:
	if not CONTENT_BANK.service().enabled or FileAccess.file_exists(storage_path) or not FileAccess.file_exists(previous): return
	DirAccess.make_dir_recursive_absolute(storage_path.get_base_dir())
	DirAccess.copy_absolute(previous, storage_path)


func _empty_profile() -> Dictionary:
	var modules: Array = []
	for i in range(BANK.MODULES.size()):
		modules.append(_empty_module(i))
	return {"version": VERSION, "wallet": 0, "modules": modules,
		"shop_inventory_revision": SHOP_INVENTORY_REVISION,
		"owned_companions": [COMPANIONS.STARTER], "selected_companion": COMPANIONS.STARTER,
		"companion_starter": COMPANIONS.STARTER,
		"owned_locations": LOCATIONS.initial_owned(), "selected_location": LOCATIONS.DEFAULT}


func owns_companion(id: String) -> bool:
	return (shop_test_access_enabled and COMPANIONS.is_available(id)) or profile.get("owned_companions", [COMPANIONS.STARTER]).has(id)


func selected_companion() -> String:
	var id: String = profile.get("selected_companion", COMPANIONS.STARTER)
	if shop_test_access_enabled: id = profile.get("shop_test_companion", id)
	return id if COMPANIONS.is_available(id) and owns_companion(id) else COMPANIONS.STARTER


func purchase_companion(id: String) -> bool:
	var item := COMPANIONS.entry(id)
	if not COMPANIONS.is_available(id) or item.is_empty() or owns_companion(id) or profile.wallet < item.price:
		return false
	# Inventory, active appearance and wallet are saved in the same atomic profile.
	profile.wallet -= item.price
	profile.owned_companions.append(id)
	profile.selected_companion = id
	_commit()
	return true


func select_companion(id: String) -> bool:
	if not COMPANIONS.is_available(id) or not owns_companion(id) or COMPANIONS.entry(id).is_empty(): return false
	if selected_companion() == id: return true
	if shop_test_access_enabled: profile.shop_test_companion = id
	else: profile.selected_companion = id
	_commit()
	return true


func owns_location(id: String) -> bool:
	return (shop_test_access_enabled and not LOCATIONS.entry(id).is_empty()) or profile.get("owned_locations", LOCATIONS.initial_owned()).has(id)


func selected_location() -> String:
	var id: String = profile.get("selected_location", LOCATIONS.DEFAULT)
	if shop_test_access_enabled: id = profile.get("shop_test_location", id)
	return id if owns_location(id) and not LOCATIONS.entry(id).is_empty() else LOCATIONS.DEFAULT


func purchase_location(id: String) -> bool:
	var item := LOCATIONS.entry(id)
	if item.is_empty() or owns_location(id) or profile.wallet < item.price: return false
	profile.wallet -= item.price
	profile.owned_locations.append(id)
	profile.selected_location = id
	_commit()
	return true


func select_location(id: String) -> bool:
	if LOCATIONS.entry(id).is_empty() or not owns_location(id): return false
	if selected_location() == id: return true
	if shop_test_access_enabled: profile.shop_test_location = id
	else: profile.selected_location = id
	_commit()
	return true


func _empty_module(index: int) -> Dictionary:
	var order: Array = BANK.MODULES[index].words.duplicate()
	return {"order": order, "scores": {}, "active_slot": -1, "practice": false,
		"run": "", "attempt": _token(), "quiz": {}, "finished": false,
		"ever_completed": false, "best_paid": 0}


func _token() -> String:
	return "%d_%d" % [Time.get_ticks_usec(), randi()]


func unlocked(index: int) -> bool:
	return index >= 0 and index < BANK.MODULES.size() and (BANK.MODULES[index].get("unlock", "previous") == "open" or index == 0 or profile.modules[index - 1].ever_completed)


func module_total(index: int) -> int:
	var total := 0
	for value in profile.modules[index].scores.values():
		total += int(value)
	return total


func completed_count(index: int) -> int:
	return profile.modules[index].scores.size()


func can_start(index: int, slot: int) -> bool:
	if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id): return false
	if not unlocked(index) or slot < 0 or slot >= BANK.word_count(index):
		return false
	return true


func start_level(index: int, slot: int) -> bool:
	if not can_start(index, slot):
		return false
	var record: Dictionary = profile.modules[index]
	var id: String = record.order[slot]
	if record.has("bonus"): record.bonus.active = false
	record.active_slot = slot
	record.practice = record.finished
	record.run = _token()
	if not record.practice:
		record.scores.erase(id)
		record.quiz = {}
	selection = context(index)
	browser_module = index
	GameProgress.start_new()
	_commit()
	return true


func context(index: int) -> Dictionary:
	var record: Dictionary = profile.modules[index]
	if record.get("bonus",{}).get("active",false):
		var bonus: Dictionary = record.bonus
		var id: String = bonus.queue[bonus.cursor]
		var result := {"module":index,"slot":record.order.find(id),"entry_id":id,
			"run":bonus.run,"attempt":record.attempt,"practice":true,"bonus":true,
			"bonus_index":bonus.cursor,"bonus_queue":bonus.queue.duplicate()}
		if BANK.remote(): result.merge({"course_id": CONTENT_BANK.service().active_id, "module_id": BANK.module_id(index)})
		return result
	if record.active_slot < 0:
		return {}
	var result := {"module": index, "slot": record.active_slot, "entry_id": record.order[record.active_slot],
		"run": record.run, "attempt": record.attempt, "practice": record.practice}
	if BANK.remote(): result.merge({"course_id": CONTENT_BANK.service().active_id, "module_id": BANK.module_id(index)})
	return result


func matches(context_value: Dictionary) -> bool:
	var index = context_value.get("module", -1)
	return index is int and index >= 0 and index < BANK.MODULES.size() and context(index) == context_value


func finish_level(context_value: Dictionary, cents: int) -> bool:
	if not matches(context_value):
		return false
	var index: int = context_value.module
	var record: Dictionary = profile.modules[index]
	if context_value.get("bonus",false):
		var updated := false
		if not record.bonus.solved.has(context_value.entry_id):
			record.bonus.solved.append(context_value.entry_id)
			updated = true
		if bonus_completed(index) and _grant_bonus_companion(index): updated = true
		if updated: _commit()
		return true
	if not context_value.practice and not record.scores.has(context_value.entry_id):
		record.scores[context_value.entry_id] = clampi(cents, 0, roundi(BANK.max_points(index) * 100))
		_commit()
	return true


static func bonus_companion(index: int) -> String:
	if BANK.remote():
		var id: String = BANK.MODULES[index].get("bonus_reward_id", "") if BANK.MODULES[index].get("bonus_reward_id") != null else ""
		return id if COMPANIONS.is_available(id) else ""
	return BONUS_COMPANIONS[index] if index >= 0 and index < BONUS_COMPANIONS.size() else ""


func _grant_bonus_companion(index: int) -> bool:
	var id := bonus_companion(index)
	var bonus: Dictionary = profile.modules[index].bonus
	if id.is_empty() or bonus.get("reward_claimed",false): return false
	bonus.reward_new = not profile.get("owned_companions", [COMPANIONS.STARTER]).has(id)
	bonus.reward_claimed = true
	if bonus.reward_new: profile.owned_companions.append(id)
	# The caller commits completion and ownership in one atomic profile write.
	return true


func can_start_bonus(index: int) -> bool:
	if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id): return false
	return unlocked(index) and BANK.MODULES[index].get("bonus_enabled", true) and profile.modules[index].quiz.get("settled",false)


func bonus_targets(index: int) -> Array:
	if not can_start_bonus(index): return []
	var quiz: Dictionary = profile.modules[index].quiz
	var targets: Array = []
	for i in range(quiz.order.size()):
		if quiz.order[i] != quiz.answers[i]: targets.append(quiz.order[i])
	return targets


func bonus_completed(index: int) -> bool:
	var bonus: Dictionary = profile.modules[index].get("bonus",{})
	return not bonus.is_empty() and bonus.solved.size() == bonus.queue.size()


func start_bonus(index: int) -> bool:
	if not can_start_bonus(index): return false
	var record: Dictionary = profile.modules[index]
	var queue := bonus_targets(index)
	if queue.is_empty(): queue.append(record.order.pick_random())
	record.bonus = {"queue":queue,"cursor":0,"solved":[],"run":_token(),"active":true}
	selection = context(index)
	browser_module = index
	GameProgress.start_new()
	_commit()
	return true


func advance_bonus(context_value: Dictionary) -> bool:
	if not matches(context_value) or not context_value.get("bonus",false): return false
	var bonus: Dictionary = profile.modules[context_value.module].bonus
	if bonus.solved.size() != bonus.cursor + 1 or bonus.cursor + 1 >= bonus.queue.size(): return false
	bonus.cursor += 1
	bonus.run = _token()
	selection = context(context_value.module)
	GameProgress.start_new()
	_commit()
	return true


static func _validate_bonus(record: Dictionary) -> bool:
	if not record.has("bonus"): return true
	var bonus = record.bonus
	if not (bonus is Dictionary) or not record.quiz.get("settled",false): return false
	var queue = bonus.get("queue")
	if not (queue is Array) or queue.is_empty() or queue.size() > record.order.size(): return false
	var missed: Array = []
	var quiz: Dictionary = record.quiz
	if not (quiz.get("order") is Array) or not (quiz.get("answers") is Array) or quiz.order.size() != record.order.size() or quiz.answers.size() != record.order.size(): return false
	for i in range(record.order.size()):
		if quiz.order[i] != quiz.answers[i]: missed.append(quiz.order[i])
	if not missed.is_empty():
		if queue != missed: return false
	elif queue.size() != 1 or not record.order.has(queue[0]): return false
	if not (bonus.get("cursor") is int) or bonus.cursor < 0 or bonus.cursor >= queue.size(): return false
	if not (bonus.get("run") is String) or bonus.run.is_empty() or not (bonus.get("active") is bool): return false
	var solved = bonus.get("solved")
	return solved is Array and solved.size() in [bonus.cursor,bonus.cursor+1] and solved == queue.slice(0,solved.size())


func next_slot(index: int, after_slot: int = -1) -> int:
	var record: Dictionary = profile.modules[index]
	# Continue to the right, skipping completed words; wrap to earlier omissions.
	var start: int = clampi(after_slot + 1, 0, record.order.size()) % record.order.size()
	for offset in range(record.order.size()):
		var slot: int = (start + offset) % record.order.size()
		if not record.scores.has(record.order[slot]):
			return slot
	return -1


func restart_module(index: int) -> void:
	if not unlocked(index):
		return
	var previous: Dictionary = profile.modules[index]
	var fresh := _empty_module(index)
	fresh.ever_completed = previous.ever_completed
	fresh.best_paid = previous.best_paid
	profile.modules[index] = fresh
	selection = {}
	_clear_snapshot(index)
	_commit()


func reset_all() -> void:
	profile = _empty_profile()
	selection = {}
	browser_module = -1
	GameProgress.discard()
	_commit()


func _clear_snapshot(index: int) -> void:
	if GameProgress.has_save():
		var saved_context: Dictionary = GameProgress._latest.lesson.get("course", {})
		if saved_context.get("module", -1) == index:
			GameProgress.discard()


func begin_quiz(index: int) -> bool:
	if CONTENT_BANK.service().required_update_pending(CONTENT_BANK.service().active_id): return false
	if not unlocked(index) or completed_count(index) != BANK.word_count(index):
		return false
	var record: Dictionary = profile.modules[index]
	if not record.quiz.is_empty():
		return true
	var order: Array = record.order.duplicate()
	order.shuffle()
	var choices: Array = []
	for id in order:
		var distractors: Array = record.order.duplicate()
		distractors.erase(id)
		distractors.shuffle()
		var answers: Array = []
		var translations := {BANK.entry(id).answer: true}
		for candidate in distractors:
			var text: String = BANK.entry(candidate).answer
			if translations.has(text): continue
			answers.append(candidate)
			translations[text] = true
			if answers.size() == 3: break
		answers.append(id)
		answers.shuffle()
		choices.append(answers)
	record.quiz = {"order": order, "choices": choices, "answers": [], "settled": false, "correct": 0, "award": 0, "paid": 0}
	_commit()
	return true


func answer_quiz(index: int, answer: String) -> bool:
	var record: Dictionary = profile.modules[index]
	var quiz: Dictionary = record.quiz
	if quiz.is_empty() or quiz.settled or quiz.answers.size() >= record.order.size():
		return false
	var question: int = quiz.answers.size()
	if not quiz.choices[question].has(answer):
		return false
	quiz.answers.append(answer)
	if quiz.order[question] == answer:
		quiz.correct += 1
	if quiz.answers.size() == record.order.size():
		# Settlement and the paid high-water mark are persisted in ONE transaction.
		quiz.award = roundi(module_total(index) * BANK.test_multiplier(quiz.correct, record.order.size()))
		quiz.paid = maxi(0, quiz.award - int(record.best_paid))
		profile.wallet += quiz.paid
		record.best_paid = maxi(record.best_paid, quiz.award)
		record.ever_completed = true
		record.finished = true
		quiz.settled = true
		selection = {}
	_commit()
	return true


func _commit() -> void:
	if CONTENT_BANK.service().enabled: _store_course_records()
	_write_failed = false
	if persist_enabled:
		_pending = profile.duplicate(true)
		if _task < 0:
			_start_write()
	changed.emit()


func _start_write() -> void:
	_job = FILE_JOB.new()
	_job.path = ProjectSettings.globalize_path(storage_path)
	_job.payload = _pending
	_pending = {}
	_task = WorkerThreadPool.add_task(_job.write)


func _finish_write() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var error: int = _job.result
	_task = -1
	_job = null
	_write_failed = error != OK
	if error != OK:
		_pending = profile.duplicate(true)
		save_failed.emit(error)
		push_warning("Course save failed: " + error_string(error))


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_write()
	if _task < 0 and not _pending.is_empty() and not _write_failed:
		_start_write()
	# A failed write is retried on the next user change or explicit flush.


func flush() -> void:
	if _task >= 0:
		_finish_write()
	if not _pending.is_empty():
		_start_write()
		_finish_write()


func reload_saved() -> bool:
	flush()
	_profile_migrated = false
	var saved := _read(storage_path)
	if saved.is_empty():
		saved = _read(storage_path + ".bak")
	profile = _empty_profile() if saved.is_empty() else saved
	# Upgrade already completed bonuses without replaying or changing the wallet.
	for index in range(BANK.MODULES.size()):
		if bonus_completed(index) and _grant_bonus_companion(index): _profile_migrated = true
	selection = {}
	if CONTENT_BANK.service().enabled: GameProgress.select_server_course(CONTENT_BANK.service().active_id)
	if _profile_migrated: _commit()
	else: changed.emit()
	return not saved.is_empty()


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1048576:
		return {}
	var value = file.get_var(false)
	if value is Dictionary and CONTENT_BANK.service().enabled:
		var id: String = value.get("active_course_id", "uk-ro")
		if not CONTENT_BANK.service().restore_profile_course(id) and value.has("active_course_id"):
			return {}
		_reconcile_records(value)
	if not (value is Dictionary) or not validate(value): return {}
	# Scores and quizzes use word IDs. Only the displayed slot of an active word moves.
	for index in range(BANK.MODULES.size()):
		var record: Dictionary = value.modules[index]
		var fixed_order: Array = BANK.MODULES[index].words
		if record.order == fixed_order: continue
		var active_id: String = record.order[record.active_slot] if record.active_slot >= 0 else ""
		record.order = fixed_order.duplicate()
		if not active_id.is_empty(): record.active_slot = record.order.find(active_id)
		_profile_migrated = true
	# Version-one saves before the shop keep all course progress and their wallet.
	if not value.has("owned_companions"):
		value.owned_companions = [COMPANIONS.STARTER]
		value.selected_companion = COMPANIONS.STARTER
	elif not value.has("companion_starter"):
		# Upgrade the old free fawn once; retain every acquired friend and point.
		if not value.owned_companions.has(COMPANIONS.STARTER):
			value.owned_companions.append(COMPANIONS.STARTER)
		if value.selected_companion == "fawn":
			value.selected_companion = COMPANIONS.STARTER
	value.companion_starter = COMPANIONS.STARTER
	# Retain historical purchases and course data; archived appearances cannot play.
	if not COMPANIONS.is_available(value.selected_companion):
		value.selected_companion = COMPANIONS.STARTER
	if not value.has("owned_locations"):
		value.owned_locations = LOCATIONS.initial_owned()
		value.selected_location = LOCATIONS.DEFAULT
	else:
		for id in LOCATIONS.initial_owned():
			if not value.owned_locations.has(id): value.owned_locations.append(id)
	if value.get("shop_inventory_revision", 0) < SHOP_INVENTORY_REVISION:
		# End the all-owned playtest once. Course, wallet and session data survive.
		value.owned_companions = [COMPANIONS.STARTER]
		value.selected_companion = COMPANIONS.STARTER
		value.owned_locations = LOCATIONS.initial_owned()
		value.selected_location = LOCATIONS.DEFAULT
		value.shop_inventory_revision = SHOP_INVENTORY_REVISION
		_profile_migrated = true
	return value


static func validate(data: Dictionary) -> bool:
	if data.get("version") != VERSION or not (data.get("wallet") is int) or data.wallet < 0 or not (data.get("modules") is Array) or data.modules.size() != BANK.MODULES.size():
		return false
	for key in ["shop_test_companion", "shop_test_location"]:
		if data.has(key) and not (data[key] is String): return false
	if data.has("shop_inventory_revision"):
		var revision = data.shop_inventory_revision
		if not (revision is int) or revision < 0 or revision > SHOP_INVENTORY_REVISION: return false
	if data.has("owned_companions") or data.has("selected_companion"):
		var owned = data.get("owned_companions")
		if not (owned is Array) or owned.is_empty() or owned.size() > COMPANIONS.ENTRIES.size(): return false
		var seen_companions := {}
		for id in owned:
			if not (id is String) or COMPANIONS.entry(id).is_empty() or seen_companions.has(id): return false
			seen_companions[id] = true
		var legacy_starter := not data.has("companion_starter") and seen_companions.has("fawn")
		if not (seen_companions.has(COMPANIONS.STARTER) or legacy_starter) or not (data.get("selected_companion") is String) or not seen_companions.has(data.selected_companion): return false
	if data.has("companion_starter") and (data.companion_starter != COMPANIONS.STARTER or not data.has("owned_companions")): return false
	if data.has("owned_locations") or data.has("selected_location"):
		var owned = data.get("owned_locations")
		if not (owned is Array) or owned.is_empty() or owned.size() > LOCATIONS.ENTRIES.size(): return false
		var seen_locations := {}
		for id in owned:
			if not (id is String) or LOCATIONS.entry(id).is_empty() or seen_locations.has(id): return false
			seen_locations[id] = true
		if not seen_locations.has(LOCATIONS.DEFAULT) or not (data.get("selected_location") is String) or not seen_locations.has(data.selected_location): return false
	for i in range(BANK.MODULES.size()):
		var record = data.modules[i]
		if not (record is Dictionary) or not (record.get("order") is Array) or record.order.size() != BANK.word_count(i) or not (record.get("scores") is Dictionary):
			return false
		var seen := {}
		for id in record.order:
			if not (id is String) or not BANK.MODULES[i].words.has(id) or seen.has(id):
				return false
			seen[id] = true
		for id in record.scores:
			if not seen.has(id) or not (record.scores[id] is int) or record.scores[id] < 0 or record.scores[id] > roundi(BANK.max_points(i) * 100):
				return false
		if not (record.get("active_slot") is int) or record.active_slot < -1 or record.active_slot >= BANK.word_count(i) or not (record.get("run") is String) or not (record.get("attempt") is String) or record.attempt.is_empty():
			return false
		for key in ["practice", "finished", "ever_completed"]:
			if not (record.get(key) is bool):
				return false
		if not (record.get("best_paid") is int) or record.best_paid < 0 or record.best_paid > (1000000000 if BANK.remote() else roundi(BANK.max_points(i) * 2000)) or not (record.get("quiz") is Dictionary):
			return false
		if not _validate_bonus(record): return false
		var bonus: Dictionary = record.get("bonus",{})
		if bonus.has("reward_claimed") or bonus.has("reward_new"):
			if bonus.get("reward_claimed") != true or not (bonus.get("reward_new") is bool) or bonus.solved.size() != bonus.queue.size(): return false
			var reward := bonus_companion(i)
			if reward.is_empty() or not data.get("owned_companions",[]).has(reward): return false
		var q: Dictionary = record.quiz
		if q.is_empty():
			if record.finished: return false
			continue
		if record.scores.size() != record.order.size() or not (q.get("order") is Array) or q.order.size() != record.order.size() or not (q.get("choices") is Array) or q.choices.size() != record.order.size() or not (q.get("answers") is Array) or q.answers.size() > record.order.size():
			return false
		var questions := {}
		var correct := 0
		for j in range(record.order.size()):
			var id = q.order[j]
			if not (id is String) or not seen.has(id) or questions.has(id) or not (q.choices[j] is Array) or q.choices[j].size() != 4:
				return false
			questions[id] = true
			var distinct := {}
			for option in q.choices[j]:
				if not seen.has(option) or distinct.has(option): return false
				distinct[option] = true
			if not distinct.has(id): return false
			if j < q.answers.size():
				if not distinct.has(q.answers[j]): return false
				if q.answers[j] == id: correct += 1
		if not (q.get("correct") is int) or q.correct != correct or not (q.get("settled") is bool) or q.settled != (q.answers.size() == record.order.size()) or record.finished != q.settled:
			return false
		for key in ["award", "paid"]:
			if not (q.get(key) is int) or q[key] < 0: return false
		if q.settled:
			var sum := 0
			for value in record.scores.values(): sum += value
			if q.award != roundi(sum * BANK.test_multiplier(correct, record.order.size())) or q.paid > q.award or record.best_paid < q.award or not record.ever_completed:
				return false
	return true


static func money(cents: int) -> String:
	return ("%.2f" % (cents / 100.0)).replace(".", ",")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		flush()


func _exit_tree() -> void:
	flush()


func _definition(index: int) -> Dictionary:
	var ids: Array = BANK.MODULES[index].words.duplicate()
	ids.sort()
	var multipliers: Array = []
	for correct in range(BANK.word_count(index) + 1): multipliers.append(BANK.test_multiplier(correct, BANK.word_count(index)))
	return {"words": ids, "max": BANK.max_points(index), "reward": bonus_companion(index), "bonus": BANK.MODULES[index].get("bonus_enabled", true), "multipliers": multipliers}

func _store_course_records() -> void:
	if not profile.has("saved_courses"): profile.saved_courses = {}
	var records := {}
	for i in range(profile.modules.size()):
		var record: Dictionary = profile.modules[i].duplicate(true)
		record["definition"] = _definition(i)
		records[BANK.module_id(i)] = record
	profile.saved_courses[CONTENT_BANK.service().active_id] = records
	profile.active_course_id = CONTENT_BANK.service().active_id
	profile.module_ids = []
	for i in range(BANK.MODULES.size()): profile.module_ids.append(BANK.module_id(i))

func _reconcile_records(value: Dictionary) -> void:
	var saved: Dictionary = value.get("saved_courses", {}).get(CONTENT_BANK.service().active_id, {})
	# Existing Romanian saves use the same m01..m10 and word IDs as the imported course.
	if saved.is_empty():
		for i in range(value.get("modules", []).size()):
			var ids: Array = value.get("module_ids", [])
			var key := str(ids[i]) if i < ids.size() else "m%02d" % (i + 1)
			saved[key] = value.modules[i]
	var records: Array = []
	for i in range(BANK.MODULES.size()):
		var fresh := _empty_module(i)
		var old: Dictionary = saved.get(BANK.module_id(i), {})
		if not old.is_empty():
			var changed_definition: bool = old.get("definition", _definition(i)) != _definition(i)
			var current_ids: Array = BANK.MODULES[i].words
			var same_words: bool = old.get("order", []).size() == current_ids.size()
			for id in current_ids:
				if not old.get("order", []).has(id): same_words = false
			if same_words and not changed_definition:
				fresh = old.duplicate(true)
				var active_word: String = fresh.order[fresh.active_slot] if fresh.active_slot >= 0 else ""
				fresh.order = current_ids.duplicate()
				fresh.active_slot = fresh.order.find(active_word) if not active_word.is_empty() else -1
			else:
				for id in current_ids:
					if old.get("scores", {}).has(id): fresh.scores[id] = mini(int(old.scores[id]), roundi(BANK.max_points(i) * 100))
				fresh.best_paid = int(old.get("best_paid", 0))
				fresh.ever_completed = old.get("ever_completed", false)
			records.append(fresh)
		else: records.append(fresh)
	value.modules = records

func select_server_course(id: String) -> bool:
	if not CONTENT_BANK.service().enabled: return false
	_store_course_records()
	if not CONTENT_BANK.service().activate(id): return false
	# A new course never inherits another course's slots; only the wallet is shared.
	var view := profile.duplicate(true)
	view.modules = []
	_reconcile_records(view)
	profile = view
	selection = {}
	browser_module = -1
	GameProgress.select_server_course(id)
	_commit()
	return true
