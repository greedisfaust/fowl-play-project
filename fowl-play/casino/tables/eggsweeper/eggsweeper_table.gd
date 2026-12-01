## Shared Eggsweeper board: one player owns the wager; nearby players may reveal and cash out.
extends BaseTable
class_name EggsweeperTable

const Rules = preload("res://casino/tables/eggsweeper/eggsweeper_rules.gd")
const Identity = preload("res://core/player_identity.gd")

@export var proximity_area: Area3D
@export var visuals: EggsweeperVisualBuilder
@export var terminal_display: Node

var _rng := RandomNumberGenerator.new()
var _board: Array[bool] = []
var _revealed: Dictionary = {}
var _drafts: Dictionary = {}
var _last_selected_peer_id: int = 0
var _owner_peer_id: int = 0
var _owner_name: String = ""
var _stake: int = 0
var _wager_id: String = ""
var _golden_found: int = 0
var _multiplier: float = 0.0
var _round_over: bool = false
var _network: Node
var _terminal_original_title: String = ""
var _terminal_original_accent_color: Color = Color.WHITE
var _terminal_original_invalid_color: Color = Color.WHITE
var _terminal_flash_tween: Tween

func _ready() -> void:
	super._ready()
	_rng.randomize()
	_network = get_node_or_null("/root/Network")
	if is_instance_valid(_network) and _network.has_signal("roster_changed"):
		_network.roster_changed.connect(_on_network_roster_changed)
	participant_left_after_start.connect(_on_participant_left_after_start)
	if is_instance_valid(terminal_display):
		var terminal_profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
		if terminal_profile != null:
			terminal_profile = terminal_profile.duplicate(true) as BettingTerminalProfile
			terminal_display.call("set_profile", terminal_profile)
			_terminal_original_title = terminal_profile.game_title
			_terminal_original_accent_color = terminal_profile.accent_color
			_terminal_original_invalid_color = terminal_profile.invalid_color
	if is_instance_valid(proximity_area):
		proximity_area.body_entered.connect(_on_proximity_entered)
		proximity_area.body_exited.connect(_on_proximity_exited)
	if is_instance_valid(visuals):
		visuals.tile_interacted.connect(_on_tile_interacted)
		visuals.control_interacted.connect(_on_control_interacted)
		_bind_tile_interaction_guards()
	round_auto_resolution_requested.connect(_on_auto_resolution_requested)
	_setup_betting_keypad()
	_update_readout("READY  /  SELECT A WAGER", 0.0, "NO ROUND OWNER")

func _exit_tree() -> void:
	if is_instance_valid(proximity_area):
		if proximity_area.body_entered.is_connected(_on_proximity_entered):
			proximity_area.body_entered.disconnect(_on_proximity_entered)
		if proximity_area.body_exited.is_connected(_on_proximity_exited):
			proximity_area.body_exited.disconnect(_on_proximity_exited)
	if is_instance_valid(visuals):
		if visuals.tile_interacted.is_connected(_on_tile_interacted):
			visuals.tile_interacted.disconnect(_on_tile_interacted)
		if visuals.control_interacted.is_connected(_on_control_interacted):
			visuals.control_interacted.disconnect(_on_control_interacted)
	if round_auto_resolution_requested.is_connected(_on_auto_resolution_requested):
		round_auto_resolution_requested.disconnect(_on_auto_resolution_requested)
	if participant_left_after_start.is_connected(_on_participant_left_after_start):
		participant_left_after_start.disconnect(_on_participant_left_after_start)
	if is_instance_valid(_network) and _network.has_signal("roster_changed") and _network.roster_changed.is_connected(_on_network_roster_changed):
		_network.roster_changed.disconnect(_on_network_roster_changed)
	super._exit_tree()

func get_wager_limits() -> Dictionary:
	# Keep Eggsweeper on the shared day-snapshot and terminal-profile limits.
	# The selected wager is only a draft until START reserves it.
	return super.get_wager_limits()

func get_round_snapshot() -> Dictionary:
	return {
		"state": _state_name(),
		"owner_peer_id": _owner_peer_id,
		"owner_name": _owner_name,
		"stake": _stake,
		"golden_eggs_found": _golden_found,
		"revealed_count": _revealed.size(),
		"multiplier": _multiplier,
		"cashout": Rules.calculate_gross_return(_stake, _golden_found),
		"round_over": _round_over,
	}

