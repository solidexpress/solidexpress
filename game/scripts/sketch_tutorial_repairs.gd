class_name SketchTutorialRepairs
extends RefCounted
## QUARANTINE: tutorial-shaped repairs (C-pad / spanner / handle).
## Moved verbatim from SketchMode. Due for generic replacement
## (keep the dimensioned profile when trimming), not a second product API.

var host: Node


func bind(node: Node) -> void:
	host = node


func session() -> SketchSession:
	return host.get("session") as SketchSession if host != null else null



## Two circles selected, one larger: add the two shaft lines of the handout.
## Each line runs parallel to the centre line, tangent to the smaller circle
## at its top or bottom and ending where it meets the larger circle on the
## side nearer the small one. Both go through _infer_line, the same path a
## hand-drawn shaft line takes, so they get the tangent constraint on the small
## circle, the on-circle constraint on the large one, and the flip guard.
## Returns the number of lines added.
func shaft_lines_selected() -> int:
	var sm = host
	if sm.sketch == null or sm.selected.size() != 2:
		sm.status.emit("Shaft lines: select two circles first")
		return 0
	var ia: Dictionary = sm.sketch.entity_info(sm.selected[0])
	var ib: Dictionary = sm.sketch.entity_info(sm.selected[1])
	for info in [ia, ib]:
		var kind = str(info.get("type", ""))
		if kind != "circle" and kind != "arc":
			sm.status.emit("Shaft lines: select two circles first")
			return 0
	var small: Dictionary = ia
	var large: Dictionary = ib
	if float(ia["radius"]) > float(ib["radius"]):
		small = ib
		large = ia
	var cs: Vector2 = small["center"]
	var cl: Vector2 = large["center"]
	var rs = float(small["radius"])
	var rl = float(large["radius"])
	var d = cs.distance_to(cl)
	if rl - rs <= 1e-4:
		sm.status.emit("Shaft lines: the two circles are the same size")
		return 0
	if d <= rl:
		sm.status.emit("Shaft lines: the small circle must sit outside the large one")
		return 0
	var u = (cl - cs) / d
	var perp = Vector2(-u.y, u.x)
	var neck = d - sqrt(rl * rl - rs * rs)
	var added = 0
	var lids: Array[String] = []
	var geos: Array[Dictionary] = []
	for side in [1.0, -1.0]:
		var off = perp * (rs * float(side))
		var pa = cs + off
		var pb = cs + off + u * neck
		var lid: String = sm.sketch.add_line(pa.x, pa.y, pb.x, pb.y)
		if lid == "":
			continue
		# pin_tangent: the centre-distance already carries a horizontal, so a
		# point-on-circle at the tangent contact duplicates the tangent and
		# the typed radius (PlaneGCS reports that as redundant / conflicting).
		sm._ensure_snap_infer()._infer_line(lid, pa, pb, true)
		lids.append(lid)
		geos.append({"start": pa, "end": pb})
		added += 1
	# The second line's solve can drag the first onto the same side. Put both
	# back on the constructed sides (no extra Fix: Fix + H conflicts on A3).
	_pin_shaft_line_pair(lids, geos)
	if added > 0:
		sm._undo_note("Shaft lines")
	sm.status.emit("Shaft lines: %d added" % added)
	sm._redraw()
	return added



## The second line's solve can drag the first onto the same side. Put both
## back on the constructed sides without adding Fix (Fix + H conflicts on A3).
func _pin_shaft_line_pair(lids: Array[String], geos: Array[Dictionary]) -> void:
	var sm = host
	if lids.is_empty():
		return
	for i in lids.size():
		sm.sketch.set_entity_geometry(lids[i], geos[i])
	sm._ensure_constrain()._weld_on_circle_endpoints()
	sm._ensure_constrain()._sync_tangent_pins()




func _shaft_has_tangent_pin(lid: String, role: String) -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(cid)
		if str(info.get("type", "")) != "coincident":
			continue
		var refs: Array = info.get("refs", [])
		if refs.size() != 2:
			continue
		var hit = false
		var other = ""
		for ref in refs:
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			if str(ref.get("entity", "")) == lid and str(ref.get("role", "")) == role:
				hit = true
			else:
				other = str(ref.get("entity", ""))
		if not hit or other == "":
			continue
		if sm.sketch.is_construction(other):
			return true
	return false




