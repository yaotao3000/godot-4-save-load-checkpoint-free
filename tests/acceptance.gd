extends SceneTree

const Store := preload("res://checkpoint_store.gd")
const MEADOW := {"scene": "meadow", "position": {"x": 243.5, "y": 208.0}, "coins": 3, "inventory": ["Pine token"]}
const OBSERVATORY := {"scene": "observatory", "position": {"x": 420.0, "y": 330.0}, "coins": 6, "inventory": ["Pine token", "Star token"]}

var directory: String
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, case: String) -> void:
	if condition:
		passed += 1
		print("PASS ", case)
	else:
		failed += 1
		printerr("FAIL ", case)

func store_for(name: String):
	return Store.new(directory.path_join(name + ".json"))

func fixture(path: String, bytes: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(bytes):
		printerr("FAIL could not write fixture ", path)
		failed += 1
		return
	file.close()

func data_version(path: String) -> Variant:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data.get("version", -1) if data is Dictionary else -1

func normal_and_recovery() -> void:
	var slot = store_for("roundtrip")
	expect(slot.load_checkpoint().status == "missing", "A missing slot returns missing")
	expect(slot.save_checkpoint(MEADOW) == OK and data_version(slot.path) == 2, "First save writes version 2")
	expect(not FileAccess.file_exists(slot.backup), "First save does not invent a backup")
	expect(slot.save_checkpoint(OBSERVATORY) == OK, "Second save uses same-directory replacement")
	var main: Dictionary = slot.load_checkpoint()
	expect(main.source == "main" and main.state == OBSERVATORY and slot.inspect(slot.backup).state == MEADOW, "Newest primary and previous backup match both snapshots")
	expect(not FileAccess.file_exists(slot.path + ".tmp") and not FileAccess.file_exists(slot.backup + ".tmp"), "Successful commits consume both staging files")
	fixture(slot.path, "{\"version\":")
	var recovered: Dictionary = slot.load_checkpoint()
	expect(recovered.source == "backup" and recovered.state == MEADOW and recovered.repair_error == OK, "Truncated JSON loads and repairs from the verified backup")
	expect(slot.load_checkpoint().source == "main" and slot.inspect(slot.backup).state == MEADOW, "Repair leaves backup intact and the next read uses the primary")
	DirAccess.remove_absolute(slot.path)
	expect(slot.load_checkpoint().source == "backup" and FileAccess.file_exists(slot.path), "A missing primary is restored")
	fixture(slot.path, "broken")
	fixture(slot.backup, "also broken")
	expect(slot.load_checkpoint().status == "corrupt", "Two damaged files do not silently produce a fresh game")

func schemas_and_guards() -> void:
	var slot = store_for("schemas")
	var legacy := {"version": 1, "checkpoint": {"scene": "meadow", "position": [90, 125], "gold": 8}}
	fixture(slot.path, JSON.stringify(legacy))
	var read: Dictionary = slot.load_checkpoint()
	expect(read.status == "ok" and read.state == {"scene": "meadow", "position": {"x": 90.0, "y": 125.0}, "coins": 8, "inventory": []}, "V1 position and gold migrate with an empty inventory")
	expect(data_version(slot.path) == 1, "Reading legacy JSON leaves its on-disk version alone")
	expect(slot.save_checkpoint(read.state) == OK and data_version(slot.path) == 2, "The next explicit save emits canonical V2")
	fixture(slot.backup, JSON.stringify(legacy))
	fixture(slot.path, JSON.stringify({"version": 2, "checkpoint": {"scene": "invalid_path"}}))
	read = slot.load_checkpoint()
	expect(read.source == "backup" and read.state.coins == 8 and data_version(slot.path) == 2, "Schema-invalid primary recovers from a legacy backup")
	var future := JSON.stringify({"version": 3, "checkpoint": OBSERVATORY})
	fixture(slot.path, future)
	expect(slot.load_checkpoint().status == "future" and slot.save_checkpoint(MEADOW) == ERR_UNAVAILABLE, "Future primary blocks fallback and overwriting")
	expect(FileAccess.get_file_as_string(slot.path) == future, "A future primary is left byte-for-byte intact")
	fixture(slot.path, "damaged")
	fixture(slot.backup, future)
	expect(slot.load_checkpoint().status == "future" and slot.save_checkpoint(MEADOW) == ERR_UNAVAILABLE, "Future-only backup gets the same protection")
	expect(FileAccess.get_file_as_string(slot.backup) == future, "A future backup remains intact")
	expect(slot.decode({"version": "2", "checkpoint": MEADOW}).status == "corrupt", "A string version is invalid")
	var malformed := MEADOW.duplicate(true)
	malformed.inventory = [73]
	expect(slot.decode({"version": 2, "checkpoint": malformed}).status == "corrupt", "Malformed inventory is rejected")

func interrupted_writes() -> void:
	var slot = store_for("interruption")
	expect(slot.save_checkpoint(MEADOW) == OK, "Interruption fixture has a valid primary")
	fixture(slot.path + ".tmp", JSON.stringify({"version": 2, "checkpoint": OBSERVATORY}))
	expect(slot.load_checkpoint().state == MEADOW, "An orphan stage is ignored after an interrupted save")
	DirAccess.remove_absolute(slot.path + ".tmp")
	DirAccess.make_dir_absolute(slot.path + ".tmp")
	expect(slot.save_checkpoint(OBSERVATORY) != OK and slot.load_checkpoint().state == MEADOW, "A blocked staging file leaves the primary intact")
	DirAccess.remove_absolute(slot.path + ".tmp")
	DirAccess.make_dir_absolute(slot.backup + ".tmp")
	expect(slot.save_checkpoint(OBSERVATORY) != OK and slot.load_checkpoint().state == MEADOW, "A blocked backup stage leaves the primary intact")
	DirAccess.remove_absolute(slot.backup + ".tmp")
	expect(slot.save_checkpoint(OBSERVATORY) == OK, "Retry after the staging problem succeeds")
	fixture(slot.path, "{")
	DirAccess.make_dir_absolute(slot.path + ".tmp")
	var recovered: Dictionary = slot.load_checkpoint()
	expect(recovered.source == "backup" and recovered.state == MEADOW and recovered.repair_error != OK, "Fallback remains usable when primary repair cannot write")
	DirAccess.remove_absolute(slot.path + ".tmp")
	expect(slot.save_checkpoint(OBSERVATORY) == OK and slot.inspect(slot.backup).state == MEADOW, "Saving over corrupt primary never rotates it into backup")

func cross_scene() -> void:
	var session := root.get_node("Session")
	session.store = store_for("scenes")
	session.state = MEADOW.duplicate(true)
	var initial := change_scene_to_file("res://scenes/meadow.tscn")
	expect(initial == OK, "Request the Meadow scene")
	if initial != OK:
		return
	await scene_changed
	expect(current_scene.room_id == "meadow" and session.save_slot() == OK, "Boot the real Meadow scene and checkpoint it")
	var departure: Error = session.travel("observatory")
	expect(departure == OK, "Request the Observatory scene")
	if departure != OK:
		return
	await scene_changed
	expect(current_scene.room_id == "observatory", "Observatory is an actual separate scene")
	session.state = OBSERVATORY.duplicate(true)
	expect(session.save_slot() == OK, "Checkpoint position and inventory in the Observatory")
	session.state.position = {"x": 800.0, "y": 400.0}
	expect(session.damage_demo_slot(), "Corruption drill writes only the isolated test primary")
	var read: Dictionary = session.load_slot()
	var returns_to_meadow: bool = read.get("source") == "backup" and session.state.scene == "meadow"
	expect(returns_to_meadow, "Load chooses the Meadow backup")
	if not returns_to_meadow:
		return
	await scene_changed
	expect(current_scene.room_id == "meadow" and session.state == MEADOW, "Scene ID, position, coins and inventory are restored together")
	expect(session.load_slot().source == "main", "The healed primary loads after transition")

func run() -> void:
	directory = "user://checkpoint-qa-" + str(Time.get_ticks_usec())
	if DirAccess.make_dir_absolute(directory) != OK:
		printerr("FAIL Could not isolate test slot files")
		quit(1)
		return
	normal_and_recovery()
	schemas_and_guards()
	interrupted_writes()
	await cross_scene()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Checkpoint Lab acceptance: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
