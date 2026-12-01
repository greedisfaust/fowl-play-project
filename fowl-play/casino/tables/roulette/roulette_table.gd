## Host-authoritative European Roulette table.
## The keypad selects a chip value; every physical bet placement reserves its own wallet wager.
extends BaseTable
class_name RouletteTable

const Rules = preload("res://casino/tables/roulette/roulette_rules.gd")
const KeypadControllerScript = preload("res://casino/terminals/components/betting_keypad_controller.gd")
const IdentityScript = preload("res://core/player_identity.gd")

@export_group("Scene References")
@export var proximity_area: Area3D
@export var visuals: RouletteVisualBuilder
@export var terminal_display: Node
@export var spin_interactable: Interactable

@export_group("Physics Resolution")
@export_range(8.0, 40.0, 0.5) var maximum_spin_seconds: float = 24.0
@export_range(0.25, 2.0, 0.05) var required_stable_seconds: float = 0.85
@export_range(0.02, 0.25, 0.01) var settled_linear_speed: float = 0.075
@export_range(0.02, 0.3, 0.01) var settled_angular_speed: float = 0.12
@export_range(0.02, 0.2, 0.01) var snapshot_interval: float = 0.08

var _network: Node
var _selected_wagers: Dictionary = {}
var _spinning: bool = false
var _spin_serial: int = 0
var _last_settled_serial: int = -1
var _elapsed_spin_seconds: float = 0.0
var _stable_spin_seconds: float = 0.0
var _snapshot_elapsed: float = 0.0
var _tracker_refresh_elapsed: float = 0.0
var _last_result_number: int = -1
var _last_announced_serial: int = -1
var _replicated_bet_count: int = 0
var _roulette_watch_prefix: String = ""
var _result_histogram: Array[int] = []
var _visuals_ready: bool = false


func _ready() -> void:
	super._ready()
	set_physics_process(true)
	set_process(true)
	_network = get_node_or_null("/root/Network")
	max_participants = 4
	_result_histogram.resize(Rules.POCKET_COUNT)
	_result_histogram.fill(0)
	if is_instance_valid(_debug_hub):
		var watch_key: String = table_id if not table_id.is_empty() else str(get_instance_id())
		_roulette_watch_prefix = "casino_roulette/%s/" % watch_key
		_debug_hub.call("watch", StringName(_roulette_watch_prefix + "spinning"), func() -> bool: return _spinning)
		_debug_hub.call("watch", StringName(_roulette_watch_prefix + "spin_elapsed_s"), func() -> float: return _elapsed_spin_seconds)
		_debug_hub.call("watch", StringName(_roulette_watch_prefix + "stable_s"), func() -> float: return _stable_spin_seconds)
		_debug_hub.call("watch", StringName(_roulette_watch_prefix + "last_number"), func() -> int: return _last_result_number)
		_debug_hub.call("watch", StringName(_roulette_watch_prefix + "result_histogram"), func() -> Array: return _result_histogram.duplicate())
		_debug_hub.call("command", &"roulette_spin", Callable(self, "_debug_start_spin"), "Start the open Roulette round through the normal proximity and wallet checks.", true, false)
		_debug_hub.call("command", &"roulette_status", Callable(self, "_debug_get_status"), "Report this Roulette table's current round and physical spin state.", true, false)
	if is_instance_valid(visuals):
		_visuals_ready = visuals.bind_scene()
		if not _visuals_ready:
			push_error("Roulette table cannot accept wagers until its authored wheel and betting layout are valid.")
		if _visuals_ready and not _is_authority():
			visuals.ball.collision_layer = 0
			visuals.ball.collision_mask = 0
			(visuals.wheel_rotor as AnimatableBody3D).collision_layer = 0
			(visuals.wheel_rotor as AnimatableBody3D).collision_mask = 0
		if _visuals_ready and not is_instance_valid(spin_interactable):
			spin_interactable = visuals.spin_interactable
		if _visuals_ready:
			for spot: Dictionary in visuals.bet_spots:
				var interactable: Interactable = spot.get("interactable") as Interactable
				if is_instance_valid(interactable):
					var callback: Callable = Callable(self, "_on_bet_interacted").bind(str(spot.get("spot_id", "")))
					if not interactable.interacted.is_connected(callback):
						interactable.interacted.connect(callback)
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
	if is_instance_valid(visuals):
		for spot: Dictionary in visuals.bet_spots:
			var interactable: Interactable = spot.get("interactable") as Interactable
			if not is_instance_valid(interactable):
				continue
			for connection: Dictionary in interactable.interacted.get_connections():
				if connection.callable.get_object() == self:
					interactable.interacted.disconnect(connection.callable)
	if round_cancelled.is_connected(_on_round_cancelled):
		round_cancelled.disconnect(_on_round_cancelled)
	if round_auto_resolution_requested.is_connected(_on_auto_resolution_requested):
		round_auto_resolution_requested.disconnect(_on_auto_resolution_requested)
	if is_instance_valid(_debug_hub) and not _roulette_watch_prefix.is_empty():
		_debug_hub.call("unwatch", StringName(_roulette_watch_prefix + "spinning"))
		_debug_hub.call("unwatch", StringName(_roulette_watch_prefix + "spin_elapsed_s"))
		_debug_hub.call("unwatch", StringName(_roulette_watch_prefix + "stable_s"))
		_debug_hub.call("unwatch", StringName(_roulette_watch_prefix + "last_number"))
		_debug_hub.call("unwatch", StringName(_roulette_watch_prefix + "result_histogram"))
		_debug_hub.call("unregister_command", &"roulette_spin")
		_debug_hub.call("unregister_command", &"roulette_status")
	super._exit_tree()