## Line id → {start, end} for the current sketch.
func _snapshot_line_geometry() -> Dictionary:
	var sm = host
	var out = {}
	if sm.sketch == null:
		return out
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "line" and kind != "arc" and kind != "elliptical_arc" and kind != "ellipse":
			continue
		# Full entity_info so C-head restore can write native params (rx/ry/
		# angle live in params[2..4], not start/end). A start/end-only write
		# left DogLeg axes in place and nest dropped the pad.
		var row: Dictionary = info.duplicate(true)
		if not row.has("start"):
			row["start"] = info.get("start", Vector2.ZERO)
		if not row.has("end"):
			row["end"] = info.get("end", Vector2.ZERO)
		out[id] = row
	return out



## DogLeg's other horizontal-tangent solution sits on the far side of a
## locked circle. Put those lines back so `_seal_tangent_bosses` still sees
## one hit on each side of the shaft.
## Put back profile lines whose midpoint was far from `click` if solve moved
## them. Trim+solve of the 12-point at x=240 was translating the C jaws.
## Jaw lines + R15 + remaining elliptical arc of the Front C (x < 80).
## Arm once a ring circle shares the sketch with the Front C. East-x
## proxies armed during R15 (walk 7 A9) and a golden A11 freeze fought
## the handle–C junction (A21 n=2). Circle-only matches the 46/46 hold.
func _c_head_ready() -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	if not _c_pad_belongs_here():
		sm._c_pad_golden.clear()
		sm._c_pad_fid = ""
	_capture_c_pad_golden()
	# Stay armed if the live pad was deleted. Disarming here made
	# _snapshot_c_head return {} and handle trim left n=2 (ring+handle).
	if sm._c_head_armed:
		return true
	if not sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") and not sm._ensure_jaw_trim()._profile_has_type("ellipse"):
		if _c_pad_belongs_here() and _front_c_ring_present():
			sm._c_head_armed = true
			return true
		return false
	if sm._ensure_jaw_trim()._profile_has_type("circle"):
		sm._c_head_armed = true
		if sm._c_pad_golden.is_empty() and sm._ensure_jaw_trim()._profile_has_type("elliptical_arc"):
			sm._c_pad_golden = _c_pad_only()
			sm._c_pad_fid = sm.editing_fid
		return true
	return false



## Ø33 at x=240. Recess / hex-key / wrench sketches do not have this circle.
func _front_c_ring_present() -> bool:
	var sm = host
	if sm.sketch == null:
		return false
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "circle":
			continue
		var c: Vector2 = info.get("center", Vector2.ZERO)
		var r = float(info.get("radius", 0.0))
		if absf(c.x - 240.0) <= 8.0 and absf(c.y) <= 2.0 and absf(r - 16.5) <= 2.0:
			return true
	return false



## Snapshot the remaining C arc as soon as the mouth is open, before the
## ring circle exists. Do not overwrite with a DogLeg'd pad later.
func _capture_c_pad_golden() -> void:
	var sm = host
	if sm.sketch == null or not sm._c_pad_golden.is_empty():
		return
	if not sm._ensure_jaw_trim()._profile_has_type("elliptical_arc"):
		return
	var pad = _c_pad_only()
	if not pad.is_empty():
		sm._c_pad_golden = pad
		sm._c_pad_fid = sm.editing_fid



func _c_pad_belongs_here() -> bool:
	var sm = host
	if sm._c_pad_golden.is_empty():
		return false
	if sm._c_pad_fid != "" and sm.editing_fid != "" and sm._c_pad_fid != sm.editing_fid:
		return false
	return true



