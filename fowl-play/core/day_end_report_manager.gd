## Host-authoritative daily performance report shown between Casino and Apartment.
## Tracks settled net wager results only; the shared wallet remains owned by CasinoWallet.
extends CanvasLayer

signal report_completed
signal report_started
signal report_data_ready
signal game_over_started
signal game_over_completed

const COLOR_GOLD := Color(0.91, 0.72, 0.39)
const COLOR_TEXT := Color(0.91, 0.92, 0.94)
const COLOR_MUTED := Color(0.53, 0.57, 0.62)
const COLOR_PANEL := Color(0.035, 0.045, 0.058, 0.97)
const SKIP_VOTE_DELAY_SECONDS := 7.0
const REPORT_DURATION_SECONDS := 15.0
const REPORT_COMPLETION_WATCHDOG_SECONDS := 20.0
const REPORT_EVENT_LIMIT := 5
const GAME_OVER_PLAY_AGAIN := 1
const GAME_OVER_EXIT := 2

var _wallet: Node
var _network: Node
var _day_manager: Node
var _run_manager: Node
var _day_number := 0
var _player_totals: Dictionary = {}
var _player_series: Dictionary = {}
var _events: Array[Dictionary] = []
var _combat_stats: Dictionary = {}
var _house_commentary_history: Array[String] = []
var _table_announcements: Array[Dictionary] = []
var _table_announcement_sources: Dictionary = {}
var _root: Control
var _title: Label
var _subtitle: Label
var _left_column: VBoxContainer
var _bulletin_scroll: ScrollContainer
var _bulletin_content: VBoxContainer
var _graph: Control
var _skip_label: Label
var _timer_bar: ProgressBar
var _close_started := false
var _elapsed := 0.0
var _report_running := false
var _report_pending := false
var _report_data_is_ready := false
var _skip_votes: Dictionary = {}
var _report_snapshot: Dictionary = {}
var _pending_day_result: Dictionary = {}
var _report_received_for_transition := false
var _game_over_running := false
var _game_over_votes: Dictionary = {}
var _game_over_root: Control
var _game_over_status: Label
var _is_contract_ending := false
var _game_over_result := 0


func _ready() -> void:
	layer = 120
	_wallet = get_node_or_null("/root/CasinoWallet")
	_network = get_node_or_null("/root/Network")
	_day_manager = get_node_or_null("/root/CasinoDayManager")
	_run_manager = get_node_or_null("/root/RunManager")
	if is_instance_valid(_run_manager) and _run_manager.has_signal("run_state_changed"):
		_run_manager.run_state_changed.connect(_on_run_state_changed)
	if is_instance_valid(_day_manager) and _day_manager.has_signal("day_state_changed"):
		_day_manager.day_state_changed.connect(_on_day_state_changed)
	if is_instance_valid(_day_manager) and _day_manager.has_signal("day_finished"):
		_day_manager.day_finished.connect(_on_day_finished)
	if is_instance_valid(_wallet) and _wallet.has_signal("wager_changed"):
		_wallet.wager_changed.connect(_on_wager_changed)
	if is_instance_valid(_network) and _network.has_signal("combat_knockdown"):
		_network.combat_knockdown.connect(_on_combat_knockdown)
	get_tree().node_added.connect(_on_scene_node_added)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	call_deferred("_connect_existing_table_sources")
	visible = false


func _on_run_state_changed(snapshot: Dictionary) -> void:
	if bool(snapshot.get("run_active", false)) and int(snapshot.get("current_day", 0)) == 1 and int(snapshot.get("phase", -1)) == 1 and not bool(snapshot.get("continuation_used", false)):
		_house_commentary_history.clear()


func _on_day_state_changed(snapshot: Dictionary) -> void:
	var incoming_day := int(snapshot.get("day_number", 0))
	if incoming_day == 0:
		# RUN_FAILED and CONTRACT_FULFILLED also reset CasinoDayManager to day 0.
		# Preserve the just-finished report until MainController presents it.
		if _report_pending:
			return
		_day_number = 0
		_player_totals.clear()
		_player_series.clear()
		_events.clear()
		_combat_stats.clear()
		_house_commentary_history.clear()
		_table_announcements.clear()
		_skip_votes.clear()
		_report_data_is_ready = false
		_report_received_for_transition = false
		_pending_day_result.clear()
	elif incoming_day != _day_number:
		_day_number = incoming_day
		_player_totals.clear()
		_player_series.clear()
		_events.clear()
		_combat_stats.clear()
		_table_announcements.clear()
		_skip_votes.clear()
		_report_pending = false
		_report_data_is_ready = false
		_report_received_for_transition = false
		_pending_day_result.clear()
		_initialize_player_series()
		call_deferred("_connect_existing_table_sources")
	elif incoming_day == _day_number and not bool(snapshot.get("day_active", false)) and not bool(snapshot.get("day_result_recorded", false)) and not _report_pending:
		# Day 10 may be replayed without changing its number. Treat the prepared
		# replay as a fresh report ledger rather than carrying the failed attempt.
		_player_totals.clear()
		_player_series.clear()
		_events.clear()
		_combat_stats.clear()
		_table_announcements.clear()
		_skip_votes.clear()
		_report_received_for_transition = false
		_initialize_player_series()
		call_deferred("_connect_existing_table_sources")


func _connect_existing_table_sources() -> void:
	for table: Node in get_tree().get_nodes_in_group("casino_tables"):
		_try_connect_table_source(table)


func _on_scene_node_added(_node: Node) -> void:
	call_deferred("_connect_existing_table_sources")


