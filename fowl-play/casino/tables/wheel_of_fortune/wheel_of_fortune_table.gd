## Host-authoritative Wheel of Fortune table.
## Players confirm individual stakes; one shared spin resolves every locked wager.
extends BaseTable
class_name WheelOfFortuneTable

const Rules = preload("res://casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd")
const KeypadControllerScript = preload("res://casino/terminals/components/betting_keypad_controller.gd")

@export_group("Scene References")
@export var proximity_area: Area3D
@export var visuals: WheelOfFortuneVisualBuilder
@export var terminal_display: Node
@export var spin_interactable: Interactable

@export_group("Wheel Settings")
@export_range(4.0, 12.0, 0.1) var spin_duration: float = 7.2
@export_range(6, 14, 1) var minimum_full_turns: int = 8
@export_range(6, 14, 1) var maximum_full_turns: int = 11

var _network: Node
var _rng := RandomNumberGenerator.new()
var _selected_wagers: Dictionary = {}
var _last_selected_peer_id: int = 0
var _spinning: bool = false
var _active_result_index: int = -1
var _active_final_angle: float = 0.0
var _spin_serial: int = 0
var _last_settled_serial: int = -1
var _last_announced_serial: int = -1
var _live_tracker_elapsed: float = 0.0

func _process(delta: float) -> void:
	if not _spinning or not is_instance_valid(visuals) or not is_instance_valid(terminal_display):
		return
	_live_tracker_elapsed += delta
	if _live_tracker_elapsed < 0.075:
		return
	_live_tracker_elapsed = 0.0
	var current_segment: int = visuals.get_current_pointer_segment_index()
	if Rules.is_valid_segment(current_segment) and terminal_display.has_method("show_live_multiplier"):
		terminal_display.call("show_live_multiplier", Rules.get_multiplier(current_segment))

func _ready() -> void:
	super._ready()
	_network = get_node_or_null("/root/Network")
	_rng.randomize()
	if is_instance_valid(visuals):
		visuals.bind_scene()
		if not is_instance_valid(spin_interactable):
			spin_interactable = visuals.spin_interactable
	if is_instance_valid(proximity_area):
		proximity_area.body_entered.connect(_on_proximity_entered)
		proximity_area.body_exited.connect(_on_proximity_exited)
	if is_instance_valid(spin_interactable):
		spin_interactable.interacted.connect(_on_spin_interacted)
	round_cancelled.connect(_on_round_cancelled)
	round_auto_resolution_requested.connect(_on_auto_resolution_requested)
	_prepare_terminal_profile()
	_setup_betting_keypad()
	_update_terminal_status()

func _exit_tree() -> void:
	if is_instance_valid(proximity_area):
		if proximity_area.body_entered.is_connected(_on_proximity_entered):
			proximity_area.body_entered.disconnect(_on_proximity_entered)
		if proximity_area.body_exited.is_connected(_on_proximity_exited):
			proximity_area.body_exited.disconnect(_on_proximity_exited)
	if is_instance_valid(spin_interactable) and spin_interactable.interacted.is_connected(_on_spin_interacted):
		spin_interactable.interacted.disconnect(_on_spin_interacted)
	if round_cancelled.is_connected(_on_round_cancelled):
		round_cancelled.disconnect(_on_round_cancelled)
	if round_auto_resolution_requested.is_connected(_on_auto_resolution_requested):
		round_auto_resolution_requested.disconnect(_on_auto_resolution_requested)
	if is_instance_valid(visuals):
		visuals.cancel_spin()
	super._exit_tree()

## Selection-only keypad flow: confirming a number does not reserve money.
func set_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not multiplayer.is_server():
		if multiplayer.multiplayer_peer == null:
			return _failure("Only the host can select a Wheel of Fortune wager.")
		_rpc_request_selected_wager.rpc_id(1, amount)
		return _success({"pending": true, "selected_wager": amount})
	return _handle_selected_wager(peer_id, amount)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_selected_wager(amount: int) -> void:
	if not multiplayer.is_server() or not _validate_remote_sender():
		return
	_handle_selected_wager(multiplayer.get_remote_sender_id(), amount)

