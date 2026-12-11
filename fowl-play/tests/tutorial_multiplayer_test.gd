## Separate-process tutorial integration checks using real Main, Player, and ENet.
## Run a host and client with --test-role=host/client and the same --port=24789.
extends SceneTree

class HeadlessTutorial:
	extends "res://ui/tutorial/tutorial_controller.gd"

	# The headless DisplayServer cannot capture a mouse. Only that observation
	# is replaced; actual player instances, carry RPCs, and wallet signals run.
	func _is_mouse_captured() -> bool:
		return true


class TestProtocol:
	extends Node
	var phase: int = 0
	var acknowledged_phase: int = -1

	@rpc("authority", "call_local", "reliable")
	func advance(next_phase: int) -> void:
		phase = next_phase

	@rpc("any_peer", "call_remote", "reliable")
	func acknowledge(completed_phase: int) -> void:
		if multiplayer.is_server():
			acknowledged_phase = completed_phase


var _role: String = "host"
var _failed: bool = false
var _main: Node3D
var _tutorial: CanvasLayer
var _players: Node3D
var _network: Node
var _wallet: Node
var _protocol: TestProtocol
var _local_player: CharacterBody3D
var _local_id: int = 1
var _client_id: int = 0


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--test-role="):
			_role = argument.trim_prefix("--test-role=")
	_run.call_deferred()


func _run() -> void:
	_network = root.get_node("Network")
	_wallet = root.get_node("CasinoWallet")
	_protocol = TestProtocol.new()
	_protocol.name = "TutorialTestProtocol"
	root.add_child(_protocol)
	_main = load("res://world/main.tscn").instantiate() as Node3D
	_main.set("apartment_scene", _make_world(Vector3.ZERO))
	_main.set("casino_scene", _make_world(Vector3(6.0, 0.0, 0.0)))
	_main.set("fade_duration_seconds", 0.0)
	_main.set("transition_hold_seconds", 0.0)
	_tutorial = _main.get_node("Tutorial") as CanvasLayer
	_tutorial.set_script(HeadlessTutorial)
	_tutorial.set("remember_progress", false)
	_tutorial.get_node("AdvanceTimer").set("wait_time", 30.0)
	_add_floor()
	_add_prop("HostProp", Vector3(-3.0, 0.6, -1.4))
	_add_prop("ClientProp", Vector3(3.0, 0.6, -1.4))
	root.add_child(_main)
	_players = _main.get_node("Players") as Node3D
	if not await _wait_until(func() -> bool: return is_instance_valid(_tutorial.get("_player")), "offline tutorial binding"):
		await _finish()
		return
	var offline_player: Node = _tutorial.get("_player")
	var requested: String = str(_network.call("_request_session", _role == "host", "" if _role == "host" else "127.0.0.1"))
	if not _check(requested.begins_with("Starting host") if _role == "host" else requested.begins_with("Joining"), requested):
		await _finish()
		return
	print("TUTORIAL NETWORK STARTED %s" % _role)
	if not await _wait_until(func() -> bool: return _players.get_child_count() == 2 and is_instance_valid(_tutorial.get("_player")), "two real players and tutorial binding", 20000):
		await _finish()
		return
	_local_id = _main.multiplayer.get_unique_id()
	_local_player = _players.get_node(str(_local_id)) as CharacterBody3D
	_client_id = _local_id if _role == "client" else _main.multiplayer.get_peers()[0]
	_check(_tutorial.get("_player") == _local_player, "Tutorial must bind this peer's actual Player")
	_check(not is_instance_valid(offline_player) or offline_player != _local_player, "Session startup must replace the temporary offline player")
	_select_lesson("grab")
	if _role == "host":
		await _run_host()
	else:
		await _run_client()
	await _finish()