func _try_connect_table_source(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_in_group("casino_tables"):
		return
	var instance_id := node.get_instance_id()
	if _table_announcement_sources.has(instance_id) or not node.has_signal("global_announcement"):
		return
	node.connect("global_announcement", Callable(self, "_on_table_global_announcement").bind(node))
	_table_announcement_sources[instance_id] = true


func _on_table_global_announcement(message: String, category: String, priority: int, source: Node) -> void:
	if not multiplayer.is_server() or not is_instance_valid(_day_manager):
		return
	if not bool(_day_manager.get("day_active")) and not _report_pending:
		return
	if message.strip_edges().is_empty():
		return
	_table_announcements.append({
		"message": message.strip_edges(),
		"category": category.strip_edges().to_upper(),
		"priority": clampi(priority, 0, 3),
		"table": str(source.get("table_id")) if is_instance_valid(source) else "",
	})
	if _table_announcements.size() > 80:
		_table_announcements.pop_front()


func _on_combat_knockdown(attacker_id: int, target_id: int) -> void:
	if not multiplayer.is_server() or attacker_id <= 0 or target_id <= 0:
		return
	if not is_instance_valid(_day_manager):
		return
	if not bool(_day_manager.get("day_active")) and not _report_pending:
		return
	var attacker_stats: Dictionary = _combat_stats.get(attacker_id, {"dealt": 0, "received": 0})
	attacker_stats["dealt"] = int(attacker_stats.get("dealt", 0)) + 1
	_combat_stats[attacker_id] = attacker_stats
	var target_stats: Dictionary = _combat_stats.get(target_id, {"dealt": 0, "received": 0})
	target_stats["received"] = int(target_stats.get("received", 0)) + 1
	_combat_stats[target_id] = target_stats


func _on_wager_changed(wager_id: String, status: String) -> void:
	if not multiplayer.is_server() or status != "settled" or not is_instance_valid(_wallet):
		return
	if not is_instance_valid(_day_manager):
		return
	if not bool(_day_manager.get("day_active")) and not _report_pending:
		return
	var wager: Dictionary = _wallet.call("get_wager", wager_id)
	if wager.is_empty():
		return
	var peer_id := int(wager.get("peer_id", 0))
	if peer_id <= 0:
		return
	var net_result := int(wager.get("net_result", 0))
	var total := int(_player_totals.get(peer_id, 0)) + net_result
	_player_totals[peer_id] = total
	# Every player receives a sample for every settled wager event, so all lines
	# share the same horizontal timeline even when only one person is betting.
	for player_value: Variant in _player_totals.keys():
		var tracked_peer := int(player_value)
		var points: Array = _player_series.get(tracked_peer, [0])
		points.append(int(_player_totals.get(tracked_peer, 0)))
		_player_series[tracked_peer] = points
	var table_name := str(wager.get("table_id", "casino")).replace("_", " ").to_upper()
	var payload: Dictionary = wager.get("payload", {})
	_events.append({
		"peer_id": peer_id,
		"name": _player_name(peer_id),
		"color": _player_color(peer_id).to_html(false),
		"table": table_name,
		"game": str(payload.get("game", wager.get("table_id", "CASINO"))).to_upper(),
		"net": net_result,
		"stake": int(wager.get("stake", 0)),
		"return_amount": int(wager.get("return_amount", 0)),
	})
	if _events.size() > 100:
		_events.pop_front()


func _initialize_player_series() -> void:
	var peer_ids: Array[int] = [multiplayer.get_unique_id()]
	for peer_id: int in multiplayer.get_peers():
		if not peer_ids.has(peer_id):
			peer_ids.append(peer_id)
	for peer_id: int in peer_ids:
		_ensure_player_series(peer_id)


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server() and _day_number > 0 and is_instance_valid(_day_manager) and bool(_day_manager.get("day_active")):
		_ensure_player_series(peer_id)


func _on_peer_disconnected(_peer_id: int) -> void:
	if multiplayer.is_server() and _game_over_running:
		_try_resolve_game_over_votes()


func _ensure_player_series(peer_id: int) -> void:
	if peer_id <= 0 or _player_totals.has(peer_id):
		return
	_player_totals[peer_id] = 0
	_player_series[peer_id] = [0]


func _player_name(peer_id: int) -> String:
	if is_instance_valid(_network) and _network.has_method("get_player_identity"):
		var identity: Object = _network.call("get_player_identity", peer_id) as Object
		if is_instance_valid(identity):
			return str(identity.get("nickname"))
	return "PLAYER %d" % peer_id


func _player_color(peer_id: int) -> Color:
	if is_instance_valid(_network) and _network.has_method("get_player_identity"):
		var identity: Object = _network.call("get_player_identity", peer_id) as Object
		if is_instance_valid(identity) and identity.has_method("get_color"):
			var resolved_color: Variant = identity.call("get_color")
			if resolved_color is Color:
				return resolved_color
	return Color.WHITE


func _on_day_finished(day_number: int, success: bool, final_wallet: int, quota: int) -> void:
	if not multiplayer.is_server():
		return
	# Do not build the report yet. RunManager resolves the continuation/Game Over
	# state when MainController emits world_changed, just before this report appears.
	# Building here would race that transition and show the wrong result.
	_pending_day_result = {
		"day": day_number,
		"success": success,
		"wallet": final_wallet,
		"quota": quota,
	}
	_report_pending = true
	_report_data_is_ready = false


func _build_report_snapshot(day_number: int, success: bool, final_wallet: int, quota: int) -> Dictionary:
	var peers: Array = _player_totals.keys()
	peers.sort()
	var players: Array[Dictionary] = []
	for peer_value: Variant in peers:
		var peer_id := int(peer_value)
		players.append({
			"peer_id": peer_id,
			"name": _player_name(peer_id),
			"color": _player_color(peer_id).to_html(false),
			"total": int(_player_totals[peer_id]),
			"points": _player_series.get(peer_id, [0]).duplicate(),
		})
	var featured_events: Array[Dictionary] = []
	var first_event: int = maxi(0, _events.size() - 8)
	for event_index: int in range(first_event, _events.size()):
		featured_events.append(_events[event_index].duplicate(true))
	var announcements := _build_house_announcements(_events)
	var highlights: Array[String] = []
	var quota_delta := final_wallet - quota
	var margin_text := "AHEAD BY %s" % _money(quota_delta) if quota_delta >= 0 else "SHORT BY %s" % _money(absi(quota_delta))
	highlights.append("QUOTA %s — FINAL WALLET %s / TARGET %s (%s)" % ["REACHED" if success else "MISSED", _money(final_wallet), _money(quota), margin_text])
	var run_manager: Node = get_node_or_null("/root/RunManager")
	var continuation_used := is_instance_valid(run_manager) and bool(run_manager.get("continuation_used"))
	var run_phase := int(run_manager.get("phase")) if is_instance_valid(run_manager) else -1
	var continuation_loan := int(run_manager.get("continuation_loan_amount")) if is_instance_valid(run_manager) else 0
	var extra_life_used_now := not success and continuation_used and run_phase == 3
	var game_over := not success and run_phase == 6
	if day_number == 10 and success:
		highlights.append("DEBT SETTLED. CONTRACT NULLIFIED. THE HOUSE HAS NO FURTHER CLAIM.")
	elif extra_life_used_now:
		highlights.append("EXTRA LIFE CONSUMED. THE HOUSE EXTENDS %s — 50%% OF YOUR OPENING WALLET. THIS IS YOUR LAST CHANCE." % _money(continuation_loan))
		if day_number == 10:
			highlights.append("THE HOUSE IS FORCING ONE FINAL DAY 10 REPLAY. DO NOT WASTE IT.")
	elif game_over:
		highlights.append("DEBT UNPAID. THE HOUSE HAS EXHAUSTED YOUR ONE-TIME EXTENSION. YOUR CONTRACT REMAINS IN FORCE.")
	elif not success and not continuation_used:
		var starting_wallet := int(_day_manager.get("starting_wallet")) if is_instance_valid(_day_manager) else 0
		var house_advance := ceili(float(starting_wallet) * 0.5)
		var continuation_destination := "A DAY 10 REPLAY" if day_number == 10 else "TOMORROW"
		highlights.append("THE HOUSE IS EXTENDING YOUR CREDIT. +%s FOR %s — 50%% OF TODAY'S OPENING WALLET. DON'T FAIL THEM AGAIN." % [_money(house_advance), continuation_destination])
	return {
		"day": day_number,
		"success": success,
		"game_over": game_over,
		"extra_life_used": extra_life_used_now,
		"continuation_loan": continuation_loan,
		"wallet": final_wallet,
		"quota": quota,
		"players": players,
		"events": featured_events,
		"announcements": announcements,
		"highlights": highlights,
	}


func _build_house_announcements(all_events: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	for event_value: Variant in _table_announcements:
		var table_event: Dictionary = event_value
		var message := str(table_event.get("message", ""))
		var key := message.to_lower()
		if message.is_empty() or seen.has(key):
			continue
		seen[key] = true
		result.append({
			"tag": str(table_event.get("category", "THE HOUSE NOTICED")),
			"text": message,
			"color": "D6B36A" if int(table_event.get("priority", 0)) < 2 else "F0C878",
			"priority": int(table_event.get("priority", 0)),
		})

	var best_win: Dictionary = {}
	var worst_loss: Dictionary = {}
	var net_total := 0
	var win_count := 0
	var loss_count := 0
	var player_streaks: Dictionary = {}
	for event: Dictionary in all_events:
		var net := int(event.get("net", 0))
		net_total += net
		var peer_id := int(event.get("peer_id", 0))
		if peer_id <= 0:
			continue
		if net > 0:
			win_count += 1
			if net > int(best_win.get("net", 0)):
				best_win = event
		elif net < 0:
			loss_count += 1
			if net < int(worst_loss.get("net", 0)):
				worst_loss = event

		var streak: Dictionary = player_streaks.get(peer_id, {
			"current_count": 0,
			"current_direction": 0,
			"current_table": "",
			"best_count": 0,
			"best_direction": 0,
			"best_table": "",
		})
		var direction := 1 if net > 0 else -1 if net < 0 else 0
		if direction == 0:
			streak["current_count"] = 0
			streak["current_direction"] = 0
		elif int(streak.get("current_direction", 0)) == direction:
			streak["current_count"] = int(streak.get("current_count", 0)) + 1
		else:
			streak["current_count"] = 1
			streak["current_direction"] = direction
		if direction != 0:
			streak["current_table"] = str(event.get("table", "TABLE"))
			streak["player_name"] = str(event.get("name", _player_name(peer_id)))
			streak["player_color"] = str(event.get("color", _player_color(peer_id).to_html(false)))
			if int(streak.get("current_count", 0)) > int(streak.get("best_count", 0)):
				streak["best_count"] = int(streak.get("current_count", 0))
				streak["best_direction"] = direction
				streak["best_table"] = str(streak.get("current_table", "TABLE"))
		player_streaks[peer_id] = streak

	if not all_events.is_empty():
		result.append({
			"tag": "THE HOUSE'S LEDGER",
			"text": "The team settled %d rounds: %d wins, %d losses. Net result: %s." % [all_events.size(), win_count, loss_count, _money(net_total)],
			"color": "D6B36A",
			"priority": 1,
		})
	if not best_win.is_empty():
		result.append({
			"tag": "THE HOUSE REMEMBERS",
			"text": "%s finished with the day's biggest net win: %s at %s." % [str(best_win.get("name", "A PLAYER")), _money(int(best_win.get("net", 0))), str(best_win.get("table", "THE TABLE"))],
			"color": str(best_win.get("color", "D6B36A")),
			"priority": 2,
		})
	if not worst_loss.is_empty():
		result.append({
			"tag": "A GENEROUS DONATION",
			"text": "%s donated %s at %s. The House appreciates your contribution." % [str(worst_loss.get("name", "A PLAYER")), _money(absi(int(worst_loss.get("net", 0)))), str(worst_loss.get("table", "THE TABLE"))],
			"color": "FF7777",
			"priority": 2,
		})

	var streak_peers: Array = player_streaks.keys()
	streak_peers.sort()
	for peer_value: Variant in streak_peers:
		var streak_peer_id := int(peer_value)
		var streak: Dictionary = player_streaks[streak_peer_id]
		var count := int(streak.get("best_count", 0))
		if count < 3:
			continue
		var winning_streak := int(streak.get("best_direction", 0)) > 0
		var streak_name := str(streak.get("player_name", _player_name(streak_peer_id)))
		var streak_color := str(streak.get("player_color", _player_color(streak_peer_id).to_html(false)))
		result.append({
			"tag": "UNUSUALLY HOT HAND" if winning_streak else "THE HOUSE SEES A PATTERN",
			"text": "%s %s %d rounds in a row%s. %s." % [
				streak_name,
				"won" if winning_streak else "lost",
				count,
				" at %s" % str(streak.get("best_table", "THE TABLE")),
				"The House is beginning to take this personally" if winning_streak else "Perhaps try a different strategy",
			],
			"color": streak_color if winning_streak else "FF7777",
			"priority": 4,
		})

	var combat_peers: Array = _combat_stats.keys()
	combat_peers.sort()
	for peer_value: Variant in combat_peers:
		var combat_peer_id := int(peer_value)
		var stats: Dictionary = _combat_stats[combat_peer_id]
		var dealt := int(stats.get("dealt", 0))
		var received := int(stats.get("received", 0))
		if dealt > 0:
			result.append({
				"tag": "PUBLIC MENACE",
				"text": "%s put %d player(s) on the floor. The House recommends keeping those hands in sight." % [_player_name(combat_peer_id), dealt],
				"color": _player_color(combat_peer_id).to_html(false),
				"priority": 3,
			})
		if received > 0:
			result.append({
				"tag": "GRAVITY'S FAVORITE",
				"text": "%s took %d knockdown(s). The floor sends its regards." % [_player_name(combat_peer_id), received],
				"color": "FF7777",
				"priority": 3,
			})

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("priority", 0)) > int(b.get("priority", 0)))
	# Reserve the final bulletin slot for one fresh House aside so it cannot be
	# crowded out by a busy day full of streaks, fights, and table callouts.
	if result.size() > 3:
		result.resize(3)

	var rare_commentary: Array[String] = [
		"The security cameras have requested hazard pay after reviewing today's footage.",
		"The House admires your confidence. Your risk assessment remains under investigation.",
		"Somewhere, a calculator has quietly handed in its resignation.",
		"The chandeliers have seen many things. They would prefer not to discuss this afternoon.",
		"Your decisions have been forwarded to the Department of Unusual Financial Behaviour.",
		"The House reminds you that the felt is a table covering, not a financial safety net.",
		"An anonymous dealer has described today's play as 'educational'. The dealer has been reassigned.",
		"Your continued patronage is appreciated. The new marble floor thanks you personally.",
		"The House has reviewed the footage. It has decided to keep the footage.",
		"Please remember: confidence is not a multiplier.",
		"The night staff has started a betting pool about tomorrow. The House disapproves, naturally.",
		"Your strategy is difficult to explain. Fortunately, the House does not need to explain it.",
	]
	var commentary_start := posmod(hash("%d:%d:%d" % [_day_number, net_total, _house_commentary_history.size()]), rare_commentary.size())
	var selected_commentary := ""
	for offset: int in range(rare_commentary.size()):
		var candidate: String = rare_commentary[(commentary_start + offset) % rare_commentary.size()]
		if not _house_commentary_history.has(candidate):
			selected_commentary = candidate
			break
	if not selected_commentary.is_empty():
		_house_commentary_history.append(selected_commentary)
		result.append({
			"tag": "A RARE HOUSE OBSERVATION",
			"text": selected_commentary,
			"color": "C8A66A",
			"priority": 1,
		})
	return result

