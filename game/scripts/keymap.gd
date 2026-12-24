class_name Keymap
extends RefCounted
## Display strings for shortcuts. CommandRegistry.TABLE is the only table.


static func keys_for(command: String, context: String = "") -> String:
	if command == "":
		return ""
	var found := ""
	for entry in CommandRegistry.TABLE:
		if str(entry.get("command", "")) != command:
			continue
		if context != "" and str(entry.get("context", "")) != context:
			continue
		var keys := str(entry.get("keys", ""))
		if keys != "":
			return keys
		found = keys
	return found


static func label(command: String, fallback: String = "") -> String:
	var keys := keys_for(command)
	if keys == "":
		return fallback
	return keys


static func tooltip(base: String, command: String, context: String = "") -> String:
	var keys := keys_for(command, context)
	if keys == "":
		return base
	if base.contains(keys):
		return base
	if base == "":
		return keys
	return "%s (%s)" % [base, keys]


static func entries() -> Array[Dictionary]:
	return CommandRegistry.TABLE
