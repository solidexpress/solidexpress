class_name Eventually
extends RefCounted
## Poll a predicate once per process frame and return as soon as it is true.


static func until(tree: SceneTree, predicate: Callable, max_frames: int = 120) -> bool:
	if tree == null or predicate == null:
		return false
	var i := 0
	while i < max_frames:
		if bool(predicate.call()):
			return true
		await tree.process_frame
		i += 1
	return bool(predicate.call())
