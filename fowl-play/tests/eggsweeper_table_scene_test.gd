extends SceneTree

const TableScene: PackedScene = preload("res://casino/tables/eggsweeper/eggsweeper_table.tscn")
const Rules = preload("res://casino/tables/eggsweeper/eggsweeper_rules.gd")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var table: Node3D = TableScene.instantiate() as Node3D
	root.add_child(table)
	await process_frame
	var visuals: Node = table.get_node("Visuals")
	_check(visuals.tile_bodies.size() == Rules.TILE_COUNT, "Physical board builds all thirty tiles")
	_check(visuals.tile_interactables.size() == Rules.TILE_COUNT, "Every tile has a real Interactable")
	_check(visuals.control_interactables.size() == 5, "Five clear physical controls are built")
	_check(visuals.control_interactables.has(&"CONFIRM"), "Wager confirmation control exists")
	_check(visuals.control_interactables.has(&"CASH_OUT"), "Shared cash-out control exists")
	_check(table.get("table_id") == "eggsweeper_main", "Scene has a stable casino table ID")
	_check(table.get("game_id") == "eggsweeper", "Scene registers the Eggsweeper game ID")
	_check(table.get("max_participants") == 1, "Only the wager owner is registered as the wallet participant")
	table.queue_free()
	if _failed:
		quit(1)
		return
	print("EGGSWEEPER TABLE SCENE PASS")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error("EGGSWEEPER TABLE FAIL: " + message)