func _setup_betting_keypad() -> void:
	var keypad: Node = get_node_or_null("BettingKeypad")
	if not is_instance_valid(keypad) or not is_instance_valid(terminal_display):
		push_warning("Eggsweeper requires the shared BettingKeypad and BettingTerminalDisplay.")
		return
	if keypad.get_node_or_null("BettingKeypadController") != null:
		return
	var controller: Node = preload("res://casino/terminals/components/betting_keypad_controller.gd").new()
	controller.name = "BettingKeypadController"
	controller.set("table", self)
	controller.set("display", terminal_display)
	controller.set("profile", terminal_display.get("profile"))
	controller.set("one_wager_per_player", true)
	controller.set("selection_only", true)
	keypad.add_child(controller)
	controller.call_deferred("_connect_key_buttons")
	controller.call_deferred("_apply_pending_amount")
	terminal_display.call_deferred("refresh_display")

## The shared keypad confirms a draft only; the actual stake is reserved when
## the player confirms the round using the table's dedicated action.
func set_selected_wager(peer_id: int, amount: int) -> Dictionary:
	if not _is_authority():
		if multiplayer.multiplayer_peer == null:
			return _failure("Only the host can select an Eggsweeper wager.")
		_rpc_request_selected_wager.rpc_id(1, amount)
		return _success({"pending": true})
	return _handle_selected_wager(peer_id, amount)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_selected_wager(amount: int) -> void:
	if _is_authority() and _validate_remote_action_sender():
		_handle_selected_wager(multiplayer.get_remote_sender_id(), amount)

func _handle_selected_wager(peer_id: int, amount: int) -> Dictionary:
	_refresh_peer_proximity(peer_id)
	if not _is_near_table(peer_id) or state != TableState.IDLE:
		return _reject(peer_id, "Move closer to an idle Eggsweeper table.")
	if not _drafts.is_empty() and not _drafts.has(peer_id):
		return _reject(peer_id, "Eggsweeper is a solo table. Another player already selected this wager.")
	var limits: Dictionary = get_wager_limits()
	if amount < int(limits.get("minimum", 0)) or amount > int(limits.get("maximum", 0)):
		return _reject(peer_id, "Choose a wager within your available wallet balance.")
	_drafts.clear()
	_drafts[peer_id] = amount
	_last_selected_peer_id = peer_id
	_update_terminal_status()
	if multiplayer.multiplayer_peer != null:
		_rpc_sync_selected_wager.rpc(peer_id, amount)
	return _success({"selected_wager": amount})

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_selected_wager(peer_id: int, amount: int) -> void:
	_drafts[peer_id] = amount
	_last_selected_peer_id = peer_id
	_update_terminal_status()

func get_selected_wager(peer_id: int = 0) -> int:
	return int(_drafts.get(peer_id, 0))

func get_shared_selected_wager() -> int:
	if _drafts.has(_last_selected_peer_id):
		return int(_drafts[_last_selected_peer_id])
	if _drafts.is_empty():
		return 0
	var peer_ids: Array = _drafts.keys()
	peer_ids.sort()
	return int(_drafts[peer_ids[0]])

func confirm_selected_wager(peer_id: int) -> Dictionary:
	if not _is_authority():
		if multiplayer.multiplayer_peer == null:
			return _failure("Only the host can start Eggsweeper.")
		_rpc_request_start_round.rpc_id(1)
		return _success({"pending": true})
	return _confirm_wager(peer_id, int(_drafts.get(peer_id, 0)))

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_start_round() -> void:
	if _is_authority() and _validate_remote_action_sender():
		_confirm_wager(multiplayer.get_remote_sender_id(), int(_drafts.get(multiplayer.get_remote_sender_id(), 0)))

func _on_proximity_entered(body: Node3D) -> void:
	if _is_authority():
		var peer_id: int = _peer_id_for_actor(body)
		if peer_id > 0:
			enter_proximity(peer_id)

