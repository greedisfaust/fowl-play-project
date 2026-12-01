extends Node3D
class_name CasinoTableSpawner

## Places the six daily game scenes selected by CasinoManager into the six configured table slots.
## Every peer instantiates the same static world objects locally when the Casino scene loads.
## BaseTable remains responsible for host-authoritative gameplay.

@export_node_path("Node3D") var spawn_points_path: NodePath = ^"SpawnPoints"
@export_node_path("Node3D") var spawned_tables_path: NodePath = ^"SpawnedTables"
@export var spawn_on_ready: bool = true
@export var allow_single_chicken_cross_test_table: bool = true
@export_enum("chicken_cross", "egg_plinko", "cluckpot", "perya", "eggsweeper", "wheel_of_fortune", "roulette") var development_test_game_id: String = "wheel_of_fortune"

var _spawned_slot_ids: Dictionary = {}
var _spawned_day_number: int = 0
var _casino_manager: Node = null
var _run_manager: Node = null
var _debug_hub: Node = null

func _ready() -> void:
	_casino_manager = get_node_or_null("/root/CasinoManager")
	_run_manager = get_node_or_null("/root/RunManager")
	_debug_hub = get_node_or_null("/root/DebugHub")
	if is_instance_valid(_debug_hub):
		_debug_hub.call("watch", &"casino/table_spawner/active_tables", func() -> int: return _spawned_slot_ids.size())
	if is_instance_valid(_casino_manager) and _casino_manager.has_signal("daily_selection_changed"):
		var callback: Callable = Callable(self, "_on_daily_selection_changed")
		if not _casino_manager.is_connected("daily_selection_changed", callback):
			_casino_manager.connect("daily_selection_changed", callback)
	if is_instance_valid(_run_manager) and _run_manager.has_signal("run_state_changed"):
		var run_callback: Callable = Callable(self, "_on_run_state_changed")
		if not _run_manager.is_connected("run_state_changed", run_callback):
			_run_manager.connect("run_state_changed", run_callback)
	if spawn_on_ready:
		call_deferred("spawn_tables")

func _exit_tree() -> void:
	if is_instance_valid(_run_manager) and _run_manager.has_signal("run_state_changed"):
		var run_callback: Callable = Callable(self, "_on_run_state_changed")
		if _run_manager.is_connected("run_state_changed", run_callback):
			_run_manager.disconnect("run_state_changed", run_callback)
	if is_instance_valid(_casino_manager) and _casino_manager.has_signal("daily_selection_changed"):
		var callback: Callable = Callable(self, "_on_daily_selection_changed")
		if _casino_manager.is_connected("daily_selection_changed", callback):
			_casino_manager.disconnect("daily_selection_changed", callback)
	if is_instance_valid(_debug_hub):
		_debug_hub.call("unwatch", &"casino/table_spawner/active_tables")

func _on_daily_selection_changed(_day_number: int, _game_ids: Array) -> void:
	call_deferred("spawn_tables")


func _on_run_state_changed(snapshot: Dictionary) -> void:
	if int(snapshot.get("phase", -1)) == 2:
		call_deferred("spawn_tables")

## Uses the current authoritative daily selection. If the catalog is not ready yet,
## the spawner waits for CasinoManager.daily_selection_changed.
func spawn_tables() -> Dictionary:
	if not is_instance_valid(_casino_manager):
		return _report_spawn_failure(_failure("CasinoManager is unavailable."))

	var definitions: Array[CasinoGameDefinition] = _casino_manager.call("get_selected_game_definitions")
	var day_number: int = _get_active_casino_day_number()

	# A partial catalog is supported during development; use the single-table fallback only before six games exist.
	if allow_single_chicken_cross_test_table and not bool(_casino_manager.call("is_catalog_complete")):
		# The spawner only exists in the Casino world, so standalone scene testing can
		# safely use Day 1 when no RunManager session has been started.
		if day_number < 1:
			day_number = 1
		var test_definition: CasinoGameDefinition = _casino_manager.call("get_game_definition", StringName(development_test_game_id)) as CasinoGameDefinition
		if not is_instance_valid(test_definition):
			return _report_spawn_failure(_failure("CasinoManager has no registered definition for development game '%s'." % development_test_game_id))
		return _report_spawn_failure(spawn_single_test_table(day_number, test_definition))

	if day_number < 1 or definitions.is_empty():
		return {
			"ok": true,
			"pending": true,
			"reason": "Waiting for the complete daily game catalog.",
			"spawned_count": 0,
			"skipped_count": 0,
			"total_spawned": _spawned_slot_ids.size(),
		}
	return _report_spawn_failure(spawn_tables_for_definitions(day_number, definitions))


