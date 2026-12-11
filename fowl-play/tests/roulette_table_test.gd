## Roulette integration checks for separate bettor wagers and the shared BaseTable lifecycle.
extends SceneTree

const TableScript = preload("res://casino/tables/roulette/roulette_table.gd")
const VisualScript = preload("res://casino/tables/roulette/roulette_visual_builder.gd")
const Rules = preload("res://casino/tables/roulette/roulette_rules.gd")

var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wallet: Node = root.get_node("CasinoWallet")
	_check_result(wallet.call("begin_run", 1000), true, "Initialize wallet for Roulette settlement test")
	_test_multiple_independent_bets(wallet)
	_test_spin_start_clears_selected_chip_values(wallet)
	_test_round_cancellation_clears_selected_chip_values(wallet)
	_test_departure_refunds(wallet)
	_test_day_end_void_refund(wallet)
	if _failed:
		push_error("ROULETTE TABLE FAIL")
		quit(1)
		return
	print("ROULETTE TABLE PASS")
	quit(0)


func _test_multiple_independent_bets(wallet: Node) -> void:
	var table: Node3D = _create_table("roulette_multi_test")
	for peer_id: int in [1, 2, 3]:
		_check_result(table.call("enter_proximity", peer_id), true, "Peer %d enters Roulette proximity" % peer_id)
	_check_result(table.call("set_selected_wager", 1, 100), true, "Peer 1 selects a $100 chip value")
	_check_result(table.call("place_bet", "straight_17", 1), true, "Peer 1 places a straight-up bet on 17")
	_check_result(table.call("place_bet", "red", 1), true, "Peer 1 places a second independent bet on red")
	_check_result(table.call("set_selected_wager", 2, 100), true, "Peer 2 selects a $100 chip value")
	_check_result(table.call("place_bet", "black", 2), true, "Peer 2 places an independent bet on black")
	var wagers: Array[Dictionary] = table.call("get_round_wagers")
	_check(wagers.size() == 3, "Three physical placements create three separate wallet wagers")
	var wager_ids: Dictionary = {}
	for wager: Dictionary in wagers:
		wager_ids[str(wager.get("wager_id", ""))] = true
	_check(wager_ids.size() == 3, "Every placement receives a unique wager ID")
	_check(int(wallet.call("get_snapshot").get("available_balance", 0)) == 700, "Every placement immediately reserves its own stake")
	_check_result(table.call("start_round", 3), true, "A nearby non-bettor can start and lock the shared round")
	var locked_wagers: Array[Dictionary] = table.call("get_round_wagers")
	_check(locked_wagers.size() == 3, "All player wagers remain in the same shared round")
	for wager: Dictionary in locked_wagers:
		_check(str(wager.get("status", "")) == "locked", "Starting locks every reserved Roulette wager")
	var payouts: Dictionary = Rules.calculate_round_payouts(locked_wagers, 19)
	_check(payouts.size() == 3, "One physical result calculates every independent wager")
	var straight_id: String = ""
	var red_id: String = ""
	var black_id: String = ""
	for wager: Dictionary in locked_wagers:
		var payload: Dictionary = wager.get("payload", {})
		match str(payload.get("bet_type", "")):
			"straight": straight_id = str(wager.get("wager_id", ""))
			"red": red_id = str(wager.get("wager_id", ""))
			"black": black_id = str(wager.get("wager_id", ""))
	_check(int(payouts.get(straight_id, -1)) == 0, "Straight-up wager on 17 loses when the wheel lands on 19")
	_check(int(payouts.get(red_id, 0)) == 200, "Red bet wins independently on red 19")
	_check(int(payouts.get(black_id, -1)) == 0, "Black bet loses independently on red 19")
	_check_result(table.call("settle_round", payouts), true, "The shared Roulette round settles atomically")
	_check(int(wallet.call("get_snapshot").get("available_balance", 0)) == 900, "Wallet receives the sum of the winning independent gross returns")
	_check(int(table.get("state")) == 0 and str(table.get("current_round_id")) == "", "Settled Roulette round returns to IDLE")
	var visuals: Node = table.get("visuals") as Node
	table.free()
	if is_instance_valid(visuals):
		visuals.free()


func _test_spin_start_clears_selected_chip_values(wallet: Node) -> void:
	_check_result(wallet.call("begin_run", 1000), true, "Reset wallet for replicated spin-start test")
	var table: Node3D = _create_table("roulette_spin_sync_test")
	_check_result(table.call("enter_proximity", 1), true, "Player enters replicated spin-start test table")
	_check_result(table.call("set_selected_wager", 1, 100), true, "Player selects a chip value before the spin")
	_check(int(table.call("get_selected_wager", 1)) == 100, "Selected chip value is present before spin-start replication")
	# Call the authority RPC handler directly to exercise the client-side state transition.
	table.call("_rpc_begin_spin", 1)
	_check(bool(table.get("_spinning")), "Replicated spin-start marks the client table as spinning")
	_check(int(table.call("get_selected_wager", 1)) == 0, "Replicated spin-start clears stale selected chip values")
	var visuals: Node = table.get("visuals") as Node
	table.free()
	if is_instance_valid(visuals):
		visuals.free()


