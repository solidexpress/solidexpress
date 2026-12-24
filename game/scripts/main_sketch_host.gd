class_name MainSketchHost
extends RefCounted

const _Diagnostics := preload("res://scripts/diagnostics.gd")
## Sketch host wiring: start/finish, pads, rail, dimension chrome. Main keeps same-name wrappers.

var host: Node


func bind(node: Node) -> void:
	host = node


func _on_sketch_solve(dofs: int, solve_status: String, conflicts: int) -> void:
	var main = host
	if main.dof_label == null:
		return
	if dofs < 0:
		main.dof_label.text = "—"
		main.dof_label.remove_theme_color_override("font_color")
		_on_sketch_selection_chips()
		return
	var named := _Diagnostics.named_solve_state(main.sketch_mode) if main.sketch_mode != null else ""
	# Chip stays ! / OK / n so the sketch rail width and walk chrome stay put.
	# Named solver state is the tooltip (F3-c).
	if named in ["Inconsistent", "Didn't converge", "Redundant", "Too many unknowns"] \
			or conflicts > 0 or solve_status == "failed":
		main.dof_label.text = "!"
		main.dof_label.tooltip_text = named if named != "" else "Inconsistent"
		main.dof_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
	elif dofs == 0:
		main.dof_label.text = "OK"
		main.dof_label.tooltip_text = "Fully defined"
		main.dof_label.add_theme_color_override("font_color", Color(0.35, 0.85, 0.45))
	else:
		main.dof_label.text = "%d" % dofs
		main.dof_label.tooltip_text = named if named != "" else "Under-defined"
		main.dof_label.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
	_on_sketch_selection_chips()

func _attach_dim_expr(main) -> void:
	if main == null or main.sketch_mode == null or main.sketch_chrome == null:
		return
	var text := str(main.sketch_chrome.last_committed_text).strip_edges()
	if text == "" or text.is_valid_float():
		return
	var dims: Array = main.sketch_mode.dimensions
	if dims.is_empty():
		return
	main.sketch_mode.set_dimension_value(dims.size() - 1, text)


func _apply_constraint(type: String, value: float) -> void:
	var main = host
	var result =  main.sketch_mode.constrain(type, value)
	if result == "":
		if main.sketch_mode.last_relation_note != "":
			pass  # constrain() already named the miss / conflict
		else:
			main._on_status("Select entities with the Sel tool first (%s)" % type)
	elif main.sketch_mode.last_relation_note != "":
		pass  # constrain() already named the conflict or redundant set
	else:
		var shown =  type
		if type == "vertical":
			shown = "Vertical"
		elif type == "horizontal":
			shown = "Horizontal"
		main._on_status("%s: %s" % [shown, result])

func _apply_dimension(value: float = NAN) -> void:
	var main = host
	var v =  value
	if is_nan(v):
		v = main.sketch_chrome.dim_value() if main.sketch_chrome else main.dim_value.value
	# DimSpin is always millimetres. Two non-parallel lines already show a
	# ° callout: the typed number is degrees. Committing 17 mm start-to-start
	# yanked the 17° CL off the origin (film_spanner clicks 22→23).
	if main.sketch_mode != null and main.sketch_mode.apply_chrome_dimension(v):
		return
	var kind =  "distance"
	if main.sketch_mode.selected.size() == 1:
		var t: String = main.sketch_mode.sketch.entity_info(main.sketch_mode.selected[0]).get("type", "")
		if t == "circle" or t == "arc":
			kind = "radius"
	main.dim_value.value = v
	_apply_constraint(kind, v)
	_attach_dim_expr(main)

func _on_sketch_selection(ids: Array) -> void:
	var main = host
	var v =  main.sketch_mode.measured_value()
	if v > 0.0:
		main.dim_value.value = v
	if ids.is_empty():
		main._on_status("No sketch entities")
	elif ids.size() == 1:
		main._on_status("Selected 1 sketch entity")
	else:
		main._on_status("Selected %d sketch entities" % ids.size())

func _request_sketch() -> void:
	var main = host
	# Fast path: face already selected → start immediately; else arm pick mode.
	if main.sketch_mode.active:
		return
	if main.view.selected_face != "":
		_start_sketch_on_face(main.view.selected_face, main.view.selected_body)
		return
	main.interaction.arm_pick_sketch_host()