func _process(delta: float) -> void:
	if not _spinning:
		return
	# Clients follow the host's interpolated ball snapshots and keep their own
	# terminal tracker clock; only the host advances the physical simulation.
	if not _is_authority():
		_elapsed_spin_seconds += delta
	_tracker_refresh_elapsed += delta
	if _tracker_refresh_elapsed >= 0.16:
		_tracker_refresh_elapsed = 0.0
		_update_live_spin_tracker()


func _physics_process(delta: float) -> void:
	if not _spinning or not _is_authority() or not is_instance_valid(visuals):
		return
	_elapsed_spin_seconds += delta
	_snapshot_elapsed += delta
	visuals.advance_rotor(delta)
	visuals.advance_ball(delta)
	if _snapshot_elapsed >= snapshot_interval:
		_snapshot_elapsed = 0.0
		if _is_network_session_active():
			_rpc_sync_spin_snapshot.rpc(_spin_serial, visuals.get_ball_transform(), visuals.get_rotor_angle())
	if visuals.is_ball_settled(settled_linear_speed, settled_angular_speed):
		_stable_spin_seconds += delta
	else:
		_stable_spin_seconds = 0.0
	if _elapsed_spin_seconds >= 3.5 and _stable_spin_seconds >= required_stable_seconds:
		var landed_number: int = visuals.get_landed_number()
		if Rules.is_valid_number(landed_number):
			_finish_spin(_spin_serial, landed_number)
			return
	if _elapsed_spin_seconds >= maximum_spin_seconds:
		_void_failed_spin(_spin_serial)


## Selection-only keypad flow: confirming an amount does not reserve funds.
func set_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not _is_authority():
		if not _is_network_session_active():
			return _failure("Only the host can select a Roulette chip value.")
		_rpc_request_selected_wager.rpc_id(1, amount)
		return _success({"pending": true, "selected_wager": amount})
	return _handle_selected_wager(peer_id, amount)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_selected_wager(amount: int) -> void:
	if not _is_authority() or not _validate_remote_sender():
		return
	_handle_selected_wager(multiplayer.get_remote_sender_id(), amount)


func _handle_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not _visuals_ready:
		return _reject(peer_id, "The Roulette betting layout is not ready.")
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to Roulette before selecting a chip value.")
	if _spinning or (state != TableState.IDLE and state != TableState.OPEN):
		return _reject(peer_id, "The wheel is spinning. Wait for the result before changing chip value.")
	if not is_instance_valid(_wallet) or not _wallet.has_method("get_snapshot"):
		return _reject(peer_id, "The shared casino wallet is unavailable.")
	var limits: Dictionary = get_wager_limits()
	var minimum: int = int(limits.get("minimum", 0))
	var maximum: int = int(limits.get("maximum", 0))
	var wallet_snapshot: Dictionary = _wallet.call("get_snapshot") if is_instance_valid(_wallet) else {}
	var available: int = maxi(int(wallet_snapshot.get("available_balance", 0)), 0)
	if minimum <= 0 or maximum <= 0 or amount < minimum or amount > maximum or amount > available:
		return _reject(peer_id, "Choose a chip value within the current wallet and daily limits.")
	_selected_wagers[peer_id] = amount
	if _is_network_session_active():
		_rpc_sync_selected_wager.rpc(peer_id, amount)
	_update_terminal_status()
	return _success({"peer_id": peer_id, "selected_wager": amount})


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_selected_wager(peer_id: int, amount: int) -> void:
	_selected_wagers[peer_id] = amount
	_update_terminal_status()


