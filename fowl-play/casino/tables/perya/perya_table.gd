## Host-authoritative Perya color table. Every color click reserves a distinct wager.
extends BaseTable
class_name PeryaTable

const Rules = preload("res://casino/tables/perya/perya_rules.gd")
const KeypadControllerScript = preload("res://casino/terminals/components/betting_keypad_controller.gd")
const IdentityScript = preload("res://core/player_identity.gd")

@export var proximity_area: Area3D
@export var visuals: PeryaVisualBuilder
@export var terminal_display: Node
@export var roll_interactable: Interactable

var _network: Node
var _rng := RandomNumberGenerator.new()
var _selected_wagers: Dictionary = {}
var _last_selected_peer_id: int = 0
var _bet_visual_totals: Dictionary = {}
var _round_dice: Array[int] = []
var _rolling: bool = false
var _roll_recovery_attempts: int = 0
var _round_serial: int = 0
var _last_result_line: String = ""
var _last_settled_serial: int = -1
var _last_result_serial: int = -1
var _last_announced_serial: int = -1

func _ready() -> void:
	super._ready()
	_network = get_node_or_null("/root/Network")
	_rng.randomize()
	if not is_instance_valid(roll_interactable) and is_instance_valid(visuals):
		roll_interactable = visuals.roll_interactable
	if is_instance_valid(proximity_area):
		proximity_area.body_entered.connect(_on_proximity_entered)
		proximity_area.body_exited.connect(_on_proximity_exited)
	if is_instance_valid(visuals):
		for zone in visuals.color_zones:
			var interactable := zone.get_parent().get_node_or_null("Interactable") as Interactable
			if is_instance_valid(interactable):
				interactable.interacted.connect(_on_color_interacted.bind(int(interactable.get_meta("perya_color_index", -1))))
	if is_instance_valid(roll_interactable):
		roll_interactable.interacted.connect(_on_roll_interacted)
	round_auto_resolution_requested.connect(_on_auto_resolution_requested)
	round_cancelled.connect(_on_round_cancelled)
	_prepare_terminal_profile()
	_setup_betting_keypad()
	_update_terminal_status()

func _exit_tree() -> void:
	if is_instance_valid(proximity_area):
		if proximity_area.body_entered.is_connected(_on_proximity_entered):
			proximity_area.body_entered.disconnect(_on_proximity_entered)
		if proximity_area.body_exited.is_connected(_on_proximity_exited):
			proximity_area.body_exited.disconnect(_on_proximity_exited)
	if is_instance_valid(roll_interactable) and roll_interactable.interacted.is_connected(_on_roll_interacted):
		roll_interactable.interacted.disconnect(_on_roll_interacted)
	if is_instance_valid(visuals):
		for zone in visuals.color_zones:
			var interactable := zone.get_parent().get_node_or_null("Interactable") as Interactable
			if is_instance_valid(interactable):
				for connection in interactable.interacted.get_connections():
					if connection.callable.get_object() == self:
						interactable.interacted.disconnect(connection.callable)
	if round_cancelled.is_connected(_on_round_cancelled):
		round_cancelled.disconnect(_on_round_cancelled)
	if round_auto_resolution_requested.is_connected(_on_auto_resolution_requested):
		round_auto_resolution_requested.disconnect(_on_auto_resolution_requested)
	super._exit_tree()

## Keep physical chip stacks consistent with BaseTable's pre-start departure refunds.
func exit_proximity(peer_id: int) -> Dictionary:
	var result: Dictionary = super.exit_proximity(peer_id)
	if bool(result.get("ok", false)):
		_selected_wagers.erase(peer_id)
		if _last_selected_peer_id == peer_id:
			_last_selected_peer_id = 0
		if multiplayer.multiplayer_peer != null:
			_rpc_remove_selected_wager.rpc(peer_id)
		if state == TableState.OPEN:
			_rebuild_chip_stacks_from_wagers()
		_update_terminal_status()
	return result