func _handle_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not _is_authority():
		return _failure("Only the host can select a Wheel of Fortune wager.")
	if not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to the Wheel of Fortune table before selecting a wager.")
	if state != TableState.IDLE or _spinning:
		return _reject(peer_id, "Wagers are locked until the wheel finishes.")
	var limits: Dictionary = get_wager_limits()
	var minimum: int = int(limits.get("minimum", 0))
	var maximum: int = int(limits.get("maximum", 0))
	if not is_instance_valid(_wallet) or not _wallet.has_method("get_snapshot"):
		return _reject(peer_id, "The shared casino wallet is unavailable.")
	var wallet_snapshot: Dictionary = _wallet.call("get_snapshot")
	var available: int = maxi(int(wallet_snapshot.get("available_balance", 0)), 0)
	var other_selected_total: int = 0
	for selected_peer_value: Variant in _selected_wagers.keys():
		var selected_peer_id: int = int(selected_peer_value)
		if selected_peer_id != peer_id:
			other_selected_total += int(_selected_wagers[selected_peer_id])
	if minimum <= 0 or maximum <= 0 or amount < minimum or amount > maximum or amount > available:
		return _reject(peer_id, "Choose a wager within the current wallet and quota limits.")
	if other_selected_total + amount > mini(maximum, available):
		return _reject(peer_id, "Confirmed wagers cannot exceed the shared available balance or table limit.")
	_prepare_new_wager_presentation()
	_selected_wagers[peer_id] = amount
	_last_selected_peer_id = peer_id
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_selected_wager.rpc(peer_id, amount)
	else:
		_rpc_sync_selected_wager(peer_id, amount)
	_update_terminal_status()
	return _success({"peer_id": peer_id, "selected_wager": amount, "limits": limits})

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_selected_wager(peer_id: int, amount: int) -> void:
	_prepare_new_wager_presentation()
	_selected_wagers[peer_id] = amount
	_last_selected_peer_id = peer_id
	_update_terminal_status()

func _prepare_new_wager_presentation() -> void:
	if is_instance_valid(terminal_display) and terminal_display.has_method("clear_presentation_override"):
		terminal_display.call("clear_presentation_override")
	if is_instance_valid(visuals):
		visuals.clear_result()

## The shared terminal reads this before the spin from the confirmed selection
## map. Once the host opens a real round, the base wallet records take precedence.
func get_round_wagers() -> Array[Dictionary]:
	if state == TableState.IDLE and not _selected_wagers.is_empty():
		var selected_rows: Array[Dictionary] = []
		for peer_value: Variant in _selected_wagers.keys():
			var peer_id: int = int(peer_value)
			selected_rows.append({
				"wager_id": "wheel_selection_%d" % peer_id,
				"peer_id": peer_id,
				"stake": int(_selected_wagers[peer_id]),
				"status": "reserved" if not _spinning else "locked",
				"payload": {"source": "wheel_selection"},
			})
		return selected_rows
	return super.get_round_wagers()

func get_selected_wager(peer_id: int = 0) -> int:
	return int(_selected_wagers.get(peer_id, 0))

func get_shared_selected_wager() -> int:
	if _selected_wagers.has(_last_selected_peer_id):
		return int(_selected_wagers[_last_selected_peer_id])
	if _selected_wagers.is_empty():
		return 0
	var peer_ids: Array = _selected_wagers.keys()
	peer_ids.sort()
	return int(_selected_wagers[peer_ids[0]])

