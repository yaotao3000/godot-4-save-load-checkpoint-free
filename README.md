# Godot 4 Save & Load Checkpoint System

**Free MIT project for Godot 4.6.** Save two checkpoints, damage the demo's primary JSON, then recover the previous room and inventory. For a finished interface, [Waystation save menu UI is $2.90](https://yaotao3000.itch.io/save-load-ui-icons).
[Start Kit with world map, rooms and a shared save is $4.14 during the sale](https://yaotao3000.itch.io/quest-objective-icons). [All eight connected Godot systems are $14.90 through Dec 20 at 00:00 Beijing time (Dec 19 at 16:00 UTC)](https://itch.io/s/230500/small-hours-godot-46-systems-launch-sale).

![Godot 4.6 checkpoint demo recovering a damaged primary and returning to Meadow](docs/checkpoint-recovery.gif)

## Run the project

1. Extract the release ZIP. In Godot 4.6 Standard, import `project.godot` and press F5.
2. In Meadow, collect a token, move with the arrow keys and choose **Save checkpoint**. Go to Observatory, collect its token and save again. The previous Meadow checkpoint becomes the backup.
3. Choose **Damage demo save**, then **Load checkpoint**. The game returns to Meadow with the original location, three coins and the Pine token. The primary is repaired, and the backup remains available.

The deliberate damage button requires an existing valid backup and writes only to this example's `user://demo-checkpoint.json`. `checkpoint_store.gd` handles files and validation. `session.gd` maps trusted scene IDs to packaged scenes and restores the state.

## File format and write order

A V2 checkpoint stores its scene ID, two coordinates, coins and item IDs.

```json
{
  "version": 2,
  "checkpoint": {
    "scene": "meadow",
    "position": {"x": 243.5, "y": 208},
    "coins": 3,
    "inventory": ["Pine token"]
  }
}
```

- Validate the new snapshot before staging it in `demo-checkpoint.json.tmp`.
- If the existing primary validates, stage it in `demo-checkpoint.json.bak.tmp` and rename it to `.bak`. Then rename the new primary into place. Stage files live beside their targets on the same filesystem.
- On load, read the primary first. If it is missing or invalid, validate `.bak` and use it. Repair the primary by staging the recovered state, while keeping the backup. If repair fails, the loaded state is still usable and the UI reports that the disk repair failed.
- V1 stores `position` as a two-element array and calls money `gold`. Migration converts those fields and defaults the V1 inventory to empty. Unsupported newer versions are left intact. Unknown scene IDs and malformed known-schema fields are rejected.

The example serializes one writer per slot in the main Godot process. Rename is the replacement boundary. It was tested on macOS using the local filesystem. `flush()` and closing the file address application-level buffering. Guaranteed durability across power loss and simultaneous writers require separate platform work.

## Automated checks

```sh
godot --headless --path . --editor --import
godot --headless --path . --script tests/acceptance.gd
```

The suite creates isolated test slots, then checks valid writes, old-schema migration, bad JSON, corrupt and missing primaries, failed repairs, interrupted writes, future-version protection and restoration into a real second scene.

## License and AI disclosure

MIT, copyright 2026 Small Hours / yaotao3000. All art is drawn with Godot shapes in `room.gd`. The GIF and screenshot are real captures of this project. AI assisted code, tests and documentation.