func get_selected_wager(peer_id: int = 0) -> int:
	return int(_selected_wagers.get(peer_id, 0))


## Roulette keeps the common daily snapshot limits; each placement is separately wallet-validated.
func place_bet(spot_id: String, peer_id: int) -> Dictionary:
	if _is_authority():
		return _handle_place_bet(peer_id, spot_id)
	if not _is_network_session_active():
		return _failure("No multiplayer session is active.")
	_rpc_request_place_bet.rpc_id(1, spot_id)
	return _success({"pending": true})


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_place_bet(spot_id: String) -> void:
	if not _is_authority() or not _validate_remote_sender():
		return
	_handle_place_bet(multiplayer.get_remote_sender_id(), spot_id)


func _handle_place_bet(peer_id: int, spot_id: String) -> Dictionary:
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to the Roulette table to place a bet.")
	if not _visuals_ready:
		return _reject(peer_id, "The Roulette betting layout is not ready.")
	if _spinning or (state != TableState.IDLE and state != TableState.OPEN):
		return _reject(peer_id, "Bets are locked until the wheel finishes.")
	var spot: Dictionary = _find_bet_spot(spot_id)
	if spot.is_empty():
		return _reject(peer_id, "That Roulette betting position is unavailable.")
	var bet_type: StringName = StringName(str(spot.get("bet_type", "")))
	var selection: Variant = spot.get("selection", null)
	if not Rules.is_valid_bet(bet_type, selection):
		return _reject(peer_id, "That Roulette bet is not valid.")
	var stake: int = get_selected_wager(peer_id)
	if stake <= 0:
		return _reject(peer_id, "Enter a chip value on the keypad and press CONFIRM first.")
	if stake > Rules.maximum_safe_stake(bet_type):
		return _reject(peer_id, "That chip value is too large for this bet type's maximum possible payout.")
	if not is_instance_valid(_wallet) or not _wallet.has_method("get_snapshot"):
		return _reject(peer_id, "The shared casino wallet is unavailable.")
	var wallet_snapshot: Dictionary = _wallet.call("get_snapshot")
	var available: int = maxi(int(wallet_snapshot.get("available_balance", 0)), 0)
	var limits: Dictionary = get_wager_limits()
	if stake > available or stake > int(limits.get("maximum", 0)):
		return _reject(peer_id, "That chip value is above the remaining available wager limit.")
	if state == TableState.IDLE:
		if is_instance_valid(terminal_display) and terminal_display.has_method("clear_presentation_override"):
			terminal_display.call("clear_presentation_override")
		var opened: Dictionary = open_round(peer_id)
		if not bool(opened.get("ok", false)):
			return _reject(peer_id, str(opened.get("reason", "Could not open Roulette betting.")))
		_last_result_number = -1
		if is_instance_valid(visuals):
			visuals.clear_result()
		if _is_network_session_active():
			_rpc_clear_round_visuals.rpc(false)
	var joined: Dictionary = join_table(peer_id)
	if not bool(joined.get("ok", false)):
		return _reject(peer_id, str(joined.get("reason", "Could not join the Roulette round.")))
	var payload: Dictionary = {
		"bet_type": String(bet_type),
		"selection": selection,
		"spot_id": spot_id,
		"source": "roulette_betting_layout",
	}
	var reserved: Dictionary = place_wager(peer_id, stake, payload)
	if not bool(reserved.get("ok", false)):
		return _reject(peer_id, str(reserved.get("reason", "The shared wallet rejected this bet.")))
	var record: Dictionary = _build_bet_presentation(peer_id, spot_id, bet_type, selection, stake, str(reserved.get("wager_id", "")))
	if is_instance_valid(visuals):
		visuals.add_chip_record(record)
	_replicated_bet_count += 1
	if _is_network_session_active():
		_rpc_sync_bet.rpc(record)
	_log_roulette("Peer %d placed %s wager %s for %d." % [peer_id, String(bet_type), str(reserved.get("wager_id", "")), stake])
	report_player_feedback(peer_id, "ROULETTE BET  /  %s  /  %s" % [spot_id.replace("_", " ").to_upper(), _format_money(stake)], &"success")
	_update_terminal_status()
	return _success({"wager_id": str(reserved.get("wager_id", "")), "spot_id": spot_id, "stake": stake})