## Any nearby player can trigger the shared spin after at least one player confirms.
func start_spin(peer_id: int) -> Dictionary:
	if multiplayer.is_server():
		return _handle_start_spin(peer_id)
	if multiplayer.multiplayer_peer == null:
		return _failure("No multiplayer session is active.")
	_rpc_request_start_spin.rpc_id(1)
	return _success({"pending": true})

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_start_spin() -> void:
	if not multiplayer.is_server() or not _validate_remote_sender():
		return
	_handle_start_spin(multiplayer.get_remote_sender_id())

func _handle_start_spin(peer_id: int) -> Dictionary:
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to the wheel to start the spin.")
	if state != TableState.IDLE or _spinning:
		return _reject(peer_id, "The wheel is already in use.")
	if _selected_wagers.is_empty():
		return _reject(peer_id, "Confirm a wager on the keypad before pressing SPIN.")
	var wallet_snapshot: Dictionary = _wallet.call("get_snapshot") if is_instance_valid(_wallet) else {}
	var selected_total: int = 0
	for selected_value: Variant in _selected_wagers.values():
		selected_total += int(selected_value)
	var live_limits: Dictionary = get_wager_limits()
	var total_limit: int = mini(int(live_limits.get("maximum", 0)), int(wallet_snapshot.get("available_balance", 0)))
	if total_limit <= 0 or selected_total > total_limit:
		return _reject(peer_id, "Confirmed wagers now exceed the shared wallet or daily table limit. Adjust the wagers before spinning.")

	var selected_peer_ids: Array[int] = []
	for peer_value: Variant in _selected_wagers.keys():
		selected_peer_ids.append(int(peer_value))
	selected_peer_ids.sort()

	var open_result: Dictionary = open_round(peer_id)
	if not bool(open_result.get("ok", false)):
		return _reject(peer_id, str(open_result.get("reason", "Could not open the wheel round.")))

	var accepted_count: int = 0
	for selected_peer_id: int in selected_peer_ids:
		var stake: int = int(_selected_wagers.get(selected_peer_id, 0))
		if stake <= 0 or not _is_near_table(selected_peer_id):
			_selected_wagers.erase(selected_peer_id)
			continue
		var join_result: Dictionary = join_table(selected_peer_id)
		if not bool(join_result.get("ok", false)):
			cancel_open_round()
			return _reject(peer_id, str(join_result.get("reason", "A player could not join the wheel round.")))
		var wager_result: Dictionary = place_wager(selected_peer_id, stake, {"source": "wheel_of_fortune"})
		if not bool(wager_result.get("ok", false)):
			cancel_open_round()
			return _reject(selected_peer_id, str(wager_result.get("reason", "The wallet rejected a wheel wager.")))
		accepted_count += 1

	if accepted_count <= 0:
		cancel_open_round()
		return _reject(peer_id, "No confirmed wagers are still eligible to spin.")

	var start_result: Dictionary = super.start_round(peer_id)
	if not bool(start_result.get("ok", false)):
		cancel_open_round()
		return _reject(peer_id, str(start_result.get("reason", "The wheel round could not start.")))

	var result_index: int = _rng.randi_range(0, Rules.SEGMENT_COUNT - 1)
	var full_turns: int = _rng.randi_range(minimum_full_turns, maxi(minimum_full_turns, maximum_full_turns))
	var start_angle: float = 0.0
	if is_instance_valid(visuals) and is_instance_valid(visuals.wheel_rotor):
		start_angle = fposmod(visuals.wheel_rotor.rotation.z, TAU)
		visuals.wheel_rotor.rotation.z = start_angle
	var final_angle: float = Rules.calculate_final_angle(start_angle, result_index, full_turns)
	_active_final_angle = final_angle
	_spin_serial += 1
	_active_result_index = result_index
	_spinning = true
	_live_tracker_elapsed = 0.0
	_update_terminal_status()
	var serial: int = _spin_serial
	if multiplayer.multiplayer_peer != null:
		_rpc_begin_spin.rpc(serial, result_index, start_angle, final_angle, spin_duration)
	_begin_spin_local(serial, result_index, start_angle, final_angle, spin_duration, false)
	call_deferred("_animate_and_settle", serial, result_index, final_angle, spin_duration)
	return _success({"spinning": true, "serial": serial, "participant_count": accepted_count})