func _run_host() -> void:
	if not await _wait_ack(0):
		return
	if not _check(bool(_network.call("host_begin_carry", _local_player, _main.get_node("HostProp"))), "Host carry accepted"):
		return
	_check(_step_completed(), "Host's accepted carry completes its own lesson")
	_protocol.advance.rpc(1)
	if not await _wait_ack(1):
		return
	_network.call("force_drop_carry", 1, "tutorial test fixture")
	_select_lesson("grab")
	_protocol.advance.rpc(2)
	if not await _wait_ack(2):
		return
	var client_carrier: Carrier = _players.get_node("%d/Carrier" % _client_id) as Carrier
	_check(client_carrier.is_holding(), "Host observes client's authoritative pickup")
	_check(not _step_completed(), "Client's pickup must not complete host's tutorial")
	_network.call("force_drop_carry", _client_id, "tutorial test fixture")
	_select_lesson("wager")
	var run_result: Dictionary = root.get_node("RunManager").call("begin_new_run")
	_check(bool(run_result.get("ok", false)), "Fixture starts the real shared wallet")
	_protocol.advance.rpc(3)
	if not await _wait_ack(3):
		return
	_wallet.call("open_round", "tutorial_host", "host_round")
	var host_wager: Dictionary = _wallet.call("reserve_wager", 1, "tutorial_host", "host_round", 10)
	_check(bool(host_wager.get("ok", false)) and _step_completed(), "Host's wager completes its own tutorial")
	_protocol.advance.rpc(4)
	if not await _wait_ack(4):
		return
	_select_lesson("wager")
	_wallet.call("open_round", "tutorial_client", "client_round")
	var client_wager: Dictionary = _wallet.call("reserve_wager", _client_id, "tutorial_client", "client_round", 11)
	_check(bool(client_wager.get("ok", false)), "Host creates attributed client wager")
	# Reserve and lock in one frame so the client's real snapshot can coalesce
	# the transient reserved state and first deliver the wager as locked.
	_wallet.call("lock_round", "tutorial_client", "client_round")
	_protocol.advance.rpc(5)
	if not await _wait_ack(5):
		return
	_check(not _step_completed(), "Client's wallet record must not complete host's tutorial")
	# Let Prop's normal release-grace callbacks finish before disconnecting
	# their player references; this test deliberately runs much faster than play.
	await create_timer(0.4).timeout
	_protocol.advance.rpc(6)
	if not await _wait_ack(6):
		return
	_main.call("transition_to", 1)
	if not await _wait_ack(7):
		return
	_check(int(_main.get("active_world")) == 1 and _tutorial.get("_player") == _local_player, "Host tutorial survives the real world transition")
	_protocol.advance.rpc(8)
	if not await _wait_until(func() -> bool: return _players.get_child_count() == 1, "Host observes client disconnect"):
		return
	_check(_tutorial.get("_player") == _local_player, "Remote disconnect must preserve host's tutorial binding")


func _run_client() -> void:
	_protocol.acknowledge.rpc_id(1, 0)
	if not await _wait_phase(1):
		return
	var host_carrier: Carrier = _players.get_node("1/Carrier") as Carrier
	if not await _wait_until(func() -> bool: return host_carrier.is_holding(), "Client receives real carry RPC"):
		return
	_check(not _step_completed(), "Host's pickup must not complete client's tutorial")
	_protocol.acknowledge.rpc_id(1, 1)
	if not await _wait_phase(2):
		return
	var target: Interactable = _main.get_node("ClientProp/Interactable") as Interactable
	# Submit through the existing client intent and host validation path.
	_check(bool(_network.call("request_interaction", target.get_path(), &"grab")), "Client submits normal grab intent")
	if not await _wait_until(func() -> bool: return _step_completed(), "Client tutorial observes approved local carry"):
		return
	_check((_local_player.get_node("Carrier") as Carrier).is_holding(), "Client completion corresponds to a held prop")
	_protocol.acknowledge.rpc_id(1, 2)
	if not await _wait_phase(3):
		return
	_select_lesson("wager")
	_protocol.acknowledge.rpc_id(1, 3)
	if not await _wait_phase(4):
		return
	if not await _wait_until(func() -> bool: return not (_wallet.call("get_wager", "W00000001") as Dictionary).is_empty(), "Client receives host's wallet wager"):
		return
	_check(not _step_completed(), "Host wager must not complete client's tutorial")
	_protocol.acknowledge.rpc_id(1, 4)
	if not await _wait_phase(5):
		return
	if not await _wait_until(func() -> bool: return _step_completed(), "Client's replicated wager completes its tutorial"):
		return
	var wager: Dictionary = _wallet.call("get_wager", "W00000002")
	_check(int(wager.get("peer_id", 0)) == _local_id and str(wager.get("status", "")) == "locked", "Coalesced locked snapshot retains local bettor")
	_protocol.acknowledge.rpc_id(1, 5)
	if not await _wait_phase(6):
		return
	_protocol.acknowledge.rpc_id(1, 6)
	if not await _wait_until(func() -> bool: return int(_main.get("active_world")) == 1, "Client receives real world transition"):
		return
	await process_frame
	_check(_tutorial.get("_player") == _local_player and _main.get_node("Tutorial") == _tutorial, "Client tutorial and Player survive world replacement")
	_protocol.acknowledge.rpc_id(1, 7)
	if not await _wait_phase(8):
		return
	_network.call("shutdown")
	if not await _wait_until(func() -> bool: return _players.get_child_count() == 1 and is_instance_valid(_tutorial.get("_player")), "Client tutorial rebinds after disconnect"):
		return
	var restored: Node = _tutorial.get("_player")
	_check(int(restored.get("input_peer_id")) == 1 and bool(restored.get("is_local_player")), "Disconnected client observes restored offline Player")