func _build_bet_presentation(peer_id: int, spot_id: String, bet_type: StringName, selection: Variant, stake: int, wager_id: String) -> Dictionary:
	var identity: PlayerIdentity = null
	if is_instance_valid(_network) and _network.has_method("get_player_identity"):
		identity = _network.call("get_player_identity", peer_id) as PlayerIdentity
	var color_index: int = identity.color_index if identity != null else posmod(peer_id - 1, IdentityScript.palette_size())
	var peer_slot: int = 0
	var participants: Array[Dictionary] = get_participants()
	for participant_index: int in range(participants.size()):
		if int(participants[participant_index].get("peer_id", 0)) == peer_id:
			peer_slot = participant_index
			break
	return {
		"wager_id": wager_id,
		"peer_id": peer_id,
		"nickname": identity.nickname if identity != null else "PLAYER %d" % peer_id,
		"player_color_index": color_index,
		"peer_slot": peer_slot,
		"player_color": IdentityScript.color_for_index(color_index),
		"spot_id": spot_id,
		"bet_type": String(bet_type),
		"selection": selection,
		"stake": stake,
	}


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_bet(record: Dictionary) -> void:
	_replicated_bet_count += 1
	if is_instance_valid(visuals):
		visuals.add_chip_record(record)
	# Bet replication also drives the local Spin control and terminal state.
	_update_terminal_status()


func start_spin(peer_id: int) -> Dictionary:
	if _is_authority():
		return _handle_start_spin(peer_id)
	if not _is_network_session_active():
		return _failure("No multiplayer session is active.")
	_rpc_request_start_spin.rpc_id(1)
	return _success({"pending": true})


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_start_spin() -> void:
	if not _is_authority() or not _validate_remote_sender():
		return
	_handle_start_spin(multiplayer.get_remote_sender_id())


func _handle_start_spin(peer_id: int) -> Dictionary:
	if not _visuals_ready or not is_instance_valid(visuals) or not is_instance_valid(visuals.ball):
		return _reject(peer_id, "The Roulette wheel physics assembly is not ready.")
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to Roulette to start the spin.")
	if state != TableState.OPEN or _spinning:
		return _reject(peer_id, "Place at least one bet before starting the wheel.")
	var start_result: Dictionary = super.start_round(peer_id)
	if not bool(start_result.get("ok", false)):
		return _reject(peer_id, str(start_result.get("reason", "The Roulette round could not start.")))
	_selected_wagers.clear()
	_spin_serial += 1
	_elapsed_spin_seconds = 0.0
	_stable_spin_seconds = 0.0
	_snapshot_elapsed = 0.0
	_spinning = true
	_log_roulette("Spin %d started; %d wagers locked." % [_spin_serial, int(start_result.get("locked_count", 0))])
	if is_instance_valid(visuals):
		visuals.begin_authoritative_spin(-1.0 if _spin_serial % 2 == 0 else 1.0)
		if not visuals.is_spin_active():
			_void_failed_spin(_spin_serial, "PHYSICS START FAILED")
			return _reject(peer_id, "The roulette ball could not start moving. All wagers have been refunded.")
	if _is_network_session_active():
		_rpc_begin_spin.rpc(_spin_serial)
	_update_terminal_status()
	report_global_announcement("ROULETTE  /  NO MORE BETS", "EUROPEAN ROULETTE", 1)
	return _success({"spinning": true, "serial": _spin_serial, "locked_count": int(start_result.get("locked_count", 0))})


@rpc("authority", "call_remote", "reliable")
func _rpc_begin_spin(serial: int) -> void:
	if serial <= _spin_serial:
		return
	_spin_serial = serial
	_spinning = true
	_selected_wagers.clear()
	_elapsed_spin_seconds = 0.0
	_stable_spin_seconds = 0.0
	if is_instance_valid(visuals):
		visuals.begin_remote_spin()
	_update_terminal_status()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_spin_snapshot(serial: int, ball_transform: Transform3D, rotor_angle: float) -> void:
	if serial != _spin_serial or not _spinning or not is_instance_valid(visuals):
		return
	visuals.apply_remote_snapshot(ball_transform, rotor_angle)


