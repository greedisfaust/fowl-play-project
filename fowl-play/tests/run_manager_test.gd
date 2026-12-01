## Offline tests for the persistent RunManager autoload.
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manager: Node = root.get_node_or_null("RunManager")
	if manager == null:
		_finish(false, "RunManager autoload was not registered.")
		return

	var transition_source: Node = Node.new()
	transition_source.add_user_signal("world_changed", [
		{"name": "previous_world", "type": TYPE_INT},
		{"name": "current_world", "type": TYPE_INT},
	])
	manager.call("bind_main_controller", transition_source)

	var start_result: Dictionary = manager.call("begin_new_run")
	if not bool(start_result.get("ok", false)):
		_finish(false, "A new run should begin successfully: %s" % str(start_result.get("reason", "")))
		return
	var wallet: Node = root.get_node_or_null("CasinoWallet")
	if not is_instance_valid(wallet):
		_finish(false, "CasinoWallet autoload should be available.")
		return
	var wallet_snapshot: Dictionary = wallet.call("get_snapshot")
	if not bool(wallet_snapshot.get("run_active", false)) or int(wallet_snapshot.get("initial_balance", -1)) != 1000 or int(wallet_snapshot.get("available_balance", -1)) != 1000:
		_finish(false, "A fresh run should initialize the wallet ledger and available balance to 1,000.")
		return
	var snapshot: Dictionary = manager.call("get_snapshot")
	if not bool(snapshot.get("run_active", false)) or int(snapshot.get("current_day", 0)) != 1 or int(snapshot.get("phase", -1)) != 1:
		_finish(false, "A new run should start active on Day 1 in the Apartment.")
		return

	if int(manager.call("get_departure_destination", 0)) != 1:
		_finish(false, "Apartment departure should lead to the Casino.")
		return
	if int(manager.call("get_departure_destination", 2)) != -1:
		_finish(false, "The Apartment phase should reject a departure from an invalid world ID.")
		return
	transition_source.emit_signal("world_changed", 0, 1)
	var day_manager: Node = root.get_node_or_null("CasinoDayManager")
	if not is_instance_valid(day_manager):
		_finish(false, "CasinoDayManager should be available after Casino arrival.")
		return
	var day_start_result: Dictionary = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)):
		_finish(false, "The first player disembarking should start Day 1: %s" % str(day_start_result.get("reason", "")))
		return
	if int(manager.call("get_snapshot").get("phase", -1)) != 2:
		_finish(false, "Completing Apartment to Casino should advance the phase.")
		return

	snapshot = manager.call("get_snapshot")
	if int(snapshot.get("phase", -1)) != 2 or int(snapshot.get("current_day", 0)) != 1:
		_finish(false, "Entering the Casino should preserve Day 1 and set the Casino phase.")
		return
	if int(manager.call("get_departure_destination", 1)) != -1:
		_finish(false, "Casino departure must remain locked until quota/deadline logic allows it.")
		return
	if not bool(manager.call("set_casino_departure_allowed", true)):
		_finish(false, "The host should be able to unlock Casino departure during the Casino phase.")
		return
	if int(manager.call("get_departure_destination", 1)) != 0:
		_finish(false, "An unlocked Casino departure should return to the Apartment for the Rest phase.")
		return
	if not bool(day_manager.get("day_active")):
		_finish(false, "Day 1 casino state should be active before its deadline is simulated.")
		return
	day_manager.call("advance_day_timer", 300.0, 1000)
	if bool(day_manager.get("day_active")) or not bool(day_manager.get("day_result_recorded")):
		_finish(false, "Simulating the deadline should close Day 1 before entering Rest.")
		return
	transition_source.emit_signal("world_changed", 1, 0)
	snapshot = manager.call("get_snapshot")
	if int(snapshot.get("phase", -1)) != 3:
		_finish(false, "Completing Casino to Apartment should advance into the Rest phase.")
		return
	if not bool(snapshot.get("continuation_used", false)) or int(snapshot.get("continuation_loan_amount", 0)) != 500:
		_finish(false, "The first failed quota should consume the one-time 50% House continuation.")
		return
	wallet_snapshot = wallet.call("get_snapshot")
	if int(wallet_snapshot.get("available_balance", 0)) != 1500:
		_finish(false, "The House continuation should be added to the remaining shared wallet.")
		return
	if int(manager.call("get_departure_destination", 0)) != 1:
		_finish(false, "Apartment Rest-phase departure should lead to the next Casino day.")
		return
	transition_source.emit_signal("world_changed", 0, 1)
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)):
		_finish(false, "The first player disembarking should start Day 2.")
		return
	if int(manager.call("get_snapshot").get("current_day", 0)) != 2:
		_finish(false, "Completing Apartment Rest phase to Casino should advance the day.")
		return

	snapshot = manager.call("get_snapshot")
	if int(snapshot.get("current_day", 0)) != 2 or int(snapshot.get("phase", -1)) != 2:
		_finish(false, "Returning from the Apartment Rest phase should begin Day 2 in the Casino.")
		return
	if not bool(day_manager.get("day_active")) or int(day_manager.get("starting_wallet")) != 1500 or int(day_manager.get("daily_quota")) != 2670:
		_finish(false, "Day 2 should start with the continued wallet and recalculate its quota.")
		return
	day_manager.call("advance_day_timer", 300.0, 2670)
	transition_source.emit_signal("world_changed", 1, 0)
	if int(manager.call("get_snapshot").get("phase", -1)) != 3:
		_finish(false, "A successful Day 2 should enter the Apartment Rest phase.")
		return
	transition_source.emit_signal("world_changed", 0, 1)
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)):
		_finish(false, "The first player disembarking should start Day 3.")
		return
	if int(manager.call("get_snapshot").get("current_day", 0)) != 3:
		_finish(false, "A successful Day 2 should advance the next Casino day to Day 3.")
		return
	var repeated_start: Dictionary = manager.call("begin_new_run")
	if bool(repeated_start.get("ok", false)):
		_finish(false, "A second run must not overwrite an active run.")
		return

	if not bool(day_manager.get("day_active")) or int(day_manager.get("day_number")) != 3:
		_finish(false, "The Day 2 casino state should be active before session cleanup is tested.")
		return

	var reset_ok: bool = bool(manager.call("reset_for_session_end"))
	if not reset_ok:
		_finish(false, "RunManager should permit local reset after the network session ends.")
		return
	snapshot = manager.call("get_snapshot")
	if bool(snapshot.get("run_active", true)) or int(snapshot.get("current_day", -1)) != 0 or int(snapshot.get("phase", -1)) != 0:
		_finish(false, "Session reset should return progression to IDLE with no active day.")
		return
	var wallet_after_reset: Dictionary = wallet.call("get_snapshot")
	if bool(wallet_after_reset.get("run_active", true)) or int(wallet_after_reset.get("available_balance", -1)) != 0:
		_finish(false, "Session reset should clear the local wallet ledger.")
		return
	if bool(day_manager.get("day_active")) or int(day_manager.get("day_number")) != 0:
		_finish(false, "Session reset should clear the local casino-day state.")
		return

	# A zero shared wallet unlocks early return; the failed day uses the one-time House continuation.
	fresh_run = manager.call("begin_new_run")
	if not bool(fresh_run.get("ok", false)):
		_finish(false, "A fresh run should be available for the bankruptcy departure test.")
		return
	manager.call("_publish_state", true, 1, 2, false)
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)):
		_finish(false, "The bankruptcy test day should start.")
		return
	var bankruptcy_round: String = "bankruptcy_round"
	var open_bankruptcy_round: Dictionary = wallet.call("open_round", "bankruptcy_test", bankruptcy_round)
	if not bool(open_bankruptcy_round.get("ok", false)):
		_finish(false, "The bankruptcy test should open a wallet round.")
		return
	var reserve_bankruptcy: Dictionary = wallet.call("reserve_wager", multiplayer.get_unique_id(), "bankruptcy_test", bankruptcy_round, 1000)
	if not bool(reserve_bankruptcy.get("ok", false)):
		_finish(false, "The bankruptcy test should reserve the complete wallet.")
		return
	var bankruptcy_wager_id: String = str(reserve_bankruptcy.get("wager_id", ""))
	if not bool(wallet.call("lock_round", "bankruptcy_test", bankruptcy_round).get("ok", false)):
		_finish(false, "The bankruptcy test wager should lock.")
		return
	if not bool(wallet.call("settle_round", "bankruptcy_test", bankruptcy_round, {bankruptcy_wager_id: 0}).get("ok", false)):
		_finish(false, "The bankruptcy test wager should settle with no return.")
		return
	day_manager.call("advance_day_timer", 1.0, 0)
	if int(manager.call("get_departure_destination", 1)) != 0:
		_finish(false, "An empty, fully settled shared wallet should unlock the Casino elevator before the five-minute deadline.")
		return
	var bankruptcy_departure: Dictionary = day_manager.call("finish_early_departure")
	if not bool(bankruptcy_departure.get("ok", false)):
		_finish(false, "An empty wallet should record an early failed day.")
		return
	if not bool(manager.call("complete_world_transition", 1, 0)):
		_finish(false, "The bankruptcy return should resolve through normal Apartment progression.")
		return
	snapshot = manager.call("get_snapshot")
	if not bool(snapshot.get("continuation_used", false)) or int(snapshot.get("continuation_loan_amount", 0)) != 500:
		_finish(false, "The House should still grant its one-time 50% opening-wallet advance after bankruptcy.")
		return
	manager.call("reset_for_session_end")

	# Day 10 failure uses the continuation to replay Day 10 once, then a second
	# failed attempt ends the run instead of creating a Day 11.
	var fresh_run: Dictionary = manager.call("begin_new_run")
	if not bool(fresh_run.get("ok", false)):
		_finish(false, "A fresh run should be available after session cleanup.")
		return
	manager.call("_publish_state", true, 10, 2, false)
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)) or not bool(day_manager.get("day_active")) or int(day_manager.get("day_number")) != 10:
		_finish(false, "The Day 10 test phase should initialize the Day 10 timer.")
		return
	day_manager.call("advance_day_timer", 300.0, 1000)
	if not bool(manager.call("complete_world_transition", 1, 0)):
		_finish(false, "The first failed Day 10 should be allowed to use the continuation.")
		return
	snapshot = manager.call("get_snapshot")
	if int(snapshot.get("phase", -1)) != 3 or not bool(snapshot.get("repeat_day_after_rest", false)):
		_finish(false, "The first Day 10 failure should schedule one Day 10 replay.")
		return
	if int(manager.call("get_departure_destination", 0)) != 1:
		_finish(false, "The Day 10 replay must permit returning from the Apartment.")
		return
	if not bool(manager.call("complete_world_transition", 0, 1)):
		_finish(false, "The House continuation should successfully restart Day 10.")
		return
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)):
		_finish(false, "The first player disembarking should start the replayed Day 10.")
		return
	if not bool(day_manager.get("day_active")) or int(day_manager.get("day_number")) != 10 or int(day_manager.get("starting_wallet")) != 1500:
		_finish(false, "The replayed Day 10 should restart its timer using the continued wallet.")
		return
	day_manager.call("advance_day_timer", 300.0, 1500)
	if not bool(manager.call("complete_world_transition", 1, 0)):
		_finish(false, "The second failed Day 10 should still complete the return transition.")
		return
	if int(manager.call("get_snapshot").get("phase", -1)) != 6:
		_finish(false, "A second failed quota after the continuation is used must end the run.")
		return
	manager.call("reset_for_session_end")

	# A successful Day 10 ends the contract without a Day 11.
	fresh_run = manager.call("begin_new_run")
	if not bool(fresh_run.get("ok", false)):
		_finish(false, "A new run should start after the failed run is reset.")
		return
	manager.call("_publish_state", true, 10, 2, false)
	day_start_result = day_manager.call("start_casino_day_after_disembark")
	if not bool(day_start_result.get("ok", false)) or not bool(day_manager.get("day_active")) or int(day_manager.get("day_number")) != 10:
		_finish(false, "The successful Day 10 test should initialize correctly.")
		return
	day_manager.call("advance_day_timer", 300.0, 2200)
	if not bool(manager.call("complete_world_transition", 1, 0)):
		_finish(false, "Successful Day 10 should complete its final transition.")
		return
	if int(manager.call("get_snapshot").get("phase", -1)) != 4:
		_finish(false, "Successful Day 10 should mark the contract fulfilled.")
		return
	if int(manager.call("get_departure_destination", 0)) != -1:
		_finish(false, "A fulfilled contract must not start Day 11.")
		return
	manager.call("reset_for_session_end")

	transition_source.free()
	_finish(true, "Day 1 continuation loan, carried wallet and Day 2 quota, Day 10 replay/game over, Day 10 victory, and session cleanup")


func _finish(passed: bool, message: String) -> void:
	if passed:
		print("RUN MANAGER PASS: %s" % message)
		quit(0)
	else:
		push_error("RUN MANAGER FAIL: %s" % message)
		quit(1)
