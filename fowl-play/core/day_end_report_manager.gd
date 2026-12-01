## Host-authoritative daily performance report shown between Casino and Apartment.
## Tracks settled net wager results only; the shared wallet remains owned by CasinoWallet.
extends CanvasLayer

signal report_completed
signal report_started
signal report_data_ready

const COLOR_GOLD := Color(0.91, 0.72, 0.39)
const COLOR_TEXT := Color(0.91, 0.92, 0.94)
const COLOR_MUTED := Color(0.53, 0.57, 0.62)
const COLOR_PANEL := Color(0.035, 0.045, 0.058, 0.97)
const SKIP_VOTE_DELAY_SECONDS := 3.0
const REPORT_DURATION_SECONDS := 15.0
const REPORT_COMPLETION_WATCHDOG_SECONDS := 20.0

var _wallet: Node
var _network: Node
var _day_manager: Node
var _day_number := 0
var _player_totals: Dictionary = {}
var _player_series: Dictionary = {}
var _events: Array[Dictionary] = []
var _root: Control
var _title: Label
var _subtitle: Label
var _left_column: VBoxContainer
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


func _ready() -> void:
	layer = 120
	_wallet = get_node_or_null("/root/CasinoWallet")
	_network = get_node_or_null("/root/Network")
	_day_manager = get_node_or_null("/root/CasinoDayManager")
	if is_instance_valid(_day_manager) and _day_manager.has_signal("day_state_changed"):
		_day_manager.day_state_changed.connect(_on_day_state_changed)
	if is_instance_valid(_day_manager) and _day_manager.has_signal("day_finished"):
		_day_manager.day_finished.connect(_on_day_finished)
	if is_instance_valid(_wallet) and _wallet.has_signal("wager_changed"):
		_wallet.wager_changed.connect(_on_wager_changed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	visible = false


func _on_day_state_changed(snapshot: Dictionary) -> void:
	var incoming_day := int(snapshot.get("day_number", 0))
	if incoming_day == 0:
		_day_number = 0
		_player_totals.clear()
		_player_series.clear()
		_events.clear()
		_skip_votes.clear()
		_report_pending = false
		_report_data_is_ready = false
	elif incoming_day != _day_number:
		_day_number = incoming_day
		_player_totals.clear()
		_player_series.clear()
		_events.clear()
		_skip_votes.clear()
		_report_pending = false
		_report_data_is_ready = false
		_initialize_player_series()


func _on_wager_changed(wager_id: String, status: String) -> void:
	if not multiplayer.is_server() or status != "settled" or not is_instance_valid(_wallet):
		return
	if not is_instance_valid(_day_manager) or not bool(_day_manager.get("day_active")):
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
	if net_result != 0:
		_events.append({"peer_id": peer_id, "name": _player_name(peer_id), "color": _player_color(peer_id).to_html(false), "table": table_name, "net": net_result})
	if _events.size() > 60:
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
	_report_pending = true
	# Let CasinoDayManager finish its synchronous table cleanup first. The report
	# still uses the pre-cleanup wallet snapshot supplied by the day manager.
	call_deferred("_broadcast_report", day_number, success, final_wallet, quota)


func _broadcast_report(day_number: int, success: bool, final_wallet: int, quota: int) -> void:
	var snapshot := _build_report_snapshot(day_number, success, final_wallet, quota)
	_report_snapshot = snapshot
	_report_data_is_ready = true
	report_data_ready.emit()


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
	var best_win: Dictionary = {}
	var worst_loss: Dictionary = {}
	for event: Dictionary in _events:
		var net := int(event.get("net", 0))
		if net > int(best_win.get("net", 0)):
			best_win = event
		elif net < int(worst_loss.get("net", 0)):
			worst_loss = event
	var featured_events: Array[Dictionary] = []
	if not best_win.is_empty():
		var win := best_win.duplicate(true)
		win["headline"] = "THE HOUSE NOTICED"
		featured_events.append(win)
	if not worst_loss.is_empty():
		var loss := worst_loss.duplicate(true)
		loss["headline"] = "A PAINFUL DONATION"
		featured_events.append(loss)
	var highlights: Array[String] = []
	if featured_events.is_empty():
		highlights.append("NO SETTLED WAGERS. A FINANCIALLY RESPONSIBLE BUNCH.")
	var quota_delta := final_wallet - quota
	var margin_text := "AHEAD BY %s" % _money(quota_delta) if quota_delta >= 0 else "SHORT BY %s" % _money(absi(quota_delta))
	highlights.append("QUOTA %s — FINAL WALLET %s / TARGET %s (%s)" % ["REACHED" if success else "MISSED", _money(final_wallet), _money(quota), margin_text])
	var run_manager: Node = get_node_or_null("/root/RunManager")
	var continuation_used := is_instance_valid(run_manager) and bool(run_manager.get("continuation_used"))
	var game_over := not success and continuation_used
	if day_number == 10 and success:
		highlights.append("DEBT SETTLED. CONTRACT FULFILLED. THE HOUSE HAS NOTHING LEFT TO SAY.")
	elif not success and not continuation_used:
		var starting_wallet := int(_day_manager.get("starting_wallet")) if is_instance_valid(_day_manager) else 0
		var house_advance := ceili(float(starting_wallet) * 0.5)
		var continuation_destination := "A DAY 10 REPLAY" if day_number == 10 else "TOMORROW"
		highlights.append("THE HOUSE IS EXTENDING YOUR CREDIT. +%s FOR %s — 50%% OF TODAY'S OPENING WALLET. DON'T FAIL THEM AGAIN." % [_money(house_advance), continuation_destination])
	elif game_over:
		highlights.append("THE HOUSE ALREADY GAVE YOU A CHANCE. NO FURTHER CREDIT. CONTRACT TERMINATED.")
	return {"day": day_number, "success": success, "game_over": game_over, "wallet": final_wallet, "quota": quota, "players": players, "events": featured_events, "highlights": highlights}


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
	await get_tree().create_timer(0.9).timeout
	if not _report_running:
		return
	var left_tween := create_tween()
	left_tween.set_parallel(true)
	left_tween.tween_property(_left_column, "anchor_left", 0.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	left_tween.tween_property(_left_column, "anchor_right", 0.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	left_tween.tween_property(_left_column, "offset_left", 42.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	left_tween.tween_property(_left_column, "offset_right", 492.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	left_tween.tween_property(_left_column, "offset_top", 145.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	left_tween.tween_property(_left_column, "offset_bottom", 480.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await left_tween.finished
	if not _report_running:
		return
	var stagger := 0.0
	for child: Control in _left_column.get_children():
		child.modulate.a = 0.0
		child.position.x -= 16.0
		child.scale = Vector2(0.985, 0.985)
		var item_tween := create_tween().set_parallel(true)
		item_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		item_tween.tween_property(child, "modulate:a", 1.0, 0.38).set_delay(stagger)
		item_tween.tween_property(child, "position:x", child.position.x + 16.0, 0.55).set_delay(stagger)
		item_tween.tween_property(child, "scale", Vector2.ONE, 0.55).set_delay(stagger)
		stagger += 0.11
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


func present_for_transition() -> void:
	if multiplayer.is_server():
		if _report_pending and not _report_data_is_ready:
			await report_data_ready
		if _report_data_is_ready:
			if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
				_rpc_start_report(_report_snapshot)
			else:
				rpc("_rpc_start_report", _report_snapshot)
			_report_data_is_ready = false
	else:
		if not _report_running:
			await report_started
	if _report_running:
		await report_completed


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
	_subtitle = _make_label("DAILY PERFORMANCE REPORT", 12, COLOR_MUTED, true)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.anchor_left = 0
	_subtitle.anchor_right = 1
	_subtitle.offset_top = 272
	_subtitle.offset_bottom = 294
	layout.add_child(_subtitle)
	_left_column = VBoxContainer.new()
	_left_column.anchor_left = 0.5
	_left_column.anchor_right = 0.5
	_left_column.offset_left = -310.0
	_left_column.offset_top = 170.0
	_left_column.offset_right = 310.0
	_left_column.offset_bottom = 560.0
	_left_column.modulate.a = 0.0
	_left_column.add_theme_constant_override("separation", 18)
	layout.add_child(_left_column)
	for event_value: Variant in _report_snapshot.get("events", []):
		var event: Dictionary = event_value
		var net := int(event.get("net", 0))
		var player_color := Color.from_string(str(event.get("color", "ffffff")), Color.WHITE)
		var money_color := Color("#58D68D") if net > 0 else Color("#FF6268")
		var money_text := "+%s" % _money(net) if net > 0 else "-%s" % _money(absi(net))
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 78)
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(0.055, 0.068, 0.083, 0.94)
		card_style.border_color = player_color.darkened(0.18)
		card_style.border_width_left = 3
		card_style.border_width_top = 1
		card_style.border_width_right = 1
		card_style.border_width_bottom = 1
		card_style.corner_radius_top_left = 3
		card_style.corner_radius_top_right = 3
		card_style.corner_radius_bottom_left = 3
		card_style.corner_radius_bottom_right = 3
		card_style.content_margin_left = 14
		card_style.content_margin_right = 12
		card_style.content_margin_top = 8
		card_style.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", card_style)
		var card_text := RichTextLabel.new()
		card_text.bbcode_enabled = true
		card_text.fit_content = true
		card_text.scroll_active = false
		card_text.custom_minimum_size.y = 58
		card_text.add_theme_font_size_override("normal_font_size", 13)
		card_text.add_theme_font_size_override("bold_font_size", 13)
		card_text.text = "[color=#AAB3BF][b]%s[/b][/color]     [color=%s][b]%s[/b][/color]\n[color=#%s][b]%s[/b][/color]   [color=#AAB3BF]%s[/color]" % [str(event.get("headline", "TABLE NEWS")), money_color.to_html(false), money_text, player_color.to_html(false), str(event.get("name", "PLAYER")).to_upper(), str(event.get("table", "CASINO"))]
		card.add_child(card_text)
		_left_column.add_child(card)
	for item: String in _report_snapshot.get("highlights", []):
		var notice_color := COLOR_GOLD if item.contains("THE HOUSE IS EXTENDING") else Color("#FF6268") if item.contains("CONTRACT TERMINATED") else COLOR_TEXT
		var notice := _make_label(item, 12, notice_color, true)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.custom_minimum_size.y = 58 if item.contains("THE HOUSE") else 48
		_left_column.add_child(notice)
	var verdict_text := "CONTRACT FULFILLED" if bool(_report_snapshot.get("success", false)) and int(_report_snapshot.get("day", 0)) == 10 else "QUOTA CLEARED" if bool(_report_snapshot.get("success", false)) else "GAME OVER" if bool(_report_snapshot.get("game_over", false)) else "QUOTA MISSED"
	var verdict_color := COLOR_GOLD if bool(_report_snapshot.get("success", false)) else Color("#FF6268")
	var verdict := _make_label("RESULT: %s" % verdict_text, 16, verdict_color, true)
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_column.add_child(verdict)
	var wallet_line := _make_label("WALLET  %s     QUOTA  %s" % [_money(int(_report_snapshot.get("wallet", 0))), _money(int(_report_snapshot.get("quota", 0)))], 13, COLOR_TEXT, false)
	wallet_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_column.add_child(wallet_line)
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
	var series: Array = []
	var draw_progress := 0.0
	var drawing := false

	func begin_draw() -> void:
		draw_progress = 0.0
		drawing = true
		set_process(true)

	func _process(delta: float) -> void:
		if drawing:
			draw_progress = minf(1.0, draw_progress + delta * 0.48)
			queue_redraw()
			if draw_progress >= 1.0:
				drawing = false
				set_process(false)

	func _draw() -> void:
		var plot := Rect2(Vector2(30, 18), size - Vector2(48, 58))
		draw_rect(plot, Color(0.025, 0.035, 0.048), true)
		draw_line(Vector2(plot.position.x, plot.position.y + plot.size.y * 0.5), Vector2(plot.end.x, plot.position.y + plot.size.y * 0.5), Color(0.45, 0.47, 0.5, 0.6), 1.0)
		for step in range(1, 4):
			var y := plot.position.y + plot.size.y * float(step) / 4.0
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(0.28, 0.31, 0.35, 0.35), 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(0, plot.position.y + 5), "NET", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GRAPH_MUTED)
		var legend_y := plot.end.y + 18.0
		var legend_x := plot.position.x
		for player_value: Variant in series:
			var player: Dictionary = player_value
			var color := Color.from_string(str(player.get("color", "ffffff")), Color.WHITE)
			var points: Array = player.get("points", [0])
			var max_abs := 1.0
			for other_player_value: Variant in series:
				var other_player: Dictionary = other_player_value
				for point_value: Variant in other_player.get("points", [0]):
					max_abs = maxf(max_abs, absf(float(point_value)))
			var path := PackedVector2Array()
			for index in range(points.size()):
				var x := plot.position.x + plot.size.x * float(index) / float(maxi(1, points.size() - 1))
				var y := plot.position.y + plot.size.y * (0.5 - float(points[index]) / (max_abs * 1.15))
				path.append(Vector2(x, clampf(y, plot.position.y, plot.end.y)))
			var visible_count := maxi(2, ceili(float(path.size() - 1) * draw_progress) + 1)
			var partial := PackedVector2Array()
			for index in range(mini(visible_count, path.size())):
				partial.append(path[index])
			if partial.size() >= 2:
				draw_polyline(partial, color, 2.5, true)
				var endpoint: Vector2 = partial[partial.size() - 1]
				draw_circle(endpoint, 3.5, color)
				var final_total := int(player.get("total", 0))
				draw_string(ThemeDB.fallback_font, endpoint + Vector2(-56, -9), _format_net(final_total), HORIZONTAL_ALIGNMENT_RIGHT, 54, 10, color)
			if legend_x + 160 > size.x:
				legend_x = plot.position.x
				legend_y += 18
			draw_circle(Vector2(legend_x + 4, legend_y - 4), 4, color)
			draw_string(ThemeDB.fallback_font, Vector2(legend_x + 14, legend_y), str(player.get("name", "PLAYER")), HORIZONTAL_ALIGNMENT_LEFT, 145, 10, GRAPH_TEXT)
			legend_x += 160

	func _format_net(amount: int) -> String:
		var digits := str(absi(amount))
		var grouped := ""
		while digits.length() > 3:
			grouped = "," + digits.substr(digits.length() - 3, 3) + grouped
			digits = digits.substr(0, digits.length() - 3)
		grouped = digits + grouped
		return ("-" if amount < 0 else "+") + "$" + grouped
