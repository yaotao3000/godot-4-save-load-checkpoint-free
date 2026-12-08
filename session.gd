extends Node

const Store := preload("res://checkpoint_store.gd")
const ROOMS := {
	"meadow": "res://scenes/meadow.tscn",
	"observatory": "res://scenes/observatory.tscn",
}

var store := Store.new("user://demo-checkpoint.json")
var state := {"scene": "meadow", "position": {"x": 255.0, "y": 210.0}, "coins": 0, "inventory": []}
var message := "Collect a token and save in both rooms. Then run the damage drill."

func travel(room: String) -> Error:
	if not ROOMS.has(room):
		return ERR_INVALID_PARAMETER
	var error := get_tree().change_scene_to_file(ROOMS[room])
	if error == OK:
		state.scene = room
		state.position = {"x": 255.0, "y": 210.0}
		message = "Arrived in " + room.capitalize() + ". Save here or load the prior checkpoint."
	return error

func save_slot() -> Error:
	var error := store.save_checkpoint(state)
	message = "Saved in %s · %d coins" % [state.scene.capitalize(), state.coins] if error == OK else "Save stopped: " + error_string(error)
	return error

func load_slot() -> Dictionary:
	var result: Dictionary = store.load_checkpoint()
	if result.status != "ok":
		match result.status:
			"missing": message = "Create a checkpoint first."
			"future": message = "This checkpoint belongs to a newer version."
			"corrupt": message = "Neither file contains a valid checkpoint."
			_: message = "A checkpoint could not be read."
		return result
	var destination: String = result.state.scene
	if destination != state.scene:
		var error := get_tree().change_scene_to_file(ROOMS[destination])
		if error != OK:
			message = "Could not open the saved room: " + error_string(error)
			return {"status": "scene_error", "error": error}
	state = result.state
	if result.source == "backup":
		message = "Backup restored · primary repaired" if result.repair_error == OK else "Backup restored · could not repair primary"
	else:
		message = "Loaded the primary checkpoint"
	return result

func damage_demo_slot() -> bool:
	if store.inspect(store.backup).status != "ok":
		message = "Save twice to create a valid backup before running the drill."
		return false
	var file := FileAccess.open(store.path, FileAccess.WRITE)
	if file == null:
		message = "Could not open the demo slot."
		return false
	# This button intentionally writes an incomplete JSON fixture to the demo slot.
	var written := file.store_string("{\"version\":")
	file.close()
	message = "Demo primary damaged. Load to recover the previous checkpoint." if written else "Could not write the drill fixture."
	return written
