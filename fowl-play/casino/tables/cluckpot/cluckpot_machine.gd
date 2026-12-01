## Host-authoritative Cluckpot slot machine. Each scene instance is one independent cabinet.
extends BaseTable

const Rules = preload("res://casino/tables/cluckpot/cluckpot_rules.gd")
const LAYERS = preload("res://core/layers.gd")
const KeypadControllerScript = preload("res://casino/terminals/components/betting_keypad_controller.gd")
const KeypadScene: PackedScene = preload("res://casino/terminals/components/betting_keypad.tscn")
const Profile: BettingTerminalProfile = preload("res://casino/tables/cluckpot/cluckpot_profile.tres")

signal spin_started(record: Dictionary)
signal spin_settled(record: Dictionary, settlement: Dictionary)
signal selected_wager_changed(peer_id: int, amount: int)

@export var machine_number: int = 1
@export_range(4.0, 6.0, 0.1) var spin_duration: float = 5.2

var _network: Node
var _rng := RandomNumberGenerator.new()
var _selected_wagers: Dictionary = {}
var _active_spin: Dictionary = {}
var last_spin_result: Dictionary = {}
var _spin_sequence: int = 1
var _visuals: Node3D
var _proximity: Area3D
var _keypad: Node3D
var _display: Node
var _reel_cells: Array[Array] = []
var _reel_drums: Array[Node3D] = []
var _wager_screen: WorldScreen
var _spin_locked: bool = false
var _reels_stopped: int = 0
var _reel_symbol_indices: Dictionary = {}


func _ready() -> void:
	super._ready()
	_network = get_node_or_null("/root/Network")
	_rng.randomize()
	_build_machine()
	_setup_keypad()


func _exit_tree() -> void:
	if is_instance_valid(_proximity):
		if _proximity.body_entered.is_connected(_on_body_entered):
			_proximity.body_entered.disconnect(_on_body_entered)
		if _proximity.body_exited.is_connected(_on_body_exited):
			_proximity.body_exited.disconnect(_on_body_exited)
	super._exit_tree()


func set_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not _is_authority():
		return _failure("Only the host can change a Cluckpot wager.")
	if not _is_near_table(peer_id):
		return _failure("Move closer to this slot machine before selecting a wager.")
	var limits: Dictionary = get_wager_limits()
	var minimum: int = int(limits.get("minimum", 0))
	var maximum: int = int(limits.get("maximum", 0))
	if minimum <= 0 or maximum <= 0 or amount < minimum or amount > maximum:
		return _failure("Wager must be between %d and %d." % [minimum, maximum])
	_selected_wagers[peer_id] = amount
	_set_status("WAGER SELECTED", "MIN %s  MAX %s\nWAGER %s" % [_format_money(int(limits.get("minimum", 0))), _format_money(int(limits.get("maximum", 0))), _format_money(amount)])
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_selected_wager.rpc(peer_id, amount)
	selected_wager_changed.emit(peer_id, amount)
	return _success({"peer_id": peer_id, "selected_wager": amount, "limits": limits})


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_selected_wager(peer_id: int, amount: int) -> void:
	_selected_wagers[peer_id] = amount
	var limits: Dictionary = get_wager_limits()
	_set_status("WAGER SELECTED", "MIN %s  MAX %s\nWAGER %s" % [
		_format_money(int(limits.get("minimum", 0))),
		_format_money(int(limits.get("maximum", 0))),
		_format_money(amount),
	])
	selected_wager_changed.emit(peer_id, amount)


func get_selected_wager(peer_id: int = 0) -> int:
	return int(_selected_wagers.get(peer_id, 0))


## Called by the shared keypad when Confirm is pressed with an empty draft.
## The saved wager is charged again as a fresh, independently settled spin.
func confirm_selected_wager(peer_id: int) -> Dictionary:
	if get_selected_wager(peer_id) <= 0:
		return _reject_spin(peer_id, "SELECT A WAGER ON THE KEYPAD FIRST.")
	return _handle_spin(peer_id)


func get_shared_selected_wager() -> int:
	var peer_ids: Array = _selected_wagers.keys()
	if peer_ids.is_empty():
		return 0
	peer_ids.sort()
	return int(_selected_wagers[peer_ids[0]])


