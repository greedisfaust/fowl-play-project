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
	for tile_index: int in range(Rules.TILE_COUNT):
		var expected_name: String = "TileButton%02d" % (tile_index + 1)
		_check(visuals.tile_buttons[tile_index] != null and visuals.tile_buttons[tile_index].name == expected_name, "Tile index %d maps to %s" % [tile_index, expected_name])
		var tile_collision: CollisionShape3D = visuals.tile_buttons[tile_index].get_node_or_null("InteractionBody/CollisionShape3D") as CollisionShape3D
		var tile_shape: BoxShape3D = tile_collision.shape as BoxShape3D if tile_collision != null else null
		_check(tile_shape != null and tile_shape.size.is_equal_approx(Vector3(0.12, 0.045, 0.12)) and is_equal_approx(tile_collision.position.y, 0.047), "%s has a keycap-matched interaction hitbox" % expected_name)
		var tile_interactable: Interactable = visuals.tile_buttons[tile_index].get("interactable") as Interactable
		_check(tile_interactable != null and tile_interactable.availability_check.is_valid(), "%s validates round/tile availability before click feedback" % expected_name)
		var tile_button: Node = visuals.tile_buttons[tile_index]
		_check(tile_collision != null and tile_button.has_method("get_interaction_world_position") and Vector3(tile_button.call("get_interaction_world_position")).is_equal_approx(tile_collision.global_position), "%s raycasts to the actual interaction volume" % expected_name)
	_check(visuals.tile_key_meshes.size() == Rules.TILE_COUNT, "Every tile exposes its reusable key mesh for result styling")
	_check(table.has_method("_trigger_bomb_reaction"), "Bomb failure has a host-authoritative player ragdoll reaction")
	_check(table.is_connected("participant_left_after_start", Callable(table, "_on_participant_left_after_start")), "Leaving after start auto-resolves the solo wager")
	var network: Node = root.get_node_or_null("Network")
	_check(is_instance_valid(network) and network.has_signal("roster_changed") and network.is_connected("roster_changed", Callable(table, "_on_network_roster_changed")), "Disconnecting the wager owner auto-resolves the solo wager")
	var hidden_faces_blank: bool = true
	for tile_button: Node in visuals.tile_buttons:
		if str(tile_button.get("display_text")) != "":
			hidden_faces_blank = false
			break
	_check(hidden_faces_blank, "Unrevealed tile faces start blank without visible numbers")
	visuals.call("set_tile_revealed", 0, true)
	var revealed_egg: Node = visuals.tile_buttons[0]
	var egg_interactable: Node = revealed_egg.get("interactable")
	_check(str(revealed_egg.get("display_text")) == "", "Golden egg tile remains text-free")
	_check(egg_interactable != null and str(egg_interactable.get("prompt_text")) == "", "Golden egg tile has no redundant interaction prompt")
	visuals.call("set_tile_revealed", 1, false)
	var revealed_bomb: Node = visuals.tile_buttons[1]
	var bomb_interactable: Node = revealed_bomb.get("interactable")
	_check(str(revealed_bomb.get("display_text")) == "", "Bomb tile remains text-free")
	_check(bomb_interactable != null and str(bomb_interactable.get("prompt_text")) == "", "Bomb tile has no redundant interaction prompt")
	var bomb_burst: CPUParticles3D
	for child: Node in visuals.get_children():
		if child is CPUParticles3D and child.name == "EggsweeperBombBurst":
			bomb_burst = child as CPUParticles3D
	_check(is_instance_valid(bomb_burst), "Bomb reveal creates the local burst effect")
	_check(bomb_burst != null and bomb_burst.amount == 38, "Bomb burst uses a visible particle count")
	_check(bomb_burst != null and bomb_burst.scale_amount_min >= 0.8, "Bomb particles are not scaled down to near-invisible specks")

	var terminal_display: Node = table.get_node("BettingTerminalDisplay")
	table.call("_show_payout_terminal", 2.5, 2500)
	_check(str(terminal_display.get("_presentation_override_markup")).contains("CASH OUT VALUE"), "Live egg result is presented as a potential cash-out, not a completed payout")
	table.call("_show_payout_terminal", 2.5, 2500, "CASHED OUT")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("CASHED OUT"), "Settled win is explicitly identified as cashed out")
	_check(bool(terminal_display.get("_presentation_override_active")), "Golden egg result activates persistent terminal presentation")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("2.50X"), "Golden egg terminal shows the multiplier")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("[font_size=250]"), "Golden egg multiplier uses the standardized 250px result typography")
	_check(terminal_display.has_method("show_game_result"), "Eggsweeper uses the shared casino result presentation API")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("$2,500"), "Golden egg terminal shows the cash-out amount")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("[font_size=200]"), "Golden egg cash-out amount uses 200px typography")
	terminal_display.call("refresh_display")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("2.50X"), "Normal terminal refresh preserves the golden payout")
	table.call("_show_failure_terminal", "TEST", 1000)
	_check(str(terminal_display.get("_presentation_override_markup")).contains("GREED WILL CONSUME YOU"), "Failure terminal uses the single-line failure indication")
	_check(str(terminal_display.get("_presentation_override_markup")).contains("[font_size=250]"), "Failure terminal uses the standardized 250px result typography")
	table.call("_restore_terminal_identity")
	_check(not bool(terminal_display.get("_presentation_override_active")), "Restoring the betting terminal clears the result presentation")

	_check(visuals.control_interactables.size() == 2, "START and CASH OUT use shared TerminalButton instances")
	_check(visuals.control_interactables.has(&"START"), "Round start control exists")
	_check(visuals.control_interactables.has(&"CASH_OUT"), "Shared cash-out control exists")
	_check(table.get("table_id") == "eggsweeper_main", "Scene has a stable casino table ID")
	_check(table.get("game_id") == "eggsweeper", "Scene registers the Eggsweeper game ID")
	_check(table.get("max_participants") == 1, "Eggsweeper permits one wager owner")
	_check(not table.get_script().source_code.contains("Only the wager owner can reveal tiles"), "Nearby players are not blocked from revealing the shared board")
	_check(not table.get_script().source_code.contains("Only the wager owner can cash out"), "Nearby players can trigger cash-out for the wager owner")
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