## Compatibility entry for tests / callers that skip the pick-host step.
func _start_sketch() -> void:
	var main = host
	if main.sketch_mode.active:
		return
	if main.view.selected_face != "":
		_start_sketch_on_face(main.view.selected_face, main.view.selected_body)
	else:
		_start_sketch_on_ground()

## Explicit plane (films / path legs) — same chrome as ground/face entry.
func _start_sketch_on_plane(origin: Vector3, x_dir: Vector3, y_dir: Vector3) -> void:
	var main = host
	if main.sketch_mode.active:
		return
	if main.sketch_mode.begin_on_plane(origin, x_dir, y_dir):
		_on_sketch_session_started("Sketch on plane")

func _on_sketch_host_picked(kind: String, face_id: String, body_id: String, pad_fid: String) -> void:
	var main = host
	if kind == "pad" and pad_fid != "":
		_on_sketch_pad_clicked(pad_fid, false)
	elif kind == "face":
		_start_sketch_on_face(face_id, body_id)
	elif kind == "datum":
		OriginPlanes.begin(main, face_id)
	else:
		_start_sketch_on_ground()

func _on_sketch_pad_clicked(fid: String, additive: bool = false) -> void:
	var main = host
	if main.sketch_mode.active:
		return
	if main.sweep_boss != null and main.sweep_boss.consume_pad(fid, _sketch_pad_role(fid)):
		return
	# Ctrl/Cmd+click accumulates pads for Merge sketches… (SW 3D-sketch substitute).
	var multi =  additive or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	if multi:
		if fid in main.selected_sketch_pads:
			main.selected_sketch_pads.erase(fid)
		else:
			main.selected_sketch_pads.append(fid)
		_refresh_merge_chrome()
		main._on_status("%d sketch pad(s) selected — Merge sketches…" % main.selected_sketch_pads.size())
		return
	main.selected_sketch_pads.clear()
	if main.sketch_chrome != null:
		main.sketch_chrome.hide_selection_actions()
	if main.sketch_mode.begin_edit(fid):
		_on_sketch_session_started("Editing sketch")
		main.view.refresh_sketch_pads(main.sketch_mode.editing_fid)

func _refresh_merge_chrome() -> void:
	var main = host
	if main.sketch_chrome == null:
		return
	var actions =  main._sketch_to_3d_actions()
	if actions.is_empty():
		main.sketch_chrome.hide_selection_actions()
		if not main.sketch_mode.active:
			main.sketch_chrome.visible = false
		return
	main.sketch_chrome.visible = true
	main.sketch_chrome.show_sketch_to_3d_menu(actions, main.get_viewport().get_mouse_position())

## Classify a committed sketch pad for multi-sketch → 3D workflows.
func _sketch_pad_role(fid: String) -> String:
	var main = host
	return SweepBoss.role(main.view.doc.graph_get_sketch(fid))

func _on_timeline_feature_selected(fid: String, ftype: String) -> void:
	var main = host
	if main.sweep_boss != null and main.sweep_boss.armed() and ftype == "sketch":
		main.sweep_boss.consume_pad(fid, _sketch_pad_role(fid))
		return
	if ftype == "path":
		main.selected_path_fid = fid
		main._on_status("Path selected — Ctrl+click a profile pad, then Sweep along path")
	else:
		main.selected_path_fid = ""
	_refresh_merge_chrome()

func _start_sketch_on_face(face_id: String, body_id: String) -> void:
	var main = host
	var origin =  Vector3.ZERO
	var normal =  Vector3(0, 0, 1)
	var plane_msg =  "Sketch on ground (XY)"
	main.sketch_mode.target_fid = ""
	if face_id != "" and body_id == "" and main.view.has_method("body_of_face"):
		body_id = main.view.body_of_face(face_id)
	if face_id != "" and body_id != "":
		main.sketch_mode.target_fid = main.view.feature_of_body(body_id)
		var fn =  main.view.face_normal(body_id, face_id)
		var plane: Dictionary = SketchMode.derive_face_plane(
			main.view.doc, face_id, body_id, fn)
		plane_msg = plane["message"]
		if not plane["ok"]:
			main._on_status(plane_msg)
			return
		origin = plane["origin"]
		normal = plane["normal"]
		var side =  SketchMode._support_side(main.view.doc, body_id, face_id, normal)
		main.sketch_mode.begin(origin, normal, {
			"host": main.sketch_mode.target_fid,
			"normal": normal,
			"side": side,
			"face": face_id,
		})
		_on_sketch_session_started(plane_msg)
		return
	main.sketch_mode.begin(origin, normal)
	_on_sketch_session_started(plane_msg)