func _handle_spin(peer_id: int) -> Dictionary:
	if not _is_authority():
		return _failure("Only the host can spin this machine.")
	if not _is_near_table(peer_id):
		return _reject_spin(peer_id, "Move closer to this machine to spin.")
	if _spin_locked:
		return _reject_spin(peer_id, "THIS MACHINE IS STILL SPINNING.")
	var stake: int = get_selected_wager(peer_id)
	if stake <= 0:
		return _reject_spin(peer_id, "SELECT A WAGER ON THE KEYPAD FIRST.")
	var limits: Dictionary = get_wager_limits()
	if stake < int(limits.get("minimum", 0)) or stake > int(limits.get("maximum", 0)):
		return _reject_spin(peer_id, "YOUR SELECTED WAGER IS OUTSIDE TODAY'S LIMITS.")

	var sequence: int = _spin_sequence
	_spin_sequence += 1
	var round_id: String = "cluckpot_%d_%06d" % [Time.get_ticks_usec(), sequence]
	var outcome: Dictionary = Rules.roll_outcome(_rng)
	var visual_seed: int = maxi(1, _rng.randi())
	var builder: CluckpotVisualBuilder = _visuals as CluckpotVisualBuilder
	if not is_instance_valid(builder):
		return _reject_spin(peer_id, "The reel assembly is unavailable.")
	# Install the roll on the physical reel cells first, then read the symbols
	# back from the exact Sprite3D faces visible at rest. Settlement is derived
	# from that read-back, never from a parallel/stale outcome array.
	for reel_index: int in range(3):
		builder.set_reel_outcome(reel_index, outcome["symbols"][reel_index], visual_seed + reel_index * 1013)
	var installed_symbols: Array = builder.get_visible_reel_symbols()
	if installed_symbols.size() != 3:
		return _reject_spin(peer_id, "The reel symbols could not be verified.")
	outcome["symbols"] = installed_symbols
	var verified_wins: Array[Dictionary] = Rules.evaluate_lines(installed_symbols)
	outcome["line_wins"] = verified_wins
	var payout: int = Rules.calculate_payout(stake, outcome)
	var opened: Dictionary = _wallet.call("open_round", table_id, round_id)
	if not bool(opened.get("ok", false)):
		return _reject_spin(peer_id, str(opened.get("reason", "Could not open the spin wager.")))
	var reserved: Dictionary = _wallet.call("reserve_wager", peer_id, table_id, round_id, stake, {
		"machine_number": machine_number,
		"symbols": outcome["symbols"],
		"payout": payout,
		"source": "cluckpot_spin",
	})
	if not bool(reserved.get("ok", false)):
		_wallet.call("cancel_open_round", table_id, round_id)
		return _reject_spin(peer_id, str(reserved.get("reason", "The shared wallet rejected this spin.")))
	var locked: Dictionary = _wallet.call("lock_round", table_id, round_id)
	if not bool(locked.get("ok", false)):
		_wallet.call("cancel_open_round", table_id, round_id)
		return _reject_spin(peer_id, str(locked.get("reason", "Could not lock the spin wager.")))

	var record: Dictionary = {
		"round_id": round_id,
		"wager_id": str(reserved.get("wager_id", "")),
		"peer_id": peer_id,
		"nickname": _get_player_nickname(peer_id),
		"stake": stake,
		"symbols": outcome["symbols"],
		"line_wins": outcome["line_wins"],
		"payout": payout,
		"spin_duration": spin_duration,
		"visual_seed": visual_seed,
		"sequence": sequence,
	}
	_active_spin = record
	_spin_locked = true
	_play_spin_visual(record)
	if multiplayer.multiplayer_peer != null:
		# Wallet replication is queued during open/reserve/lock. Queue the spin
		# announcement after it so clients receive the final locked wager state
		# before the reel animation starts.
		call_deferred("_send_spin_rpc", record.duplicate(true))
	spin_started.emit(record.duplicate(true))
	return _success({"round_id": round_id, "wager_id": str(reserved.get("wager_id", "")), "stake": stake, "payout": payout, "line_wins": outcome["line_wins"]})


