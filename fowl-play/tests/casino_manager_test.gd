## Headless checks for the seven-game production roster, future catalog expansion, and unique daily draws.
extends SceneTree

const CasinoGameDefinitionScript = preload("res://casino/casino_game_definition.gd")
const CasinoManagerScript = preload("res://casino/casino_manager.gd")
var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manager: Node = root.get_node_or_null("CasinoManager")
	if not is_instance_valid(manager):
		_finish(false, "CasinoManager autoload was not registered.")
		return

	var initial_ids: Array[StringName] = manager.call("get_registered_game_ids")
	_check(initial_ids.size() == 7 and initial_ids.has(&"chicken_cross") and initial_ids.has(&"egg_plinko") and initial_ids.has(&"cluckpot") and initial_ids.has(&"perya") and initial_ids.has(&"eggsweeper") and initial_ids.has(&"wheel_of_fortune") and initial_ids.has(&"roulette"), "All seven production games, including Roulette, are registered")
	_check(bool(manager.call("is_catalog_complete")), "The seven-game production roster is ready immediately")
	var first_selection: Dictionary = manager.call("select_games_for_day", 1, 42)
	_check(bool(first_selection.get("ok", false)), "The six current games can be selected without future games")
	var first_ids: Array[StringName] = manager.call("get_selected_game_ids")
	_check(first_ids.size() == 6, "All six current games are selected")
	var first_unique: Dictionary = {}
	for game_id: StringName in first_ids:
		first_unique[game_id] = true
	_check(first_unique.size() == 6, "The six-game selection contains no duplicates")

	var unchanged: Dictionary = manager.call("select_games_for_day", 1, 999)
	_check(bool(unchanged.get("ok", false)), "Repeated request for the active day succeeds")
	_check(manager.call("get_selected_game_ids") == first_ids, "The active day's selection cannot be rerolled")

	# Future additions must remain possible without changing today's six-table requirement.
	for index: int in range(2):
		var definition: Resource = CasinoGameDefinitionScript.new()
		definition.set("game_id", StringName("future_game_%02d" % index))
		definition.set("display_name", "Future Game %02d" % index)
		var scene_root: Node = Node.new()
		var test_scene: PackedScene = PackedScene.new()
		var pack_result: int = test_scene.pack(scene_root)
		scene_root.free()
		_check(pack_result == OK, "Future game test scene packs")
		definition.set("table_scene", test_scene)
		_check(bool(manager.call("register_game", definition).get("ok", false)), "Future game definitions can be registered")
	_check(manager.call("get_registered_game_ids").size() == 9, "Catalog can expand to nine game types")
	_check(bool(manager.call("is_catalog_complete")), "Expanded catalog remains eligible for daily selection")

	var overflow: Resource = CasinoGameDefinitionScript.new()
	overflow.set("game_id", &"tenth_game")
	overflow.set("display_name", "Thirteenth Game")
	var overflow_root: Node = Node.new()
	var overflow_scene: PackedScene = PackedScene.new()
	_check(overflow_scene.pack(overflow_root) == OK, "Overflow test scene packs")
	overflow_root.free()
	overflow.set("table_scene", overflow_scene)
	_check(not bool(manager.call("register_game", overflow).get("ok", false)), "Catalog rejects a tenth game type")

	var duplicate: Resource = CasinoGameDefinitionScript.new()
	duplicate.set("game_id", &"chicken_cross")
	duplicate.set("display_name", "Duplicate Chicken Cross")
	var duplicate_root: Node = Node.new()
	var duplicate_scene: PackedScene = PackedScene.new()
	_check(duplicate_scene.pack(duplicate_root) == OK, "Duplicate test scene packs")
	duplicate_root.free()
	duplicate.set("table_scene", duplicate_scene)
	_check(not bool(manager.call("register_game", duplicate).get("ok", false)), "Duplicate game IDs are rejected")

	var selected: Dictionary = manager.call("select_games_for_day", 2, 123456)
	_check(bool(selected.get("ok", false)), "An expanded catalog can still select six games")
	var selected_ids: Array[StringName] = manager.call("get_selected_game_ids")
	_check(selected_ids.size() == 6, "Expanded catalog still selects exactly six games")
	var selected_unique: Dictionary = {}
	for game_id: StringName in selected_ids:
		selected_unique[game_id] = true
		_check(is_instance_valid(manager.call("get_game_definition", game_id)), "Every selected ID resolves to a registered definition")
	_check(selected_unique.size() == 6, "Expanded-catalog draw contains six unique games")

	manager.call("_on_run_state_changed", {"run_active": true, "phase_name": "APARTMENT"})
	_check(int(manager.get("selected_day")) == 0, "Starting a fresh run clears the previous run's daily selection")
	_check(manager.call("get_selected_game_ids").is_empty(), "Fresh-run reset clears selected game IDs")
	manager.call("_on_run_state_changed", {"run_active": true, "phase_name": "CASINO", "current_day": 3})
	_check(int(manager.get("selected_day")) == 3, "A six-game catalog selects automatically on Casino arrival")
	_check(manager.call("get_selected_game_ids").size() == 6, "Automatic arrival selection still chooses six games")

	var roster: Array[String] = []
	for game_id: StringName in manager.call("get_registered_game_ids"):
		roster.append(String(game_id))
	var seen: Dictionary = {}
	for seed_value: int in range(128):
		var draw: Array[String] = CasinoManagerScript.draw_unique_game_ids(roster, 6, seed_value)
		_check(draw.size() == 6, "Every seeded draw returns six games")
		var draw_unique: Dictionary = {}
		for game_id: String in draw:
			draw_unique[game_id] = true
			seen[game_id] = true
		_check(draw_unique.size() == 6, "Every seeded draw contains six unique games")
	_check(seen.size() == 9, "Repeated seeded draws demonstrate all nine catalog entries are eligible")

	_check(CasinoManagerScript.draw_unique_game_ids(roster, 10, 1).is_empty(), "Selection larger than roster is rejected")
	_check(CasinoManagerScript.draw_unique_game_ids(["same", "same"], 1, 1).is_empty(), "Duplicate roster IDs are rejected")

	if _failed:
		quit(1)
		return
	print("CASINO MANAGER PASS: seven-game production roster including European Roulette, expandable nine-game catalog, six unique daily selections, stable active-day draw, and fair-roster eligibility")
	quit(0)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("CASINO MANAGER FAIL: %s" % label)


func _finish(passed: bool, message: String) -> void:
	if passed:
		print("CASINO MANAGER PASS: %s" % message)
		quit(0)
	else:
		push_error("CASINO MANAGER FAIL: %s" % message)
		quit(1)