func _get_active_casino_day_number() -> int:
	if is_instance_valid(_run_manager):
		var snapshot: Dictionary = _run_manager.call("get_snapshot")
		if str(snapshot.get("phase_name", "")) == "CASINO":
			return int(snapshot.get("current_day", 0))
	if is_instance_valid(_casino_manager):
		return int(_casino_manager.get("selected_day"))
	return 0


func _report_spawn_failure(result: Dictionary) -> Dictionary:
	if not bool(result.get("ok", false)):
		var reason: String = str(result.get("reason", "Unknown table spawner failure."))
		push_warning("CasinoTableSpawner: " + reason)
		if is_instance_valid(_debug_hub):
			_debug_hub.call("warn", &"casino_games", "Table spawner: " + reason)
	return result


## Development-only fallback: place the selected registered test game in the
## first enabled physical slot while fewer than six production games are registered.
func spawn_single_test_table(day_number: int, definition: CasinoGameDefinition) -> Dictionary:
	if day_number < 1 or not is_instance_valid(definition):
		return _failure("A valid day and test game definition are required.")
	if String(definition.game_id) != String(development_test_game_id):
		return _failure("The incomplete-roster fallback must match the selected development test game.")
	if not is_instance_valid(definition.table_scene) or not definition.table_scene.can_instantiate():
		return _failure("%s has no instantiable table scene." % definition.display_name)
	if _spawned_day_number != 0 and _spawned_day_number != day_number:
		_clear_spawned_tables()
	if _spawned_day_number == day_number and not _spawned_slot_ids.is_empty():
		return {
			"ok": true,
			"pending": false,
			"test_fallback": true,
			"spawned_count": 0,
			"skipped_count": 0,
			"total_spawned": _spawned_slot_ids.size(),
		}
	var spawn_points: Node3D = get_node_or_null(spawn_points_path) as Node3D
	var spawned_tables: Node3D = get_node_or_null(spawned_tables_path) as Node3D
	if spawn_points == null or spawned_tables == null:
		return _failure("Table SpawnPoints or SpawnedTables node is missing.")
	var enabled_slots: Array[CasinoTableSpawnPoint] = []
	for child: Node in spawn_points.get_children():
		if child is CasinoTableSpawnPoint and (child as CasinoTableSpawnPoint).enabled:
			enabled_slots.append(child as CasinoTableSpawnPoint)
	enabled_slots.sort_custom(func(a: CasinoTableSpawnPoint, b: CasinoTableSpawnPoint) -> bool: return a.slot_id < b.slot_id)
	if enabled_slots.is_empty():
		return _failure("No enabled casino table slot is available for the development test table.")
	var slot: CasinoTableSpawnPoint = enabled_slots[0]
	if slot.slot_id.strip_edges().is_empty():
		return _failure("The first enabled development test slot needs a slot_id.")
	var game_id: String = String(definition.game_id)
	var table_id: String = "day_%02d_%s_test" % [day_number, game_id]
	var table_instance: Node = definition.table_scene.instantiate()
	if not table_instance is Node3D:
		if is_instance_valid(table_instance):
			table_instance.free()
		return _failure("Development test table scene must have a Node3D root.")
	var table_node: Node3D = table_instance as Node3D
	var display_game_name: String = game_id.replace("_", " ").capitalize().replace(" ", "")
	table_node.name = "%s_%s_Test" % [slot.slot_id, display_game_name]
	table_node.set_meta("casino_table_id", table_id)
	table_node.set_meta("casino_game_id", game_id)
	if table_node is BaseTable:
		var base_table: BaseTable = table_node as BaseTable
		base_table.table_id = table_id
		base_table.game_id = game_id
	spawned_tables.add_child(table_node)
	table_node.global_transform = slot.global_transform
	_apply_daily_facing_rotation(table_node, slot, day_number)
	_spawned_slot_ids[table_id] = table_node
	_spawned_day_number = day_number
	_log_test_fallback(day_number, slot.slot_id, game_id)
	return {
		"ok": true,
		"pending": false,
		"test_fallback": true,
		"spawned_count": 1,
		"skipped_count": enabled_slots.size() - 1,
		"total_spawned": _spawned_slot_ids.size(),
	}

