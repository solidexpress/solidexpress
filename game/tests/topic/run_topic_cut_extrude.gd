# Topic suite: cut_extrude. Checks moved verbatim from replan chunks.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const C0 := preload("res://topic_src/chunk_replan10_cut.gd")
const C1 := preload("res://topic_src/chunk_replan11_fillet_err.gd")
const C2 := preload("res://topic_src/chunk_replan11_fillet_ui.gd")
const C3 := preload("res://topic_src/chunk_replan11_poly.gd")
const C4 := preload("res://topic_src/chunk_replan11_slot.gd")
const C5 := preload("res://topic_src/chunk_replan12_fillet.gd")
const C6 := preload("res://topic_src/chunk_replan15_contours.gd")
const C7 := preload("res://topic_src/chunk_replan15_extrude.gd")
const C8 := preload("res://topic_src/chunk_replan15_thick.gd")
const C9 := preload("res://topic_src/chunk_replan21_dressup.gd")
const C10 := preload("res://topic_src/chunk_replan3_fillet.gd")
const C11 := preload("res://topic_src/chunk_replan6_cut.gd")
const C12 := preload("res://topic_src/chunk_replan8_cut.gd")


func _reset_between_chunks() -> void:
	status_log.clear()
	FilmUI.reset_fail_count()
	SxUi.reset_input_state()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame


func _init() -> void:
	print("topic cut_extrude")
	FilmUI.reset_fail_count()
	print("topic cut_extrude: chunk_replan10_cut")
	var c0 = C0.new()
	c0.suite = self
	await c0.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan11_fillet_err")
	var c1 = C1.new()
	c1.suite = self
	await c1.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan11_fillet_ui")
	var c2 = C2.new()
	c2.suite = self
	await c2.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan11_poly")
	var c3 = C3.new()
	c3.suite = self
	await c3.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan11_slot")
	var c4 = C4.new()
	c4.suite = self
	await c4.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan12_fillet")
	var c5 = C5.new()
	c5.suite = self
	await c5.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan15_contours")
	var c6 = C6.new()
	c6.suite = self
	await c6.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan15_extrude")
	var c7 = C7.new()
	c7.suite = self
	await c7.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan15_thick")
	var c8 = C8.new()
	c8.suite = self
	await c8.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan21_dressup")
	var c9 = C9.new()
	c9.suite = self
	await c9.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan3_fillet")
	var c10 = C10.new()
	c10.suite = self
	await c10.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan6_cut")
	var c11 = C11.new()
	c11.suite = self
	await c11.run_chunk()
	await _reset_between_chunks()
	print("topic cut_extrude: chunk_replan8_cut")
	var c12 = C12.new()
	c12.suite = self
	await c12.run_chunk()
	await _reset_between_chunks()
	finish()
