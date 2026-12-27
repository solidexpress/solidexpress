class_name CommandRegistry
extends RefCounted
## Single source of truth for keyboard / mouse shortcut documentation (F1 Help)
## and for CommandBus registration. Handlers register against TABLE so Help,
## InputQueue named actions, and CommandBus.run share one vocabulary.


const TABLE: Array[Dictionary] = [
	# View (orbit_camera.gd + viewport_interaction display/section/gizmos)
	{"keys": "Empty-space drag", "context": "View", "desc": "Orbit camera"},
	{"keys": "Right-drag", "context": "View", "desc": "Orbit camera (click alone opens context menu)"},
	{"keys": "Two-finger drag", "context": "View", "desc": "Orbit camera (trackpad; hold left-click for more sensitivity)"},
	{"keys": "Shift+Two-finger", "context": "View", "desc": "Pan camera (trackpad)"},
	{"keys": "3-finger grip / Middle-drag", "context": "View", "desc": "Pan (SX/Fusion) or orbit (SW nav preset)"},
	{"keys": "Alt+Left-drag", "context": "View", "desc": "Orbit camera (SX/SW; Fusion pans like middle)"},
	{"keys": "Shift+Middle", "context": "View", "desc": "Orbit (SX/Fusion) or pan (SW nav preset)"},
	{"keys": "Alt+Shift+Left-drag", "context": "View", "desc": "Pan (SX/SW) or orbit (Fusion)"},
	{"keys": "Double-Middle", "context": "View", "desc": "Zoom extents — fit selection (or all)"},
	{"keys": "Wheel / pinch", "context": "View", "desc": "Zoom toward cursor (Ctrl+wheel / Ctrl+two-finger harder; zoom-out gently recenters on the model)"},
	{"keys": "Shift+Wheel", "context": "View", "desc": "Pan vertically"},
	{"keys": "Alt+Wheel", "context": "View", "desc": "Orbit yaw (pans horizontally while sketch view is locked)"},
	{"keys": "Shift+Alt+Wheel", "context": "View", "desc": "Pan horizontally"},
	{"keys": "One-finger drag", "context": "View", "desc": "Orbit (touch → mouse emulation / empty-drag)"},
	{"keys": "Two-finger drag / pinch", "context": "View", "desc": "Pan + pinch-zoom (touch screen)"},
	{"keys": "Arrow keys", "context": "View", "desc": "Pan the view"},
	{"keys": "Shift+Arrows", "context": "View", "desc": "Orbit the view"},
	{"keys": "WASD", "context": "View", "desc": "Fly: W/S in/out along look, A/D strafe (sketch tools keep these keys while sketching)"},
	{"keys": "Alt+WASD", "context": "View", "desc": "Screen-space pan (arrows also pan)"},
	{"keys": "+ / - / PageUp / PageDown", "context": "View", "desc": "Zoom in / out at view center"},
	{"keys": "Ctrl+Empty-drag", "context": "View", "desc": "Rubber-band box select"},
	{"keys": "Space", "context": "View", "desc": "Orientation panel (views / fit / named view)", "command": "view.orient"},
	{"keys": "Right-click", "context": "Model", "desc": "Selection context menu (Fillet / Active plane / Look at / Hide / Delete)"},
	{"keys": "S", "context": "Model", "desc": "Radial marking menu with recents and direction memory", "command": "marking"},
	{"keys": "Right-flick", "context": "Model", "desc": "Radial slot in that direction (S held + short right-drag; longer drag still orbits)", "command": "radial.flick"},
	{"keys": "Rotate arcs / Pull tip", "context": "Model", "desc": "Rotate about X/Y/Z or push/pull selected face"},
	{"keys": "/", "context": "Model", "desc": "Command palette — fuzzy search, suggestions for this selection", "command": "command.palette"},
	{"keys": "/", "context": "Sketch", "desc": "Command palette — fuzzy search", "command": "command.palette"},
	{"keys": "Enter", "context": "Model", "desc": "Repeat last command, or Extrude after finishing a sketch", "command": "command.repeat"},
	{"keys": "F / Home", "context": "View", "desc": "Zoom extents — fit selection (or all if none), centered on the objects", "command": "view.fit"},
	{"keys": "Shift+F / Shift+Home", "context": "View", "desc": "Zoom extents — fit all visible bodies", "command": "view.fit_all"},
	{"keys": "1", "context": "View", "desc": "Front view + zoom extents", "command": "view.front"},
	{"keys": "2", "context": "View", "desc": "Right view + zoom extents", "command": "view.right"},
	{"keys": "3", "context": "View", "desc": "Top view + zoom extents", "command": "view.top"},
	{"keys": "7", "context": "View", "desc": "Isometric view + zoom extents", "command": "view.iso"},
	{"keys": "4", "context": "View", "desc": "Back view + zoom extents", "command": "view.back"},
	{"keys": "6", "context": "View", "desc": "Left view + zoom extents", "command": "view.left"},
	{"keys": "8", "context": "View", "desc": "Bottom view + zoom extents", "command": "view.bottom"},
	{"keys": "5", "context": "View", "desc": "Toggle orthographic / perspective", "command": "view.proj"},
	{"keys": "View → Save", "context": "View", "desc": "Save named view (orientation + zoom + target)"},
	{"keys": "View → Saved name", "context": "View", "desc": "Restore that named view including zoom"},
	{"keys": "Shift+W", "context": "View", "desc": "Cycle display mode (shaded / edges / wireframe)", "command": "view.display"},
	{"keys": "K", "context": "View", "desc": "Toggle section view", "command": "section"},
	{"keys": "G", "context": "View", "desc": "Toggle origin gizmos and grid", "command": "view.grid"},
	{"keys": "View → Set Active Plane…", "context": "Model", "desc": "Click a flat face (or empty ground to reset) as the body-move plane"},
	# Model (viewport_interaction.gd)
	{"keys": "Click", "context": "Model", "desc": "Select body (again for face / edge)"},
	{"keys": "Empty click", "context": "Model", "desc": "Clear selection"},
	{"keys": "Hover A then B", "context": "Model", "desc": "Measure: X on A, then diagonal + Δx/Δy/Δz to B’s nearest edge (one pair)"},
	{"keys": "Esc (with measure X)", "context": "Model", "desc": "Clear hover measure ✕ marks (up to two)"},
	{"keys": "Shift+Click", "context": "Model", "desc": "Add / toggle multi-select (empty click keeps selection)"},
	{"keys": "Ctrl+Click", "context": "Model", "desc": "Add / toggle multi-select"},
	{"keys": "Shift+Left-drag (empty)", "context": "Model", "desc": "Window box select — only fully enclosed bodies / sketch pads"},
	{"keys": "Shift+Right-drag (empty)", "context": "Model", "desc": "Crossing box select — partial capture counts"},
	{"keys": "Ctrl+Left-drag (empty)", "context": "Model", "desc": "Window box select (alias of Shift+left-drag)"},
	{"keys": "Join / Subtract / Intersect / Group / Similar", "context": "Model", "desc": "Multi-body strip — booleans, isolate group, expand by feature kind"},
	{"keys": "Drag body", "context": "Model", "desc": "Move on the active plane; shows old/new center + editable Δ"},
	{"keys": "Lift grip (inset elevator)", "context": "Model", "desc": "Double-headed grip along the active-plane normal — leave / approach the plane"},
	{"keys": "Set as active plane", "context": "Model", "desc": "Face RMB / selection strip — use that flat face as the move plane"},
	{"keys": "O", "context": "Model", "desc": "Apply hole at the selected face or body top (Depth 0 = through-all; Ø = nominal + hole_compensation)", "command": "hole"},
	{"keys": "Shift+O", "context": "Model", "desc": "Arm Place hole… — click a point on a face", "command": "hole.place"},
	{"keys": "Ctrl+Shift+O", "context": "Model", "desc": "Arm Hole Wizard… — click multiple points, then Enter / Apply holes", "command": "hole.wizard"},
	{"keys": "Enter (Hole Wizard)", "context": "Model", "desc": "Commit accumulated multi-point holes as one Hole feature"},
	{"keys": "Esc (armed pick)", "context": "Model", "desc": "Cancel Hole Wizard or other armed precision pick"},
	{"keys": "Hole (selection strip)", "context": "Model", "desc": "Hole… size / depth / through-all dialog"},
	{"keys": "X / Y / Z (while moving)", "context": "Model", "desc": "Lock the body move to that axis (Z = lift along plane normal; tap again to free)"},
	{"keys": "Stretch arrow (face)", "context": "Model", "desc": "Single outward chevron — stretch that face; Enter refines Δ"},
	{"keys": "Drag rotate arc", "context": "Model", "desc": "Rotate about that axis; Enter refines Δ°"},
	{"keys": "Drag face", "context": "Model", "desc": "Push / pull selected face"},
	{"keys": "Del / Backspace", "context": "Model", "desc": "Delete selected body (or component instance)", "command": "delete"},
	{"keys": "Ctrl+A", "context": "Model", "desc": "Select all faces on body (or all bodies)", "command": "select_all"},
	{"keys": "Ctrl+X", "context": "Model", "desc": "Cut selected bodies to clipboard", "command": "cut"},
	{"keys": "Ctrl+C", "context": "Model", "desc": "Copy selected bodies to clipboard", "command": "copy"},
	{"keys": "Ctrl+V", "context": "Model", "desc": "Paste bodies offset 20% of bounds on the ground plane", "command": "paste"},
	{"keys": "Ctrl+Shift+V", "context": "Model", "desc": "Paste Special (custom / in-place offset)", "command": "paste_special"},
	{"keys": "Edit menu", "context": "Model", "desc": "Undo / Redo / Cut / Copy / Paste / Paste Special / Select All / Delete"},
	{"keys": "Drag instance", "context": "Model", "desc": "Move a component instance; mates re-solve on release"},
	{"keys": "Ctrl+Drag instance", "context": "Model", "desc": "Copy the instance, then drag the copy", "command": "assembly.copy_instance"},
	{"keys": "Alt+Drag instance", "context": "Model", "desc": "Ghost the target implicit connector; release to mate", "command": "assembly.drag_to_mate"},
	{"keys": "Ctrl+Z", "context": "Model", "desc": "Undo", "command": "undo"},
	{"keys": "Ctrl+Y", "context": "Model", "desc": "Redo", "command": "redo"},
	{"keys": "Ctrl+Shift+Z", "context": "Model", "desc": "Redo", "command": "redo"},
	# Voice (voice_capture.gd — hold-to-talk; registry is documentation only)
	{"keys": "V (hold)", "context": "Model", "desc": "Push-to-talk voice capture"},
	# Sketch (viewport_interaction._sketch_input)
	{"keys": "S", "context": "Sketch", "desc": "Select tool", "command": "sketch.tool.select"},
	{"keys": "L", "context": "Sketch", "desc": "Line tool", "command": "sketch.tool.line"},
	{"keys": "R", "context": "Sketch", "desc": "Rectangle tool", "command": "sketch.tool.rect"},
	{"keys": "C", "context": "Sketch", "desc": "Circle tool", "command": "sketch.tool.circle"},
	{"keys": "T", "context": "Sketch", "desc": "Trim tool", "command": "sketch.tool.trim"},
	{"keys": "X", "context": "Sketch", "desc": "Toggle construction on selection", "command": "sketch.construction"},
	{"keys": "A", "context": "Sketch", "desc": "Arc tool", "command": "sketch.tool.arc"},
	{"keys": "D", "context": "Sketch", "desc": "Smart dimension tool", "command": "sketch.tool.smart_dim"},
	{"keys": "E", "context": "Sketch", "desc": "Extend tool", "command": "sketch.tool.extend"},
	{"keys": "Ctrl+X / C / V / A", "context": "Sketch", "desc": "Cut / Copy / Paste / Select-all sketch entities"},
	{"keys": "Click badge", "context": "Sketch", "desc": "Select a constraint (H/V/∥/⊥/=/◉ glyphs)"},
	{"keys": "Del", "context": "Sketch", "desc": "Delete the selected constraint badge", "command": "delete"},
	{"keys": "Click dimension", "context": "Sketch", "desc": "Edit the value in place (Enter commits)"},
	{"keys": "Digits / finish-bar mm", "context": "Sketch", "desc": "While rubber-banding (1 DOF): type length/radius; Enter places; Esc unlocks"},
	{"keys": "Right-click / Done", "context": "Sketch", "desc": "End line / spline chain (Auto-close may close the loop)"},
	{"keys": "Esc", "context": "Sketch", "desc": "Clear measure ✕, unlock length, end chain, or discard sketch"},
	{"keys": "Exit Sketch", "context": "Sketch", "desc": "Commit sketch (yellow pad) and restore camera"},
	# Timeline (timeline_panel.gd)
	{"keys": "Drag row", "context": "Timeline", "desc": "Reorder features (blocked drops flash red)"},
	{"keys": "Drag rollback bar", "context": "Timeline", "desc": "Suspend features below the bar (double-click = roll to end)"},
	# File (main.gd _unhandled_input)
	{"keys": "Ctrl+S", "context": "File", "desc": "Save", "command": "file.save"},
	{"keys": "Ctrl+O", "context": "File", "desc": "Open", "command": "file.open"},
]


