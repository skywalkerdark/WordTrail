extends RefCounted
## Cooperative main-thread work: yield before another slice can delay UI drawing.
const DEFAULT_SLICE_USEC := 4000
var slice_usec := DEFAULT_SLICE_USEC
var yields := 0
var max_slice_usec := 0
var _slice_started := Time.get_ticks_usec()
var _tree: SceneTree

func _init(tree: SceneTree) -> void:
	_tree = tree

func step(force: bool = false) -> void:
	var spent := Time.get_ticks_usec() - _slice_started
	max_slice_usec = maxi(max_slice_usec, spent)
	if not force and spent < slice_usec: return
	yields += 1
	await _tree.process_frame
	_slice_started = Time.get_ticks_usec()
