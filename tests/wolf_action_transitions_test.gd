extends "res://tests/wolf_transitions_test.gd"
## Repeated actions, complete boredom cycles, and all airborne dance entry phases.
func preparation_frames(mode: String, phase: int) -> int:
	if mode == "jump": return [10, 27, 43][phase]
	if mode == "bored": return [80, 130, 170][phase]
	if mode == "sniff" and phase == 2: return 150
	return super.preparation_frames(mode, phase)

func observation_frames(mode: String) -> int:
	return 190 if mode == "party" else super.observation_frames(mode)

func report_name() -> String:
	return "wolf-action-transitions"

func metric(label: String) -> Dictionary:
	return {"case": label, "phase": 0, "joint": 0.0, "body": 0.0, "point": 0.0, "model": 0.0, "bone": "", "api_joint": 0.0, "api_model": 0.0}

func run_scenarios() -> void:
	for phase in range(3):
		for pair in [["jump", "party"], ["sniff", "sniff"], ["party", "party"], ["bored", "run"], ["bored", "jump"]]:
			await measure(pair[0], pair[1], phase)
	# The finish API must also be continuous after a naturally completed dance.
	await reset_actor()
	activate("party")
	await steps(185)
	var result := metric("complete celebration->idle")
	var before := snapshot()
	_animator.end_celebration()
	accumulate(result, before, snapshot())
	result.api_joint = result.joint
	result.api_model = result.model
	await steps(48, result)
	verify(result)
	await reset_actor()
	activate("bored")
	result = metric("bored cycle boundaries")
	for tick in range(650):
		var phase := fposmod(_animator._bored_clock, _animator._clips.Idle01.length + 2.0)
		await steps(1, result if phase < 0.5 or phase > _animator._clips.Idle01.length - 0.8 else {})
	verify(result)
	await reset_actor()
	activate("walk")
	result = metric("rapid walk/run switches")
	for i in range(12):
		_actor.toggle_running_mode()
		await steps(6, result)
	verify(result)
	# A non-looping sniff cursor must remain stable when the search is cancelled.
	await reset_actor()
	activate("sniff", 2)
	await steps(150)
	result = metric("late sniff->run")
	activate("run")
	await steps(48, result)
	verify(result)

	# Keep movement pressed throughout flight, as in ordinary keyboard play.
	for mode in ["walk", "run", "reverse", "turn"]:
		await reset_actor()
		activate(mode)
		await steps(45)
		result = metric(mode + "->jump->" + mode)
		Input.action_press("ui_accept")
		var states := {}
		for tick in range(110):
			await steps(1, result)
			if tick == 0: Input.action_release("ui_accept")
			states[_animator.state] = true
		verify(result)
		check(states.has(&"jump_rise") and states.has(&"jump_fall") and states.has(&"landing") and _actor.is_on_floor(), "A moving jump must pass through takeoff, flight, touchdown and resumed movement: " + mode)