func _finish_spin(serial: int, winning_number: int) -> void:
	if serial != _spin_serial or not _spinning or serial <= _last_settled_serial:
		return
	var wagers: Array[Dictionary] = get_round_wagers()
	var payouts: Dictionary = Rules.calculate_round_payouts(wagers, winning_number)
	if payouts.is_empty():
		push_error("Roulette refused to settle an empty or invalid locked wager set.")
		_void_failed_spin(serial)
		return
	var player_totals: Dictionary = {}
	var total_stake: int = 0
	var total_return: int = 0
	for wager: Dictionary in wagers:
		var wager_id: String = str(wager.get("wager_id", ""))
		if not payouts.has(wager_id):
			continue
		var peer_id: int = int(wager.get("peer_id", 0))
		var stake: int = int(wager.get("stake", 0))
		var gross_return: int = int(payouts[wager_id])
		if gross_return > Rules.MAX_INT64 - total_return:
			_void_failed_spin(serial, "WALLET PAYOUT LIMIT")
			return
		total_return += gross_return
		var totals: Dictionary = player_totals.get(peer_id, {"stake": 0, "gross_return": 0, "bet_count": 0})
		totals["stake"] = int(totals["stake"]) + stake
		totals["gross_return"] = int(totals["gross_return"]) + gross_return
		totals["bet_count"] = int(totals["bet_count"]) + 1
		player_totals[peer_id] = totals
		total_stake += stake
	var wallet_snapshot: Dictionary = _wallet.call("get_snapshot")
	var available_before_return: int = maxi(int(wallet_snapshot.get("available_balance", 0)), 0)
	if total_return > Rules.MAX_INT64 - available_before_return:
		_void_failed_spin(serial, "WALLET BALANCE LIMIT")
		return
	var settlement: Dictionary = settle_round(payouts)
	if not bool(settlement.get("ok", false)):
		# Wallet settlement validates the complete payout map before mutating
		# anything. If a payout map is rejected, immediately settle the same
		# locked wagers as a full refund instead of leaving the wheel in motion.
		push_error("Roulette payout settlement failed; voiding and refunding the round: %s" % str(settlement.get("reason", "")))
		_void_failed_spin(serial, "SETTLEMENT FAILED — ALL BETS REFUNDED")
		return
	_last_settled_serial = serial
	_last_result_number = winning_number
	_result_histogram[winning_number] += 1
	_spinning = false
	_log_roulette("Spin %d landed on %02d (%s)." % [serial, winning_number, String(Rules.pocket_color(winning_number))])
	_replicated_bet_count = 0
	if is_instance_valid(visuals):
		visuals.freeze_ball()
		visuals.show_result(winning_number)
	var pocket_color: String = String(Rules.pocket_color(winning_number)).to_upper()
	for peer_value: Variant in player_totals.keys():
		var peer_id: int = int(peer_value)
		var totals: Dictionary = player_totals[peer_id]
		var net: int = int(totals["gross_return"]) - int(totals["stake"])
		var message: String
		if net > 0:
			message = "ROULETTE WIN  /  %02d %s  /  +%s NET  /  %s RETURNED" % [winning_number, pocket_color, _format_money(net), _format_money(int(totals["gross_return"]))]
		elif net == 0:
			message = "ROULETTE BREAK EVEN  /  %02d %s  /  %s RETURNED" % [winning_number, pocket_color, _format_money(int(totals["gross_return"]))]
		else:
			message = "ROULETTE LOSS  /  %02d %s  /  -%s NET" % [winning_number, pocket_color, _format_money(absi(net))]
		report_player_feedback(peer_id, message, &"success" if net > 0 else (&"warning" if net == 0 else &"error"))
	var net_total: int = total_return - total_stake
	var outcome: StringName = &"success" if net_total > 0 else (&"warning" if net_total == 0 else &"failure")
	var title: String = "ZERO!" if winning_number == 0 else ("ROUND WIN" if net_total > 0 else ("BREAK EVEN" if net_total == 0 else "ROUND LOSS"))
	var detail: String = "LANDED ON %02d %s  /  %d BETS" % [winning_number, pocket_color, payouts.size()]
	var amount_text: String = "RETURN  " + _format_money(total_return)
	_show_round_result(winning_number, title, detail, amount_text, outcome)
	if _is_network_session_active():
		_rpc_show_round_result.rpc(winning_number, visuals.get_ball_transform(), visuals.get_rotor_angle(), title, detail, amount_text, outcome)
	if serial > _last_announced_serial:
		_last_announced_serial = serial
		report_global_announcement("EUROPEAN ROULETTE  /  %02d %s" % [winning_number, pocket_color], "ROULETTE RESULT", 2 if winning_number == 0 else 1)
	if is_instance_valid(visuals):
		visuals.clear_chips()
	_replicated_bet_count = 0
	_update_terminal_status()