func _extract_event_amount(event_text: String) -> int:
	var tokens := event_text.split(" ")
	for token: String in tokens:
		if not token.begins_with("$"):
			continue
		var cleaned := token.trim_prefix("$").replace(",", "")
		if cleaned.is_valid_int():
			return int(cleaned)
	return 0


@rpc("authority", "call_local", "reliable")
func _rpc_start_report(snapshot: Dictionary) -> void:
	_report_snapshot = snapshot.duplicate(true)
	_report_pending = false
	_report_received_for_transition = true
	_start_presentation()
	report_started.emit()


func _start_presentation() -> void:
	if _report_running:
		return
	_report_running = true
	_close_started = false
	_elapsed = 0.0
	_skip_votes.clear()
	set_process(true)
	_watchdog_report_completion.call_deferred()
	_build_report_ui()
	visible = true
	_root.modulate.a = 0.0
	_root.scale = Vector2(0.985, 0.985)
	_root.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	var entrance := create_tween().set_parallel(true)
	entrance.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entrance.tween_property(_root, "modulate:a", 1.0, 0.65)
	entrance.tween_property(_root, "scale", Vector2.ONE, 0.85)
	_title.position = Vector2(0.0, 220.0)
	_title.modulate.a = 0.0
	_subtitle.position = Vector2(0.0, 272.0)
	_subtitle.modulate.a = 0.0
	var title_tween := create_tween()
	title_tween.tween_property(_title, "modulate:a", 1.0, 0.45)
	title_tween.parallel().tween_property(_title, "position:y", 44.0, 0.95).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	title_tween.parallel().tween_property(_subtitle, "modulate:a", 1.0, 0.45)
	title_tween.parallel().tween_property(_subtitle, "position:y", 90.0, 0.95).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# The House speaks first. Keep the graph hidden until the entire left column
	# has slid into place and every commentary card has had its own reveal.
	await get_tree().create_timer(0.9).timeout
	if not _report_running:
		return
	var left_tween := create_tween().set_parallel(true)
	left_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	left_tween.tween_property(_left_column, "offset_left", 42.0, 0.7)
	left_tween.tween_property(_left_column, "offset_right", 510.0, 0.7)
	await left_tween.finished
	if not _report_running:
		return
	for child: Control in _left_column.get_children():
		child.modulate.a = 0.0
		child.scale = Vector2(0.96, 0.96)
		var item_tween := create_tween().set_parallel(true)
		item_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		item_tween.tween_property(child, "modulate:a", 1.0, 0.32)
		item_tween.tween_property(child, "scale", Vector2.ONE, 0.38)
		await item_tween.finished
		if not _report_running:
			return
		await get_tree().create_timer(0.08).timeout
	await get_tree().create_timer(0.35).timeout
	if not _report_running:
		return
	var graph_in := create_tween()
	graph_in.tween_property(_graph, "modulate:a", 1.0, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await graph_in.finished
	if not _report_running:
		return
	_graph.call("begin_draw")
	_skip_label.modulate.a = 0.0
	var footer_in := create_tween()
	footer_in.tween_property(_skip_label, "modulate:a", 1.0, 0.45)

func _process(delta: float) -> void:
	if not _report_running:
		return
	_elapsed += delta
	var remaining := maxi(0, ceili(REPORT_DURATION_SECONDS - _elapsed))
	if is_instance_valid(_skip_label):
		_skip_label.text = "PRESS [E] / [SPACE] TO VOTE  •  AUTO CONTINUE IN %02d" % remaining
	if is_instance_valid(_timer_bar):
		_timer_bar.value = clampf((_elapsed / REPORT_DURATION_SECONDS) * 100.0, 0.0, 100.0)
	if _close_started:
		return
	# The host coordinates the normal close. Each peer also has a local timeout
	# fallback so a delayed/missed close RPC cannot strand its world transition.
	if _elapsed >= REPORT_DURATION_SECONDS:
		_close_started = true
		if multiplayer.is_server():
			_broadcast_report_close()
		else:
			_rpc_close_report()
		return
	if not multiplayer.is_server():
		return
	var expected := multiplayer.get_peers().size() + 1
	if _elapsed >= SKIP_VOTE_DELAY_SECONDS and _skip_votes.size() >= expected:
		_close_started = true
		_broadcast_report_close()


func _input(event: InputEvent) -> void:
	if not _report_running or _elapsed < SKIP_VOTE_DELAY_SECONDS:
		return
	if event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE):
		if multiplayer.is_server():
			_skip_votes[multiplayer.get_unique_id()] = true
			if _skip_votes.size() >= multiplayer.get_peers().size() + 1:
				_broadcast_report_close()
		else:
			rpc_id(1, "_rpc_submit_skip_vote")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit_skip_vote() -> void:
	if not multiplayer.is_server() or not _report_running:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender > 0 and multiplayer.get_peers().has(sender):
		_skip_votes[sender] = true
	if _skip_votes.size() >= multiplayer.get_peers().size() + 1:
		_broadcast_report_close()