@rpc("authority", "call_remote", "reliable")
func _rpc_begin_spin(serial: int, result_index: int, start_angle: float, final_angle: float, duration: float) -> void:
	if serial <= _spin_serial or not Rules.is_valid_segment(result_index):
		return
	_begin_spin_local(serial, result_index, start_angle, final_angle, duration, true)

func _begin_spin_local(serial: int, _result_index: int, start_angle: float, final_angle: float, duration: float, play_local_animation: bool = true) -> void:
	if serial < _spin_serial:
		return
	_spin_serial = serial
	_spinning = true
	if is_instance_valid(visuals) and is_instance_valid(visuals.wheel_rotor):
		# Keep the transform angle bounded and align late-joining peers to the
		# same starting orientation before their deterministic local tween.
		visuals.wheel_rotor.rotation.z = start_angle
	_update_terminal_status()
	if play_local_animation and is_instance_valid(visuals):
		visuals.play_spin(final_angle, duration)

func _animate_and_settle(serial: int, result_index: int, final_angle: float, duration: float) -> void:
	if serial != _spin_serial or not _spinning:
		return
	if is_instance_valid(visuals):
		await visuals.play_spin(final_angle, duration)
	else:
		await get_tree().create_timer(duration).timeout
	if serial != _spin_serial or not _spinning:
		return
	_settle_spin(serial, result_index)

func _settle_spin(serial: int, result_index: int) -> void:
	if serial != _spin_serial or not _spinning or serial <= _last_settled_serial:
		return
	var round_wagers: Array[Dictionary] = get_round_wagers()
	var payouts: Dictionary = Rules.calculate_round_payouts(round_wagers, result_index)
	if payouts.is_empty():
		push_error("Wheel of Fortune refused to settle an empty or invalid locked wager set.")
		return

	var player_totals: Dictionary = {}
	var total_stake: int = 0
	var total_return: int = 0
	for wager: Dictionary in round_wagers:
		var wager_id: String = str(wager.get("wager_id", ""))
		if not payouts.has(wager_id):
			continue
		var peer_id: int = int(wager.get("peer_id", 0))
		var stake: int = int(wager.get("stake", 0))
		var gross_return: int = int(payouts[wager_id])
		var totals: Dictionary = player_totals.get(peer_id, {"stake": 0, "gross_return": 0})
		totals["stake"] = int(totals["stake"]) + stake
		totals["gross_return"] = int(totals["gross_return"]) + gross_return
		player_totals[peer_id] = totals
		total_stake += stake
		total_return += gross_return

	var settlement: Dictionary = settle_round(payouts)
	if not bool(settlement.get("ok", false)):
		push_error("Wheel of Fortune settlement failed: %s" % str(settlement.get("reason", "")))
		return
	_last_settled_serial = serial

	for peer_value: Variant in player_totals.keys():
		var peer_id: int = int(peer_value)
		var totals: Dictionary = player_totals[peer_id]
		var net: int = int(totals["gross_return"]) - int(totals["stake"])
		var message: String
		if net > 0:
			message = "WHEEL WIN  /  %s  /  +%s NET  /  %s RETURNED" % [Rules.format_multiplier(Rules.get_multiplier(result_index)), _format_money(net), _format_money(int(totals["gross_return"]))]
		elif net == 0:
			message = "BREAK EVEN  /  %s  /  %s RETURNED" % [Rules.format_multiplier(Rules.get_multiplier(result_index)), _format_money(int(totals["gross_return"]))]
		else:
			message = "ROUND LOSS  /  %s  /  -%s NET  /  %s RETURNED" % [Rules.format_multiplier(Rules.get_multiplier(result_index)), _format_money(absi(net)), _format_money(int(totals["gross_return"]))]
		report_player_feedback(peer_id, message, &"success" if net > 0 else (&"warning" if net == 0 else &"error"))

	var multiplier: float = Rules.get_multiplier(result_index)
	var net_total: int = total_return - total_stake
	var outcome: StringName = &"success" if net_total > 0 else (&"warning" if net_total == 0 else &"failure")
	var title: String = "JACKPOT!" if multiplier >= 20.0 else ("ROUND WIN" if net_total > 0 else ("BREAK EVEN" if net_total == 0 else "ROUND LOSS"))
	var detail: String = "LANDED ON %s  /  %d PLAYER(S)" % [Rules.format_multiplier(multiplier), player_totals.size()]
	var amount_text: String = "RETURN  " + _format_money(total_return)
	_show_spin_result(result_index, title, detail, multiplier, amount_text, outcome)
	if multiplayer.multiplayer_peer != null:
		_rpc_show_spin_result.rpc(result_index, title, detail, multiplier, amount_text, outcome)
	if _last_announced_serial != serial:
		_last_announced_serial = serial
		report_global_announcement("WHEEL OF FORTUNE  /  LANDED ON %s" % Rules.format_multiplier(multiplier), "WHEEL OF FORTUNE", 2 if multiplier >= 3.0 else 1)

	_spinning = false
	_active_result_index = -1
	_active_final_angle = 0.0
	_selected_wagers.clear()
	_last_selected_peer_id = 0
	_update_terminal_status()

