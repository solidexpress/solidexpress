# Shim so run_rung01_sx038_regress.gd can still extend the walk helpers.
extends "res://tests/lib/sx_suite.gd"
const FilmUI = preload("res://tests/lib/film_ui.gd")
const _Walk = preload("res://topic_src/chunk_replan17_walk.gd")
const OUT := "/tmp/sx-038-out"
const UUID_RE := "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
var w

func _walk():
	if w == null:
		w = _Walk.new()
		w.suite = self
	return w

var _uuid:
	get:
		return _walk()._uuid
	set(v):
		_walk()._uuid = v

var _first_red:
	get:
		return _walk()._first_red
	set(v):
		_walk()._first_red = v

var _allow_editing:
	get:
		return _walk()._allow_editing
	set(v):
		_walk()._allow_editing = v

var _status_log:
	get:
		return _walk()._status_log
	set(v):
		_walk()._status_log = v

var _blank_sxp: String:
	get:
		return str(_walk()._blank_sxp)
	set(v):
		_walk()._blank_sxp = v

func _begin(id: String) -> void:
	_walk()._begin(id)


func _dump_log() -> void:
	_walk()._dump_log()


func _print_summary() -> void:
	_walk()._print_summary()


func _note(text: String) -> void:
	_walk()._note(text)


func _grab() -> String:
	return _walk()._grab()


func _saw_log(needle: String) -> bool:
	return _walk()._saw_log(needle)


func _saw(needle: String) -> bool:
	return _walk()._saw(needle)


func _boot() -> FilmContext:
	return await _walk()._boot()


func _stage_s1(ctx: FilmContext) -> void:
	await _walk()._stage_s1(ctx)


func _stage_s2(ctx: FilmContext) -> void:
	await _walk()._stage_s2(ctx)


func _stage_s3(ctx: FilmContext) -> void:
	await _walk()._stage_s3(ctx)


func _stage_s4(ctx: FilmContext) -> void:
	await _walk()._stage_s4(ctx)


func _stage_s5(ctx: FilmContext) -> void:
	await _walk()._stage_s5(ctx)


func _stage_s6(ctx: FilmContext) -> void:
	await _walk()._stage_s6(ctx)


func _stage_s7(ctx: FilmContext) -> void:
	await _walk()._stage_s7(ctx)


func _stage_s8(ctx: FilmContext) -> void:
	await _walk()._stage_s8(ctx)


func _zoom_slot_pick(ctx: FilmContext, body: String, point: Vector3) -> void:
	await _walk()._zoom_slot_pick(ctx, body, point)


func _fillet_face(ctx: FilmContext, body: String, view_key: int, point: Vector3, digits: String, tag: String) -> void:
	_walk()._fillet_face(ctx, body, view_key, point, digits, tag)


func _arm_fillet(ctx: FilmContext) -> void:
	await _walk()._arm_fillet(ctx)


func _fillet_armed(ctx: FilmContext) -> bool:
	return _walk()._fillet_armed(ctx)


func _select_body(ctx: FilmContext, body: String) -> void:
	await _walk()._select_body(ctx, body)


func _checker(args: Array) -> String:
	return _walk()._checker(args)


func _export_3mf(ctx: FilmContext, name: String) -> String:
	return _walk()._export_3mf(ctx, name)


func _save_as(ctx: FilmContext, name: String) -> String:
	return _walk()._save_as(ctx, name)


func _save_shortcut(ctx: FilmContext) -> void:
	await _walk()._save_shortcut(ctx)


func _open_sxp(ctx: FilmContext, path: String) -> void:
	await _walk()._open_sxp(ctx, path)


func _type_dialog_name(dlg: FileDialog, text: String) -> void:
	_walk()._type_dialog_name(dlg, text)


func _dialog_name_edit(dlg: FileDialog) -> LineEdit:
	return _walk()._dialog_name_edit(dlg)


func _click_dialog_row(dlg: FileDialog, needle: String) -> bool:
	return _walk()._click_dialog_row(dlg, needle)


func _file_new(ctx: FilmContext, confirm_ok: bool) -> void:
	_walk()._file_new(ctx, confirm_ok)