func _test_round_cancellation_clears_selected_chip_values(wallet: Node) -> void:
	_check_result(wallet.call("begin_run", 1000), true, "Reset wallet for round-cancellation selection test")
	var table: Node3D = _create_table("roulette_cancel_sync_test")
	_check_result(table.call("enter_proximity", 1), true, "Player enters round-cancellation test table")
	_check_result(table.call("set_selected_wager", 1, 100), true, "Player selects a chip value before the round")
	table.set("_replicated_bet_count", 1)
	# A new round's visual reset must not erase the player's keypad selection.
	table.call("_rpc_clear_round_visuals", false)
	_check(int(table.call("get_selected_wager", 1)) == 100, "Starting a fresh open round preserves selected chip value")
	# A true cancellation must clear that stale selection on clients.
	table.call("_rpc_clear_round_visuals", true)
	_check(int(table.call("get_selected_wager", 1)) == 0, "Cancelled round clears selected chip value")
	_check(int(table.get("_replicated_bet_count")) == 0, "Cancelled round resets replicated wager count")
	var visuals: Node = table.get("visuals") as Node
	table.free()
	if is_instance_valid(visuals):
		visuals.free()


func _test_departure_refunds(wallet: Node) -> void:
	_check_result(wallet.call("begin_run", 1000), true, "Reset wallet for proximity-refund test")
	var table: Node3D = _create_table("roulette_departure_test")
	for peer_id: int in [1, 2]:
		_check_result(table.call("enter_proximity", peer_id), true, "Peer %d enters refund test table" % peer_id)
	_check_result(table.call("set_selected_wager", 1, 100), true, "Peer 1 selects a chip value")
	_check_result(table.call("place_bet", "straight_17", 1), true, "Peer 1 reserves their first bet")
	_check_result(table.call("place_bet", "red", 1), true, "Peer 1 reserves their second bet")
	_check_result(table.call("set_selected_wager", 2, 100), true, "Peer 2 selects a chip value")
	_check_result(table.call("place_bet", "black", 2), true, "Peer 2 reserves their own bet")
	_check_result(table.call("exit_proximity", 1), true, "Peer 1 leaving before the spin refunds their reserved bets")
	_check(int(wallet.call("get_snapshot").get("available_balance", 0)) == 900, "Only peer 1's two $100 bets are refunded")
	var remaining: Array[Dictionary] = table.call("get_round_wagers")
	_check(remaining.size() == 3, "Wallet ledger retains all three original wager records")
	var reserved_count: int = 0
	for wager: Dictionary in remaining:
		if str(wager.get("status", "")) == "reserved":
			reserved_count += 1
			_check(int(wager.get("peer_id", 0)) == 2, "Only the remaining player's wager stays reserved")
	_check(reserved_count == 1, "Both departing-player bets are refunded while peer 2's bet remains open")
	_check_result(table.call("cancel_open_round"), true, "Cancelling the unstarted round refunds the remaining bet")
	_check(int(wallet.call("get_snapshot").get("available_balance", 0)) == 1000, "All unstarted Roulette funds are safely refunded")
	var visuals: Node = table.get("visuals") as Node
	table.free()
	if is_instance_valid(visuals):
		visuals.free()


func _test_day_end_void_refund(wallet: Node) -> void:
	_check_result(wallet.call("begin_run", 1000), true, "Reset wallet for day-end void test")
	var table: Node3D = _create_table("roulette_day_end_test")
	_check_result(table.call("enter_proximity", 1), true, "Player enters day-end test table")
	_check_result(table.call("set_selected_wager", 1, 100), true, "Player selects a chip value")
	_check_result(table.call("place_bet", "red", 1), true, "Player reserves a red bet")
	_check_result(table.call("start_round", 1), true, "Player starts the round and locks the wager")
	table.set("_spin_serial", 1)
	table.set("_spinning", true)
	table.call("_on_auto_resolution_requested", "roulette_day_end_test", str(table.get("current_round_id")), "early_departure")
	_check(int(wallet.call("get_snapshot").get("available_balance", 0)) == 1000, "Day-end cleanup synchronously refunds every locked Roulette stake")
	_check(int(table.get("state")) == 0 and not bool(table.get("_spinning")), "Voided day-end round returns to IDLE")
	_check(int(table.get("_last_result_number")) == -1, "Day-end void does not invent a physical winning number")
	var histogram: Array = table.get("_result_histogram")
	var result_count: int = 0
	for count: int in histogram:
		result_count += count
	_check(result_count == 0, "Voided round does not contaminate physical outcome distribution")
	var visuals: Node = table.get("visuals") as Node
	table.free()
	if is_instance_valid(visuals):
		visuals.free()


func _create_table(test_table_id: String) -> Node3D:
	var table: Node3D = TableScript.new()
	table.set("table_id", test_table_id)
	table.set("game_id", "roulette")
	root.add_child(table)
	var visuals: Node3D = VisualScript.new()
	var anchors: Array[Node3D] = []
	for spot_id: String in ["straight_17", "red", "black"]:
		var anchor: Node3D = Node3D.new()
		anchor.name = spot_id
		visuals.add_child(anchor)
		anchors.append(anchor)
	var spots: Array[Dictionary] = [
		{"spot_id": "straight_17", "bet_type": &"straight", "selection": 17, "anchor": anchors[0], "interactable": null},
		{"spot_id": "red", "bet_type": &"red", "selection": null, "anchor": anchors[1], "interactable": null},
		{"spot_id": "black", "bet_type": &"black", "selection": null, "anchor": anchors[2], "interactable": null},
	]
	visuals.set("bet_spots", spots)
	table.set("visuals", visuals)
	table.set("_visuals_ready", true)
	return table


func _check_result(result: Dictionary, expected_ok: bool, label: String) -> void:
	_check(bool(result.get("ok", false)) == expected_ok, "%s (%s)" % [label, str(result.get("reason", ""))])


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("Roulette table check failed: " + label)
