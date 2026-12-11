## Headless contract checks for the daily report's settled-wager accounting.
extends SceneTree

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var report: Node = root.get_node_or_null("DayEndReportManager")
	var wallet: Node = root.get_node_or_null("CasinoWallet")
	var day_manager: Node = root.get_node_or_null("CasinoDayManager")
	if not is_instance_valid(report) or not is_instance_valid(wallet) or not is_instance_valid(day_manager):
		_finish(false, "Required report, wallet, or day-manager autoload is missing.")
		return

	var reset_result: Dictionary = wallet.call("begin_run", 1000)
	_check(bool(reset_result.get("ok", false)), "Wallet test run initializes")
	report.call("_on_day_state_changed", {"day_number": 1})
	var day_result: Dictionary = day_manager.call("begin_casino_day", 1, 1000)
	_check(bool(day_result.get("ok", false)), "Day 1 begins for report accounting")
	var round_result: Dictionary = wallet.call("open_round", "report_test", "round_1")
	_check(bool(round_result.get("ok", false)), "Report test round opens")
	var wager_result: Dictionary = wallet.call("reserve_wager", 1, "report_test", "round_1", 100)
	_check(bool(wager_result.get("ok", false)), "Report test wager is attributed to peer 1")
	var wager_id := str(wager_result.get("wager_id", ""))
	var lock_result: Dictionary = wallet.call("lock_round", "report_test", "round_1")
	_check(bool(lock_result.get("ok", false)), "Report test round locks")
	var payout_result: Dictionary = wallet.call("settle_round", "report_test", "round_1", {wager_id: 250})
	_check(bool(payout_result.get("ok", false)), "Report test wager settles")

	var snapshot: Dictionary = report.call("_build_report_snapshot", 1, false, 1150, 1750)
	var players: Array = snapshot.get("players", [])
	var host_player: Dictionary = {}
	for player_value: Variant in players:
		var player: Dictionary = player_value
		if int(player.get("peer_id", 0)) == 1:
			host_player = player
	_check(not host_player.is_empty(), "Report includes the host player")
	_check(int(host_player.get("total", 0)) == 150, "Report records gross return minus stake as net result")
	var points: Array = host_player.get("points", [])
	_check(points.size() == 2 and int(points[0]) == 0 and int(points[1]) == 150, "Report graph stores a cumulative series beginning at zero")
	var events: Array = snapshot.get("events", [])
	var announcements: Array = snapshot.get("announcements", [])
	_check(not announcements.is_empty(), "Daily report always has at least one House announcement")
	var has_ledger := false
	for announcement_value: Variant in announcements:
		var announcement: Dictionary = announcement_value
		if str(announcement.get("tag", "")) == "THE HOUSE'S LEDGER":
			has_ledger = true
	_check(has_ledger, "House commentary summarizes settled wagers even without table-specific callouts")
	var has_best_win := false
	for event_value: Variant in events:
		var event: Dictionary = event_value
		if int(event.get("net", 0)) == 150 and str(event.get("name", "")) != "" and str(event.get("color", "")).length() == 6:
			has_best_win = true
	_check(has_best_win, "House commentary preserves the winning player's identity and net result")

	report.set("_report_snapshot", snapshot)
	report.call("_build_report_ui")
	var bulletin: VBoxContainer = report.get("_left_column") as VBoxContainer
	var bulletin_scroll: ScrollContainer = report.get("_bulletin_scroll") as ScrollContainer
	var bulletin_content: VBoxContainer = report.get("_bulletin_content") as VBoxContainer
	var graph_control: Control = report.get("_graph") as Control
	var bulletin_heading: Label = bulletin.get_child(0) as Label if is_instance_valid(bulletin) and bulletin.get_child_count() > 0 else null
	_check(is_instance_valid(bulletin) and is_equal_approx(bulletin.anchor_left, 0.0) and bulletin.offset_left < 0.0, "House bulletin has a fixed left-side entrance position")
	_check(is_instance_valid(bulletin_heading) and bulletin_heading.text.begins_with("HOUSE BULLETIN"), "Daily report visibly labels the announcement column")
	_check(is_instance_valid(bulletin_scroll) and bulletin_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and bulletin_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "House bulletin clips overflow and scrolls vertically inside its fixed viewport")
	_check(is_instance_valid(bulletin_content) and bulletin_content.get_parent() == bulletin_scroll, "All announcement cards and report details stay inside the scrollable bulletin content")
	_check(is_instance_valid(graph_control) and is_equal_approx(graph_control.modulate.a, 0.0), "Line graph stays hidden until the House bulletin reveal completes")

	var streak_events: Array[Dictionary] = [
		{"peer_id": 1, "name": "HOST", "color": "FFFFFF", "table": "EGG PLINKO", "net": 20},
		{"peer_id": 1, "name": "HOST", "color": "FFFFFF", "table": "CLUCKPOT", "net": 30},
		{"peer_id": 1, "name": "HOST", "color": "FFFFFF", "table": "CHICKEN CROSS", "net": 40},
	]
	var streak_announcements: Array = report.call("_build_house_announcements", streak_events)
	var has_player_streak := false
	for announcement_value: Variant in streak_announcements:
		var announcement: Dictionary = announcement_value
		if str(announcement.get("tag", "")) == "UNUSUALLY HOT HAND" and str(announcement.get("text", "")).contains("HOST"):
			has_player_streak = true
	_check(has_player_streak, "Three consecutive wins produce player-specific commentary across different tables")

	var loss_events: Array[Dictionary] = [
		{"peer_id": 2, "name": "CLIENT", "color": "FF5555", "table": "EGG PLINKO", "net": -20},
		{"peer_id": 2, "name": "CLIENT", "color": "FF5555", "table": "CLUCKPOT", "net": -30},
		{"peer_id": 2, "name": "CLIENT", "color": "FF5555", "table": "CHICKEN CROSS", "net": -40},
	]
	var loss_announcements: Array = report.call("_build_house_announcements", loss_events)
	var has_player_loss_streak := false
	for announcement_value: Variant in loss_announcements:
		var announcement: Dictionary = announcement_value
		if str(announcement.get("tag", "")) == "THE HOUSE SEES A PATTERN" and str(announcement.get("text", "")).contains("CLIENT"):
			has_player_loss_streak = true
	_check(has_player_loss_streak, "Three consecutive losses produce player-specific House commentary")

	report.set("_combat_stats", {})
	report.set("_report_pending", true)
	report.call("_on_combat_knockdown", 1, 2)
	report.set("_report_pending", false)
	var captured_combat_stats: Dictionary = report.get("_combat_stats")
	_check(int(captured_combat_stats.get(1, {}).get("dealt", 0)) == 1 and int(captured_combat_stats.get(2, {}).get("received", 0)) == 1, "Host knockdown events attribute attacker and victim correctly")
	var empty_events: Array[Dictionary] = []
	report.set("_combat_stats", {1: {"dealt": 2, "received": 1}})
	var combat_announcements: Array = report.call("_build_house_announcements", empty_events)
	var has_combat_callout := false
	var has_knockdown_callout := false
	for announcement_value: Variant in combat_announcements:
		var announcement: Dictionary = announcement_value
		has_combat_callout = has_combat_callout or str(announcement.get("tag", "")) == "PUBLIC MENACE"
		has_knockdown_callout = has_knockdown_callout or str(announcement.get("tag", "")) == "GRAVITY'S FAVORITE"
	_check(has_combat_callout and has_knockdown_callout, "Combat report records knockdowns dealt and received")

	report.set("_combat_stats", {})
	var rare_observations: Array[String] = []
	# Four earlier assertions already generated four distinct observations;
	# consume the remaining eight from the same run without resetting history.
	for index: int in range(8):
		var rare_announcements: Array = report.call("_build_house_announcements", empty_events)
		for announcement_value: Variant in rare_announcements:
			var announcement: Dictionary = announcement_value
			if str(announcement.get("tag", "")) == "A RARE HOUSE OBSERVATION":
				rare_observations.append(str(announcement.get("text", "")))
	var rare_seen: Dictionary = {}
	for observation: String in rare_observations:
		rare_seen[observation] = true
	_check(rare_observations.size() == 8 and rare_seen.size() == 8, "Rare House commentary does not repeat across the remaining reports in a run")

	report.call("_on_day_state_changed", {"day_number": 0})
	report.call("_on_day_state_changed", {"day_number": 1})
	var cleared: Dictionary = report.call("_build_report_snapshot", 1, false, 1000, 1750)
	var cleared_players: Array = cleared.get("players", [])
	var cleared_total := 0
	for player_value: Variant in cleared_players:
		var cleared_player: Dictionary = player_value
		cleared_total += int(cleared_player.get("total", 0))
	_check(cleared_total == 0, "Fresh run/day reset clears prior report totals")
	var run_manager: Node = root.get_node_or_null("RunManager")
	if is_instance_valid(run_manager):
		day_manager.set("day_active", false)
		var set_day_result: Dictionary = run_manager.call("_debug_set_day", [10])
		_check(bool(set_day_result.get("ok", false)), "run_set_day accepts Day 10 for host testing")
		_check(int(run_manager.get("current_day")) == 10 and int(run_manager.get("phase")) == 1, "run_set_day starts Day 10 in the Apartment")
		var test_wallet: Dictionary = wallet.call("get_snapshot")
		_check(int(test_wallet.get("available_balance", 0)) == 1000, "run_set_day resets the shared wallet to $1,000")
		run_manager.set("phase", 4)
		var day_ten_success: Dictionary = report.call("_build_report_snapshot", 10, true, 2500, 2200)
		var success_text := ""
		for highlight_value: Variant in day_ten_success.get("highlights", []):
			success_text += str(highlight_value) + " "
		_check(success_text.contains("CONTRACT NULLIFIED"), "Successful Day 10 quota settlement nullifies the contract")
		report.set("_report_snapshot", day_ten_success)
		_check(bool(report.call("_is_final_contract_victory")), "Successful Day 10 report triggers the dedicated House ending")
		run_manager.set("continuation_used", true)
		run_manager.set("continuation_loan_amount", 500)
		run_manager.set("phase", 3)
		var first_day_ten_failure: Dictionary = report.call("_build_report_snapshot", 10, false, 1000, 2200)
		var first_failure_text := ""
		for highlight_value: Variant in first_day_ten_failure.get("highlights", []):
			first_failure_text += str(highlight_value) + " "
		_check(bool(first_day_ten_failure.get("extra_life_used", false)), "First failed day marks the extra life as consumed in the report snapshot")
		_check(not bool(first_day_ten_failure.get("game_over", true)), "First failed day does not show Game Over while the continuation is active")
		_check(first_failure_text.contains("EXTRA LIFE") and first_failure_text.contains("$500"), "First Day 10 failure reports the real House continuation advance")
		run_manager.set("phase", 6)
		var final_day_ten_failure: Dictionary = report.call("_build_report_snapshot", 10, false, 1000, 2200)
		var final_failure_text := ""
		for highlight_value: Variant in final_day_ten_failure.get("highlights", []):
			final_failure_text += str(highlight_value) + " "
		_check(bool(final_day_ten_failure.get("game_over", false)), "Second failed day enters the dedicated Game Over state")
		_check(final_failure_text.contains("YOUR CONTRACT REMAINS IN FORCE") and not final_failure_text.contains("CONTRACT TERMINATED"), "Second Day 10 failure keeps the unpaid contract active")
		run_manager.set("phase", 0)
		report.call("_on_day_finished", 10, false, 1000, 2200)
		report.call("_on_day_state_changed", {"day_number": 0})
		_check(bool(report.get("_report_pending")), "Terminal day reset preserves the pending end-of-day report")

	if _failed:
		quit(1)
		return
	print("DAY-END REPORT PASS: wager attribution, announcement sequencing data, player streaks, combat callouts, rare House lines, run_set_day, and day reset")
	quit(0)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("DAY-END REPORT FAIL: %s" % label)


func _finish(passed: bool, message: String) -> void:
	if passed:
		print("DAY-END REPORT PASS: %s" % message)
		quit(0)
	else:
		push_error("DAY-END REPORT FAIL: %s" % message)
		quit(1)
