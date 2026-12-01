## Headless physical integration check: the authored ball must complete a real wheel spin.
extends SceneTree

const TABLE_SCENE: PackedScene = preload("res://casino/tables/roulette/roulette_table.tscn")
const RULES = preload("res://casino/tables/roulette/roulette_rules.gd")

var _failed: bool = false
var _containment_escape_detected: bool = false
var _containment_escape_trace: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wallet: Node = root.get_node("CasinoWallet")
	var begin_result: Dictionary = wallet.call("begin_run", 1000)
	_check(bool(begin_result.get("ok", false)), "Wallet initializes for physical spin")
	var table: Node3D = TABLE_SCENE.instantiate() as Node3D
	table.set("table_id", "roulette_physics_test")
	root.add_child(table)
	await process_frame
	await physics_frame
	_check(bool(table.get("_visuals_ready")), "Authored Roulette wheel and all betting positions bind")
	_check_result(table.call("enter_proximity", 1), "Test player enters Roulette range")
	_check_result(table.call("set_selected_wager", 1, 10), "Player selects a $10 chip")
	_check_result(table.call("place_bet", "red", 1), "Player places a red outside bet")
	var visuals: Node = table.get("visuals")
	var spin_rng: RandomNumberGenerator = visuals.get("_rng") as RandomNumberGenerator
	var test_seeds: Array[int] = [123456, 20261201, 424242]
	for spin_index: int in range(test_seeds.size()):
		if spin_index > 0:
			_check_result(table.call("set_selected_wager", 1, 10), "Player selects the next $10 chip")
			_check_result(table.call("place_bet", "red", 1), "Player places the next red outside bet")
		spin_rng.seed = test_seeds[spin_index]
		_check_result(table.call("start_spin", 1), "Player starts physical spin %d with seed %d" % [spin_index + 1, test_seeds[spin_index]])
		if not bool(table.get("_spinning")):
			_finish(table, false, "Physical spin %d did not start" % (spin_index + 1))
			return
				var spin_ball: RigidBody3D = visuals.get("ball") as RigidBody3D
		var initial_ball_position: Vector3 = spin_ball.global_position
		var initial_rotor_angle: float = float(visuals.call("get_rotor_angle"))
		_check(is_instance_valid(spin_ball) and spin_ball.visible and not spin_ball.freeze, "Spin %d visibly launches the physical roulette ball" % (spin_index + 1))
		_check(bool(visuals.call("is_spin_active")), "Spin %d starts the live rotor and ball physics" % (spin_index + 1))
		for launch_frame: int in range(12):
			await physics_frame
		_check(spin_ball.global_position.distance_to(initial_ball_position) > 0.005, "Spin %d physically moves the ball from its launch position" % (spin_index + 1))
		_check(absf(wrapf(float(visuals.call("get_rotor_angle")) - initial_rotor_angle, -PI, PI)) > 0.05, "Spin %d visibly rotates the wheel rotor" % (spin_index + 1))
		var terminal: Node = table.get("terminal_display")
		_check(bool(terminal.get("_presentation_override_active")) and str(terminal.get("_presentation_override_markup")).contains("BALL IN MOTION"), "Terminal shows the live roulette spin tracker")
		var maximum_frames: int = int(float(table.get("maximum_spin_seconds")) * float(Engine.physics_ticks_per_second)) + 120
		var containment_escape_detected: bool = false
		var containment_escape_trace: String = ""
		for frame_index: int in range(maximum_frames):
			if not bool(table.get("_spinning")):
				break
			await physics_frame
			var trace_ball: RigidBody3D = visuals.get("ball")
			var trace_rotor: Node3D = visuals.get("wheel_rotor")
			var trace_local: Vector3 = trace_rotor.to_local(trace_ball.global_position)
			var trace_radius: float = Vector2(trace_local.x, trace_local.z).length()
			if not containment_escape_detected and (trace_radius < 0.54 or trace_radius > 0.98 or trace_local.y < -0.02 or trace_local.y > 0.45):
				containment_escape_detected = true
				containment_escape_trace = "r=%.3f y=%.3f" % [trace_radius, trace_local.y]
			if frame_index % (Engine.physics_ticks_per_second * 2) == 0:
				print("ROULETTE PHYSICS SAMPLE: spin=%d t=%.1f local=%s speed=%.3f angular=%.3f rotor=%.3f stable=%.2f contacts=%d" % [spin_index + 1, float(frame_index) / float(Engine.physics_ticks_per_second), str(trace_local), trace_ball.linear_velocity.length(), trace_ball.angular_velocity.length(), float(visuals.get("rotor_angular_speed")), float(table.get("_stable_spin_seconds")), trace_ball.get_contact_count()])
		var result_number: int = int(table.get("_last_result_number"))
		var ball: RigidBody3D = visuals.get("ball")
		var rotor: Node3D = visuals.get("wheel_rotor")
		var ball_local: Vector3 = rotor.to_local(ball.global_position)
		var nearest_distance: float = INF
		var nearest_number: int = -1
		for pocket_index: int in range(visuals.get("pocket_anchors").size()):
			var anchor: Node3D = visuals.get("pocket_anchors")[pocket_index]
			var distance: float = ball_local.distance_to(rotor.to_local(anchor.global_position))
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_number = pocket_index
		print("ROULETTE PHYSICS TRACE: spin=%d ball_local=%s nearest=%d distance=%.4f velocity=%s angular=%s contacts=%d rotor_speed=%.4f" % [spin_index + 1, str(ball_local), nearest_number, nearest_distance, str(ball.linear_velocity), str(ball.angular_velocity), ball.get_contact_count(), float(visuals.get("rotor_angular_speed"))])
		_check(not containment_escape_detected, "Spin %d keeps the ball inside the wheel containment volume (%s)" % [spin_index + 1, containment_escape_trace])
		_check(RULES.is_valid_number(result_number), "Physical spin %d settles into one of the 37 European pockets" % (spin_index + 1))
		_check(not bool(table.get("_spinning")), "Physical spin %d resolves before the configured timeout" % (spin_index + 1))
		var histogram: Array = table.get("_result_histogram")
		var result_count: int = 0
		for count: int in histogram:
			result_count += int(count)
		_check(result_count == spin_index + 1, "Exactly one physical result is recorded for spin %d" % (spin_index + 1))
		var balance: int = int(wallet.call("get_snapshot").get("available_balance", 0))
		var maximum_delta: int = 10 * (spin_index + 1)
		_check(balance >= 1000 - maximum_delta and balance <= 1000 + maximum_delta, "Spin %d settles its $10 wager exactly once" % (spin_index + 1))

	_finish(table, not _failed, "three seeded physical ball spins")


func _check_result(result: Dictionary, label: String) -> void:
	_check(bool(result.get("ok", false)), "%s (%s)" % [label, str(result.get("reason", ""))])


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("ROULETTE PHYSICS FAIL: " + label)


func _finish(table: Node3D, passed: bool, label: String) -> void:
	if is_instance_valid(table):
		table.queue_free()
	if passed and not _failed:
		print("ROULETTE PHYSICS PASS: " + label)
		quit(0)
	else:
		push_error("ROULETTE PHYSICS FAIL: " + label)
		quit(1)
