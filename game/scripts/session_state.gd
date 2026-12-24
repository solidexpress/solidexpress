class_name SessionState
extends RefCounted
## Single reset door for document / sketch scratch. Participants register a
## callable; reset(reason) calls them in ORDER. Scratch lives on SketchSession
## (replaced on reset), not on long-lived SketchMode / ViewportInteraction nodes.

enum Reason { NEW, OPEN, ESC, LEAVE_SKETCH, SUITE_BOOT }

const ORDER: PackedStringArray = [
	"diagnostics",
	"sketch_mode",
	"viewport_interaction",
	"ops_panel",
	"main_tool_state",
	"sx_ui",
]

## Reason for the in-flight (or last) reset. Callers set this before New/Open.
static var pending: int = Reason.NEW
## Same-frame Esc guard moved off ViewportInteraction (cluster-only field).
static var sketch_esc_frame: int = -1

static var _fn: Dictionary = {}
static var _running := false


static func register(name: String, fn: Callable) -> void:
	_fn[name] = fn


static func bind_skip_esc(name: String, fn: Callable) -> void:
	_fn[name] = func(reason: int) -> void:
		if reason != Reason.ESC and reason != Reason.LEAVE_SKETCH:
			fn.call()


static func bind_app(main: Node) -> void:
	bind_skip_esc("main_tool_state", Callable(main, "_reset_document_tool_state"))
	_fn["sx_ui"] = sx_ui_reset
	var ix = main.get("interaction")
	if ix != null:
		bind_skip_esc("viewport_interaction", Callable(ix, "reset_document_session"))
	var ops = main.get("ops_panel")
	if ops != null:
		bind_skip_esc("ops_panel", Callable(ops, "reset_document_session"))


static func is_running() -> bool:
	return _running


static func effective_reason(fallback: int) -> int:
	return pending if pending >= 0 else fallback


static func sx_ui_reset(reason: int) -> void:
	if reason == Reason.NEW or reason == Reason.OPEN or reason == Reason.SUITE_BOOT:
		SxUi.reset_input_state()


static func is_document_reason(reason: int) -> bool:
	return reason == Reason.NEW or reason == Reason.OPEN or reason == Reason.SUITE_BOOT


static func reset(reason: int) -> void:
	if not _fn.has("sx_ui"):
		_fn["sx_ui"] = sx_ui_reset
	if _running:
		return
	_running = true
	# File → New/Open/suite boot set pending first, then cancel() the sketch.
	# That inner Esc must not overwrite the document reason, or the later
	# _reset_document_tool_state door would skip chrome (finish Op/End).
	if is_document_reason(reason) or not is_document_reason(pending):
		pending = reason
	for name in ORDER:
		var fn: Callable = _fn.get(name, Callable())
		if fn.is_valid():
			fn.call(reason)
	_running = false
