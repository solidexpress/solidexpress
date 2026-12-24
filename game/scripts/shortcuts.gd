class_name Shortcuts
## Help overlay + tests. CommandRegistry.TABLE is the only keymap.


static func all() -> Array[Dictionary]:
	return CommandRegistry.TABLE


static func by_context() -> Dictionary:
	return CommandRegistry.by_context()


static func describe(keys: String) -> String:
	return CommandRegistry.describe(keys)