func _reject_spin(peer_id: int, message: String) -> Dictionary:
	report_player_feedback(peer_id, message, &"error")
	return _failure(message)


func _send_spin_rpc(record: Dictionary) -> void:
	if multiplayer.multiplayer_peer != null:
		_rpc_play_spin.rpc(record)


@rpc("authority", "call_remote", "reliable")
func _rpc_play_spin(record: Dictionary) -> void:
	_active_spin = record.duplicate(true)
	_spin_locked = true
	_play_spin_visual(record)


func _play_spin_visual(record: Dictionary) -> void:
	_animate_lever()
	_animate_cabinet()
	var columns: Array = record.get("symbols", [])
	if columns.size() != 3 or _reel_drums.size() != 3:
		push_warning("Cluckpot received an incomplete reel outcome or drum assembly.")
		return
	var builder: CluckpotVisualBuilder = _visuals as CluckpotVisualBuilder
	if not is_instance_valid(builder):
		return
	# Install the host-rolled result on the actual symbol ring before any rotation.
	# The visible center/top/bottom faces are therefore the same symbols that settle.
	var visual_seed: int = int(record.get("visual_seed", 1))
	var visual_rng := RandomNumberGenerator.new()
	visual_rng.seed = visual_seed
	for reel_index: int in range(3):
		builder.set_reel_outcome(reel_index, columns[reel_index], visual_seed + reel_index * 1013)
	_set_status("REELS IN MOTION", "WAGER %s  /  GOOD LUCK" % _format_money(int(record.get("stake", 0))))
	_flash_win(false)
	_reels_stopped = 0
	var duration: float = clampf(float(record.get("spin_duration", spin_duration)), 4.0, 6.0)
	for reel_index: int in range(3):
		var drum: Node3D = _reel_drums[reel_index]
		# Randomize the starting phase, but always finish at an exact whole revolution.
		# Eight turns gives a recognizable mechanical spin rather than symbol shuffling.
		var start_phase: float = visual_rng.randf_range(0.0, TAU)
		drum.quaternion = Quaternion(Vector3.RIGHT, wrapf(start_phase, 0.0, TAU))
		var reel_duration: float = duration - float(2 - reel_index) * 0.42
		var acceleration_end: float = start_phase + TAU * 0.65
		var cruise_end: float = TAU * 6.6
		var final_rotation: float = TAU * 8.0
		var acceleration_time: float = reel_duration * 0.16
		var cruise_time: float = reel_duration * 0.62
		var deceleration_time: float = reel_duration - acceleration_time - cruise_time
		var reel_tween: Tween = create_tween()
		var angle_callback: Callable = Callable(self, "_set_reel_drum_angle").bind(reel_index)
		reel_tween.tween_method(angle_callback, start_phase, acceleration_end, acceleration_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		reel_tween.tween_method(angle_callback, acceleration_end, cruise_end, cruise_time).set_trans(Tween.TRANS_LINEAR)
		reel_tween.tween_method(angle_callback, cruise_end, final_rotation, deceleration_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reel_tween.tween_callback(Callable(self, "_on_reel_spin_finished").bind(reel_index, record))


func _set_reel_drum_angle(angle: float, reel_index: int) -> void:
	if reel_index < 0 or reel_index >= _reel_drums.size():
		return
	# Store only the wrapped physical orientation. Keeping eight-turn Euler values
	# on Node3D can accumulate a large angle and produce an unstable final basis.
	var wrapped_angle: float = wrapf(angle, 0.0, TAU)
	_reel_drums[reel_index].quaternion = Quaternion(Vector3.RIGHT, wrapped_angle)


func _on_reel_spin_finished(reel_index: int, record: Dictionary) -> void:
	if str(_active_spin.get("round_id", "")) != str(record.get("round_id", "")):
		return
	# The drum has landed at an exact whole turn. Do not swap or redraw its front symbols.
	# Land on an exact identity orientation so the pinned center/top/bottom
	# symbols remain facing the viewing window after the tween is finished.
	_reel_drums[reel_index].quaternion = Quaternion.IDENTITY
	_reel_stop_pulse(reel_index)
	_reels_stopped += 1
	if _reels_stopped >= 3:
		_finish_spin_visual(record)


func _reel_stop_pulse(reel_index: int) -> void:
	var reels: Node3D = _visuals.get_node_or_null("Cabinet/Reels") as Node3D
	if not is_instance_valid(reels):
		return
	var reel: Node3D = reels.get_node_or_null("Reel_%d" % reel_index) as Node3D
	if not is_instance_valid(reel):
		return
	# The reel's resting depth is part of the cabinet alignment (currently z=0.27).
	# Never tween to a hard-coded zero here: that pulls the whole drum behind
	# the front viewing window, making it appear to vanish after the stop.
	var resting_depth: float = reel.position.z
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(reel, "position:z", resting_depth - 0.035, 0.055)
	tween.tween_property(reel, "position:z", resting_depth, 0.12)


func _finish_spin_visual(record: Dictionary) -> void:
	if str(_active_spin.get("round_id", "")) != str(record.get("round_id", "")):
		return
	# Final settlement guard: rebuild the win list and payout from the exact
	# symbol matrix carried by this spin record. Never settle a cached payout.
	var verified_wins: Array[Dictionary] = Rules.evaluate_lines(record.get("symbols", []))
	var verified_payout: int = Rules.calculate_payout(int(record.get("stake", 0)), {"line_wins": verified_wins})
	record["line_wins"] = verified_wins
	record["payout"] = verified_payout
	last_spin_result = record.duplicate(true)
	var payout: int = verified_payout
	var jackpot: bool = payout >= int(record.get("stake", 0)) * 20 and payout > 0
	var stake: int = int(record.get("stake", 0))
	var outcome: StringName = &"success" if payout > stake else (&"warning" if payout == stake else &"failure")
	var result_text: String = "GOLDEN JACKPOT" if jackpot else ("CLUCKPOT WIN" if outcome == &"success" else ("BREAK EVEN" if outcome == &"warning" else "TRY AGAIN"))
	var result_multiplier: float = float(payout) / float(stake) if payout > 0 and stake > 0 else -1.0
	var amount_text: String = "RETURN  " + _format_money(payout) if payout > 0 else "LOST  " + _format_money(stake)
	var result_detail: String = "%s  /  STAKE %s" % [str(record.get("nickname", "PLAYER")).to_upper(), _format_money(stake)]
	_set_status("REELS STOPPED", result_detail)
	_flash_win(payout > 0, jackpot)
	if payout > 0:
		_play_win_confetti(jackpot)
	if not _is_authority():
		_active_spin.clear()
		_spin_locked = false
		return
	var wager_id: String = str(record.get("wager_id", ""))
	var settlement: Dictionary = _wallet.call("settle_round", table_id, str(record.get("round_id", "")), {wager_id: payout})
	if not bool(settlement.get("ok", false)):
		push_error("Cluckpot settlement failed: %s" % str(settlement.get("reason", "")))
		return
	_show_spin_terminal_result(result_text, result_detail, result_multiplier, amount_text, outcome)
	if multiplayer.multiplayer_peer != null:
		_rpc_show_spin_terminal_result.rpc(result_text, result_detail, result_multiplier, amount_text, outcome)
	if payout > 0:
		var player_name: String = str(record.get("nickname", "Player")).strip_edges()
		var is_jackpot: bool = payout >= int(record.get("stake", 1)) * 20
		var announcement: String = "%s hit a jackpot on Cluckpot, winning %s!" % [player_name, _format_money(payout)] if is_jackpot else "%s won %s on Cluckpot." % [player_name, _format_money(payout)]
		report_global_announcement(announcement, "CLUCKPOT", 2 if is_jackpot else 1)
	else:
		report_player_feedback(int(record.get("peer_id", 0)), "No win this time. Better luck on the next spin.", &"info")
	var settled: Dictionary = record.duplicate(true)
	settled["status"] = "settled"
	spin_settled.emit(settled, settlement.duplicate(true))
	_active_spin.clear()
	_spin_locked = false


func _show_spin_terminal_result(title: String, detail: String, multiplier: float, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(_display) and _display.has_method("show_game_result"):
		_display.call("show_game_result", title, detail, multiplier, amount_text, outcome)
	elif is_instance_valid(_wager_screen):
		var screen_text: ScreenText = _wager_screen.get_screen_text()
		if is_instance_valid(screen_text):
			screen_text.clear_screen()
			screen_text.append_text(ScreenText.build_game_result_markup(title, detail, multiplier, amount_text, outcome))
			_wager_screen.request_update()

@rpc("authority", "call_remote", "reliable")
func _rpc_show_spin_terminal_result(title: String, detail: String, multiplier: float, amount_text: String, outcome: StringName) -> void:
	_show_spin_terminal_result(title, detail, multiplier, amount_text, outcome)


func request_day_end_cleanup(reason: String) -> Dictionary:
	if not _is_authority():
		return _failure("Only the host can clean up Cluckpot.")
	if reason.strip_edges().is_empty():
		return _failure("A cleanup reason is required.")
	if _active_spin.is_empty():
		_selected_wagers.clear()
		return _success({"round_id": "", "action": "none"})
	var record: Dictionary = _active_spin.duplicate(true)
	var settlement: Dictionary = _wallet.call("settle_round", table_id, str(record.get("round_id", "")), {
		str(record.get("wager_id", "")): int(record.get("payout", 0))
	})
	if not bool(settlement.get("ok", false)):
		return settlement
	_active_spin.clear()
	_spin_locked = false
	_selected_wagers.clear()
	_set_status("DAY CLOSED")
	var payout: int = int(record.get("payout", 0))
	var stake: int = int(record.get("stake", 0))
	var jackpot: bool = payout >= stake * 20 and payout > 0
	var title: String = "GOLDEN JACKPOT" if jackpot else ("CLUCKPOT WIN" if payout > stake else ("BREAK EVEN" if payout == stake else "TRY AGAIN"))
	var outcome: StringName = &"success" if payout > stake else (&"warning" if payout == stake else &"failure")
	var multiplier: float = float(payout) / float(stake) if payout > 0 and stake > 0 else -1.0
	var amount_text: String = "RETURN  " + _format_money(payout) if payout > 0 else "LOST  " + _format_money(stake)
	var detail: String = "%s  /  %s" % [str(record.get("nickname", "PLAYER")).to_upper(), reason.to_upper()]
	if multiplayer.multiplayer_peer != null:
		_rpc_clear_spin.rpc()
	_show_spin_terminal_result(title, detail, multiplier, amount_text, outcome)
	if multiplayer.multiplayer_peer != null:
		_rpc_show_spin_terminal_result.rpc(title, detail, multiplier, amount_text, outcome)
	return _success({"round_id": str(record.get("round_id", "")), "action": "settled_in_flight", "payout": payout})


@rpc("authority", "call_remote", "reliable")
func _rpc_clear_spin() -> void:
	_active_spin.clear()
	_spin_locked = false
	_selected_wagers.clear()
	_set_status("DAY CLOSED")


func _build_machine() -> void:
	_visuals = get_node_or_null("Visuals") as Node3D
	if not is_instance_valid(_visuals):
		_visuals = Node3D.new()
		_visuals.name = "Visuals"
		add_child(_visuals)
	var builder: CluckpotVisualBuilder = _visuals as CluckpotVisualBuilder
	if is_instance_valid(builder):
		builder.machine_number = machine_number
		builder.call("_rebuild")
		_reel_cells = builder.reel_cells
		_reel_drums = builder.reel_drums
		_wager_screen = _visuals.get_node_or_null("Cabinet/WagerWorldScreen") as WorldScreen
	else:
		push_warning("CluckpotMachine requires a CluckpotVisualBuilder child named Visuals.")
	_proximity = Area3D.new()
	_proximity.name = "ProximityArea"
	_proximity.collision_layer = 0
	_proximity.collision_mask = (1 << (LAYERS.HEALTHY_PLAYERS - 1)) | (1 << (LAYERS.LIMP_BODIES - 1))
	var proximity_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.5
	proximity_shape.shape = sphere
	proximity_shape.position = Vector3(0.0, 1.0, 1.0)
	_proximity.add_child(proximity_shape)
	add_child(_proximity)
	_proximity.body_entered.connect(_on_body_entered)
	_proximity.body_exited.connect(_on_body_exited)


func _setup_keypad() -> void:
	if not is_instance_valid(KeypadScene):
		return
	_keypad = KeypadScene.instantiate() as Node3D
	if not is_instance_valid(_keypad):
		return
	_keypad.name = "BettingKeypad"
	_keypad.position = Vector3(-0.48, 0.82, 1.08)
	_keypad.rotation = Vector3(deg_to_rad(62.0), 0.0, 0.0)
	_display = Node.new()
	_display.name = "WagerDisplayAdapter"
	_display.set_script(load("res://casino/tables/cluckpot/cluckpot_wager_display.gd"))
	_display.set("profile", Profile)
	_display.set("table", self)
	_display.set("screen", _wager_screen)
	add_child(_display)
	var controller: Node = _keypad.get_node_or_null("BettingKeypadController")
	if not is_instance_valid(controller):
		controller = KeypadControllerScript.new()
		controller.name = "BettingKeypadController"
		_keypad.add_child(controller)
	controller.set("table", self)
	controller.set("display", _display)
	controller.set("profile", Profile)
	controller.set("selection_only", true)
	controller.set("reuse_selected_wager_on_confirm", true)
	controller.set("one_wager_per_player", false)
	controller.connect("wager_confirmation_result", _on_keypad_confirmation_result)
	add_child(_keypad)
	_refresh_machine_screen()


func _refresh_machine_screen() -> void:
	var limits: Dictionary = get_wager_limits()
	if is_instance_valid(_display) and _display.has_method("refresh_display"):
		_display.call("refresh_display")
	else:
		_set_status("READY FOR WAGER", "MIN %s  MAX %s\nWAGER --" % [
			_format_money(int(limits.get("minimum", 0))),
			_format_money(int(limits.get("maximum", 0))),
		])


func _on_keypad_confirmation_result(peer_id: int, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	# A successful keypad confirmation is the spin trigger; no separate button.
	if _is_authority():
		_handle_spin(peer_id)


func _on_body_entered(body: Node3D) -> void:
	if not _is_authority():
		return
	var peer_id: int = _peer_id_for_actor(body)
	if peer_id > 0:
		enter_proximity(peer_id)


func _on_body_exited(body: Node3D) -> void:
	if not _is_authority():
		return
	var peer_id: int = _peer_id_for_actor(body)
	if peer_id > 0 and _is_near_table(peer_id):
		exit_proximity(peer_id)


func _peer_id_for_actor(actor: Node) -> int:
	if not is_instance_valid(actor):
		return 0
	for property_info: Dictionary in actor.get_property_list():
		if str(property_info.get("name", "")) == "input_peer_id":
			var value: Variant = actor.get("input_peer_id")
			if typeof(value) == TYPE_INT and int(value) > 0:
				return int(value)
	if is_instance_valid(_network) and _network.get("peer") == null:
		return multiplayer.get_unique_id()
	return 0


func _validate_remote_action_sender() -> bool:
	return is_instance_valid(_network) and _network.has_method("validate_rpc") and bool(_network.call("validate_rpc"))


func _animate_cabinet() -> void:
	var cabinet: Node3D = _visuals.get_node_or_null("Cabinet") as Node3D
	if not is_instance_valid(cabinet):
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.tween_property(cabinet, "position:y", -0.018, 0.07)
	tween.tween_property(cabinet, "position:y", 0.008, 0.08)
	tween.tween_property(cabinet, "position:y", 0.0, 0.12)


func _animate_lever() -> void:
	var lever: MeshInstance3D = _visuals.get_node_or_null("Cabinet/LeverArm") as MeshInstance3D
	var grip: MeshInstance3D = _visuals.get_node_or_null("Cabinet/LeverGrip") as MeshInstance3D
	if not is_instance_valid(lever) or not is_instance_valid(grip):
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(lever, "rotation:z", 0.62, 0.22)
	tween.parallel().tween_property(grip, "position:y", 1.72, 0.22)
	tween.tween_interval(0.12)
	tween.tween_property(lever, "rotation:z", deg_to_rad(-22.0), 0.3)
	tween.parallel().tween_property(grip, "position:y", 2.1, 0.3)


func _set_status(header: String, detail: String = "") -> void:
	if is_instance_valid(_display) and _display.has_method("set_status"):
		var valid_state: bool = header == "WAGER SELECTED" or header == "REELS IN MOTION" or header.begins_with("WIN") or header.begins_with("GOLDEN JACKPOT")
		_display.call("set_status", header, detail, valid_state)
		return
	if not is_instance_valid(_wager_screen):
		return
	var screen_text: ScreenText = _wager_screen.get_screen_text()
	if screen_text == null:
		return
	screen_text.show_layout(ScreenText.LAYOUT_WARNING, header, detail)



func _play_win_confetti(jackpot: bool = false) -> void:
	# Cosmetic celebration is local to this cabinet instance, so four Cluckpots
	# can celebrate independently without affecting another machine.
	var burst := Node3D.new()
	burst.name = "WinConfettiBurst"
	_visuals.add_child(burst)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var piece_count: int = 64 if jackpot else 44
	var gold := Color("#ffd36a")
	var red := Color("#c92e38")
	var cream := Color("#fff0cf")
	for index: int in range(piece_count):
		var piece := MeshInstance3D.new()
		piece.name = "Confetti_%02d" % index
		var mesh := BoxMesh.new()
		mesh.size = Vector3(
			rng.randf_range(0.025, 0.055),
			rng.randf_range(0.012, 0.025),
			rng.randf_range(0.003, 0.008)
		)
		piece.mesh = mesh
		var material := StandardMaterial3D.new()
		var color_pick: float = rng.randf()
		material.albedo_color = gold if color_pick < 0.58 else (red if color_pick < 0.92 else cream)
		material.metallic = 0.35 if color_pick < 0.58 else 0.08
		material.roughness = 0.28
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		piece.material_override = material
		burst.add_child(piece)
		var start := Vector3(
			rng.randf_range(-0.72, 0.72),
			rng.randf_range(1.75, 2.55),
			rng.randf_range(0.78, 1.12)
		)
		piece.position = start
		piece.rotation = Vector3(
			rng.randf_range(-PI, PI),
			rng.randf_range(-PI, PI),
			rng.randf_range(-PI, PI)
		)
		var travel := Vector3(
			start.x + rng.randf_range(-1.0, 1.0),
			start.y + rng.randf_range(-1.35, 0.35),
			start.z + rng.randf_range(-0.18, 0.32)
		)
		var spin := Vector3(
			rng.randf_range(-TAU * 2.0, TAU * 2.0),
			rng.randf_range(-TAU * 2.0, TAU * 2.0),
			rng.randf_range(-TAU * 3.0, TAU * 3.0)
		)
		var duration: float = rng.randf_range(1.45, 2.25)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.set_trans(Tween.TRANS_QUAD)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(piece, "position", travel, duration)
		tween.tween_property(piece, "rotation", piece.rotation + spin, duration)
		tween.tween_property(piece, "scale", Vector3.ZERO, duration).set_delay(duration * 0.72)
		tween.tween_property(material, "albedo_color:a", 0.0, duration * 0.28).set_delay(duration * 0.72)
		tween.chain().tween_callback(piece.queue_free)
	var cleanup := create_tween()
	cleanup.tween_interval(2.6)
	cleanup.tween_callback(burst.queue_free)


func _flash_win(won: bool, jackpot: bool = false) -> void:
	var frame: MeshInstance3D = _visuals.get_node_or_null("Cabinet/PaylineGold") as MeshInstance3D
	if not is_instance_valid(frame):
		return
	var material: StandardMaterial3D = frame.material_override as StandardMaterial3D
	if not is_instance_valid(material):
		return
	material.emission_enabled = true
	material.emission = Color("#ffbd58")
	material.emission_energy_multiplier = 5.0 if jackpot else (2.5 if won else 0.25)


func _format_money(amount: int) -> String:
	return "$" + Rules.format_money(amount)


func _get_player_nickname(peer_id: int) -> String:
	if is_instance_valid(_network) and _network.has_method("get_player_identity"):
		var identity: PlayerIdentity = _network.call("get_player_identity", peer_id) as PlayerIdentity
		if is_instance_valid(identity) and not identity.nickname.is_empty():
			return identity.nickname
	return "PLAYER %d" % peer_id