@rpc("authority", "call_remote", "reliable")
func _rpc_remove_selected_wager(peer_id: int) -> void:
	_selected_wagers.erase(peer_id)
	if _last_selected_peer_id == peer_id:
		_last_selected_peer_id = 0
	_update_terminal_status()

func _rebuild_chip_stacks_from_wagers() -> void:
	var records: Array[Dictionary] = []
	for wager in get_round_wagers():
		if str(wager.get("status", "")) != "reserved":
			continue
		var payload: Dictionary = wager.get("payload", {})
		var peer_id := int(wager.get("peer_id", 0))
		var color_index := int(payload.get("color_index", -1))
		records.append(_build_bet_presentation(peer_id, color_index, int(wager.get("stake", 0)), str(wager.get("wager_id", ""))))
	_apply_chip_snapshot(records)
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_chip_snapshot.rpc(records)

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_chip_snapshot(records: Array[Dictionary]) -> void:
	_apply_chip_snapshot(records)

func _apply_chip_snapshot(records: Array[Dictionary]) -> void:
	_bet_visual_totals.clear()
	if is_instance_valid(visuals):
		visuals.clear_chip_stacks()
	for record in records:
		_apply_bet_presentation(record, false)
	# Rebuild all chip visuals first, then refresh the terminal and interaction
	# state once. A snapshot can contain many wagers and should not redraw the
	# full WorldScreen once per chip record.
	_update_terminal_status()

func _on_round_cancelled(_table_id: String, _round_id: String, _refund_total: int) -> void:
	var no_dice: Array[int] = []
	_selected_wagers.clear()
	_last_selected_peer_id = 0
	if multiplayer.multiplayer_peer != null:
		_rpc_clear_round_visuals.rpc(no_dice)
	_clear_round_visuals_local(no_dice)

## Selection is only a keypad confirmation. No money is reserved until a color is clicked.
func set_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not multiplayer.is_server():
		if multiplayer.multiplayer_peer == null:
			return _failure("Only the host can set the Perya wager amount.")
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
		return _failure("Only the host can set the Perya wager amount.")
	if not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to Perya before selecting a wager.")
	if state != TableState.IDLE and state != TableState.OPEN:
		return _reject(peer_id, "Wagers are locked until this table is available again.")
	var snapshot: Dictionary = _wallet.call("get_snapshot")
	var available := maxi(int(snapshot.get("available_balance", 0)), 0)
	if amount <= 0 or amount > available:
		return _reject(peer_id, "Choose an amount from $1 to your available wallet balance.")
	_selected_wagers[peer_id] = amount
	_last_selected_peer_id = peer_id
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_selected_wager.rpc(peer_id, amount)
	else:
		_rpc_sync_selected_wager(peer_id, amount)
	_update_terminal_status()
	return _success({"peer_id": peer_id, "selected_wager": amount, "available_balance": available})

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_selected_wager(peer_id: int, amount: int) -> void:
	_selected_wagers[peer_id] = amount
	_last_selected_peer_id = peer_id
	_update_terminal_status()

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

## Perya allows any positive stake up to the live available balance; no profile cap or safety hold.
func get_wager_limits() -> Dictionary:
	var available := 0
	if is_instance_valid(_wallet) and _wallet.has_method("get_snapshot"):
		available = maxi(int(_wallet.call("get_snapshot").get("available_balance", 0)), 0)
	return {"minimum": 1 if available > 0 else 0, "maximum": available, "available_balance": available}

func place_color_bet(color_index: int, peer_id: int) -> Dictionary:
	if multiplayer.is_server():
		return _handle_color_bet(peer_id, color_index)
	if multiplayer.multiplayer_peer == null:
		return _failure("No multiplayer session is active.")
	_rpc_request_color_bet.rpc_id(1, color_index)
	return _success({"pending": true})

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_color_bet(color_index: int) -> void:
	if not multiplayer.is_server() or not _validate_remote_sender():
		return
	_handle_color_bet(multiplayer.get_remote_sender_id(), color_index)