func _start_sketch_on_ground() -> void:
	var main = host
	main.sketch_mode.target_fid = ""
	main.sketch_mode.begin(Vector3.ZERO, Vector3(0, 0, 1))
	_on_sketch_session_started("Sketch on ground (XY)")

func _on_sketch_session_started(msg: String) -> void:
	var main = host
	if main.interaction != null and main.interaction.has_method("_sync_view_cube_place_through"):
		main.interaction._sync_view_cube_place_through()
	if main.interaction != null and main.interaction.world_gizmos != null:
		main.interaction.world_gizmos.set_grid_visible(true)
	if main.sketch_mode != null:
		main.sketch_mode.temp_axes_visible = main.show_temp_axes
	_remember_sketch_host_face()
	main._update_panel_visibility()
	main._sync_world_background()
	main.interaction.refresh_selection_chrome()
	main.interaction.refresh_sketch_intersections()
	# begin / begin_edit already published the chip via refresh_dof_state.
	# Leave that text alone: a reopened jaw keeps its number, an empty sketch
	# stays "—". A placeholder here used to wipe the count on every reopen.
	main.view.refresh_sketch_pads(main.sketch_mode.editing_fid if main.sketch_mode.editing_fid != "" else "_active")
	main._reset_sketch_rail_scroll()
	if main.sketch_mode != null:
		main._sync_sketch_rail_highlight(int(main.sketch_mode.tool))
	if main.sketch_chrome != null:
		main.sketch_chrome.visible = true
		# show_for_session owns Blind/New reset vs same-owner keep (Save As).
		var fid =  ""
		if main.sketch_mode != null:
			fid = str(main.sketch_mode.editing_fid)
		main.sketch_chrome.show_for_session(true, fid)
	if not main.sketch_mode.tool_changed.is_connected(_on_sketch_tool_changed):
		main.sketch_mode.tool_changed.connect(_on_sketch_tool_changed)
	if not main.sketch_mode.selection_actions_needed.is_connected(_on_sketch_selection_chips):
		main.sketch_mode.selection_actions_needed.connect(_on_sketch_selection_chips)
	main._on_status(msg)

func _on_sketch_session_ended() -> void:
	var main = host
	# Cancel and save both land here. End the finish-bar face pick before the
	# next part-mode Esc, and drop the host face so its card does not cover
	# the rail. A body the extrude finish just selected is not the host face
	# and stays.
	if main.interaction != null and main.interaction.world_gizmos != null:
		main.interaction.world_gizmos.set_grid_visible(false)
	if main.interaction != null and main.interaction.has_method("drop_up_to_face_pick"):
		main.interaction.drop_up_to_face_pick()
	_release_sketch_host_face()
	main._update_panel_visibility()
	main._sync_world_background()
	main.interaction.refresh_selection_chrome()
	main.view.refresh_sketch_pads("")
	if main.sketch_chrome != null:
		main.sketch_chrome.show_for_session(false)
		main.sketch_chrome.hide_variants()
		main.sketch_chrome.hide_selection_actions()
		main.sketch_chrome.visible = false

## Face sketches opened from a selected face remember that face. Ground and
## plane sketches do not, unless the current face already lies on the plane.
func _remember_sketch_host_face() -> void:
	var main = host
	if main.sketch_mode == null or main.view == null:
		return
	if main.sketch_mode.host_face_id != "":
		return
	var face =  main.view.selected_face
	if face != "" and main.sketch_mode.face_lies_on_plane(face):
		main.sketch_mode.host_face_id = face

## The face used to enter the sketch is not a part-mode selection. Drop that
## face even when a body is also selected, and drop hover frozen while the
## sketch camera owned the pointer. A finished extrude selects the body with
## no face; that body stays. A multi-face or edge pick keeps everything except
## the host face.
func _release_sketch_host_face() -> void:
	var main = host
	if main.view == null or main.sketch_mode == null:
		return
	var host =  str(main.sketch_mode.host_face_id)
	main.sketch_mode.host_face_id = ""
	var face =  host
	if face == "" or (main.view.selected_face != face and not main.view.selected_faces.has(face)):
		# Naming can replace the id. A lone selected face that still lies on
		# the sketch plane is that host.
		if main.view.selected_faces.size() == 1 and main.view.selected_edges.is_empty() \
				and main.view.selected_bodies.is_empty() and main.view.selected_instance == "" \
				and main.sketch_mode.face_lies_on_plane(main.view.selected_face):
			face = main.view.selected_face
		else:
			face = ""
	if face != "":
		main.view.drop_face(face)
	# Hover is not updated while the sketch is active, so the pre-sketch
	# highlight (tan/gold) is still painted after Exit. The restored camera
	# makes that screen point a different model hit.
	main.view.clear_hover()

