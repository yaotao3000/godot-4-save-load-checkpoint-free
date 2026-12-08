extends RefCounted
## One writer per slot. Stage and rename on the same filesystem.
const VERSION := 2
const SCENES := {"meadow": true, "observatory": true}
const LIMIT := 1000000

var path: String
var backup: String:
	get:
		return path + ".bak"

func _init(slot_path: String) -> void:
	path = slot_path

func save_checkpoint(checkpoint: Dictionary) -> Error:
	var snapshot := decode({"version": VERSION, "checkpoint": checkpoint})
	if snapshot.status != "ok":
		return ERR_INVALID_DATA

	var previous := inspect(path)
	var previous_backup := inspect(backup)
	if previous.status == "future" or previous_backup.status == "future":
		return ERR_UNAVAILABLE
	if previous.status == "io" or previous_backup.status == "io":
		return ERR_CANT_OPEN

	# Stage the new save before changing either readable file.
	var error := stage(path, snapshot.state)
	if error != OK:
		return error
	if previous.status == "ok":
		error = replace(backup, previous.state)
		if error != OK:
			return error
	return DirAccess.rename_absolute(path + ".tmp", path)

func load_checkpoint() -> Dictionary:
	var main := inspect(path)
	if main.status == "ok":
		return {"status": "ok", "state": main.state, "source": "main", "repair_error": OK}
	if main.status in ["future", "io"]:
		return {"status": main.status, "source": "main"}

	var saved := inspect(backup)
	if saved.status == "ok":
		# Repair the primary from the backup without rotating the broken file.
		var error := replace(path, saved.state)
		return {"status": "ok", "state": saved.state, "source": "backup", "repair_error": error}
	if saved.status in ["future", "io"]:
		return {"status": saved.status, "source": "backup"}
	var status := "missing" if main.status == "missing" and saved.status == "missing" else "corrupt"
	return {"status": status, "source": ""}

func replace(target: String, state: Dictionary) -> Error:
	var error := stage(target, state)
	if error != OK:
		return error
	return DirAccess.rename_absolute(target + ".tmp", target)

func stage(target: String, state: Dictionary) -> Error:
	var file := FileAccess.open(target + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var encoded := JSON.stringify({"version": VERSION, "checkpoint": state})
	if not file.store_string(encoded):
		file.close()
		return ERR_FILE_CANT_WRITE
	file.flush()
	var error := file.get_error()
	file.close()
	return error

func inspect(candidate: String) -> Dictionary:
	if not FileAccess.file_exists(candidate):
		return {"status": "missing"}
	var file := FileAccess.open(candidate, FileAccess.READ)
	if file == null:
		return {"status": "io"}
	var parser := JSON.new()
	var error := parser.parse(file.get_as_text())
	file.close()
	if error != OK:
		return {"status": "corrupt"}
	return decode(parser.data)

func decode(document: Variant) -> Dictionary:
	if not document is Dictionary:
		return {"status": "corrupt"}
	var version: Variant = document.get("version")
	# Godot's JSON parser represents file numbers as floats.
	if not whole(version) or version < 1:
		return {"status": "corrupt"}
	if version > VERSION:
		return {"status": "future"}
	var state: Variant = document.get("checkpoint")
	if not state is Dictionary:
		return {"status": "corrupt"}
	var scene: Variant = state.get("scene")
	if not scene is String or not SCENES.has(scene):
		return {"status": "corrupt"}
	var position: Variant = state.get("position")
	if version == 1 and position is Array and position.size() == 2:
		position = {"x": position[0], "y": position[1]}
	if not position is Dictionary or not coordinate(position.get("x")) or not coordinate(position.get("y")):
		return {"status": "corrupt"}
	var coins: Variant = state.get("gold", 0) if version == 1 else state.get("coins")
	var inventory: Variant = state.get("inventory", []) if version == 1 else state.get("inventory")
	if not whole(coins) or coins < 0 or coins > LIMIT or not inventory is Array:
		return {"status": "corrupt"}
	for item in inventory:
		if not item is String or item.is_empty():
			return {"status": "corrupt"}
	return {"status": "ok", "state": {
		"scene": scene,
		"position": {"x": float(position.x), "y": float(position.y)},
		"coins": int(coins),
		"inventory": inventory.duplicate(),
	}}

func whole(number: Variant) -> bool:
	return coordinate(number) and float(number) == floorf(float(number))

func coordinate(number: Variant) -> bool:
	return (number is int or number is float) and is_finite(float(number)) and absf(float(number)) <= LIMIT