func _handle_color_bet(peer_id: int, color_index: int) -> Dictionary:
	if not _is_authority() or color_index < 0 or color_index >= Rules.COLOR_COUNT:
		return _reject(peer_id, "That color is not available.")
	if not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to the Perya table to place a bet.")
	if state != TableState.IDLE and state != TableState.OPEN:
		return _reject(peer_id, "Bets are locked. Wait for the dice to finish.")
	var stake := int(_selected_wagers.get(peer_id, 0))
	if stake <= 0:
		return _reject(peer_id, "Enter an amount on the keypad and press CONFIRM first.")
	var available := int(_wallet.call("get_snapshot").get("available_balance", 0))
	if stake > available:
		return _reject(peer_id, "Your selected amount is above your remaining wallet balance.")
	if state == TableState.IDLE:
		_last_result_line = ""
		if is_instance_valid(visuals):
			visuals.clear_round_result()
		var opened := open_round(peer_id)
		if not bool(opened.get("ok", false)):
			return _reject(peer_id, str(opened.get("reason", "Could not open betting.")))
	var joined := join_table(peer_id)
	if not bool(joined.get("ok", false)):
		return _reject(peer_id, str(joined.get("reason", "Could not join this round.")))
	var result: Dictionary = _wallet.call("reserve_wager", peer_id, table_id, current_round_id, stake, {
		"color_index": color_index,
		"source": "perya_color_board",
	})
	if not bool(result.get("ok", false)):
		return _reject(peer_id, str(result.get("reason", "The wallet rejected this bet.")))
	_reset_open_round_inactivity()
	var wager_id := str(result.get("wager_id", ""))
	var record := _build_bet_presentation(peer_id, color_index, stake, wager_id)
	_apply_bet_presentation(record)
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_bet.rpc(record)
	report_player_feedback(peer_id, "BET PLACED  /  %s  /  %s" % [Rules.COLOR_NAMES[color_index], _format_money(stake)], &"success")
	_update_terminal_status()
	return _success({"wager_id": wager_id, "color_index": color_index, "stake": stake})

func _build_bet_presentation(peer_id: int, color_index: int, stake: int, wager_id: String) -> Dictionary:
	var identity: PlayerIdentity = _network.call("get_player_identity", peer_id) as PlayerIdentity if is_instance_valid(_network) and _network.has_method("get_player_identity") else null
	var color_index_player := identity.color_index if identity != null else posmod(peer_id - 1, IdentityScript.palette_size())
	return {
		"wager_id": wager_id,
		"peer_id": peer_id,
		"nickname": identity.nickname if identity != null else "PLAYER %d" % peer_id,
		"player_color_index": color_index_player,
		"player_color": IdentityScript.color_for_index(color_index_player),
		"color_index": color_index,
		"stake": stake,
	}

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_bet(record: Dictionary) -> void:
	_apply_bet_presentation(record)

func _apply_bet_presentation(record: Dictionary, refresh_status: bool = true) -> void:
	if _bet_visual_totals.is_empty():
		_last_result_line = ""
		if is_instance_valid(visuals):
			visuals.clear_round_result()
	var peer_id := int(record.get("peer_id", 0))
	var color_index := int(record.get("color_index", -1))
	if peer_id <= 0 or color_index < 0 or color_index >= Rules.COLOR_COUNT:
		return
	var key := "%d:%d" % [color_index, peer_id]
	var totals: Dictionary = _bet_visual_totals.get(key, {"count": 0, "stake": 0})
	totals["count"] = int(totals["count"]) + 1
	totals["stake"] = int(totals["stake"]) + int(record.get("stake", 0))
	_bet_visual_totals[key] = totals
	if is_instance_valid(visuals):
		visuals.animate_color_selection(color_index)
		var player_color: Color = record.get("player_color", Color.WHITE)
		visuals.add_or_update_chip_stack(
			color_index, peer_id, str(record.get("nickname", "PLAYER")),
			player_color, int(totals["count"]), int(totals["stake"])
		)
	if refresh_status:
		_update_terminal_status()