func _show_spin_result(segment_index: int, title: String, detail: String, multiplier: float, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(visuals):
		visuals.show_result(segment_index)
	if is_instance_valid(terminal_display) and terminal_display.has_method("show_game_result"):
		terminal_display.call("show_game_result", title, detail, multiplier, amount_text, outcome)

@rpc("authority", "call_remote", "reliable")
func _rpc_show_spin_result(segment_index: int, title: String, detail: String, multiplier: float, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(visuals):
		await visuals.wait_for_spin()
	_show_spin_result(segment_index, title, detail, multiplier, amount_text, outcome)
	_spinning = false
	_active_result_index = -1
	_active_final_angle = 0.0
	_selected_wagers.clear()
	_last_selected_peer_id = 0
	_update_terminal_status()

func _on_round_cancelled(_table_id: String, _round_id: String, _refund_total: int) -> void:
	if multiplayer.multiplayer_peer != null:
		_rpc_clear_selection.rpc()
	_clear_selection_local()

@rpc("authority", "call_remote", "reliable")
func _rpc_clear_selection() -> void:
	_clear_selection_local()

func _clear_selection_local() -> void:
	_spinning = false
	_active_result_index = -1
	_active_final_angle = 0.0
	_selected_wagers.clear()
	_last_selected_peer_id = 0
	if is_instance_valid(visuals):
		visuals.cancel_spin()
		visuals.clear_result()
	_update_terminal_status()

func exit_proximity(peer_id: int) -> Dictionary:
	var result: Dictionary = super.exit_proximity(peer_id)
	if bool(result.get("ok", false)):
		# Once the spin is locked, a player who walks away remains in the round
		# and must still receive their authoritative payout.
		if state == TableState.IDLE:
			_selected_wagers.erase(peer_id)
			_refresh_last_selected_peer()
			if multiplayer.multiplayer_peer != null:
				_rpc_remove_selected_wager.rpc(peer_id)
		_update_terminal_status()
	return result

@rpc("authority", "call_remote", "reliable")
func _rpc_remove_selected_wager(peer_id: int) -> void:
	_selected_wagers.erase(peer_id)
	_refresh_last_selected_peer()
	_update_terminal_status()

func _refresh_last_selected_peer() -> void:
	if _selected_wagers.has(_last_selected_peer_id):
		return
	_last_selected_peer_id = 0
	if not _selected_wagers.is_empty():
		var peer_ids: Array = _selected_wagers.keys()
		peer_ids.sort()
		_last_selected_peer_id = int(peer_ids[0])

func _on_auto_resolution_requested(_table_id: String, _round_id: String, _reason: String) -> void:
	# Keep the result chosen at spin start. Day-end finishes that exact segment
	# immediately so the casino wallet snapshot includes the settlement.
	if not _spinning or not Rules.is_valid_segment(_active_result_index):
		return
	if multiplayer.multiplayer_peer != null:
		_rpc_finish_spin_immediately.rpc(_active_final_angle)
	if is_instance_valid(visuals):
		visuals.finish_spin_immediately(_active_final_angle)
	_settle_spin(_spin_serial, _active_result_index)

@rpc("authority", "call_remote", "reliable")
func _rpc_finish_spin_immediately(final_angle: float) -> void:
	if is_instance_valid(visuals):
		visuals.finish_spin_immediately(final_angle)

func _on_spin_interacted(actor: Node, action: StringName) -> void:
	if action != &"use" or not is_instance_valid(actor):
		return
	var peer_id: int = _peer_id_for_actor(actor)
	if peer_id > 0:
		start_spin(peer_id)

func _on_proximity_entered(body: Node3D) -> void:
	if not _is_authority():
		return
	var peer_id: int = _peer_id_for_actor(body)
	if peer_id > 0:
		enter_proximity(peer_id)

func _on_proximity_exited(body: Node3D) -> void:
	if not _is_authority():
		return
	var peer_id: int = _peer_id_for_actor(body)
	if peer_id > 0 and get_nearby_peer_ids().has(peer_id):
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

func _validate_remote_sender() -> bool:
	return is_instance_valid(_network) and _network.has_method("validate_rpc") and bool(_network.call("validate_rpc"))

func _reject(peer_id: int, message: String) -> Dictionary:
	if peer_id > 0:
		report_player_feedback(peer_id, message, &"error")
	return _failure(message)

func _setup_betting_keypad() -> void:
	var keypad: Node = get_node_or_null("BettingKeypad")
	if not is_instance_valid(keypad) or not is_instance_valid(terminal_display):
		push_warning("Wheel of Fortune requires the shared BettingKeypad and terminal display.")
		return
	var controller := KeypadControllerScript.new()
	controller.name = "BettingKeypadController"
	controller.set("table", self)
	controller.set("display", terminal_display)
	controller.set("profile", terminal_display.get("profile"))
	controller.set("one_wager_per_player", true)
	controller.set("selection_only", true)
	keypad.add_child(controller)

func _prepare_terminal_profile() -> void:
	if not is_instance_valid(terminal_display):
		return
	var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
	if is_instance_valid(profile):
		terminal_display.set("profile", profile.duplicate(true))

func _update_terminal_status() -> void:
	var has_wagers: bool = not _selected_wagers.is_empty()
	if is_instance_valid(visuals):
		visuals.set_spin_ready(has_wagers and not _spinning, _spinning)
	if not is_instance_valid(terminal_display):
		return
	var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
	if is_instance_valid(profile):
		if _spinning:
			profile.game_description = "WHEEL SPINNING / WAGERS LOCKED. WAIT FOR THE POINTER."
		elif has_wagers:
			profile.game_description = "%d READY / SPIN TO LOCK WAGERS. 0X LOSES, 0.5X AND 0.8X PARTIAL RETURNS. JACKPOT 20X." % _selected_wagers.size()
		else:
			profile.game_description = "SET WAGER, CONFIRM, THEN SPIN. LIVE POINTER TRACKER. MULTIPLIERS 0X TO 20X."
	if terminal_display.has_method("refresh_display"):
		terminal_display.call("refresh_display")

func _format_money(amount: int) -> String:
	var digits: String = str(maxi(amount, 0))
	var formatted: String = ""
	for index: int in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			formatted += ","
		formatted += digits.substr(index, 1)
	return "$" + formatted
