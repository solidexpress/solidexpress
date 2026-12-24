# Topic suite: saveload. Checks moved verbatim from replan chunks.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const C0 := preload("res://topic_src/chunk_replan10_new.gd")
const C1 := preload("res://topic_src/chunk_replan13_dirty.gd")
const C2 := preload("res://topic_src/chunk_replan14_undo.gd")
const C3 := preload("res://topic_src/chunk_replan15_export.gd")
const C4 := preload("res://topic_src/chunk_replan21_sketchundo.gd")
const C5 := preload("res://topic_src/chunk_replan21_state.gd")
const C6 := preload("res://topic_src/chunk_replan2_commit.gd")
const C7 := preload("res://topic_src/chunk_replan5_session.gd")
const C8 := preload("res://topic_src/chunk_replan6_export.gd")
const C9 := preload("res://topic_src/chunk_replan9_dirty.gd")


func _reset_between_chunks() -> void:
	status_log.clear()
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame


func _init() -> void:
	print("topic saveload")
	FilmUI.reset_fail_count()
	print("topic saveload: chunk_replan10_new")
	var c0 = C0.new()
	c0.suite = self
	await c0.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan13_dirty")
	var c1 = C1.new()
	c1.suite = self
	await c1.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan14_undo")
	var c2 = C2.new()
	c2.suite = self
	await c2.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan15_export")
	var c3 = C3.new()
	c3.suite = self
	await c3.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan21_sketchundo")
	var c4 = C4.new()
	c4.suite = self
	await c4.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan21_state")
	var c5 = C5.new()
	c5.suite = self
	await c5.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan2_commit")
	var c6 = C6.new()
	c6.suite = self
	await c6.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan5_session")
	var c7 = C7.new()
	c7.suite = self
	await c7.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan6_export")
	var c8 = C8.new()
	c8.suite = self
	await c8.run_chunk()
	await _reset_between_chunks()
	print("topic saveload: chunk_replan9_dirty")
	var c9 = C9.new()
	c9.suite = self
	await c9.run_chunk()
	await _reset_between_chunks()
	finish()
