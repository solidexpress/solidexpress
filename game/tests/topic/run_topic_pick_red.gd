# Topic suite: pick_red. Checks moved verbatim from replan chunks.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const C0 := preload("res://topic_src/chunk_replan12_pick.gd")


func _reset_between_chunks() -> void:
	status_log.clear()
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame


func _init() -> void:
	print("topic pick_red")
	FilmUI.reset_fail_count()
	print("topic pick_red: chunk_replan12_pick")
	var c0 = C0.new()
	c0.suite = self
	await c0.run_chunk()
	await _reset_between_chunks()
	finish()