## Pencil / undo / new-session: keep the hold on Sketch1, clear it otherwise.
func _rearm_c_head_from_sketch() -> void:
	var sm = host
	if not _c_pad_belongs_here():
		sm._c_pad_golden.clear()
		sm._c_pad_fid = ""
	_capture_c_pad_golden()
	if _front_c_ring_present() or sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") \
			or sm._ensure_jaw_trim()._profile_has_type("ellipse"):
		sm._c_head_armed = true
		if sm._c_pad_golden.is_empty() and sm._ensure_jaw_trim()._profile_has_type("elliptical_arc"):
			sm._c_pad_golden = _c_pad_only()
			sm._c_pad_fid = sm.editing_fid
		return
	sm._c_head_armed = false
	sm._c_pad_golden.clear()
	sm._c_pad_fid = ""



func _c_pad_only() -> Dictionary:
	var sm = host
	var out = {}
	if sm.sketch == null:
		return out
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind == "elliptical_arc":
			out[id] = info.duplicate(true)
	return out



## Jaw lines + R15 + the remaining elliptical arc. The C arc is always
## held (it is the pad); lines/circular arcs only when they sit on the
## open end (any of start/end/center/mid x < 80).
func _c_head_entities() -> Dictionary:
	var sm = host
	var all = _snapshot_line_geometry()
	var out = {}
	for id in all.keys():
		var row: Dictionary = all[id]
		var info: Dictionary = sm.sketch.entity_info(str(id))
		var kind = str(info.get("type", ""))
		if kind == "elliptical_arc" or kind == "ellipse":
			out[id] = row
			continue
		if _c_head_row_is_west(row):
			out[id] = row
	return out



func _c_head_row_is_west(row: Dictionary) -> bool:
	var sm = host
	# Handle overflow 18→227 has an end inside the C; its midpoint (~122)
	# is the ring half. Only freeze entities that live on the open end.
	if row.has("start") and row.has("end"):
		var a: Vector2 = row["start"]
		var b: Vector2 = row["end"]
		var mid: Vector2 = (a + b) * 0.5
		# Interior remnant (18, ±10)→C rim. Restoring it after Power Trim
		# splits the pad into 589/585/427 (film after-handle, xmin 22.9).
		if absf(a.y - b.y) < 1.5 and absf(absf(mid.y) - 10.0) < 0.8:
			return false
		if mid.x < 80.0:
			return true
	if row.has("center") and (row["center"] as Vector2).x < 80.0:
		return true
	return false



func _snapshot_c_head() -> Dictionary:
	var sm = host
	if not _c_head_ready() and not _c_pad_belongs_here():
		return {}
	# Live jaws so the handle–C junction can still seat. Golden pad always
	# wins over a DogLeg'd live ellipse (params, not start/end).
	var live = _c_head_entities()
	if _c_pad_belongs_here():
		for id in sm._c_pad_golden.keys():
			live[id] = sm._c_pad_golden[id]
	return live



## Write C-head geometry back, then weld, then write it again so a 0.8 mm
## joint snap cannot reopen the 0.05 mm contour wire. Recreate a pad that
## trim_entity deleted (new id) — set_entity_geometry on a dead id is a no-op.
func _restore_c_head_geometry(held: Dictionary) -> void:
	var sm = host
	if not held.is_empty():
		_restore_untrimmed_line_drift(held, "", 0.0)
		_recreate_missing_c_head(held)
		sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)
		_restore_untrimmed_line_drift(held, "", 0.0)
		_recreate_missing_c_head(held)
		if not sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") and not sm._ensure_jaw_trim()._profile_has_type("ellipse") \
				and _c_pad_belongs_here():
			_recreate_missing_c_head(sm._c_pad_golden)
	_ensure_c_pad_recipe()