func _ground_sketch(ctx: FilmContext) -> void:
	_walk()._ground_sketch(ctx)


func _sketch_on_top(ctx: FilmContext, body: String, z_top: float) -> void:
	await _walk()._sketch_on_top(ctx, body, z_top)


func _draw_circle(ctx: FilmContext, center: Vector2, radius_text: String) -> void:
	await _walk()._draw_circle(ctx, center, radius_text)


func _draw_circle_right(ctx: FilmContext, radius_text: String) -> void:
	_walk()._draw_circle_right(ctx, radius_text)


func _draw_line(ctx: FilmContext, a: Vector2, b: Vector2) -> void:
	_walk()._draw_line(ctx, a, b)


func _smart_dim_centres(ctx: FilmContext, text: String) -> void:
	_walk()._smart_dim_centres(ctx, text)


func _shaft_lines(ctx: FilmContext) -> void:
	_walk()._shaft_lines(ctx)


func _jaw_three(ctx: FilmContext, center: Vector2) -> void:
	_walk()._jaw_three(ctx, center)


func _edit_label_near(ctx: FilmContext, kind: String, near: float, text: String) -> void:
	_walk()._edit_label_near(ctx, kind, near, text)


func _undo_redo_jaw(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._undo_redo_jaw(ctx, sm)


func _type_dim(ctx: FilmContext, text: String, read_back: bool) -> void:
	_walk()._type_dim(ctx, text, read_back)


func _type_distance(ctx: FilmContext, text: String) -> void:
	await _walk()._type_distance(ctx, text)


func _type_strip(ctx: FilmContext, digits: String) -> void:
	await _walk()._type_strip(ctx, digits)


func _type_panel(ctx: FilmContext, digits: String) -> void:
	_walk()._type_panel(ctx, digits)


func _type_timeline_distance(ctx: FilmContext, fid: String, digits: String) -> void:
	await _walk()._type_timeline_distance(ctx, fid, digits)


func _press_extrude(ctx: FilmContext) -> void:
	await _walk()._press_extrude(ctx)


func _press_rail(ctx: FilmContext, label: String) -> Button:
	return await _walk()._press_rail(ctx, label)


func _opposite_face(ctx: FilmContext, bottom: String) -> void:
	_walk()._opposite_face(ctx, bottom)


func _show_timeline(ctx: FilmContext) -> void:
	await _walk()._show_timeline(ctx)


func _pick_end(opt: OptionButton, index: int) -> void:
	await _walk()._pick_end(opt, index)


func _pick_op(opt: OptionButton, index: int) -> void:
	await _walk()._pick_op(opt, index)


func _finish_end(ctx: FilmContext) -> OptionButton:
	return _walk()._finish_end(ctx)


func _finish_op(ctx: FilmContext) -> OptionButton:
	return _walk()._finish_op(ctx)


func _finish_sig(ctx: FilmContext) -> String:
	return _walk()._finish_sig(ctx)


func _click_popup_item(popup: PopupMenu, id: int) -> void:
	_walk()._click_popup_item(popup, id)


func _click_menu_item(ctx: FilmContext, title: String, id: int, desc: String) -> bool:
	return await _walk()._click_menu_item(ctx, title, id, desc)


func _menu_button(main, title: String) -> MenuButton:
	return _walk()._menu_button(main, title)


func _click_uv_local(ctx: FilmContext, uv: Vector2, _desc: String) -> void:
	await _walk()._click_uv_local(ctx, uv, _desc)


func _hover_uv(ctx: FilmContext, uv: Vector2) -> void:
	_walk()._hover_uv(ctx, uv)


func _click_model(ctx: FilmContext, pt: Vector3) -> void:
	await _walk()._click_model(ctx, pt)


func _drag_model(ctx: FilmContext, from_uv: Vector2, to_uv: Vector2, window: bool) -> void:
	_walk()._drag_model(ctx, from_uv, to_uv, window)


func _drag_screen(ctx: FilmContext, a: Vector2, b: Vector2) -> void:
	_walk()._drag_screen(ctx, a, b)


func _drag_between(ctx: FilmContext, from_uv: Vector2, to_uv: Vector2) -> void:
	_walk()._drag_between(ctx, from_uv, to_uv)


func _zoom_model(ctx: FilmContext, model_pivot: Vector3, size_mm: float) -> void:
	_walk()._zoom_model(ctx, model_pivot, size_mm)


func _zoom_head_px(ctx: FilmContext, sm: SketchMode, want_px: float) -> void:
	_walk()._zoom_head_px(ctx, sm, want_px)


func _head_diameter_px(ctx: FilmContext, sm: SketchMode) -> float:
	return _walk()._head_diameter_px(ctx, sm)


func _wheel(ctx: FilmContext, at: Vector2, zoom_in: bool) -> void:
	_walk()._wheel(ctx, at, zoom_in)


func _key(ctx: FilmContext, code: Key) -> void:
	await _walk()._key(ctx, code)


func _key_mod(ctx: FilmContext, code: Key, ctrl: bool, shift: bool) -> void:
	_walk()._key_mod(ctx, code, ctrl, shift)


func _type_text(vp: Viewport, text: String) -> void:
	_walk()._type_text(vp, text)


func _select_all(vp: Viewport) -> void:
	_walk()._select_all(vp)


func _click_screen(vp: Viewport, pos: Vector2, double_click := false) -> void:
	await _walk()._click_screen(vp, pos, double_click)


func _motion(vp: Viewport, pos: Vector2) -> void:
	_walk()._motion(vp, pos)


func _x11_click(ctrl: Control) -> void:
	await _walk()._x11_click(ctrl)


func _x11_click_embedded(ctrl: Control) -> void:
	_walk()._x11_click_embedded(ctrl)


func _double_click(ctrl: Control) -> void:
	_walk()._double_click(ctrl)


func _release_focus(ctx: FilmContext) -> void:
	await _walk()._release_focus(ctx)


func _dim_edit(ctx: FilmContext) -> LineEdit:
	return _walk()._dim_edit(ctx)


func _distance_edit(ctx: FilmContext) -> LineEdit:
	return _walk()._distance_edit(ctx)


func _distance(ctx: FilmContext) -> float:
	return _walk()._distance(ctx)


func _strip(ctx: FilmContext) -> SpinBox:
	return _walk()._strip(ctx)


func _spin_text(spin: SpinBox) -> String:
	return _walk()._spin_text(spin)


func _spin_arrow_pos(spin: SpinBox, up: bool) -> Vector2:
	return _walk()._spin_arrow_pos(spin, up)


func _spin_text_pos(spin: SpinBox) -> Vector2:
	return _walk()._spin_text_pos(spin)


func _label_glyph_screen(ctx: FilmContext, index: int) -> Vector2:
	return _walk()._label_glyph_screen(ctx, index)


func _label_texts(sm: SketchMode) -> Array[String]:
	return _walk()._label_texts(sm)


func _labels_overlap(ctx: FilmContext, sm: SketchMode) -> bool:
	return _walk()._labels_overlap(ctx, sm)


func _circles(sm: SketchMode) -> Array:
	return _walk()._circles(sm)


func _first_line_mid(sm: SketchMode) -> Vector2:
	return _walk()._first_line_mid(sm)


func _count_type(ctx: FilmContext, type_name: String) -> int:
	return _walk()._count_type(ctx, type_name)


func _only_body(ctx: FilmContext) -> String:
	return _walk()._only_body(ctx)


func _face_at(ctx: FilmContext, body: String, z: float) -> String:
	return _walk()._face_at(ctx, body, z)


func _last_sketch_id(ctx: FilmContext) -> String:
	return _walk()._last_sketch_id(ctx)


func _row_name_button(tl: TimelinePanel, fid: String) -> Button:
	return _walk()._row_name_button(tl, fid)


func _row_edit(ctx: FilmContext, fid: String) -> Button:
	return _walk()._row_edit(ctx, fid)


func _boss_extrude_id(ctx: FilmContext) -> String:
	return _walk()._boss_extrude_id(ctx)


func _feature_distance(ctx: FilmContext, fid: String) -> float:
	return _walk()._feature_distance(ctx, fid)


func _pose(ctx: FilmContext) -> Dictionary:
	return _walk()._pose(ctx)


func _pose_close(a: Dictionary, b: Dictionary) -> bool:
	return _walk()._pose_close(a, b)


func _assert_framed(ctx: FilmContext, body: String) -> void:
	_walk()._assert_framed(ctx, body)


func _find_button(node: Node, text: String) -> Button:
	return _walk()._find_button(node, text)


func _check_n22() -> void:
	_walk()._check_n22()


func _variant_texts(ctx: FilmContext) -> Array[String]:
	return _walk()._variant_texts(ctx)


func _variant_chip(ctx: FilmContext, text: String) -> Button:
	return _walk()._variant_chip(ctx, text)


func _check_rail_accent(ctx: FilmContext, label: String, tag: String) -> void:
	_walk()._check_rail_accent(ctx, label, tag)


func _sketch_has_type(sm: SketchMode, type_name: String) -> bool:
	return _walk()._sketch_has_type(sm, type_name)


func _entity_types(sm: SketchMode) -> Array[String]:
	return _walk()._entity_types(sm)


func _sketch_overlay_lines(main) -> Array[String]:
	return _walk()._sketch_overlay_lines(main)


func _collect_sketch_meshes(node: Node, hits: Array[String]) -> void:
	_walk()._collect_sketch_meshes(node, hits)


func _check_head_in_canvas(ctx: FilmContext, sm: SketchMode, tag: String) -> void:
	_walk()._check_head_in_canvas(ctx, sm, tag)


func _feature_names(ctx: FilmContext) -> Array[String]:
	return _walk()._feature_names(ctx)


func _preview_uvs(sm: SketchMode) -> Array[Vector2]:
	return _walk()._preview_uvs(sm)


func _jaw_preview_count(sm: SketchMode) -> int:
	return _walk()._jaw_preview_count(sm)


func _preview_segs(sm: SketchMode) -> Array:
	return _walk()._preview_segs(sm)


func _length_blank_text(ctx: FilmContext) -> String:
	return _walk()._length_blank_text(ctx)


func _check_trim_trail_gone(sm: SketchMode, tag: String) -> void:
	_walk()._check_trim_trail_gone(sm, tag)


func _check_glyphs(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_glyphs(ctx, sm)


func _rect_separation(a: Rect2, b: Rect2) -> float:
	return _walk()._rect_separation(a, b)


func _measure_has_delta(ctx: FilmContext) -> bool:
	return _walk()._measure_has_delta(ctx)


func _check_l12(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_l12(ctx, sm)


func _check_n24(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_n24(ctx, sm)


func _check_a17(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_a17(ctx, sm)


func _check_orientation_menu(ctx: FilmContext) -> void:
	_walk()._check_orientation_menu(ctx)


func _contour_chips(ctx: FilmContext) -> Array:
	return _walk()._contour_chips(ctx)


func _region_index(ctx: FilmContext, sm: SketchMode, uv: Vector2) -> int:
	return _walk()._region_index(ctx, sm, uv)


func _check_n10(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_n10(ctx, sm)


func _rect_inside(outer: Rect2, inner: Rect2) -> bool:
	return _walk()._rect_inside(outer, inner)


func _check_n23(ctx: FilmContext, body: String) -> void:
	_walk()._check_n23(ctx, body)


func _is_hover_hint(text: String) -> bool:
	return _walk()._is_hover_hint(text)


func _await_until(deadline_ms: int) -> void:
	_walk()._await_until(deadline_ms)


func _empty_screen(on_body: Vector2) -> Vector2:
	return _walk()._empty_screen(on_body)


func _check_n16(ctx: FilmContext, body: String) -> void:
	_walk()._check_n16(ctx, body)


func _shown_tris(ctx: FilmContext) -> int:
	return _walk()._shown_tris(ctx)


func _kernel_tris(ctx: FilmContext) -> int:
	return _walk()._kernel_tris(ctx)


func _mesh_tris(mesh: Mesh) -> int:
	return _walk()._mesh_tris(mesh)


func _check_polygon_bearings(ctx: FilmContext, sm: SketchMode) -> void:
	_walk()._check_polygon_bearings(ctx, sm)


func _dump_sketch(sm: SketchMode) -> void:
	_walk()._dump_sketch(sm)


