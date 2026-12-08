extends Control

const INK := Color("#f8f0d8")
const MINT := Color("#afd8cc")
const GOLD := Color("#ffc675")
const MEADOW := Color("#254d49")
const OBSERVATORY := Color("#313857")
const MAP := Rect2(44, 110, 952, 390)

@export_enum("meadow", "observatory") var room_id := "meadow"

var status: Label
var stats: Label
var buttons := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_label(room_id.capitalize(), Vector2(47, 25), 35, INK)
	add_label("CHECKPOINT LAB   /   GODOT 4.6", Vector2(48, 71), 15, MINT)

	var actions := HBoxContainer.new()
	actions.position = Vector2(45, 527)
	actions.add_theme_constant_override("separation", 12)
	add_child(actions)
	add_action(actions, "Collect token", collect)
	var next := "observatory" if room_id == "meadow" else "meadow"
	add_action(actions, "Go to " + next.capitalize(), func(): Session.travel(next))
	add_action(actions, "Save checkpoint", func(): Session.save_slot(); refresh())
	add_action(actions, "Load checkpoint", func(): Session.load_slot(); refresh())
	add_action(actions, "Damage demo save", func(): Session.damage_demo_slot(); refresh())

	stats = add_label("", Vector2(49, 590), 17, MINT)
	status = add_label("", Vector2(49, 620), 17, GOLD)
	refresh()

func add_label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label

func add_action(row: HBoxContainer, name: String, action: Callable) -> void:
	var button := Button.new()
	button.text = name
	button.custom_minimum_size = Vector2(178, 46)
	button.pressed.connect(action)
	buttons[name] = button
	row.add_child(button)

func collect() -> void:
	var name := "Pine token" if room_id == "meadow" else "Star token"
	if name not in Session.state.inventory:
		Session.state.inventory.append(name)
		Session.state.coins += 3
	Session.message = name + " is in the pack."
	refresh()

func _process(delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction.is_zero_approx() or Session.state.scene != room_id:
		return
	var prior := Vector2(Session.state.position.x, Session.state.position.y)
	var point := (prior + direction * 230.0 * delta).clamp(MAP.position + Vector2(20, 20), MAP.end - Vector2(20, 20))
	Session.state.position = {"x": point.x, "y": point.y}
	refresh()

func refresh() -> void:
	stats.text = "Coins %d    |    Pack: %s    |    Move with arrows" % [
		Session.state.coins, ", ".join(Session.state.inventory) if not Session.state.inventory.is_empty() else "empty",
	]
	status.text = Session.message
	queue_redraw()

func _draw() -> void:
	draw_rect(MAP, MEADOW if room_id == "meadow" else OBSERVATORY)
	for x in range(64, 980, 48):
		draw_line(Vector2(x, MAP.position.y), Vector2(x, MAP.end.y), Color(1, 1, 1, 0.09))
	for y in range(126, 500, 48):
		draw_line(Vector2(MAP.position.x, y), Vector2(MAP.end.x, y), Color(1, 1, 1, 0.09))
	if room_id == "meadow":
		for tree in [Vector2(165, 375), Vector2(278, 363), Vector2(617, 264), Vector2(822, 378)]:
			draw_colored_polygon(PackedVector2Array([tree + Vector2(0, -35), tree + Vector2(-29, 20), tree + Vector2(29, 20)]), Color("#86ab8d"))
	else:
		for star in [Vector2(161, 370), Vector2(311, 329), Vector2(620, 252), Vector2(806, 382)]:
			draw_colored_polygon(PackedVector2Array([star + Vector2(0, -29), star + Vector2(-24, 0), star + Vector2(0, 29), star + Vector2(24, 0)]), Color("#a9a1d3"))
	var player := Vector2(Session.state.position.x, Session.state.position.y)
	draw_circle(player, 19, GOLD)
	draw_arc(player, 23, 0, TAU, 44, INK, 2, true)
	draw_rect(Rect2(851, 150, 78, 40), MINT, false, 3)
