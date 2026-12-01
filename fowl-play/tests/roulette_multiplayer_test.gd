## Two-process ENet integration check for host-authoritative Roulette replication.
extends SceneTree

const TABLE_SCENE: PackedScene = preload("res://casino/tables/roulette/roulette_table.tscn")

var _role: String = "host"
var _failed: bool = false


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--test-role="):
			_role = argument.trim_prefix("--test-role=")
	_run.call_deferred()


func _run() -> void:
	if _role != "host" and _role != "client":
		_finish(false, "role must be host or client")
		return
	var network: Node = root.get_node("Network")
	var wallet: Node = root.get_node("CasinoWallet")
	var wallet_result: Dictionary = wallet.call("begin_run", 1000)
	_check(bool(wallet_result.get("ok", false)), "Wallet initializes for network test")
	var table: Node3D = TABLE_SCENE.instantiate() as Node3D
	table.name = "RouletteTable"
	table.set("table_id", "roulette_network_test")
	root.add_child(table)
	await process_frame
	await physics_frame
	_check(bool(table.get("_visuals_ready")), "Authored Roulette scene binds before networking")
	if _failed:
		_finish(false, "scene setup failed")
		return
	if _role == "host":
		await _run_host(network, table, wallet)
	else:
		await _run_client(network, table)


func _run_host(network: Node, table: Node3D, wallet: Node) -> void:
	var start_error: int = int(network.call("start_host"))
	_check(start_error == OK, "Host starts ENet server")
	if _failed:
		_finish(false, "host startup failed")
		return
	var connected: bool = false
	for _frame: int in range(600):
		var peers: Array = network.get("connected_peers")
		if peers.size() >= 2:
			connected = true
			break
		await process_frame
	_check(connected, "Client connects to host over ENet")
	if not connected:
		_finish(false, "client did not connect")
		return
	_check_result(table.call("enter_proximity", 1), "Host player enters Roulette proximity")
	_check_result(table.call("set_selected_wager", 1, 10), "Host selects a $10 chip")
	_check_result(table.call("place_bet", "red", 1), "Host places a red wager")
	_check_result(table.call("start_spin", 1), "Host starts the authoritative physical spin")
	var maximum_frames: int = 40 * Engine.physics_ticks_per_second
	for _frame: int in range(maximum_frames):
		if not bool(table.get("_spinning")):
			break
		await physics_frame
	var winning_number: int = int(table.get("_last_result_number"))
	_check(winning_number >= 0 and winning_number <= 36, "Host resolves one physical European pocket")
	_check(not bool(table.get("_spinning")), "Host spin resolves before network timeout")
	var balance: int = int(wallet.call("get_snapshot").get("available_balance", 0))
	_check(balance == 990 or balance == 1010, "Host wallet settles the shared wager exactly once")
	await create_timer(1.5).timeout
	_finish(not _failed, "host physical spin and wallet settlement")


func _run_client(network: Node, table: Node3D) -> void:
	var join_error: int = int(network.call("join_server", "127.0.0.1"))
	_check(join_error == OK, "Client begins ENet connection")
	if _failed:
		_finish(false, "client startup failed")
		return
	var connected: bool = false
	for _frame: int in range(600):
		if str(network.get("status")) == "connected":
			connected = true
			break
		await process_frame
	_check(connected, "Client completes ENet connection")
	if not connected:
		_finish(false, "client could not connect")
		return
	var visuals: Node = table.get("visuals")
	var saw_spin: bool = false
	var saw_snapshot: bool = false
	var snapshot_changed: bool = false
	var first_snapshot: Transform3D = Transform3D.IDENTITY
	var result_received: bool = false
	var maximum_frames: int = 40 * Engine.physics_ticks_per_second
	for _frame: int in range(maximum_frames):
		await process_frame
		if bool(table.get("_spinning")):
			saw_spin = true
		if bool(visuals.get("_remote_snapshot_received")):
			var snapshot: Transform3D = visuals.get("_remote_target_ball_transform")
			if not saw_snapshot:
				first_snapshot = snapshot
				saw_snapshot = true
			elif not snapshot.is_equal_approx(first_snapshot):
				snapshot_changed = true
		if saw_spin and not bool(table.get("_spinning")):
			result_received = true
			break
	_check(saw_spin, "Client receives the host spin-start RPC")
	_check(saw_snapshot and snapshot_changed, "Client receives changing host ball snapshots")
	_check(result_received, "Client receives the reliable final result")
	var ball: RigidBody3D = visuals.get("ball") as RigidBody3D
	_check(is_instance_valid(ball) and ball.freeze, "Client never simulates the authoritative ball")
	var result_node: MeshInstance3D = visuals.get("_result_text") as MeshInstance3D
	var result_mesh: TextMesh = result_node.mesh as TextMesh if is_instance_valid(result_node) else null
	var result_text: String = result_mesh.text if is_instance_valid(result_mesh) else ""
	var final_transform: Transform3D = visuals.get("_remote_target_ball_transform")
	_check(result_text.contains("LANDED ON"), "Client displays the host's physical pocket result")
	_check(is_instance_valid(ball) and ball.global_transform.is_equal_approx(final_transform), "Client ball matches the host's final transform")
	_finish(not _failed, "client receives authoritative spin snapshots and final result")


func _check_result(result: Dictionary, label: String) -> void:
	_check(bool(result.get("ok", false)), "%s (%s)" % [label, str(result.get("reason", ""))])


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("ROULETTE MULTIPLAYER FAIL %s: %s" % [_role, label])


func _finish(passed: bool, detail: String) -> void:
	var network: Node = root.get_node_or_null("Network")
	if is_instance_valid(network) and str(network.get("status")) != "offline":
		network.call("shutdown")
	if passed and not _failed:
		print("ROULETTE MULTIPLAYER PASS %s: %s" % [_role, detail])
		quit(0)
	else:
		push_error("ROULETTE MULTIPLAYER FAIL %s: %s" % [_role, detail])
		quit(1)