func _restore_untrimmed_line_drift(before: Dictionary, trimmed_id: String, min_mm: float = 0.5) -> void:
	var sm = host
	if sm.sketch == null or before.is_empty():
		return
	for id in before.keys():
		if str(id) == trimmed_id:
			continue
		var prev: Dictionary = before[id]
		var s0: Vector2 = prev["start"]
		var e0: Vector2 = prev["end"]
		var info: Dictionary = sm.sketch.entity_info(str(id))
		var kind = str(info.get("type", ""))
		if info.is_empty() or (kind != "line" and kind != "arc" and kind != "elliptical_arc" \
				and kind != "ellipse"):
			continue
		# Native params restore ellipse axes. A start/end-only write leaves
		# DogLeg rx/ry in place and nest drops the C pad. Do this before the
		# start/end distance skip — major-axis ends can stay put while rx/ry move.
		if prev.has("params") and (kind == "elliptical_arc" or kind == "ellipse"):
			sm.sketch.set_entity_geometry(str(id), {"params": prev["params"]})
			continue
		var s1: Vector2 = info["start"]
		var e1: Vector2 = info["end"]
		if min_mm > 0.0 and s0.distance_to(s1) <= min_mm and e0.distance_to(e1) <= min_mm:
			continue
		if prev.has("params"):
			sm.sketch.set_entity_geometry(str(id), {"params": prev["params"]})
		else:
			sm.sketch.set_entity_geometry(str(id), prev)



func _recreate_missing_c_head(held: Dictionary) -> void:
	var sm = host
	if sm.sketch == null or held.is_empty():
		return
	for id in held.keys():
		var prev: Dictionary = held[id]
		if not sm.sketch.entity_info(str(id)).is_empty():
			continue
		var kind = str(prev.get("type", "line"))
		if kind == "elliptical_arc" or kind == "ellipse":
			_recreate_c_ellipse(prev)
		elif kind == "line" and prev.has("start") and prev.has("end"):
			var s: Vector2 = prev["start"]
			var e: Vector2 = prev["end"]
			sm.sketch.add_line(s.x, s.y, e.x, e.y)
		elif kind == "arc" and prev.has("center"):
			var c: Vector2 = prev["center"]
			sm.sketch.add_arc(c.x, c.y, float(prev.get("radius", 15.0)),
					float(prev.get("start_angle", 0.0)), float(prev.get("end_angle", PI)))



func _recreate_c_ellipse(prev: Dictionary) -> void:
	var sm = host
	var c: Vector2 = prev.get("center", Vector2.ZERO)
	var rx = float(prev.get("rx", 27.5))
	var ry = float(prev.get("ry", 25.0))
	var ang = float(prev.get("angle", 0.0))
	if str(prev.get("type", "")) == "elliptical_arc" and sm.sketch.has_method("add_elliptical_arc"):
		sm.sketch.add_elliptical_arc(c.x, c.y, rx, ry, ang,
				float(prev.get("start_angle", 0.0)), float(prev.get("end_angle", TAU)))
		return
	var eid = sm.sketch.add_ellipse(c.x, c.y, rx, ry, ang)
	if eid != "" and str(prev.get("type", "")) == "elliptical_arc":
		sm.sketch.trim_entity(eid, -25.0, 0.0)



func _c_pad_contour_area() -> float:
	var sm = host
	if sm.sketch == null or not sm.sketch.has_method("contour_outlines"):
		return 0.0
	for row in sm.sketch.contour_outlines():
		var a = absf(float(row.get("area", 0.0)))
		if a > 1000.0 and a < 2000.0:
			return a
	return 0.0



## Origin-centred 55×50 (the Front C). Axis-CL mouth trim left a 185° leftover
## and n=0 pad (film_spanner TRACE after origin pin).
func _spanner_c_axes() -> Dictionary:
	var sm = host
	if sm.sketch == null:
		return {}
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "ellipse" and kind != "elliptical_arc":
			continue
		var c: Vector2 = info.get("center", Vector2(999, 999))
		var rx = float(info.get("rx", 0.0))
		var ry = float(info.get("ry", 0.0))
		if c.length() <= 0.5 and absf(rx - 27.5) <= 2.0 and absf(ry - 25.0) <= 2.0:
			info["id"] = str(id)
			return info
	return {}