func start_roll(peer_id: int) -> Dictionary:
	if multiplayer.is_server():
		return _handle_start_roll(peer_id)
	if multiplayer.multiplayer_peer == null:
		return _failure("No multiplayer session is active.")
	_rpc_request_start_roll.rpc_id(1)
	return _success({"pending": true})

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_start_roll() -> void:
	if not multiplayer.is_server() or not _validate_remote_sender():
		return
	_handle_start_roll(multiplayer.get_remote_sender_id())

func _handle_start_roll(peer_id: int) -> Dictionary:
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to start Perya.")
	if state != TableState.OPEN:
		return _reject(peer_id, "Place at least one color bet before rolling.")
	var start_result := super.start_round(peer_id)
	if not bool(start_result.get("ok", false)):
		return _reject(peer_id, str(start_result.get("reason", "The round could not start.")))
	_round_dice.clear()
	_roll_recovery_attempts = 0
	_round_serial += 1
	_rolling = true
	_update_terminal_status()
	if is_instance_valid(visuals):
		visuals.animate_roll_button()
	if multiplayer.multiplayer_peer != null:
		_rpc_begin_roll.rpc(_round_serial)
	call_deferred("_play_roll_and_settle", _round_serial)
	return _success({"rolling": true, "serial": _round_serial})

@rpc("authority", "call_remote", "reliable")
func _rpc_begin_roll(serial: int) -> void:
	if serial <= _round_serial:
		return
	_round_serial = serial
	_round_dice.clear()
	_rolling = true
	_update_terminal_status()
	if is_instance_valid(visuals):
		visuals.animate_roll_button()
		visuals.play_remote_roll_preview(_rng)

@rpc("authority", "call_remote", "reliable")
func _rpc_finish_roll(dice: Array[int], transforms: Array[Transform3D], serial: int) -> void:
	if serial != _round_serial or not _rolling or not Rules.is_valid_dice(dice):
		return
	_round_dice = dice.duplicate()
	if is_instance_valid(visuals):
		visuals.apply_authoritative_dice_result(_round_dice, transforms)
	_show_result(_round_dice)

func _play_roll_and_settle(serial: int) -> void:
	if serial != _round_serial or not _rolling or not is_instance_valid(visuals):
		return
	var dice_result: Array = await visuals.roll_dice_with_physics(_rng)
	var dice: Array[int] = []
	for color_value: Variant in dice_result:
		dice.append(int(color_value))
	if serial != _round_serial or not _rolling:
		return
	if not Rules.is_valid_dice(dice):
		# One controlled recovery attempt is allowed. Never recurse forever if
		# the physical apparatus cannot produce a valid landing.
		_roll_recovery_attempts += 1
		if _roll_recovery_attempts <= 1:
			await get_tree().create_timer(0.25).timeout
			if serial == _round_serial and _rolling:
				call_deferred("_play_roll_and_settle", serial)
		else:
			_refund_failed_physical_roll(serial)
		return
	_round_dice = dice.duplicate()
	var final_transforms: Array[Transform3D] = visuals.get_dice_transforms()
	if multiplayer.multiplayer_peer != null:
		_rpc_finish_roll.rpc(_round_dice, final_transforms, serial)
	else:
		_rpc_finish_roll(_round_dice, final_transforms, serial)
	_settle_round_from_dice(_round_dice, serial)

func _refund_failed_physical_roll(serial: int) -> void:
	if serial != _round_serial or not _rolling:
		return
	var refunds: Dictionary = {}
	var refund_peers: Dictionary = {}
	for wager in get_round_wagers():
		if str(wager.get("status", "")) != "locked":
			continue
		var wager_id := str(wager.get("wager_id", ""))
		if wager_id.is_empty():
			continue
		refunds[wager_id] = int(wager.get("stake", 0))
		refund_peers[int(wager.get("peer_id", 0))] = true
	if refunds.is_empty():
		push_error("Perya physical roll failed and there were no locked wagers to refund.")
		return
	var settlement := settle_round(refunds)
	if not bool(settlement.get("ok", false)):
		push_error("Perya failed-roll refund could not settle: %s" % str(settlement.get("reason", "")))
		return
	for peer_value: Variant in refund_peers.keys():
		report_player_feedback(int(peer_value), "ROLL VOID  /  PHYSICAL DICE DID NOT SETTLE  /  BET REFUNDED", &"warning")
	report_global_announcement("ROLL VOID  /  ALL BETS REFUNDED", "PERYA COLOR GAME", 2)
	_rolling = false
	_selected_wagers.clear()
	_round_dice.clear()
	_bet_visual_totals.clear()
	_last_result_line = "LAST ROLL VOID / BETS REFUNDED"
	var no_dice: Array[int] = []
	if multiplayer.multiplayer_peer != null:
		_rpc_clear_round_visuals.rpc(no_dice)
	_clear_round_visuals_local(no_dice)
	_publish_keypad_snapshot()
	_update_terminal_status()