func _void_failed_spin(serial: int, void_reason: String = "PHYSICAL BALL DID NOT SETTLE") -> void:
	if serial != _spin_serial or not _spinning or serial <= _last_settled_serial:
		return
	var wagers: Array[Dictionary] = get_round_wagers()
	var refunds: Dictionary = {}
	var peers: Dictionary = {}
	for wager: Dictionary in wagers:
		if str(wager.get("status", "")) != "locked":
			continue
		var wager_id: String = str(wager.get("wager_id", ""))
		if wager_id.is_empty():
			continue
		refunds[wager_id] = int(wager.get("stake", 0))
		peers[int(wager.get("peer_id", 0))] = true
	if refunds.is_empty():
		push_error("Roulette physical spin failed without any locked wagers to refund.")
		# Do not leave the presentation claiming that the ball is still moving.
		_spinning = false
		_show_terminal_result("ROUND ERROR", "NO LOCKED WAGERS FOUND", "NO PAYOUT", &"failure")
		_update_terminal_status()
		return
	var settlement: Dictionary = settle_round(refunds)
	if not bool(settlement.get("ok", false)):
		push_error("Roulette failed-spin refund could not settle: %s" % str(settlement.get("reason", "")))
		# Surface the actual ledger failure. Keep the round locked for inspection,
		# but never leave the stale BALL IN MOTION override on the screen.
		_spinning = false
		_show_terminal_result("SETTLEMENT ERROR", "WAGERS REMAIN LOCKED — HOST CHECK REQUIRED", void_reason, &"failure")
		_update_terminal_status()
		return
	_last_settled_serial = serial
	_last_result_number = -1
	_spinning = false
	_log_roulette("Spin %d voided after %.2f seconds (%s); all locked wagers refunded." % [serial, _elapsed_spin_seconds, void_reason])
	_replicated_bet_count = 0
	if is_instance_valid(visuals):
		visuals.freeze_ball()
		visuals.clear_chips()
	_show_terminal_result("SPIN VOID", "NO WINNING NUMBER — ALL BETS REFUNDED", void_reason, &"warning")
	for peer_value: Variant in peers.keys():
		report_player_feedback(int(peer_value), "ROULETTE SPIN VOID  /  %s  /  BET REFUNDED" % void_reason, &"warning")
	report_global_announcement("ROULETTE SPIN VOID  /  ALL BETS REFUNDED", "EUROPEAN ROULETTE", 2)
	if _is_network_session_active() and is_instance_valid(visuals):
		_rpc_show_void_result.rpc(visuals.get_ball_transform(), visuals.get_rotor_angle())
	_update_terminal_status()