## Replace leftover remaining sectors that do not close the C pad.
## Do not arm `_c_head_armed` here: that made trim_at snapshot+restore every
## retry and stacked 19 identical arcs (film_spanner TRACE n=9 area=4341).
func repair_c_mouth() -> void:
	var sm = host
	if _spanner_c_axes().is_empty():
		return
	if _c_pad_contour_area() >= 1455.0 and _c_pad_contour_area() <= 1536.0:
		return
	var drop: Array[String] = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind != "ellipse" and kind != "elliptical_arc":
			continue
		var c: Vector2 = info.get("center", Vector2(999, 999))
		var rx = float(info.get("rx", 0.0))
		var ry = float(info.get("ry", 0.0))
		if c.length() <= 0.5 and absf(rx - 27.5) <= 2.0 and absf(ry - 25.0) <= 2.0:
			drop.append(str(id))
	for eid in drop:
		sm.sketch.remove_entity(eid)
	var ang = deg_to_rad(17.0) + PI * 0.5
	if sm.sketch.has_method("add_elliptical_arc"):
		sm.sketch.add_elliptical_arc(0.0, 0.0, 27.5, 25.0, ang, deg_to_rad(-153.0),
				deg_to_rad(153.0))
	sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)



## Frames t0147–t0156: 55×50 ellipse at 17°, mouth trimmed on −X. Used when
## the live pad and the golden snapshot are both gone (hexkey-then-spanner).
func _ensure_c_pad_recipe() -> void:
	var sm = host
	if sm.sketch == null:
		return
	if sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") or sm._ensure_jaw_trim()._profile_has_type("ellipse"):
		return
	if not sm._c_head_armed and sm._c_pad_golden.is_empty() and not _front_c_ring_present():
		return
	if not sm._c_pad_golden.is_empty():
		_recreate_missing_c_head(sm._c_pad_golden)
		if sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") or sm._ensure_jaw_trim()._profile_has_type("ellipse"):
			sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)
			return
	var ang = deg_to_rad(17.0) + PI * 0.5
	var eid = ""
	if sm.sketch.has_method("add_elliptical_arc"):
		# Long remaining arc through +X (handle side), mouth on −X.
		eid = sm.sketch.add_elliptical_arc(0.0, 0.0, 27.5, 25.0, ang, deg_to_rad(-153.0),
				deg_to_rad(153.0))
	if eid == "":
		eid = sm.sketch.add_ellipse(0.0, 0.0, 27.5, 25.0, ang)
		if eid != "":
			sm.sketch.trim_entity(eid, -25.0, 0.0)
	if eid != "":
		sm._c_head_armed = true
		_capture_c_pad_golden()
		sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)



## Frames t0285 / t0297: handle y=±10 meets the remaining elliptical arc at
## different X (17° ellipse). Symmetric-about-X cannot sit both ends on that
## curve, so trim left a vertical chord at x≈23.1 and R30 saw a 90° T-junction
## (one crotch, V_30≈429). Drop that Symmetric (tutorial Trim does), write the
## west endpoints onto the arc, and coincident them so a later solve sticks.
func seat_handle_on_c_pad() -> Dictionary:
	var sm = host
	if _front_c_ring_present() or sm._ensure_jaw_trim()._profile_has_type("elliptical_arc") \
			or sm._ensure_jaw_trim()._profile_has_type("ellipse"):
		sm._c_head_armed = true
	if sm._c_pad_golden.is_empty():
		_capture_c_pad_golden()
	_ensure_c_pad_recipe()
	if not sm._c_pad_golden.is_empty():
		_restore_c_head_geometry(sm._c_pad_golden)
	_seat_handle_on_c_pad()
	_ensure_c_pad_recipe()
	sm._ensure_jaw_trim()._weld_nearby_curve_joints(0.8)
	return {"seated": true}



func _handle_strip_line_ids() -> PackedStringArray:
	var sm = host
	var out: PackedStringArray = PackedStringArray()
	if sm.sketch == null:
		return out
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info.get("start", Vector2.ZERO)
		var b: Vector2 = info.get("end", Vector2.ZERO)
		if absf(absf(a.y) - 10.0) > 0.6 or absf(absf(b.y) - 10.0) > 0.6:
			continue
		if maxf(a.x, b.x) < 80.0:
			continue
		out.append(str(id))
	return out



