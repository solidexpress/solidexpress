# Topic suite: trim_jaw. Checks moved verbatim from replan chunks.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const C0 := preload("res://topic_src/chunk_replan10_trim.gd")
const C1 := preload("res://topic_src/chunk_replan11_trim.gd")
const C2 := preload("res://topic_src/chunk_replan12_jaw.gd")
const C3 := preload("res://topic_src/chunk_replan13_trim.gd")
const C4 := preload("res://topic_src/chunk_replan14_trim.gd")
const C5 := preload("res://topic_src/chunk_replan15_jawstub.gd")
const C6 := preload("res://topic_src/chunk_replan19_jaw.gd")
const C7 := preload("res://topic_src/chunk_replan20_jaw.gd")
const C8 := preload("res://topic_src/chunk_replan5_trim.gd")


func _reset_between_chunks() -> void:
	status_log.clear()
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame


func _init() -> void:
	print("topic trim_jaw")
	FilmUI.reset_fail_count()
	print("topic trim_jaw: chunk_replan10_trim")
	var c0 = C0.new()
	c0.suite = self
	await c0.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan11_trim")
	var c1 = C1.new()
	c1.suite = self
	await c1.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan12_jaw")
	var c2 = C2.new()
	c2.suite = self
	await c2.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan13_trim")
	var c3 = C3.new()
	c3.suite = self
	await c3.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan14_trim")
	var c4 = C4.new()
	c4.suite = self
	await c4.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan15_jawstub")
	var c5 = C5.new()
	c5.suite = self
	await c5.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan19_jaw")
	var c6 = C6.new()
	c6.suite = self
	await c6.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan20_jaw")
	var c7 = C7.new()
	c7.suite = self
	await c7.run_chunk()
	await _reset_between_chunks()
	print("topic trim_jaw: chunk_replan5_trim")
	var c8 = C8.new()
	c8.suite = self
	await c8.run_chunk()
	await _reset_between_chunks()
	finish()