@rpc("authority", "call_remote", "reliable")
func _rpc_show_round_result(number: int, ball_transform: Transform3D, rotor_angle: float, title: String, detail: String, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(visuals):
		visuals.apply_remote_snapshot(ball_transform, rotor_angle, true)
		visuals.freeze_ball()
		visuals.show_result(number)
	_show_terminal_result(title, detail, amount_text, outcome)
	_spinning = false
	if is_instance_valid(visuals):
		visuals.clear_chips()
	_replicated_bet_count = 0
	_update_terminal_status()


@rpc("authority", "call_remote", "reliable")
func _rpc_show_void_result(ball_transform: Transform3D, rotor_angle: float) -> void:
	if is_instance_valid(visuals):
		visuals.apply_remote_snapshot(ball_transform, rotor_angle, true)
		visuals.freeze_ball()
		visuals.clear_chips()
	if is_instance_valid(visuals):
		visuals.clear_result()
	_show_terminal_result("SPIN VOID", "NO WINNING NUMBER — ALL BETS REFUNDED", "ALL WAGERS RETURNED", &"warning")
	_replicated_bet_count = 0
	_spinning = false
	_update_terminal_status()


func _show_round_result(_number: int, title: String, detail: String, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(terminal_display) and terminal_display.has_method("show_game_result"):
		terminal_display.call("show_game_result", title, detail, -1.0, amount_text, outcome)


func _show_terminal_result(title: String, detail: String, amount_text: String, outcome: StringName) -> void:
	if is_instance_valid(terminal_display) and terminal_display.has_method("show_game_result"):
		terminal_display.call("show_game_result", title, detail, -1.0, amount_text, outcome)


func _on_round_cancelled(_table_id: String, _round_id: String, _refund_total: int) -> void:
	_selected_wagers.clear()
	if _is_network_session_active():
		_rpc_clear_round_visuals.rpc(true)
	_replicated_bet_count = 0
	if is_instance_valid(visuals):
		visuals.clear_chips()
		visuals.clear_result()
	_update_terminal_status()


@rpc("authority", "call_remote", "reliable")
func _rpc_clear_round_visuals(clear_selection: bool) -> void:
	if clear_selection:
		_selected_wagers.clear()
	_replicated_bet_count = 0
	if is_instance_valid(visuals):
		visuals.clear_chips()
		visuals.clear_result()
	_update_terminal_status()


func exit_proximity(peer_id: int) -> Dictionary:
	var result: Dictionary = super.exit_proximity(peer_id)
	if bool(result.get("ok", false)):
		if state == TableState.IDLE or state == TableState.OPEN:
			_selected_wagers.erase(peer_id)
			if _is_network_session_active():
				_rpc_remove_selected_wager.rpc(peer_id)
			if state == TableState.OPEN:
				_rebuild_chip_snapshot()
		_update_terminal_status()
	return result


@rpc("authority", "call_remote", "reliable")
func _rpc_remove_selected_wager(peer_id: int) -> void:
	_selected_wagers.erase(peer_id)
	_update_terminal_status()


func _rebuild_chip_snapshot() -> void:
	var records: Array[Dictionary] = []
	for wager: Dictionary in get_round_wagers():
		if str(wager.get("status", "")) != "reserved":
			continue
		var payload: Dictionary = wager.get("payload", {})
		var peer_id: int = int(wager.get("peer_id", 0))
		var spot_id: String = str(payload.get("spot_id", ""))
		var bet_type: StringName = StringName(str(payload.get("bet_type", "")))
		var selection: Variant = payload.get("selection", null)
		records.append(_build_bet_presentation(peer_id, spot_id, bet_type, selection, int(wager.get("stake", 0)), str(wager.get("wager_id", ""))))
	_replicated_bet_count = records.size()
	if is_instance_valid(visuals):
		visuals.set_chip_snapshot(records)
	if _is_network_session_active():
		_rpc_sync_chip_snapshot.rpc(records)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_chip_snapshot(records: Array[Dictionary]) -> void:
	_replicated_bet_count = records.size()
	if is_instance_valid(visuals):
		visuals.set_chip_snapshot(records)
	# A proximity refund can replace the full chip snapshot without a new bet RPC.
	_update_terminal_status()


func _on_bet_interacted(actor: Node, action: StringName, spot_id: String) -> void:
	if action != &"use" or not is_instance_valid(actor):
		return
	var peer_id: int = _peer_id_for_actor(actor)
	if peer_id > 0:
		place_bet(spot_id, peer_id)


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


func _find_bet_spot(spot_id: String) -> Dictionary:
	if not is_instance_valid(visuals):
		return {}
	for spot: Dictionary in visuals.bet_spots:
		if str(spot.get("spot_id", "")) == spot_id:
			return spot
	return {}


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


func _is_network_session_active() -> bool:
	return is_instance_valid(_network) and _network.get("peer") != null


func _validate_remote_sender() -> bool:
	return _is_network_session_active() and _network.has_method("validate_rpc") and bool(_network.call("validate_rpc"))


func _reject(peer_id: int, message: String) -> Dictionary:
	_log_roulette("Rejected peer %d: %s" % [peer_id, message])
	if peer_id > 0:
		report_player_feedback(peer_id, message, &"error")
	return _failure(message)


func _setup_betting_keypad() -> void:
	var keypad: Node = get_node_or_null("BettingKeypad")
	if not is_instance_valid(keypad) or not is_instance_valid(terminal_display):
		push_warning("Roulette requires the shared BettingKeypad and terminal display.")
		return
	var controller := KeypadControllerScript.new()
	controller.name = "BettingKeypadController"
	controller.set("table", self)
	controller.set("display", terminal_display)
	controller.set("profile", terminal_display.get("profile"))
	controller.set("one_wager_per_player", false)
	controller.set("selection_only", true)
	keypad.add_child(controller)


func _prepare_terminal_profile() -> void:
	if not is_instance_valid(terminal_display):
		return
	var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
	if is_instance_valid(profile):
		terminal_display.set("profile", profile.duplicate(true))


func _update_live_spin_tracker() -> void:
	if not _spinning or not is_instance_valid(terminal_display):
		return
	if not terminal_display.has_method("set_presentation_override") or not is_instance_valid(visuals):
		return
	var tracking_number: int = visuals.get_ball_tracking_number()
	var tracking_text: String = "OUTER TRACK" if tracking_number < 0 else "PASSING  %02d  /  %s" % [
		tracking_number,
		String(Rules.pocket_color(tracking_number)).to_upper(),
	]
	var elapsed_text: String = "%.1f S" % _elapsed_spin_seconds
	var motion_text: String = "LIVE PHYSICS" if _is_authority() else "HOST SYNC"
	var speed_text: String = ""
	if _is_authority() and is_instance_valid(visuals.ball):
		speed_text = "BALL  %.1f M/S    WHEEL  %.1f RAD/S" % [
			visuals.ball.linear_velocity.length(),
			absf(visuals.rotor_angular_speed),
		]
	var markup: String = "[center][color=#c89a53][font_size=38][b]EUROPEAN ROULETTE[/b][/font_size][/color]\n"
	markup += "[color=#f5e9d2][font_size=112][b]BALL IN MOTION[/b][/font_size][/color]\n"
	markup += "[color=#e7c77e][font_size=86][b]%s[/b][/font_size][/color]\n" % tracking_text
	markup += "[color=#aeb5b4][font_size=34]%s    /    %s[/font_size][/color]\n" % [motion_text, elapsed_text]
	if not speed_text.is_empty():
		markup += "[color=#aeb5b4][font_size=30]%s[/font_size][/color]\n" % speed_text
	markup += "[color=#c89a53][font_size=28]ALL BETS LOCKED  /  WAIT FOR THE RESULT[/font_size][/color][/center]"
	terminal_display.call("set_presentation_override", markup, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)


func _update_terminal_status() -> void:
	var wager_count: int = _replicated_bet_count
	if _is_authority() and state == TableState.OPEN:
		wager_count = 0
		for wager: Dictionary in get_round_wagers():
			if str(wager.get("status", "")) == "reserved":
				wager_count += 1
	if is_instance_valid(visuals):
		visuals.set_spin_ready(_visuals_ready and wager_count > 0 and not _spinning, _spinning)
		for spot: Dictionary in visuals.bet_spots:
			var interactable: Interactable = spot.get("interactable") as Interactable
			if is_instance_valid(interactable):
				interactable.enabled = _visuals_ready and not _spinning
	if is_instance_valid(terminal_display):
		var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
		if is_instance_valid(profile):
			if _spinning:
				profile.game_description = "BALL IN MOTION / ALL BETS LOCKED. WAIT FOR THE BALL TO DROP INTO A NUMBERED POCKET."
			elif wager_count > 0:
				profile.game_description = "%d BETS PLACED / ANY PLAYER CAN SPIN. EUROPEAN 0–36. ZERO IS GREEN." % wager_count
			else:
				profile.game_description = "SET CHIP VALUE, CONFIRM, THEN PLACE CHIPS ON THE BETTING LAYOUT. ANY PLAYER CAN SPIN."
		if terminal_display.has_method("refresh_display"):
			terminal_display.call("refresh_display")


func _on_auto_resolution_requested(_table_id: String, _round_id: String, reason: String) -> void:
	# CasinoDayManager performs cleanup synchronously before its final wallet
	# snapshot. A still-running physics spin therefore becomes a void round:
	# refund every locked stake rather than leaving reserved funds unresolved.
	if _spinning:
		_log_roulette("Day-end cleanup voiding active spin: %s." % reason)
		_void_failed_spin(_spin_serial, "DAY ENDED BEFORE RESULT")


func _debug_start_spin(_args: Array[Variant]) -> Variant:
	return start_spin(multiplayer.get_unique_id())


func _debug_get_status(_args: Array[Variant]) -> Variant:
	return {
		"table_id": table_id,
		"state": int(state),
		"round_id": current_round_id,
		"spinning": _spinning,
		"wagers": get_round_wagers().size(),
		"elapsed_seconds": _elapsed_spin_seconds,
		"stable_seconds": _stable_spin_seconds,
		"last_number": _last_result_number,
		"result_histogram": _result_histogram.duplicate(),
	}


func _log_roulette(message: String) -> void:
	if is_instance_valid(_debug_hub):
		_debug_hub.call("log", &"casino_roulette", "[%s] %s" % [table_id, message])


func _format_money(amount: int) -> String:
	var digits: String = str(maxi(amount, 0))
	var formatted: String = ""
	for index: int in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			formatted += ","
		formatted += digits.substr(index, 1)
	return "$" + formatted