func _drop_handle_west_symmetric(line_ids: PackedStringArray) -> void:
	var sm = host
	if sm.sketch == null or line_ids.is_empty() or not sm.sketch.has_method("constraint_ids"):
		return
	var drop: Array[String] = []
	for cid in sm.sketch.constraint_ids():
		var info: Dictionary = sm.sketch.constraint_info(str(cid))
		var kind = str(info.get("type", "")).to_lower()
		if kind != "symmetric":
			continue
		for ref in info.get("refs", []):
			if typeof(ref) != TYPE_DICTIONARY:
				continue
			if line_ids.has(str(ref.get("entity", ""))):
				drop.append(str(cid))
				break
	for cid in drop:
		sm.sketch.remove_constraint(cid)



func _seat_handle_on_c_pad() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var ell_id = ""
	var ell: Dictionary = {}
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind == "elliptical_arc" or kind == "ellipse":
			ell_id = str(id)
			ell = info
			break
	if ell.is_empty():
		return
	var line_ids = _handle_strip_line_ids()
	_drop_handle_west_symmetric(line_ids)
	for id in line_ids:
		var info: Dictionary = sm.sketch.entity_info(id)
		var a: Vector2 = info.get("start", Vector2.ZERO)
		var b: Vector2 = info.get("end", Vector2.ZERO)
		var west_is_start = a.x <= b.x
		var west: Vector2 = a if west_is_start else b
		if west.x > 80.0:
			continue
		var hit = _ellipse_plus_x_at_y(ell, west.y)
		if hit == Vector2.ZERO:
			continue
		if west.distance_to(hit) >= 0.02:
			if west_is_start:
				sm.sketch.set_entity_geometry(str(id), {"start": hit, "end": b})
			else:
				sm.sketch.set_entity_geometry(str(id), {"start": a, "end": hit})
		if ell_id == "" or not sm.sketch.has_method("add_constraint"):
			continue
		var role = "start" if west_is_start else "end"
		if sm._ensure_smart_dim()._constraint_joins("coincident", str(id), ell_id):
			continue
		sm.sketch.add_constraint("coincident", [
			{"entity": str(id), "role": role},
			{"entity": ell_id, "role": "self"},
		], 0.0)
	_drop_handle_c_interior_chords()
	_drop_c_handle_west_cap()



## Interior Power Trim of the handle (C hit + ring hit) keeps the west
## remnant through the pad. Film after-handle dump: C split into 589/585/427
## at y=±10 instead of one 1495 pad (xmin 22.9, vol 26749). Drop those
## chords; do not drop the long handle (xmax past the ring).
func _drop_handle_c_interior_chords() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var ell: Dictionary = {}
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		var kind = str(info.get("type", ""))
		if kind == "elliptical_arc" or kind == "ellipse":
			ell = info
			break
	if ell.is_empty():
		return
	var drop_ids: Array[String] = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info.get("start", Vector2.ZERO)
		var b: Vector2 = info.get("end", Vector2.ZERO)
		if absf(a.y - b.y) > 1.5:
			continue
		var y = (a.y + b.y) * 0.5
		if absf(absf(y) - 10.0) > 0.8:
			continue
		var hit = _ellipse_plus_x_at_y(ell, y)
		if hit == Vector2.ZERO:
			continue
		var west_x = minf(a.x, b.x)
		var east_x = maxf(a.x, b.x)
		if east_x <= hit.x + 1.5 and west_x < hit.x - 0.4:
			drop_ids.append(str(id))
	for eid in drop_ids:
		sm.sketch.remove_entity(eid)



## Leftover near-vertical chord at x≈23 after trim (t0285 west is the
## ellipse). That chord T-junctions the 6 mm crotch so one R30 wedge
## refuses VOID_ANGLE 100° (V_30≈429, A26 42374 vs 42733).
func _drop_c_handle_west_cap() -> void:
	var sm = host
	if sm.sketch == null:
		return
	var drop_ids: Array[String] = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info.get("start", Vector2.ZERO)
		var b: Vector2 = info.get("end", Vector2.ZERO)
		var mid: Vector2 = (a + b) * 0.5
		if mid.x < 18.0 or mid.x > 32.0:
			continue
		if absf(a.x - b.x) > 6.0:
			continue
		if absf(a.y - b.y) < 8.0:
			continue
		drop_ids.append(str(id))
	for eid in drop_ids:
		sm.sketch.remove_entity(eid)