@rpc("authority", "call_local", "reliable")
func _broadcast_report_close() -> void:
	_close_started = true
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_rpc_close_report()
	else:
		rpc("_rpc_close_report")


@rpc("authority", "call_local", "reliable")
func _rpc_close_report() -> void:
	if not _report_running:
		return
	_close_started = true
	_report_running = false
	_report_pending = false
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, 0.45)
	await fade.finished
	set_process(false)
	visible = false
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	report_completed.emit()


func _watchdog_report_completion() -> void:
	# This timer continues even if the game tree is paused. It is deliberately
	# longer than the visible countdown and fade, and only acts if the report
	# is still active.
	await get_tree().create_timer(REPORT_COMPLETION_WATCHDOG_SECONDS, true).timeout
	if _report_running:
		push_warning("Day-End Report completion watchdog released a stalled transition.")
		_rpc_close_report()


func _is_final_contract_victory() -> bool:
	return bool(_report_snapshot.get("success", false)) and int(_report_snapshot.get("day", 0)) == 10


func present_for_transition() -> void:
	if multiplayer.is_server():
		if not _report_pending and is_instance_valid(_day_manager):
			var day_snapshot: Dictionary = _day_manager.call("get_snapshot")
			if bool(day_snapshot.get("day_result_recorded", false)):
				_pending_day_result = {
					"day": int(day_snapshot.get("day_number", 0)),
					"success": bool(day_snapshot.get("day_success", false)),
					"wallet": int(day_snapshot.get("final_wallet_snapshot", 0)),
					"quota": int(day_snapshot.get("daily_quota", 0)),
				}
				_report_pending = true
		if _report_pending:
			_report_snapshot = _build_report_snapshot(
				int(_pending_day_result.get("day", 0)),
				bool(_pending_day_result.get("success", false)),
				int(_pending_day_result.get("wallet", 0)),
				int(_pending_day_result.get("quota", 0))
			)
			_report_pending = false
			_pending_day_result.clear()
			if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
				_rpc_start_report(_report_snapshot)
			else:
				rpc("_rpc_start_report", _report_snapshot)
	elif not _report_running and not _report_received_for_transition:
		await report_started
	if _report_running:
		await report_completed
	var is_final_victory := _is_final_contract_victory()
	if not bool(_report_snapshot.get("game_over", false)) and not is_final_victory:
		return
	if multiplayer.is_server():
		if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
			_rpc_start_game_over()
		else:
			rpc("_rpc_start_game_over")
	elif not _game_over_running:
		await game_over_started
	if _game_over_running:
		await game_over_completed
	if multiplayer.is_server() and _game_over_result == GAME_OVER_EXIT:
		_exit_game_over_session()


