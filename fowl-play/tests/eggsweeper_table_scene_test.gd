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
	var visuals: Node3D = table.get_node("Visuals") as Node3D
	var proximity_area: Area3D = table.get_node("ProximityArea") as Area3D
	_check(proximity_area != null and (proximity_area.collision_mask & 16) != 0, "Proximity area detects player bodies on collision layer 16")
	_check(visuals.scale.is_equal_approx(Vector3(0.85, 0.85, 0.85)), "Furniture footprint is reduced by 15 percent")
	var cabinet_collision: StaticBody3D = visuals.get_node_or_null("CabinetCollision") as StaticBody3D
	_check(is_instance_valid(cabinet_collision), "Furniture has a physical StaticBody3D")
	_check(cabinet_collision != null and cabinet_collision.get_node_or_null("CollisionShape3D") != null, "Furniture collision body has a collision shape")
	_check(table.get_node_or_null("BettingKeypad") != null, "Shared physical betting keypad is instanced")
	_check(table.get_node_or_null("SlimWorldScreen") != null, "Shared world terminal is instanced")
	_check(table.get_node_or_null("BettingTerminalDisplay") != null, "Shared betting terminal display is configured")
	var world_screen: Node = table.get_node_or_null("SlimWorldScreen")
	var screen_size: Vector2 = world_screen.get("display_size") if world_screen != null else Vector2.ZERO
	_check(screen_size.is_equal_approx(Vector2(3.8165, 2.20575)), "World terminal screen is reduced by 15 percent")
	var keypad_controller: Node = table.get_node_or_null("BettingKeypad/BettingKeypadController")
	_check(keypad_controller != null and not bool(keypad_controller.get("reuse_selected_wager_on_confirm")), "Keypad CONFIRM cannot bypass the physical START control")
	var confirm_button: Node = table.get_node_or_null("BettingKeypad/TerminalButton")
	var confirm_callback := Callable(keypad_controller, "_on_button_activated") if keypad_controller != null else Callable()
	_check(confirm_button != null and confirm_button.has_signal("button_activated"), "Physical keypad CONFIRM button exists and emits its action")
	_check(confirm_button != null and confirm_button.is_connected("button_activated", confirm_callback), "Physical keypad CONFIRM is connected to the wager controller")
	_check(visuals.tile_buttons.size() == Rules.TILE_COUNT, "All thirty tiles use the shared TerminalButton scene")
	_check(visuals.tile_key_meshes.size() == Rules.TILE_COUNT, "Every tile exposes its reusable key mesh for result styling")
	var hidden_faces_blank: bool = true
	for tile_button: Node in visuals.tile_buttons:
		if str(tile_button.get("display_text")) != "":
			hidden_faces_blank = false
			break
	_check(hidden_faces_blank, "Unrevealed tile faces start blank without visible numbers")
	_check(visuals.control_interactables.size() == 2, "START and CASH OUT use shared TerminalButton instances")
	_check(visuals.control_interactables.has(&"START"), "Round start control exists")
	_check(visuals.control_interactables.has(&"CASH_OUT"), "Shared cash-out control exists")
	_check(table.get("table_id") == "eggsweeper_main", "Scene has a stable casino table ID")
	_check(table.get("game_id") == "eggsweeper", "Scene registers the Eggsweeper game ID")
	_check(table.get("max_participants") == 1, "Eggsweeper is restricted to one participant")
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