## Full shortcut table for HelpOverlay and tests.
static func entries() -> Array[Dictionary]:
	return TABLE


static func by_context() -> Dictionary:
	var out: Dictionary = {}
	for entry in TABLE:
		var ctx: String = entry["context"]
		if not out.has(ctx):
			out[ctx] = [] as Array
		(out[ctx] as Array).append(entry)
	return out


static func describe(keys: String) -> String:
	for entry in TABLE:
		var k: String = entry["keys"]
		if k == keys:
			return entry["desc"]
		# Slash-separated alternatives ("F / Home") also match each token.
		if " / " in k:
			for part in k.split(" / "):
				if part == keys:
					return entry["desc"]
	return ""


static func command_of(keys: String, context: String = "") -> String:
	for entry in TABLE:
		if context != "" and str(entry.get("context", "")) != context:
			continue
		if str(entry.get("keys", "")) == keys:
			return str(entry.get("command", ""))
	return ""


## Map a pressed key to a CommandBus name using TABLE chords.
static func match_event(event: InputEventKey, context: String = "") -> String:
	if event == null or not event.pressed or event.echo:
		return ""
	for entry in TABLE:
		if context != "" and str(entry.get("context", "")) != context:
			continue
		var cmd := str(entry.get("command", ""))
		if cmd == "":
			continue
		if _event_matches_keys(event, str(entry.get("keys", ""))):
			return cmd
	return ""