@rpc("authority", "call_local", "reliable")
func _rpc_start_game_over() -> void:
	if _game_over_running:
		return
	_is_contract_ending = _is_final_contract_victory()
	_game_over_running = true
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_game_over_votes.clear()
	_game_over_result = 0
	_build_game_over_ui()
	_update_game_over_status()
	game_over_started.emit()


func _build_game_over_ui() -> void:
	if is_instance_valid(_game_over_root):
		_game_over_root.queue_free()
	_game_over_root = Control.new()
	_game_over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_over_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_game_over_root)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.004, 0.006, 0.010, 0.985)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_game_over_root.add_child(backdrop)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -390.0
	panel.offset_top = -215.0
	panel.offset_right = 390.0
	panel.offset_bottom = 215.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.018, 0.021, 0.99)
	panel_style.border_color = Color("#9D3939")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 34
	panel_style.content_margin_right = 34
	panel_style.content_margin_top = 28
	panel_style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", panel_style)
	_game_over_root.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)
	var title_text := "THE HOUSE" if _is_contract_ending else "GAME OVER"
	var title_color := COLOR_GOLD if _is_contract_ending else Color("#FF6268")
	var title := _make_label(title_text, 38, title_color, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var contract_text := "CONTRACT NULLIFIED" if _is_contract_ending else "DEBT STILL OWED"
	var contract := _make_label(contract_text, 15, COLOR_GOLD, true)
	contract.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(contract)
	var ending_message := "YOUR DEBT HAS BEEN SETTLED.\nTHE CONTRACT IS TERMINATED. THE HOUSE HAS NO FURTHER CLAIM." if _is_contract_ending else "YOU'VE EXHAUSTED THE HOUSE'S ONE-TIME EXTENSION.\nYOUR DEBT REMAINS. YOUR CONTRACT IS STILL IN FORCE."
	var message := _make_label(ending_message, 13, COLOR_TEXT, true)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	var prompt_text := "THE HOUSE ACKNOWLEDGES YOUR DEPARTURE. WILL YOU RETURN FOR ANOTHER RUN?" if _is_contract_ending else "WILL YOU TAKE ANOTHER RUN AT CLEARING YOUR CONTRACT?"
	var prompt := _make_label(prompt_text, 13, COLOR_MUTED, true)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(prompt)
	_game_over_status = _make_label("EVERY PLAYER MUST VOTE.", 11, COLOR_MUTED, false)
	_game_over_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_game_over_status)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	content.add_child(buttons)
	var play_button := Button.new()
	play_button.text = "PLAY AGAIN  /  DAY 01  /  $1,000" if _is_contract_ending else "TRY AGAIN  /  DAY 01  /  $1,000"
	play_button.custom_minimum_size = Vector2(300, 58)
	play_button.add_theme_font_size_override("font_size", 13)
	play_button.pressed.connect(_submit_game_over_vote.bind(GAME_OVER_PLAY_AGAIN))
	buttons.add_child(play_button)
	var exit_button := Button.new()
	exit_button.text = "EXIT  /  LEAVE SESSION"
	exit_button.custom_minimum_size = Vector2(230, 58)
	exit_button.add_theme_font_size_override("font_size", 13)
	exit_button.pressed.connect(_submit_game_over_vote.bind(GAME_OVER_EXIT))
	buttons.add_child(exit_button)
	_game_over_root.modulate.a = 0.0
	var entrance := create_tween()
	entrance.tween_property(_game_over_root, "modulate:a", 1.0, 0.6)


