class_name SxQuery
extends RefCounted
## Read-only product query API. The test add-on (and FilmHarness) read this
## instead of reaching through sketch_mode / ViewportInteraction internals.


static func state_snapshot(main: Node) -> Dictionary:
	return SxStateSnapshot.capture(main)


static func session_scratch(main: Node) -> Dictionary:
	if main != null and main.has_method("session_scratch"):
		return main.session_scratch()
	return {}


static func dimension_label_screen_rects(main: Node) -> Array:
	var sm = _sketch(main)
	if sm == null or not sm.has_method("dimension_label_screen_rects"):
		return []
	var rects: Variant = sm.dimension_label_screen_rects()
	return rects if rects is Array else []


static func constraint_glyph_screen_rects(main: Node) -> Array:
	var sm = _sketch(main)
	if sm == null or not sm.has_method("constraint_glyph_screen_rects"):
		return []
	var rects: Variant = sm.constraint_glyph_screen_rects()
	return rects if rects is Array else []


static func panels(main: Node) -> Dictionary:
	var snap := SxStateSnapshot.capture(main)
	var ui: Variant = snap.get("ui", {})
	return ui if ui is Dictionary else {}


static func _sketch(main: Node) -> Node:
	if main == null:
		return null
	return main.get("sketch_mode") as Node