func _settle_round_from_dice(dice: Array[int], serial: int) -> void:
	if serial != _round_serial or not _rolling or serial <= _last_settled_serial:
		return
	if _last_result_line.is_empty():
		_show_result(dice)
	var round_wagers := get_round_wagers()
	var payouts: Dictionary = Rules.calculate_round_payouts(round_wagers, dice)
	if payouts.is_empty():
		push_error("Perya refused to settle an empty or invalid locked wager set.")
		return
	var player_totals: Dictionary = {}
	for wager in round_wagers:
		var wager_id := str(wager.get("wager_id", ""))
		if not payouts.has(wager_id):
			continue
		var peer_id := int(wager.get("peer_id", 0))
		var payload: Dictionary = wager.get("payload", {})
		var color_index := int(payload.get("color_index", -1))
		var match_count := Rules.count_matches(dice, color_index)
		var totals: Dictionary = player_totals.get(peer_id, {
			"stake": 0,
			"gross_return": 0,
			"bet_count": 0,
			"winning_colors": {},
		})
		totals["stake"] = int(totals["stake"]) + int(wager.get("stake", 0))
		totals["gross_return"] = int(totals["gross_return"]) + int(payouts[wager_id])
		totals["bet_count"] = int(totals["bet_count"]) + 1
		if match_count > 0:
			var wins: Dictionary = totals["winning_colors"]
			wins[color_index] = maxi(int(wins.get(color_index, 0)), match_count)
			totals["winning_colors"] = wins
		player_totals[peer_id] = totals
	var settlement := settle_round(payouts)
	if not bool(settlement.get("ok", false)):
		push_error("Perya settlement failed for %s: %s" % [current_round_id, str(settlement.get("reason", ""))])
		return
	_last_settled_serial = serial
	for peer_value: Variant in player_totals.keys():
		var settled_peer_id := int(peer_value)
		var player_result: Dictionary = player_totals[settled_peer_id]
		var staked := int(player_result["stake"])
		var returned := int(player_result["gross_return"])
		var net := returned - staked
		var win_parts := PackedStringArray()
		var winning_colors: Dictionary = player_result["winning_colors"]
		for color_value: Variant in winning_colors.keys():
			var color_index := int(color_value)
			win_parts.append("%s x%d" % [Rules.COLOR_NAMES[color_index], int(winning_colors[color_value])])
		win_parts.sort()
		var feedback := ""
		var winning_summary := " + ".join(win_parts) if not win_parts.is_empty() else "NO MATCHING COLORS"
		if net > 0:
			feedback = "YOU WON  /  +%s NET  /  %s  /  %s RETURNED" % [
				_format_money(net), winning_summary, _format_money(returned)
			]
		elif net == 0 and returned > 0:
			feedback = "BREAK EVEN  /  %s RETURNED  /  %s" % [
				_format_money(returned), winning_summary
			]
		elif returned > 0:
			feedback = "YOU LOST  /  -%s NET  /  %s WON  /  %s RETURNED" % [
				_format_money(absi(net)), winning_summary, _format_money(returned)
			]
		else:
			feedback = "NO WIN  /  YOU LOST %s  /  NONE OF YOUR COLORS MATCHED" % _format_money(staked)
		report_player_feedback(
			settled_peer_id,
			feedback,
			&"success" if net > 0 else &"warning"
		)
	var result_names := PackedStringArray()
	for color_index in dice:
		result_names.append(Rules.COLOR_NAMES[color_index])

	var aggregate_stake: int = 0
	var aggregate_return: int = 0
	for player_result_value: Variant in player_totals.values():
		var player_result: Dictionary = player_result_value
		aggregate_stake += int(player_result.get("stake", 0))
		aggregate_return += int(player_result.get("gross_return", 0))
	var aggregate_net: int = aggregate_return - aggregate_stake
	var result_outcome: StringName = &"success" if aggregate_net > 0 else (&"warning" if aggregate_net == 0 else &"failure")
	var result_title: String = "PERYA ROUND WIN" if aggregate_net > 0 else ("BREAK EVEN" if aggregate_net == 0 else "PERYA ROUND LOSS")
	var result_detail: String = "%s  /  NET %s%s" % [
		_last_result_line,
		"+" if aggregate_net > 0 else ("-" if aggregate_net < 0 else ""),
		_format_money(absi(aggregate_net)),
	]
	var result_amount: String = "RETURN  " + _format_money(aggregate_return)
	_show_terminal_round_result(result_title, result_detail, result_amount, result_outcome)
	if multiplayer.multiplayer_peer != null:
		_rpc_terminal_round_result.rpc(result_title, result_detail, result_amount, result_outcome)
	if _last_announced_serial != serial:
		_last_announced_serial = serial
		report_global_announcement("PERYA ROLL  /  %s" % "  •  ".join(result_names), "PERYA COLOR GAME", 1)
	var final_dice := dice.duplicate()
	_rolling = false
	_selected_wagers.clear()
	_round_dice.clear()
	_bet_visual_totals.clear()
	if multiplayer.multiplayer_peer != null:
		_rpc_clear_round_visuals.rpc(final_dice)
	_clear_round_visuals_local(final_dice)
	_publish_keypad_snapshot()
	_update_terminal_status()