## Public data-driven entry point, also used by automated checks.
func spawn_tables_for_definitions(day_number: int, definitions: Array[CasinoGameDefinition]) -> Dictionary:
	if day_number < 1:
		return _failure("A valid casino day number is required.")
	if definitions.is_empty():
		return _failure("The daily game selection is empty.")
	if _spawned_day_number == day_number and _spawned_slot_ids.size() == definitions.size() and not _spawned_slot_ids.has("day_%02d_%s_test" % [day_number, String(development_test_game_id)]):
		return {
			"ok": true,
			"pending": false,
			"spawned_count": 0,
			"skipped_count": 0,
			"total_spawned": _spawned_slot_ids.size(),
		}

	var spawn_points: Node3D = get_node_or_null(spawn_points_path) as Node3D
	var spawned_tables: Node3D = get_node_or_null(spawned_tables_path) as Node3D
	if spawn_points == null:
		return _failure("SpawnPoints node is missing.")
	if spawned_tables == null:
		return _failure("SpawnedTables node is missing.")

	var enabled_slots: Array[CasinoTableSpawnPoint] = []
	var slot_ids: Dictionary = {}
	for child: Node in spawn_points.get_children():
		if not child is CasinoTableSpawnPoint:
			continue
		var slot: CasinoTableSpawnPoint = child as CasinoTableSpawnPoint
		if not slot.enabled:
			continue
		if slot.slot_id.strip_edges().is_empty():
			return _failure("Spawn point '%s' needs a unique slot_id." % slot.name)
		if slot_ids.has(slot.slot_id):
			return _failure("Duplicate table slot ID '%s'." % slot.slot_id)
		slot_ids[slot.slot_id] = true
		enabled_slots.append(slot)

	enabled_slots.sort_custom(func(a: CasinoTableSpawnPoint, b: CasinoTableSpawnPoint) -> bool: return a.slot_id < b.slot_id)
	if enabled_slots.size() != definitions.size():
		return _failure("The daily selection contains %d games but there are %d enabled table slots. Configure one enabled slot per selected game." % [definitions.size(), enabled_slots.size()])

	var game_ids: Dictionary = {}
	for definition: CasinoGameDefinition in definitions:
		if not is_instance_valid(definition):
			return _failure("The daily selection contains an invalid game definition.")
		var game_id: String = String(definition.game_id).strip_edges()
		if game_id.is_empty() or game_ids.has(game_id):
			return _failure("The daily selection contains an empty or duplicate game ID.")
		if not is_instance_valid(definition.table_scene) or not definition.table_scene.can_instantiate():
			return _failure("Game '%s' has no instantiable table scene." % game_id)
		game_ids[game_id] = true

	if _spawned_day_number != 0 and (_spawned_day_number != day_number or _spawned_slot_ids.has("day_%02d_chicken_cross_test" % day_number)):
		_clear_spawned_tables()

	var spawned_count: int = 0
	for index: int in range(definitions.size()):
		var definition: CasinoGameDefinition = definitions[index]
		var slot: CasinoTableSpawnPoint = enabled_slots[index]
		var game_id: String = String(definition.game_id)
		var table_id: String = "day_%02d_%s_%02d" % [day_number, game_id, index + 1]
		if _spawned_slot_ids.has(table_id):
			continue

		var table_instance: Node = definition.table_scene.instantiate()
		if table_instance == null or not table_instance is Node3D:
			push_warning("Table scene for game '%s' must have a Node3D root." % game_id)
			if is_instance_valid(table_instance):
				table_instance.free()
			continue
		var table_node: Node3D = table_instance as Node3D
		table_node.name = "%s_Table" % slot.slot_id
		table_node.set_meta("casino_table_id", table_id)
		table_node.set_meta("casino_game_id", game_id)
		if table_node is BaseTable:
			var base_table: BaseTable = table_node as BaseTable
			base_table.table_id = table_id
			base_table.game_id = game_id
		spawned_tables.add_child(table_node)
		table_node.global_transform = slot.global_transform
		_apply_daily_facing_rotation(table_node, slot, day_number)
		_spawned_slot_ids[table_id] = table_node
		spawned_count += 1

	_spawned_day_number = day_number
	return {
		"ok": true,
		"pending": false,
		"spawned_count": spawned_count,
		"skipped_count": definitions.size() - spawned_count,
		"total_spawned": _spawned_slot_ids.size(),
	}