func _on_proximity_exited(body: Node3D) -> void:
	if _is_authority():
		var peer_id: int = _peer_id_for_actor(body)
		if peer_id > 0 and _inside_proximity.has(peer_id):
			exit_proximity(peer_id)

func _on_control_interacted(action: StringName, peer_id: int) -> void:
	if peer_id <= 0:
		return
	if _is_authority():
		_handle_control(peer_id, action)
	elif multiplayer.multiplayer_peer != null:
		_rpc_request_control.rpc_id(1, action)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_control(action: StringName) -> void:
	if _is_authority() and _validate_remote_action_sender():
		_handle_control(multiplayer.get_remote_sender_id(), action)

func _handle_control(peer_id: int, action: StringName) -> Dictionary:
	_refresh_peer_proximity(peer_id)
	if not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to Eggsweeper to use its controls.")
	if action == &"START":
		return confirm_selected_wager(peer_id)
	if action == &"CASH_OUT":
		return _cash_out(peer_id)
	return _reject(peer_id, "Use the shared betting keypad to select your wager.")

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_draft_status(status: String) -> void:
	_update_readout(status, 0.0, "READY TO PLAY")

func _confirm_wager(peer_id: int, amount: int) -> Dictionary:
	_refresh_peer_proximity(peer_id)
	if state != TableState.IDLE or not _is_near_table(peer_id):
		return _reject(peer_id, "The table is not ready for a new wager.")
	var limits: Dictionary = get_wager_limits()
	if amount <= 0 or amount < int(limits["minimum"]) or amount > int(limits["maximum"]):
		return _reject(peer_id, "Choose a valid wager within your available wallet balance.")
	var opened: Dictionary = open_round(peer_id)
	if not bool(opened.get("ok", false)):
		return _reject(peer_id, str(opened.get("reason", "Could not open Eggsweeper round.")))
	var joined: Dictionary = join_table(peer_id)
	if not bool(joined.get("ok", false)):
		cancel_open_round()
		return _reject(peer_id, str(joined.get("reason", "Could not join Eggsweeper round.")))
	var wager: Dictionary = place_wager(peer_id, amount, {"game": "eggsweeper", "owner_peer_id": peer_id})
	if not bool(wager.get("ok", false)):
		cancel_open_round()
		return _reject(peer_id, str(wager.get("reason", "The wallet rejected this wager.")))
	var started: Dictionary = start_round(peer_id)
	if not bool(started.get("ok", false)):
		cancel_open_round()
		return _reject(peer_id, str(started.get("reason", "Could not start Eggsweeper.")))
	if is_instance_valid(visuals):
		visuals.clear_board()
	_owner_peer_id = peer_id
	_owner_name = _nickname(peer_id)
	_stake = amount
	_wager_id = str(wager.get("wager_id", ""))
	_board = Rules.generate_board(_rng)
	_revealed.clear()
	_golden_found = 0
	_multiplier = 0.0
	_round_over = false
	_drafts.clear()
	_last_selected_peer_id = 0
	_restore_terminal_identity()
	_update_readout("ROUND LIVE  /  FIND GOLDEN EGGS", 0.0, "WAGER OWNER  " + _owner_name)
	if multiplayer.multiplayer_peer != null:
		_rpc_round_started.rpc(_owner_peer_id, _owner_name, _stake)
	report_global_announcement("%s STARTED EGGSWEEPER — %s AT RISK" % [_owner_name.to_upper(), _money(_stake)], "EGGSWEEPER", 1)
	return _success({"owner_peer_id": peer_id, "stake": amount, "round_id": current_round_id})

@rpc("authority", "call_remote", "reliable")
func _rpc_round_started(owner_peer_id: int, owner_name: String, stake: int) -> void:
	_owner_peer_id = owner_peer_id
	_owner_name = owner_name
	_stake = stake
	_drafts.clear()
	_last_selected_peer_id = 0
	_revealed.clear()
	_golden_found = 0
	_multiplier = 0.0
	_round_over = false
	if is_instance_valid(visuals):
		visuals.clear_board()
	_restore_terminal_identity()
	_update_readout("ROUND LIVE  /  FIND GOLDEN EGGS", 0.0, "WAGER OWNER  " + _owner_name)