static func _event_matches_keys(event: InputEventKey, keys: String) -> bool:
	for part in keys.split(" / "):
		var chord := str(part).strip_edges()
		if chord == "":
			continue
		if _event_matches_chord(event, chord):
			return true
	return false


static func _event_matches_chord(event: InputEventKey, chord: String) -> bool:
	var want_ctrl := false
	var want_shift := false
	var want_alt := false
	var key_tok := ""
	for raw in chord.split("+"):
		var tok := str(raw).strip_edges()
		var up := tok.to_upper()
		if up == "CTRL" or up == "CONTROL":
			want_ctrl = true
		elif up == "SHIFT":
			want_shift = true
		elif up == "ALT":
			want_alt = true
		elif up == "META" or up == "CMD":
			want_ctrl = true
		else:
			key_tok = tok
	if key_tok == "":
		return false
	var code := _token_keycode(key_tok)
	if code < 0:
		return false
	if event.keycode != code:
		return false
	if bool(event.ctrl_pressed or event.meta_pressed) != want_ctrl:
		return false
	if bool(event.shift_pressed) != want_shift:
		return false
	if bool(event.alt_pressed) != want_alt:
		return false
	return true


static func _token_keycode(tok: String) -> int:
	var t := tok.strip_edges()
	match t:
		"/":
			return KEY_SLASH
		"F":
			return KEY_F
		"Home":
			return KEY_HOME
		"Space":
			return KEY_SPACE
		"K":
			return KEY_K
		"G":
			return KEY_G
		"W":
			return KEY_W
		"O":
			return KEY_O
		"S":
			return KEY_S
		"L":
			return KEY_L
		"R":
			return KEY_R
		"C":
			return KEY_C
		"T":
			return KEY_T
		"X":
			return KEY_X
		"A":
			return KEY_A
		"D":
			return KEY_D
		"E":
			return KEY_E
		"V":
			return KEY_V
		"Y":
			return KEY_Y
		"Z":
			return KEY_Z
		"Del", "Delete":
			return KEY_DELETE
		"Backspace":
			return KEY_BACKSPACE
		"Esc", "Escape":
			return KEY_ESCAPE
		"Enter":
			return KEY_ENTER
		"1":
			return KEY_1
		"2":
			return KEY_2
		"3":
			return KEY_3
		"4":
			return KEY_4
		"5":
			return KEY_5
		"6":
			return KEY_6
		"7":
			return KEY_7
		"8":
			return KEY_8
		_:
			return -1


static func help_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for ctx in ["View", "Model", "Sketch", "Timeline", "File"]:
		lines.append("[%s]" % ctx)
		for entry in TABLE:
			if str(entry.get("context", "")) != ctx:
				continue
			lines.append("%s\t%s" % [str(entry.get("keys", "")), str(entry.get("desc", ""))])
	return "\n".join(lines)
