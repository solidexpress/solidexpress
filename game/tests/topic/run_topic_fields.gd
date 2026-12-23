# Topic suite: fields. Checks moved verbatim from replan chunks.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const C0 := preload("res://topic_src/chunk_replan11_dim.gd")
const C1 := preload("res://topic_src/chunk_replan12_slotarm.gd")
const C2 := preload("res://topic_src/chunk_replan13_radius.gd")
const C3 := preload("res://topic_src/chunk_replan13_typed.gd")
const C4 := preload("res://topic_src/chunk_replan14_focuskeys.gd")
const C5 := preload("res://topic_src/chunk_replan16_fields.gd")
const C6 := preload("res://topic_src/chunk_replan16_n2.gd")
const C7 := preload("res://topic_src/chunk_replan18_polyaf.gd")
const C8 := preload("res://topic_src/chunk_replan21_angle.gd")
const C9 := preload("res://topic_src/chunk_replan4_numeric.gd")
const C10 := preload("res://topic_src/chunk_replan4_smartdim.gd")
const C11 := preload("res://topic_src/chunk_replan5_smartdim.gd")
const C12 := preload("res://topic_src/chunk_replan6_smartdim.gd")
const C13 := preload("res://topic_src/chunk_replan9_dim.gd")


func _reset_between_chunks() -> void:
	status_log.clear()
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame


func _init() -> void:
	print("topic fields")
	FilmUI.reset_fail_count()
	print("topic fields: chunk_replan11_dim")
	var c0 = C0.new()
	c0.suite = self
	await c0.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan12_slotarm")
	var c1 = C1.new()
	c1.suite = self
	await c1.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan13_radius")
	var c2 = C2.new()
	c2.suite = self
	await c2.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan13_typed")
	var c3 = C3.new()
	c3.suite = self
	await c3.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan14_focuskeys")
	var c4 = C4.new()
	c4.suite = self
	await c4.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan16_fields")
	var c5 = C5.new()
	c5.suite = self
	await c5.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan16_n2")
	var c6 = C6.new()
	c6.suite = self
	await c6.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan18_polyaf")
	var c7 = C7.new()
	c7.suite = self
	await c7.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan21_angle")
	var c8 = C8.new()
	c8.suite = self
	await c8.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan4_numeric")
	var c9 = C9.new()
	c9.suite = self
	await c9.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan4_smartdim")
	var c10 = C10.new()
	c10.suite = self
	await c10.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan5_smartdim")
	var c11 = C11.new()
	c11.suite = self
	await c11.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan6_smartdim")
	var c12 = C12.new()
	c12.suite = self
	await c12.run_chunk()
	await _reset_between_chunks()
	print("topic fields: chunk_replan9_dim")
	var c13 = C13.new()
	c13.suite = self
	await c13.run_chunk()
	await _reset_between_chunks()
	finish()