func _on_sketch_rail_toggled(on: bool, t: int) -> void:
	if on:
		_on_sketch_rail_tool(t)

func _on_sketch_rail_tool(t: int) -> void:
	var main = host
	# The extrude click shield and a focused size blank must not eat the next
	# canvas press (sx-038 N4: first Polygon centre click).
	if main.interaction != null and main.interaction.has_method("_disarm_finish_click_shield"):
		main.interaction._disarm_finish_click_shield()
	if main.sketch_chrome != null:
		# A focused Extrude Distance blank must not take the next canvas press.
		if main.sketch_chrome.has_method("release_distance_focus"):
			main.sketch_chrome.release_distance_focus()
		# Circle keeps a radius blank the user already focused. Every other
		# rail tool drops that focus so the size field cannot eat the centre.
		if t != int(SketchMode.Tool.CIRCLE) and main.sketch_chrome.has_method("release_dim_focus"):
			main.sketch_chrome.release_dim_focus()
	if main.sketch_mode != null:
		main.sketch_mode.set_tool(t as SketchMode.Tool)

func _sync_rail_after_sketch_history() -> void:
	var main = host
	if main.sketch_mode == null:
		return
	main._sync_sketch_rail_highlight(int(main.sketch_mode.tool))

func _on_sketch_tool_changed(tool: int) -> void:
	var main = host
	if main.interaction != null and main.interaction.has_method("_sync_view_cube_place_through"):
		main.interaction._sync_view_cube_place_through()
	main._sync_sketch_rail_highlight(tool)
	if main.sketch_chrome == null:
		return
	if main.sketch_chrome.has_method("sync_for_tool"):
		main.sketch_chrome.sync_for_tool()
	var variants: Array = main.sketch_mode.variants_for_tool(tool as SketchMode.Tool)
	if variants.is_empty():
		main.sketch_chrome.hide_variants()
		return
	# Dock beside the left sketch rail — NOT under the cursor. Putting the
	# chip bar on the mouse swallowed the first Line/Circle/Polygon click.
	var rail_x =  56.0
	if main.sketch_toolbar != null and main.sketch_toolbar.visible:
		rail_x = main.sketch_toolbar.global_position.x + main.sketch_toolbar.size.x + 8.0
	if main.sketch_chrome.has_method("place_variant_row"):
		main.sketch_chrome.show_variants(_variant_kind_for(tool), variants, Vector2(rail_x, 0.0))
		main.sketch_chrome.place_variant_row(rail_x)
	else:
		# WP1 publishes place_variant_row. Keep chips visible until that lands.
		main.sketch_chrome.show_variants(_variant_kind_for(tool), variants, Vector2(rail_x, 80.0))

func _variant_kind_for(tool: int) -> String:
	return SketchToolSpec.of(tool).family

func _on_sketch_selection_chips() -> void:
	var main = host
	if main.sketch_chrome == null or not main.sketch_mode.active:
		return
	# Undo/redo clears the selection. Rebuilding Parallel? / Equal? /
	# Perpendicular? here left those chips up through the next redo (sx-037 N20).
	# propose_verbs() scans every line in the sketch, so an empty selection
	# (Esc, empty click, Delete, undo) must hide the chips before that scan.
	if main.sketch_mode.is_undo_restoring() or main.sketch_mode.selected.is_empty():
		main.sketch_chrome.hide_selection_actions()
		return
	var acts: Array = main.sketch_mode.selection_actions()
	for verb in main.sketch_mode.propose_verbs():
		if verb not in acts:
			acts.append(verb)
	if acts.is_empty():
		main.sketch_chrome.hide_selection_actions()
	else:
		# Dock to the live SketchTools right edge. Do not follow the pointer:
		# a click on the Ø20 rim sits over the rail, and a too-wide HBox then
		# clamps to x=8 and paints over Arc/Point (sx-033 A1).
		var rail_x =  60.0
		if main.sketch_toolbar != null and main.sketch_toolbar.visible:
			rail_x = main.sketch_toolbar.global_position.x + main.sketch_toolbar.size.x + 8.0
		main.sketch_chrome.show_selection_actions(acts, Vector2(rail_x, 0.0))