func _on_tile_interacted(tile_index: int, peer_id: int) -> void:
	if peer_id <= 0:
		return
	if _is_authority():
		_handle_reveal(peer_id, tile_index)
	elif multiplayer.multiplayer_peer != null:
		_rpc_request_reveal.rpc_id(1, tile_index)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_reveal(tile_index: int) -> void:
	if _is_authority() and _validate_remote_action_sender():
		_handle_reveal(multiplayer.get_remote_sender_id(), tile_index)

## Reject invalid tile presses before the shared button plays its click animation.
## This keeps the physical feedback in lockstep with the host's round state.
func _bind_tile_interaction_guards() -> void:
	for tile_index: int in range(visuals.tile_buttons.size()):
		var tile_button: Node = visuals.tile_buttons[tile_index]
		if not is_instance_valid(tile_button):
			continue
		var interactable: Interactable = tile_button.get("interactable") as Interactable
		if is_instance_valid(interactable):
			interactable.availability_check = Callable(self, "_can_reveal_tile").bind(tile_index)

func _can_reveal_tile(actor: Node, action: StringName, tile_index: int) -> bool:
	if action != &"use" or not _is_authority():
		return false
	if state != TableState.RUNNING or _round_over:
		return false
	if not Rules.is_valid_tile(tile_index) or _revealed.has(tile_index):
		return false
	var peer_id: int = _peer_id_for_actor(actor)
	if peer_id <= 0:
		return false
	_refresh_peer_proximity(peer_id)
	return _is_near_table(peer_id)

func _handle_reveal(peer_id: int, tile_index: int) -> Dictionary:
	_refresh_peer_proximity(peer_id)
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to reveal a tile.")
	if state != TableState.RUNNING or _round_over:
		return _reject(peer_id, "There is no active Eggsweeper board.")
	if not Rules.is_valid_tile(tile_index) or _revealed.has(tile_index):
		return _reject(peer_id, "That tile has already been revealed.")
	_revealed[tile_index] = true
	var is_golden: bool = _board[tile_index]
	if is_golden:
		_golden_found += 1
		_multiplier = Rules.multiplier_for_eggs(_golden_found)
		_apply_tile_result(tile_index, true, _golden_found, _multiplier, "GOLDEN EGG  /  %d FOUND" % _golden_found)
		report_global_announcement("GOLDEN EGG FOUND  —  %.2fX" % _multiplier, "EGGSWEEPER", 1)
		if _golden_found >= Rules.GOLDEN_EGG_COUNT:
			_settle_success("ALL 12 GOLDEN EGGS FOUND")
	else:
		_apply_tile_result(tile_index, false, _golden_found, _multiplier, "BOMB HIT  /  ROUND LOST")
		_settle_loss(peer_id, tile_index)
	return _success({"tile_index": tile_index, "golden": is_golden, "golden_found": _golden_found, "multiplier": _multiplier})

func _apply_tile_result(tile_index: int, golden: bool, found: int, multiplier: float, status: String) -> void:
	if is_instance_valid(visuals):
		visuals.set_tile_revealed(tile_index, golden)
	_update_readout(status, multiplier, "%s  /  %s" % [_owner_name, _money(_stake)])
	if golden:
		_show_payout_terminal(multiplier, Rules.calculate_gross_return(_stake, found))
	if multiplayer.multiplayer_peer != null:
		_rpc_tile_result.rpc(tile_index, golden, found, multiplier, status, _owner_name, _stake)

@rpc("authority", "call_remote", "reliable")
func _rpc_tile_result(tile_index: int, golden: bool, found: int, multiplier: float, status: String, owner_name: String, stake: int) -> void:
	if _revealed.has(tile_index):
		return
	_revealed[tile_index] = true
	_golden_found = found
	_multiplier = multiplier
	_owner_name = owner_name
	_stake = stake
	if is_instance_valid(visuals):
		visuals.set_tile_revealed(tile_index, golden)
	_update_readout(status, multiplier, "%s  /  %s" % [_owner_name, _money(_stake)])
	if golden:
		_show_payout_terminal(multiplier, Rules.calculate_gross_return(_stake, found))