func _show_terminal_round_result(title: String, detail: String, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(terminal_display) and terminal_display.has_method("show_game_result"):
		terminal_display.call("show_game_result", title, detail, -1.0, amount_text, outcome)

@rpc("authority", "call_remote", "reliable")
func _rpc_terminal_round_result(title: String, detail: String, amount_text: String, outcome: StringName) -> void:
	_show_terminal_round_result(title, detail, amount_text, outcome)


@rpc("authority", "call_remote", "reliable")
func _rpc_clear_round_visuals(final_dice: Array[int]) -> void:
	_clear_round_visuals_local(final_dice)

func _clear_round_visuals_local(final_dice: Array[int] = []) -> void:
	_rolling = false
	# A day-end can settle before a remote client's roll animation finishes.
	# Preserve the host's final result even when that client's animation is cancelled early.
	if Rules.is_valid_dice(final_dice) and _last_result_line.is_empty():
		_show_result(final_dice)
	if is_instance_valid(visuals):
		if Rules.is_valid_dice(final_dice):
			visuals.preserve_dice_result()
		else:
			visuals.cancel_dice_animation()
	_round_dice.clear()
	_selected_wagers.clear()
	_last_selected_peer_id = 0
	_bet_visual_totals.clear()
	if is_instance_valid(visuals):
		visuals.clear_chip_stacks()
	_update_terminal_status()

func _show_result(dice: Array[int]) -> void:
	if _round_serial == _last_result_serial:
		return
	_last_result_serial = _round_serial
	var totals: Dictionary = {}
	for color_index in dice:
		totals[color_index] = int(totals.get(color_index, 0)) + 1
	if is_instance_valid(visuals):
		visuals.show_round_result(dice)
	var parts: PackedStringArray = []
	for color_index in range(Rules.COLOR_COUNT):
		if totals.has(color_index):
			parts.append("%s x%d" % [Rules.COLOR_NAMES[color_index], int(totals[color_index])])
	var result_summary := "  •  ".join(parts)
	_last_result_line = "LAST ROLL  /  %s" % result_summary
	_update_terminal_status()

func _on_auto_resolution_requested(_table_id: String, _round_id: String, _reason: String) -> void:
	if not _is_authority() or not _rolling:
		return
	# Never substitute a random or preselected result during day-end cleanup.
	# The active host physics coroutine finishes the actual roll, then settles once.

func _on_color_interacted(actor: Node, action: StringName, color_index: int) -> void:
	if action != &"use" or not is_instance_valid(actor):
		return
	var peer_id := _peer_id_for_actor(actor)
	if peer_id > 0:
		place_color_bet(color_index, peer_id)

func _on_roll_interacted(actor: Node, action: StringName) -> void:
	if action != &"use" or not is_instance_valid(actor):
		return
	var peer_id := _peer_id_for_actor(actor)
	if peer_id > 0:
		start_roll(peer_id)

func _on_proximity_entered(body: Node3D) -> void:
	if _is_authority():
		var peer_id := _peer_id_for_actor(body)
		if peer_id > 0:
			enter_proximity(peer_id)

func _on_proximity_exited(body: Node3D) -> void:
	if _is_authority():
		var peer_id := _peer_id_for_actor(body)
		if peer_id > 0 and _is_near_table(peer_id):
			exit_proximity(peer_id)

func _peer_id_for_actor(actor: Node) -> int:
	if not is_instance_valid(actor):
		return 0
	for property_info in actor.get_property_list():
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
	var keypad := get_node_or_null("BettingKeypad")
	if not is_instance_valid(keypad) or not is_instance_valid(terminal_display):
		push_warning("Perya requires the shared BettingKeypad and terminal display.")
		return
	var controller := KeypadControllerScript.new()
	controller.name = "BettingKeypadController"
	controller.set("table", self)
	controller.set("display", terminal_display)
	controller.set("profile", terminal_display.get("profile"))
	controller.set("one_wager_per_player", false)
	controller.set("selection_only", true)
	keypad.add_child(controller)

func _publish_keypad_snapshot() -> void:
	var controller := get_node_or_null("BettingKeypad/BettingKeypadController")
	if is_instance_valid(controller) and controller.has_method("_publish_snapshot"):
		controller.call("_publish_snapshot")

func _prepare_terminal_profile() -> void:
	if not is_instance_valid(terminal_display):
		return
	var profile := terminal_display.get("profile") as BettingTerminalProfile
	if is_instance_valid(profile):
		# Each physical table owns its live copy; changing the result line must not
		# mutate a shared .tres resource used by another Perya instance.
		terminal_display.set("profile", profile.duplicate(true))

func _update_terminal_status() -> void:
	if is_instance_valid(visuals):
		var has_bets := not _bet_visual_totals.is_empty()
		visuals.set_roll_ready(has_bets and not _rolling, _rolling)
		for color_index in range(visuals.color_zones.size()):
			var zone := visuals.color_zones[color_index]
			var interactable := zone.get_parent().get_node_or_null("Interactable") as Interactable
			if is_instance_valid(interactable):
				interactable.enabled = not _rolling
				interactable.prompt_text = "BETS LOCKED" if _rolling else "BET ON %s" % Rules.COLOR_NAMES[color_index]
	if not is_instance_valid(terminal_display):
		return
	var profile := terminal_display.get("profile") as BettingTerminalProfile
	if is_instance_valid(profile):
		if _rolling:
			profile.game_description = "DICE ROLLING / ALL BETS LOCKED. MATCHES PAY 1=2X / 2=3X / 3=4X."
		elif not _last_result_line.is_empty():
			profile.game_description = "%s. MATCHES PAY 1=2X / 2=3X / 3=4X. LOSING BETS ARE NOT REFUNDED." % _last_result_line
		else:
			profile.game_description = "CONFIRM CHIP VALUE / CLICK A COLOR TO BET. START / ROLL LOCKS BETS. MATCHES: 1=2X / 2=3X / 3=4X."
	if terminal_display.has_method("refresh_display"):
		terminal_display.call("refresh_display")

func _format_money(amount: int) -> String:
	var digits := str(maxi(amount, 0))
	var formatted := ""
	for index in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			formatted += ","
		formatted += digits.substr(index, 1)
	return "$" + formatted