func _select_lesson(lesson_id: String) -> void:
	_tutorial.call("start_tutorial")
	for index: int in range(25):
		var status: Dictionary = _tutorial.call("get_status")
		if str(status.get("lesson", "")) == lesson_id:
			return
		_tutorial.call("_on_skip_pressed")
	_check(false, "Requested tutorial lesson exists: " + lesson_id)


func _step_completed() -> bool:
	var status: Dictionary = _tutorial.call("get_status")
	return bool(status.get("step_completed", false))


func _wait_phase(phase: int) -> bool:
	return await _wait_until(func() -> bool: return _protocol.phase >= phase, "Client phase %d" % phase)


func _wait_ack(phase: int) -> bool:
	return await _wait_until(func() -> bool: return _protocol.acknowledged_phase >= phase, "Host acknowledgement %d" % phase)


func _wait_until(predicate: Callable, description: String, timeout_ms: int = 12000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return _check(false, "Timed out: " + description)


func _make_world(offset: Vector3) -> PackedScene:
	var world: Node3D = Node3D.new()
	world.name = "TutorialTestWorld"
	var spawns: Node3D = Node3D.new()
	spawns.name = "SpawnPoints"
	world.add_child(spawns)
	spawns.owner = world
	for index: int in range(2):
		var marker: Marker3D = Marker3D.new()
		marker.position = offset + Vector3(-3.0 if index == 0 else 3.0, 0.0, 0.0)
		spawns.add_child(marker)
		marker.owner = world
	var packed: PackedScene = PackedScene.new()
	_check(packed.pack(world) == OK, "Lightweight test world packs")
	world.free()
	return packed


func _add_floor() -> void:
	# Keep this fixture's support surface persistent. The test verifies scene
	# replacement and player/tutorial lifetime, not procedural foot anchoring.
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "PersistentTestFloor"
	floor_body.position = Vector3(0.0, -0.1, 0.0)
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(40.0, 0.2, 40.0)
	collision.shape = shape
	floor_body.add_child(collision)
	_main.add_child(floor_body)


func _add_prop(prop_name: String, at: Vector3) -> void:
	var prop: Node3D = load("res://props/base_prop.tscn").instantiate() as Node3D
	prop.name = prop_name
	prop.position = at
	_main.add_child(prop)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failed = true
		push_error("TUTORIAL MULTIPLAYER FAIL %s: %s" % [_role, message])
	return condition


func _finish() -> void:
	_main.queue_free()
	await process_frame
	_network.call("shutdown")
	if not _failed:
		print("TUTORIAL MULTIPLAYER PASS %s: real ENet carry, wallet, transition, and rebinding" % _role)
	quit(1 if _failed else 0)