func _cash_out(peer_id: int) -> Dictionary:
	_refresh_peer_proximity(peer_id)
	if not _is_authority() or not _is_near_table(peer_id):
		return _reject(peer_id, "Move closer to cash out.")
	if state != TableState.RUNNING or _round_over or _golden_found <= 0:
		return _reject(peer_id, "Find at least one golden egg before cashing out.")
	_settle_success("CASHED OUT BY %s" % _nickname(peer_id).to_upper())
	return _success({"owner_peer_id": _owner_peer_id, "gross_return": Rules.calculate_gross_return(_stake, _golden_found)})

func _settle_success(reason: String) -> void:
	if _round_over or not _is_authority():
		return
	_round_over = true
	var payout: int = Rules.calculate_gross_return(_stake, _golden_found)
	var result: Dictionary = settle_round({_wager_id: payout})
	if not bool(result.get("ok", false)):
		_round_over = false
		_set_state(TableState.RUNNING)
		push_error("Eggsweeper payout failed: " + str(result.get("reason", "")))
		return
	_update_readout("%s  /  %s RETURN" % [reason, _money(payout)], _multiplier, "PAID TO  " + _owner_name)
	if multiplayer.multiplayer_peer != null:
		_rpc_round_finished.rpc(reason, payout, true)
	report_player_feedback(_owner_peer_id, "EGGSWEEPER CASH OUT  /  %s" % _money(payout), &"success")
	report_global_announcement("%s CASHED OUT  —  %s" % [_owner_name.to_upper(), _money(payout)], "EGGSWEEPER", 2)
	_clear_round_data_deferred()

func _settle_loss(bomb_actor_peer_id: int = 0, bomb_tile_index: int = -1) -> void:
	if _round_over or not _is_authority():
		return
	_round_over = true
	var owner: int = _owner_peer_id
	var owner_label: String = _owner_name
	var lost_amount: int = _stake
	var result: Dictionary = settle_round({_wager_id: 0})
	if not bool(result.get("ok", false)):
		_round_over = false
		_set_state(TableState.RUNNING)
		push_error("Eggsweeper loss settlement failed: " + str(result.get("reason", "")))
		return

	# Only the host starts the ragdoll. Apply the impulse after the first
	# physics frame so PhysicalBoneSimulator3D is active before touching bones.
	_trigger_bomb_reaction(bomb_actor_peer_id, bomb_tile_index)
	_show_failure_terminal(owner_label, lost_amount)
	if multiplayer.multiplayer_peer != null:
		_rpc_round_finished.rpc("BOMB HIT", 0, false)
	report_player_feedback(owner, "GREED WILL CONSUME YOU  /  RUN FAILED  /  %s LOST" % _money(lost_amount), &"error")
	report_global_announcement("%s FAILED EGGSWEEPER — HIT A BOMB — %s LOST" % [owner_label.to_upper(), _money(lost_amount)], "EGGSWEEPER", 2)
	_clear_round_data_deferred()


func _trigger_bomb_reaction(actor_peer_id: int, tile_index: int) -> void:
	if not _is_authority() or actor_peer_id <= 0 or not is_instance_valid(_network):
		return
	if not _network.has_method("start_ragdoll_spike"):
		push_warning("Eggsweeper bomb reaction: Network has no ragdoll entry point.")
		return
	if not bool(_network.call("start_ragdoll_spike", actor_peer_id)):
		push_warning("Eggsweeper bomb reaction: ragdoll start rejected for peer %d." % actor_peer_id)
		return
	_apply_bomb_impulse_after_physics(actor_peer_id, tile_index)