func _on_sketch_variant(kind: String, variant: String) -> void:
	var main = host
	if kind == "line":
		if variant == "centerline":
			main.sketch_mode.set_tool(SketchMode.Tool.CENTERLINE)
		else:
			main.sketch_mode.set_tool(SketchMode.Tool.LINE)
		return
	main.sketch_mode.set_tool_variant(variant)

func _apply_dimension_from_chrome() -> void:
	var main = host
	var v: float = main.sketch_chrome.dim_value() if main.sketch_chrome else main.dim_value.value
	_apply_dimension(v)

func _on_sketch_preview_distance(distance: float) -> void:
	var main = host
	if main.sketch_chrome == null or distance <= 0.0:
		return
	main.sketch_chrome.set_dim_value(distance)
	main.dim_value.value = distance

func _on_sketch_dim_submitted(value: float) -> void:
	var main = host
	main.dim_value.value = value
	if main.sketch_mode != null and main.sketch_mode.active \
			and main.sketch_mode.has_single_dof_preview():
		if main.sketch_mode.commit_at_length(value):
			if main.sketch_mode.tool == SketchMode.Tool.CIRCLE:
				main.sketch_mode.circle_radius = maxf(value, 0.01)
			var sentence =  ""
			if main.sketch_mode.has_method("last_commit_text"):
				sentence = str(main.sketch_mode.last_commit_text())
			if sentence != "":
				main._on_status(sentence)
			else:
				main._on_status("Length %.4f mm" % value)
			if main.sketch_chrome != null:
				main.sketch_chrome.release_dim_focus()
			return
	# Slot radius lives in the dim blank until the first centre is down.
	# Enter must not fall through to "Select entities with the Sel tool first".
	if main.sketch_mode != null and main.sketch_mode.active \
			and main.sketch_mode.tool == SketchMode.Tool.SLOT \
			and not main.sketch_mode.has_single_dof_preview():
		main.sketch_mode.slot_radius = maxf(value, 0.01)
		main._on_status("Slot radius %.4f — click the first centre, then the second (or type the length)" % main.sketch_mode.slot_radius)
		if main.sketch_chrome != null:
			main.sketch_chrome.release_dim_focus()
		return
	_apply_dimension(value)

## Unparseable dim blank (WP1 emits dim_rejected). Success stays on
## _on_sketch_dim_submitted and does not re-read the LineEdit.
func _on_sketch_dim_rejected(raw: String) -> void:
	var main = host
	main._on_status("Cannot read dimension: " + raw)

func _on_sketch_distance_rejected(raw: String) -> void:
	var main = host
	main._on_status("Cannot read distance: " + raw)

func _extrude_end_label(end: String) -> String:
	match end:
		"through_all":
			return "Through All"
		"midplane":
			return "Midplane"
		"to_face":
			return "Up To Surface"
		_:
			return "Blind"

func _distance_line_raw_text() -> String:
	var main = host
	if main.sketch_chrome == null:
		return ""
	if main.sketch_chrome.has_method("_distance_raw_text"):
		return str(main.sketch_chrome._distance_raw_text())
	if main.sketch_chrome._extrude_spin == null:
		return ""
	var edit: LineEdit = main.sketch_chrome._extrude_spin.get_line_edit()
	if edit == null:
		return ""
	return edit.text