## Stable per-day facing variation. Each physical slot gets a deterministic 0/90/180/270-degree
## local-Y offset. The marker's authored position, scale, and base facing remain the source.
static func get_daily_rotation_quadrant(day_number: int, slot_id: String) -> int:
	var quadrant: int = _get_slot_day_rotation_hash(day_number, slot_id)
	if day_number > 1:
		var previous_quadrant: int = get_daily_rotation_quadrant(day_number - 1, slot_id)
		if quadrant == previous_quadrant:
			var alternate_step: int = 1 + (_get_slot_day_rotation_hash(day_number + 17, slot_id) % 3)
			quadrant = posmod(quadrant + alternate_step, 4)
	return quadrant


static func _get_slot_day_rotation_hash(day_number: int, slot_id: String) -> int:
	var seed_text: String = "%d:%s" % [day_number, slot_id]
	var hash_value: int = 2166136261
	for character_index: int in range(seed_text.length()):
		hash_value = int((hash_value ^ seed_text.unicode_at(character_index)) * 16777619) & 0xffffffff
	hash_value = int((hash_value ^ (hash_value >> 16)) * 0x45d9f3b) & 0xffffffff
	hash_value = int((hash_value ^ (hash_value >> 16)) * 0x45d9f3b) & 0xffffffff
	hash_value = hash_value ^ (hash_value >> 16)
	return posmod(hash_value, 4)


func _apply_daily_facing_rotation(table_node: Node3D, slot: CasinoTableSpawnPoint, day_number: int) -> void:
	var quadrant: int = get_daily_rotation_quadrant(day_number, slot.slot_id)
	var rotation_degrees: float = float(quadrant * 90)
	table_node.rotate_y(deg_to_rad(rotation_degrees))
	table_node.set_meta("casino_daily_rotation_quadrant", quadrant)


func _log_test_fallback(day_number: int, slot_id: String, game_id: String) -> void:
	if is_instance_valid(_debug_hub):
		_debug_hub.call("warn", &"casino_games", "Development fallback spawned %s in slot '%s' for Day %d; remaining table slots are intentionally empty while the six-game roster is incomplete." % [game_id, slot_id, day_number])


func get_spawned_table_count() -> int:
	return _spawned_slot_ids.size()

func get_spawned_table(table_id: String) -> Node:
	var table: Node = _spawned_slot_ids.get(table_id) as Node
	if is_instance_valid(table):
		return table
	return null

func _clear_spawned_tables() -> void:
	for table_value: Variant in _spawned_slot_ids.values():
		var table: Node = table_value as Node
		if is_instance_valid(table):
			table.queue_free()
	_spawned_slot_ids.clear()
	_spawned_day_number = 0

func _failure(reason: String) -> Dictionary:
	return {
		"ok": false,
		"reason": reason,
		"spawned_count": 0,
		"skipped_count": 0,
		"total_spawned": _spawned_slot_ids.size(),
	}