func _apply_bomb_impulse_after_physics(actor_peer_id: int, tile_index: int) -> void:
	await get_tree().physics_frame
	if not is_instance_valid(_network):
		return
	var players: Dictionary = _network.get("movement_players")
	var player: Node3D = players.get(actor_peer_id) as Node3D
	if not is_instance_valid(player) or player.is_queued_for_deletion():
		return
	var rig: Node3D = player.get("rig") as Node3D
	if not is_instance_valid(rig) or not rig.has_method("apply_combat_impulse"):
		return
	var blast_origin: Vector3 = global_position
	if is_instance_valid(visuals) and tile_index >= 0 and tile_index < visuals.tile_buttons.size():
		var bomb_button: Node3D = visuals.tile_buttons[tile_index]
		if is_instance_valid(bomb_button):
			blast_origin = bomb_button.global_position
	var push_direction: Vector3 = player.global_position - blast_origin
	push_direction.y = 0.0
	if push_direction.length_squared() < 0.0001:
		push_direction = -global_basis.z
	push_direction = (push_direction.normalized() + Vector3.UP * 0.55).normalized()
	var hit_position: Vector3 = player.global_position + Vector3.UP * 1.0
	var applied: bool = bool(rig.call("apply_combat_impulse", push_direction, hit_position, 32.0, 0.38))
	if not applied:
		push_warning("Eggsweeper bomb reaction: ragdoll started but impulse was not applied to peer %d." % actor_peer_id)

@rpc("authority", "call_remote", "reliable")
func _rpc_round_finished(_reason: String, _payout: int, won: bool) -> void:
	_round_over = true
	if not won:
		_show_failure_terminal(_owner_name, _stake)
	else:
		_update_readout("ROUND COMPLETE", _multiplier, "PAID TO  " + _owner_name)

func _on_auto_resolution_requested(_table_id: String, _round_id: String, reason: String) -> void:
	if state == TableState.RUNNING:
		if _golden_found > 0:
			_settle_success("AUTO CASH OUT  /  " + reason.to_upper())
		else:
			_settle_loss()

## A solo wager must never remain locked after its owner leaves the table or session.
func _on_participant_left_after_start(peer_id: int, _table_id: String, _round_id: String) -> void:
	if peer_id == _owner_peer_id:
		_resolve_owner_departure("LEFT TABLE")

func _on_network_roster_changed() -> void:
	if not _is_authority() or _owner_peer_id <= 0 or _round_over or state != TableState.RUNNING:
		return
	if not is_instance_valid(_network) or _network.get("peer") == null:
		return
	var roster_value: Variant = _network.get("roster")
	if typeof(roster_value) != TYPE_ARRAY:
		return
	var roster: Array = roster_value
	if not roster.has(_owner_peer_id):
		# Keep BaseTable's proximity roster accurate as well as settling the stake.
		if _inside_proximity.has(_owner_peer_id):
			exit_proximity(_owner_peer_id)
		else:
			_resolve_owner_departure("DISCONNECTED")

func _resolve_owner_departure(reason: String) -> void:
	if not _is_authority() or _round_over or state != TableState.RUNNING:
		return
	if _golden_found > 0:
		_settle_success("AUTO CASH OUT  /  " + reason)
	else:
		_settle_loss()

func _clear_round_data_deferred() -> void:
	# Keep the final board visible briefly; the next confirmed wager clears it.
	set_meta("round_complete", true)

func _reject(peer_id: int, message: String) -> Dictionary:
	report_player_feedback(peer_id, message, &"error")
	return _failure(message)

func _restore_terminal_identity() -> void:
	if not is_instance_valid(terminal_display):
		return
	if terminal_display.has_method("clear_presentation_override"):
		terminal_display.call("clear_presentation_override")
	var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
	if profile == null:
		return
	profile.game_title = _terminal_original_title
	profile.accent_color = _terminal_original_accent_color
	profile.invalid_color = _terminal_original_invalid_color
	var screen_text: ScreenText = terminal_display.get("screen_text") as ScreenText
	if is_instance_valid(screen_text):
		screen_text.modulate = Color.WHITE
		screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		screen_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	terminal_display.call("refresh_display")

func _show_failure_terminal(_owner_label: String, _lost_amount: int) -> void:
	if not is_instance_valid(terminal_display) or not terminal_display.has_method("set_presentation_override"):
		return
	var screen_text: ScreenText = terminal_display.get("screen_text") as ScreenText
	if not is_instance_valid(screen_text):
		return
	var font_size: int = 500
	var markup: String = "[center][color=#ff6570][font_size=%d][b]GREED WILL CONSUME YOU[/b][/font_size][/color][/center]" % font_size
	terminal_display.call("set_presentation_override", markup, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)
	_flash_terminal(Color("#e34b55"))