func _on_sketch_finish(op: String, distance: float, end: String = "blind", thin_thickness: float = 0.0, thin_type: String = "one_side", flip_side: bool = false, selected_contours: Array = []) -> void:
	var main = host
	main.extrude_distance.value = distance
	match op:
		"cut": main.finish_op.selected = 1
		"fuse": main.finish_op.selected = 2
		_: main.finish_op.selected = 0
	# Blind Distance is unused once End is Up To Surface. Capture the solved
	# sketch-to-face depth before finish_extrude leaves the session.
	var status_dist =  distance
	var have_uts_depth =  false
	if end == "to_face" and main.sketch_mode != null \
			and main.sketch_mode.has_method("up_to_surface_depth"):
		var solved =  main.sketch_mode.up_to_surface_depth()
		if is_finite(solved):
			status_dist = solved
			have_uts_depth = true
	var draft =  0.0
	var inward =  true
	if main.sketch_chrome != null and main.sketch_chrome.has_method("draft_deg"):
		draft = main.sketch_chrome.draft_deg()
	main.sketch_mode.finish_extrude(distance, op, end, thin_thickness, thin_type, flip_side,
			selected_contours, draft, inward)
	if absf(draft) >= 75.0 and main.sketch_mode != null and main.sketch_mode.active:
		if main.sketch_chrome != null and main.sketch_chrome.has_method("set_draft_deg"):
			main.sketch_chrome.set_draft_deg(15.0)
	# Failures keep the sketch open and already wrote the failure sentence.
	if main.sketch_mode != null and not main.sketch_mode.active:
		if end == "to_face" and not have_uts_depth:
			main._on_status("Extrude %s" % _extrude_end_label(end))
		elif absf(draft) > 1e-6:
			main._on_status("Cut Blind %.4f mm, draft %.0f° inward" % [absf(status_dist), draft] if op == "cut"
					else "Extrude %s %.4f mm, draft %.0f°" % [_extrude_end_label(end), status_dist, draft])
		else:
			main._on_status("Extrude %s %.4f mm" % [_extrude_end_label(end), status_dist])
		# FinishBar / Extrude chip kept focus after the session ended, so Esc
		# never reached cancel_stack (walk 1 N17 third Esc).
		if main.interaction != null and main.interaction.has_method("return_viewport_keys"):
			main.interaction.return_viewport_keys()

func _selected_entity() -> String:
	var main = host
	return main.view.selected_face if main.view.selected_face != "" else main.view.selected_body

func _save_card_text(alias_text: String, notes_text: String) -> void:
	var main = host
	var target =  _selected_entity()
	if target == "":
		return
	main.view.doc.set_card_alias(target, alias_text)
	main.view.doc.set_card_notes(target, notes_text)
	main.card_panel.text = main.view.selection_card()
	main._on_status("Card text saved")

func _on_selection_changed(_body: String, _face: String) -> void:
	var main = host
	var md =  main.view.selection_card()
	main.card_panel.text = md if md != "" else "[i]nothing selected[/i]"
	var target =  _selected_entity()
	main.alias_edit.text = main.view.doc.get_card_alias(target) if target != "" else ""
	main.notes_edit.text = main.view.doc.get_card_notes(target) if target != "" else ""
	main.alias_edit.editable = target != ""
	main.notes_edit.editable = target != ""
	main._update_panel_visibility()
	if main.view_hud != null:
		main.view_hud.sync_from_view(main.view)

func _on_document_changed() -> void:
	var main = host
	_on_selection_changed(main.view.selected_body, main.view.selected_face)

## After creating a feature: open params ONLY if Timeline is already user-shown.
## Never force Timeline on — that broke "hidden until requested."
func open_feature_params(fid: String, lead: String = "") -> void:
	var main = host
	if fid == "" or main.timeline == null:
		return
	var head =  "Feature created" if lead == "" else lead
	if not main.show_timeline:
		main._on_status(head + " — View ▸ Timeline to edit parameters")
		return
	main._update_panel_visibility()
	main.timeline.refresh()
	main.timeline._select_feature(fid)
	if main.timeline.property_panel != null and main.timeline.property_panel.visible:
		main._on_status(head + " — adjust parameters (Esc cancels, deselect keeps)")
	else:
		main._on_status(head + " — edit Params (JSON) if needed")

## Esc / Cancel: close PropertyPanel if open.
func cancel_property_panel() -> bool:
	var main = host
	if main.timeline == null or main.timeline.property_panel == null:
		return false
	if not main.timeline.property_panel.visible:
		return false
	if not main.timeline.property_panel.has_pending_edits():
		return false
	main.timeline.property_panel.cancel_edits()
	main._sync_view_menu_checks()
	main._update_panel_visibility()
	return true

func _on_exit_sketch_pressed() -> void:
	var main = host
	if main.sketch_mode == null:
		return
	if main.sketch_mode.has_method("is_empty_new_sketch") and main.sketch_mode.is_empty_new_sketch():
		if main._empty_sketch_dialog != null:
			main._empty_sketch_dialog.popup_centered()
		return
	main.sketch_mode.exit_sketch()
	if main.sketch_mode.active:
		main.sketch_mode.cancel()
		main._on_status("Sketch edit discarded — last saved profile kept")

func _on_empty_sketch_discard_confirmed() -> void:
	var main = host
	if main.sketch_mode != null:
		main.sketch_mode.exit_sketch()