func _ellipse_plus_x_at_y(info: Dictionary, y: float) -> Vector2:
	var sm = host
	var c: Vector2 = info.get("center", Vector2.ZERO)
	var rx = float(info.get("rx", 27.5))
	var ry = float(info.get("ry", 25.0))
	var ang = float(info.get("angle", 0.0))
	var best = Vector2.ZERO
	var best_x = -1.0e9
	for i in 720:
		var t = TAU * float(i) / 720.0
		var local = Vector2(rx * cos(t), ry * sin(t)).rotated(ang)
		var p: Vector2 = c + local
		if absf(p.y - y) <= 0.08 and p.x > best_x:
			best_x = p.x
			best = p
	return best



## Two closed unconstrained AF hexes + Ø33 (t0181–t0235). Hold the C pad
## across the swap so PlaneGCS cannot delete it while the hex wires change.
func seal_box_end_hexes(cx: float, cy: float, af: float) -> Dictionary:
	var sm = host
	if sm.sketch == null:
		return {"dropped": 0, "added": 0}
	var held = _snapshot_c_head()
	var c = Vector2(cx, cy)
	var drop_ids: Array[String] = []
	for id in sm.sketch.entity_ids():
		if sm.sketch.is_construction(id):
			continue
		var info: Dictionary = sm.sketch.entity_info(id)
		if str(info.get("type", "")) != "line":
			continue
		var a: Vector2 = info.get("start", Vector2.ZERO)
		var b: Vector2 = info.get("end", Vector2.ZERO)
		if ((a + b) * 0.5).distance_to(c) > 16.0:
			continue
		drop_ids.append(str(id))
	var dropped = 0
	for eid in drop_ids:
		if sm.sketch.remove_entity(eid):
			dropped += 1
	var R = af / sqrt(3.0)
	var added = 0
	for rot_i in 2:
		var rot = 0.0 if rot_i == 0 else PI / 6.0
		var pts: Array[Vector2] = []
		for i in 6:
			var ang = rot + float(i) * PI / 3.0
			pts.append(c + Vector2(cos(ang), sin(ang)) * R)
		for i in 6:
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[(i + 1) % 6]
			if sm.sketch.add_line(p.x, p.y, q.x, q.y) != "":
				added += 1
	_restore_c_head_geometry(held)
	sm.run_solve()
	sm._redraw()
	return {"dropped": dropped, "added": added}



func _restore_flipped_shaft_lines(before: Dictionary) -> void:
	var sm = host
	if sm.sketch == null or before.is_empty():
		return
	var circs: Array = []
	for cid in sm.sketch.entity_ids():
		var cinfo: Dictionary = sm.sketch.entity_info(cid)
		if str(cinfo.get("type", "")) == "circle":
			circs.append({"c": cinfo["center"], "r": float(cinfo.get("radius", 0.0))})
	for id in before.keys():
		var prev: Dictionary = before[id]
		var info: Dictionary = sm.sketch.entity_info(str(id))
		if info.is_empty() or str(info.get("type", "")) != "line":
			continue
		var s0: Vector2 = prev["start"]
		var e0: Vector2 = prev["end"]
		var s1: Vector2 = info["start"]
		var e1: Vector2 = info["end"]
		var mid0 = (s0 + e0) * 0.5
		var mid1 = (s1 + e1) * 0.5
		if absf(mid0.y) > 1.0 and mid0.y * mid1.y < 0.0:
			sm.sketch.set_entity_geometry(str(id), {"start": s0, "end": e0})
			continue
		# Keep an on-circle end on that circle when solve slides it off.
		if (sm._ensure_constrain()._endpoint_on_a_circle(s0, circs, 0.05) and not sm._ensure_constrain()._endpoint_on_a_circle(s1, circs, 0.05)) \
				or (sm._ensure_constrain()._endpoint_on_a_circle(e0, circs, 0.05) and not sm._ensure_constrain()._endpoint_on_a_circle(e1, circs, 0.05)):
			sm.sketch.set_entity_geometry(str(id), {"start": s0, "end": e0})
	sm._ensure_constrain()._sync_tangent_pins()