func _submit_game_over_vote(choice: int) -> void:
	if not _game_over_running or choice not in [GAME_OVER_PLAY_AGAIN, GAME_OVER_EXIT]:
		return
	var local_peer := multiplayer.get_unique_id()
	if multiplayer.is_server():
		_register_game_over_vote(local_peer, choice)
	else:
		rpc_id(1, "_rpc_submit_game_over_vote", choice)
	_set_game_over_buttons_disabled(true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit_game_over_vote(choice: int) -> void:
	if not multiplayer.is_server() or not _game_over_running:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0 or not multiplayer.get_peers().has(sender):
		return
	if choice not in [GAME_OVER_PLAY_AGAIN, GAME_OVER_EXIT]:
		return
	_register_game_over_vote(sender, choice)


func _register_game_over_vote(peer_id: int, choice: int) -> void:
	if _game_over_votes.has(peer_id):
		return
	_game_over_votes[peer_id] = choice
	_update_game_over_status()
	_try_resolve_game_over_votes()


func _try_resolve_game_over_votes() -> void:
	if not multiplayer.is_server() or not _game_over_running:
		return
	var expected := multiplayer.get_peers().size() + 1
	if _game_over_votes.size() < expected:
		_update_game_over_status()
		return
	var replay := true
	for vote_value: Variant in _game_over_votes.values():
		if int(vote_value) != GAME_OVER_PLAY_AGAIN:
			replay = false
			break
	if replay:
		var run_manager: Node = get_node_or_null("/root/RunManager")
		if not is_instance_valid(run_manager):
			_game_over_status.text = "RUN MANAGER UNAVAILABLE — CANNOT RESTART."
			return
		var restart_result: Dictionary = run_manager.call("begin_new_run")
		if not bool(restart_result.get("ok", false)):
			_game_over_status.text = "RESTART FAILED: %s" % str(restart_result.get("reason", "UNKNOWN"))
			return
		_game_over_result = GAME_OVER_PLAY_AGAIN
	else:
		_game_over_result = GAME_OVER_EXIT
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_rpc_finish_game_over(_game_over_result)
	else:
		rpc("_rpc_finish_game_over", _game_over_result)


func _update_game_over_status() -> void:
	if not multiplayer.is_server():
		return
	var expected := multiplayer.get_peers().size() + 1
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_rpc_set_game_over_vote_status(_game_over_votes.size(), expected)
	else:
		rpc("_rpc_set_game_over_vote_status", _game_over_votes.size(), expected)


@rpc("authority", "call_local", "reliable")
func _rpc_set_game_over_vote_status(votes_received: int, votes_required: int) -> void:
	if is_instance_valid(_game_over_status):
		_game_over_status.text = "VOTES RECEIVED: %d / %d  —  WAITING FOR THE WHOLE CREW" % [votes_received, votes_required]


func _set_game_over_buttons_disabled(disabled: bool) -> void:
	if not is_instance_valid(_game_over_root):
		return
	for button: Button in _game_over_root.find_children("*", "Button", true, false):
		button.disabled = disabled


@rpc("authority", "call_local", "reliable")
func _rpc_finish_game_over(choice: int) -> void:
	_game_over_result = choice
	_game_over_running = false
	if is_instance_valid(_game_over_root):
		var fade := create_tween()
		fade.tween_property(_game_over_root, "modulate:a", 0.0, 0.4)
		await fade.finished
		_game_over_root.queue_free()
	_game_over_root = null
	visible = false
	game_over_completed.emit()


func _exit_game_over_session() -> void:
	var network: Node = get_node_or_null("/root/Network")
	if is_instance_valid(network) and network.get("peer") != null:
		network.call_deferred("shutdown")
	else:
		var run_manager: Node = get_node_or_null("/root/RunManager")
		if is_instance_valid(run_manager):
			run_manager.call("reset_for_session_end")


func _build_report_ui() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.008, 0.012, 0.019, 0.98)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	var frame := PanelContainer.new()
	frame.anchor_left = 0.04
	frame.anchor_top = 0.05
	frame.anchor_right = 0.96
	frame.anchor_bottom = 0.95
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color(0.35, 0.29, 0.19, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	frame.add_theme_stylebox_override("panel", style)
	_root.add_child(frame)
	var layout := Control.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.custom_minimum_size = Vector2(1000, 600)
	frame.add_child(layout)
	_title = _make_label("DAY %02d" % int(_report_snapshot.get("day", 1)), 34, COLOR_GOLD, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.offset_top = 0
	_title.offset_bottom = 48
	layout.add_child(_title)
	var subtitle_text := "EXTRA LIFE CONSUMED — HOUSE CREDIT +%s" % _money(int(_report_snapshot.get("continuation_loan", 0))) if bool(_report_snapshot.get("extra_life_used", false)) else "DAILY PERFORMANCE REPORT"
	_subtitle = _make_label(subtitle_text, 13 if bool(_report_snapshot.get("extra_life_used", false)) else 12, Color("#F0B46B") if bool(_report_snapshot.get("extra_life_used", false)) else COLOR_MUTED, true)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.anchor_left = 0
	_subtitle.anchor_right = 1
	_subtitle.offset_top = 272
	_subtitle.offset_bottom = 294
	layout.add_child(_subtitle)
	_left_column = VBoxContainer.new()
	# The bulletin has a fixed viewport inside the report frame. Long reports
	# remain accessible by scrolling instead of pushing content off-screen.
	_left_column.anchor_left = 0.0
	_left_column.anchor_right = 0.0
	_left_column.offset_left = -480.0
	_left_column.offset_top = 145.0
	_left_column.offset_right = -12.0
	_left_column.offset_bottom = 560.0
	_left_column.clip_contents = true
	_left_column.add_theme_constant_override("separation", 7)
	layout.add_child(_left_column)
	var bulletin_heading := _make_label("HOUSE BULLETIN  /  DAILY OBSERVATIONS", 11, COLOR_GOLD, true)
	bulletin_heading.custom_minimum_size.y = 18
	_left_column.add_child(bulletin_heading)
	_bulletin_scroll = ScrollContainer.new()
	_bulletin_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bulletin_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bulletin_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bulletin_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_bulletin_scroll.clip_contents = true
	_left_column.add_child(_bulletin_scroll)
	_bulletin_content = VBoxContainer.new()
	_bulletin_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bulletin_content.add_theme_constant_override("separation", 7)
	_bulletin_scroll.add_child(_bulletin_content)
	for announcement_value: Variant in _report_snapshot.get("announcements", []):
		var announcement: Dictionary = announcement_value
		var accent := Color.from_string(str(announcement.get("color", "D6B36A")), COLOR_GOLD)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 48)
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(0.055, 0.068, 0.083, 0.94)
		card_style.border_color = accent.darkened(0.18)
		card_style.border_width_left = 3
		card_style.border_width_top = 1
		card_style.border_width_right = 1
		card_style.border_width_bottom = 1
		card_style.set_corner_radius_all(3)
		card_style.content_margin_left = 14
		card_style.content_margin_right = 12
		card_style.content_margin_top = 6
		card_style.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", card_style)
		var card_text := RichTextLabel.new()
		card_text.bbcode_enabled = true
		card_text.fit_content = true
		card_text.scroll_active = false
		card_text.custom_minimum_size.y = 32
		card_text.add_theme_font_size_override("normal_font_size", 11)
		card_text.add_theme_font_size_override("bold_font_size", 11)
		card_text.text = "[color=#%s][b]%s[/b][/color]\n[color=#E1E5EA]%s[/color]" % [accent.to_html(false), str(announcement.get("tag", "THE HOUSE")), str(announcement.get("text", ""))]
		card.add_child(card_text)
		_bulletin_content.add_child(card)
	for item: String in _report_snapshot.get("highlights", []):
		var notice_color := COLOR_GOLD if item.contains("THE HOUSE IS EXTENDING") else Color("#FF6268") if item.contains("DEBT UNPAID") else COLOR_TEXT
		var notice := _make_label(item, 12, notice_color, true)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.custom_minimum_size.y = 44
		_bulletin_content.add_child(notice)
	var verdict_text := "CONTRACT NULLIFIED" if bool(_report_snapshot.get("success", false)) and int(_report_snapshot.get("day", 0)) == 10 else "QUOTA CLEARED" if bool(_report_snapshot.get("success", false)) else "GAME OVER" if bool(_report_snapshot.get("game_over", false)) else "QUOTA MISSED"
	var verdict_color := COLOR_GOLD if bool(_report_snapshot.get("success", false)) else Color("#FF6268")
	var verdict := _make_label("RESULT: %s" % verdict_text, 16, verdict_color, true)
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bulletin_content.add_child(verdict)
	var wallet_line := _make_label("WALLET  %s     QUOTA  %s" % [_money(int(_report_snapshot.get("wallet", 0))), _money(int(_report_snapshot.get("quota", 0)))], 13, COLOR_TEXT, false)
	wallet_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bulletin_content.add_child(wallet_line)
	for child: Control in _left_column.get_children():
		child.modulate.a = 0.0
		child.scale = Vector2(0.96, 0.96)
	_graph = _ReportGraph.new()
	_graph.position = Vector2(545, 178)
	_graph.size = Vector2(405, 252)
	_graph.modulate.a = 0.0
	_graph.set("series", _report_snapshot.get("players", []))
	layout.add_child(_graph)
	_timer_bar = ProgressBar.new()
	_timer_bar.min_value = 0.0
	_timer_bar.max_value = 100.0
	_timer_bar.value = 0.0
	_timer_bar.show_percentage = false
	_timer_bar.anchor_left = 0.30
	_timer_bar.anchor_right = 0.70
	_timer_bar.anchor_top = 1.0
	_timer_bar.anchor_bottom = 1.0
	_timer_bar.offset_top = -43.0
	_timer_bar.offset_bottom = -39.0
	var timer_background := StyleBoxFlat.new()
	timer_background.bg_color = Color(0.12, 0.14, 0.17, 0.95)
	timer_background.set_corner_radius_all(2)
	_timer_bar.add_theme_stylebox_override("background", timer_background)
	var timer_fill := StyleBoxFlat.new()
	timer_fill.bg_color = COLOR_GOLD
	timer_fill.set_corner_radius_all(2)
	_timer_bar.add_theme_stylebox_override("fill", timer_fill)
	layout.add_child(_timer_bar)
	_skip_label = _make_label("PRESS [E] / [SPACE] — TEAM VOTE TO CONTINUE", 11, COLOR_MUTED, true)
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_label.anchor_left = 0
	_skip_label.anchor_right = 1
	_skip_label.anchor_top = 1
	_skip_label.anchor_bottom = 1
	_skip_label.offset_top = -32
	_skip_label.offset_bottom = -8
	_skip_label.modulate.a = 0.0
	layout.add_child(_skip_label)


func _make_label(text_value: String, font_size: int, color: Color, bold: bool) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	var font_path := "res://assets/fonts/JetBrainsMono-Bold.ttf" if bold else "res://assets/fonts/JetBrainsMonoNL-Regular.ttf"
	var font := load(font_path) as Font
	if is_instance_valid(font):
		label.add_theme_font_override("font", font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3, 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	grouped = digits + grouped
	return ("-$" if amount < 0 else "$") + grouped


class _ReportGraph extends Control:
	const GRAPH_MUTED := Color(0.53, 0.57, 0.62)
	const GRAPH_TEXT := Color(0.91, 0.92, 0.94)
	const GRID := Color(0.30, 0.34, 0.39, 0.30)
	var series: Array = []
	var draw_progress := 0.0
	var drawing := false
	var _range_min := -1.0
	var _range_max := 1.0
	var _timeline_count := 1

	func begin_draw() -> void:
		draw_progress = 0.0
		drawing = true
		set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		if drawing:
			# Ease the reveal so the line has a deliberate cinematic sweep.
			draw_progress = minf(1.0, draw_progress + delta * 0.62)
			queue_redraw()
			if draw_progress >= 1.0:
				drawing = false
				set_process(false)

	func _draw() -> void:
		var plot := Rect2(Vector2(42, 22), size - Vector2(58, 78))
		if plot.size.x <= 0.0 or plot.size.y <= 0.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.018, 0.026, 0.038, 0.94), true)
		draw_rect(plot, Color(0.025, 0.035, 0.048), true)
		_calculate_range()
		for step: int in range(5):
			var t := float(step) / 4.0
			var y := plot.position.y + plot.size.y * t
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), GRID, 1.0)
			var value := lerpf(_range_max, _range_min, t)
			draw_string(ThemeDB.fallback_font, Vector2(2, y + 4), _axis_value(value), HORIZONTAL_ALIGNMENT_LEFT, 38, 9, GRAPH_MUTED)
		var zero_y := _value_to_y(0.0, plot)
		draw_line(Vector2(plot.position.x, zero_y), Vector2(plot.end.x, zero_y), Color(0.83, 0.85, 0.88, 0.55), 1.4)
		draw_string(ThemeDB.fallback_font, Vector2(plot.position.x, plot.position.y - 8), "CUMULATIVE NET", HORIZONTAL_ALIGNMENT_LEFT, 150, 10, GRAPH_MUTED)
		var legend_y := plot.end.y + 29.0
		var legend_x := plot.position.x
		for player_value: Variant in series:
			var player: Dictionary = player_value
			var color := Color.from_string(str(player.get("color", "ffffff")), Color.WHITE)
			var points: Array = player.get("points", [0])
			var path := _build_smooth_path(points, plot)
			if path.size() >= 2:
				var visible_segments := maxi(1, ceili(float(path.size() - 1) * draw_progress))
				var visible_path := PackedVector2Array()
				for point_index: int in range(mini(visible_segments + 1, path.size())):
					visible_path.append(path[point_index])
				if visible_path.size() >= 2:
					# Draw the translucent area as thin vertical strokes instead of
					# a single polygon. The graph can contain flat/zero-valued runs;
					# those can produce duplicate or degenerate polygon vertices and
					# make Godot's canvas triangulator reject the entire fill.
					var fill_color := Color(color.r, color.g, color.b, 0.10)
					for point: Vector2 in visible_path:
						if is_finite(point.x) and is_finite(point.y) and absf(point.y - zero_y) > 0.01:
							draw_line(Vector2(point.x, zero_y), point, fill_color, 1.5, true)
					draw_polyline(visible_path, Color(color.r, color.g, color.b, 0.22), 7.0, true)
					draw_polyline(visible_path, color, 2.8, true)
					var endpoint: Vector2 = visible_path[visible_path.size() - 1]
					draw_circle(endpoint, 6.0, Color(color.r, color.g, color.b, 0.18))
					draw_circle(endpoint, 3.8, color)
					if draw_progress >= 1.0:
						draw_string(ThemeDB.fallback_font, endpoint + Vector2(-4, -10), _format_net(int(player.get("total", 0))), HORIZONTAL_ALIGNMENT_RIGHT, 88, 10, color)
			elif path.size() == 1:
				draw_circle(path[0], 3.8, color)
			if legend_x + 150.0 > size.x:
				legend_x = plot.position.x
				legend_y += 17.0
			draw_circle(Vector2(legend_x + 4, legend_y - 4), 4, color)
			draw_string(ThemeDB.fallback_font, Vector2(legend_x + 14, legend_y), str(player.get("name", "PLAYER")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 130, 9, GRAPH_TEXT)
			legend_x += 150.0
		draw_string(ThemeDB.fallback_font, Vector2(plot.position.x, size.y - 5), "DAY ACTIVITY  →", HORIZONTAL_ALIGNMENT_LEFT, 150, 9, GRAPH_MUTED)

	func _calculate_range() -> void:
		var minimum := 0.0
		var maximum := 0.0
		_timeline_count = 1
		for player_value: Variant in series:
			var player: Dictionary = player_value
			var points: Array = player.get("points", [0])
			_timeline_count = maxi(_timeline_count, points.size())
			for value: Variant in points:
				minimum = minf(minimum, float(value))
				maximum = maxf(maximum, float(value))
		var span := maxf(1.0, maximum - minimum)
		var padding := span * 0.16
		_range_min = minimum - padding
		_range_max = maximum + padding
		if is_equal_approx(_range_min, _range_max):
			_range_min -= 1.0
			_range_max += 1.0

	func _build_smooth_path(points: Array, plot: Rect2) -> PackedVector2Array:
		var result := PackedVector2Array()
		if points.is_empty():
			return result
		var raw := PackedVector2Array()
		for index: int in range(points.size()):
			var x := plot.position.x + plot.size.x * float(index) / float(maxi(1, _timeline_count - 1))
			raw.append(Vector2(x, _value_to_y(float(points[index]), plot)))
		if raw.size() == 1:
			result.append(raw[0])
			return result
		for index: int in range(raw.size() - 1):
			var p0: Vector2 = raw[maxi(0, index - 1)]
			var p1: Vector2 = raw[index]
			var p2: Vector2 = raw[index + 1]
			var p3: Vector2 = raw[mini(raw.size() - 1, index + 2)]
			for sample: int in range(7):
				var t := float(sample) / 7.0
				var t2 := t * t
				var t3 := t2 * t
				var point := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
				result.append(point)
		result.append(raw[raw.size() - 1])
		return result

	func _value_to_y(value: float, plot: Rect2) -> float:
		return plot.position.y + (1.0 - (value - _range_min) / (_range_max - _range_min)) * plot.size.y

	func _axis_value(value: float) -> String:
		var absolute := absf(value)
		var prefix := "-" if value < 0.0 else ""
		if absolute >= 1000000.0:
			return "%s%.1fM" % [prefix, absolute / 1000000.0]
		if absolute >= 1000.0:
			return "%s%.1fK" % [prefix, absolute / 1000.0]
		return "%s%d" % [prefix, roundi(absolute)]

	func _format_net(amount: int) -> String:
		var prefix := "-" if amount < 0 else "+"
		return prefix + "$" + _axis_value(float(absi(amount)))