func _show_payout_terminal(multiplier: float, cashout_value: int) -> void:
	if not is_instance_valid(terminal_display) or not terminal_display.has_method("set_presentation_override"):
		return
	var screen_text: ScreenText = terminal_display.get("screen_text") as ScreenText
	if not is_instance_valid(screen_text):
		return

	# Result typography is independent of the terminal's dense wager layout.
	var multiplier_size: int = 500
	var cashout_size: int = 300
	var gold_hex: String = Color("#ffd36a").to_html(false)
	var markup: String = "[center][color=#%s][font_size=%d][b]%.2fX[/b][/font_size][/color][/center]\n" % [gold_hex, multiplier_size, multiplier]
	markup += "\n[center][color=#fff1cf][font_size=%d][b]%s[/b][/font_size][/color][/center]" % [cashout_size, _money(cashout_value)]
	terminal_display.call("set_presentation_override", markup, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)
	_flash_terminal(Color("#e0ad3d"))

func _flash_terminal(flash_color: Color) -> void:
	var screen_text: ScreenText = terminal_display.get("screen_text") as ScreenText
	if not is_instance_valid(screen_text):
		return
	if _terminal_flash_tween != null and _terminal_flash_tween.is_running():
		_terminal_flash_tween.kill()

	var background: ColorRect = screen_text.get_parent().get_node_or_null("Background") as ColorRect
	if is_instance_valid(background):
		var base_color: Color = screen_text.background_color
		var peak_color: Color = base_color.lerp(flash_color, 0.96)
		background.color = base_color
		_terminal_flash_tween = background.create_tween()
		_terminal_flash_tween.tween_property(background, "color", peak_color, 0.18)
		_terminal_flash_tween.tween_property(background, "color", base_color, 0.85)
	else:
		screen_text.modulate = Color.WHITE
		_terminal_flash_tween = screen_text.create_tween()
		_terminal_flash_tween.tween_property(screen_text, "modulate", Color(2.0, 1.65, 0.8, 1.0), 0.18)
		_terminal_flash_tween.tween_property(screen_text, "modulate", Color.WHITE, 0.85)

func _update_readout(status: String, multiplier: float, owner_text: String) -> void:
	if is_instance_valid(visuals):
		visuals.set_round_readout(status, multiplier, owner_text)
	if is_instance_valid(terminal_display):
		var profile: BettingTerminalProfile = terminal_display.get("profile") as BettingTerminalProfile
		if profile != null:
			profile.game_description = "%s  /  %s  /  %s" % [status, owner_text, "%.2fX" % multiplier]
		terminal_display.call("refresh_display")

func _update_terminal_status() -> void:
	# A newly confirmed draft starts the next betting cycle. Remove the previous
	# win/loss presentation immediately instead of waiting for the next START.
	_restore_terminal_identity()
	var amount: int = get_shared_selected_wager()
	var status: String = "WAGER CONFIRMED  /  PRESS START" if amount > 0 else "ENTER WAGER  /  PRESS CONFIRM"
	_update_readout(status, _multiplier, "PLAYER  " + (_nickname(_last_selected_peer_id) if _last_selected_peer_id > 0 else "UNASSIGNED"))

## Reconcile missed Area3D entry notifications before rejecting a table action.
## The player must still overlap the authored ProximityArea; this does not widen range.
func _refresh_peer_proximity(peer_id: int) -> void:
	if not _is_authority() or peer_id <= 0 or not is_instance_valid(proximity_area):
		return
	for body: Node3D in proximity_area.get_overlapping_bodies():
		if _peer_id_for_actor(body) == peer_id:
			if not _is_near_table(peer_id):
				enter_proximity(peer_id)
			return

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

func _nickname(peer_id: int) -> String:
	if is_instance_valid(_network) and _network.has_method("get_player_identity"):
		var identity: PlayerIdentity = _network.call("get_player_identity", peer_id) as PlayerIdentity
		if identity != null and not identity.nickname.strip_edges().is_empty():
			return identity.nickname
	return "PLAYER %d" % peer_id

func _money(amount: int) -> String:
	return "$%s" % _comma(amount)

func _comma(amount: int) -> String:
	var digits: String = str(maxi(amount, 0))
	var result: String = ""
	for index: int in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += ","
		result += digits.substr(index, 1)
	return result
