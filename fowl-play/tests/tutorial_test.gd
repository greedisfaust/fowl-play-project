## Headless observer checks using the authored tutorial and existing Player scene.
## Game-state changes below are explicit test stimuli, never tutorial operations.
extends SceneTree

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const TUTORIAL_SCENE: PackedScene = preload("res://ui/tutorial/tutorial.tscn")
const TUNING = preload("res://core/tuning.gd")
const LAYERS = preload("res://core/layers.gd")

class TutorialDisplayFixture:
	extends "res://ui/tutorial/tutorial_controller.gd"
	# Godot's headless display cannot capture a mouse. Override only that
	# environmental reading; all production action/state guards remain intact.
	var mouse_captured: bool = true
	func _is_mouse_captured() -> bool:
		return mouse_captured

class TutorialTestWorld:
	extends Node3D
	signal world_changed(previous_world: int, current_world: int)
	var active_world: int = 0
	func get_active_world() -> Node3D:
		return self

class InputProbe:
	extends Node
	var saw_movement: bool = false
	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("move_forward"):
			saw_movement = true

var _failed: bool = false
var _world: TutorialTestWorld
var _players: Node3D
var _tutorial: CanvasLayer
var _local: CharacterBody3D
var _remote: CharacterBody3D
var _wallet: Node
var _run_manager: Node
var _day_manager: Node
var _advance_timer: Timer


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_wallet = root.get_node("CasinoWallet")
	_run_manager = root.get_node("RunManager")
	_day_manager = root.get_node("CasinoDayManager")
	var main_scene: PackedScene = load("res://world/main.tscn") as PackedScene
	var authored_main: Node = main_scene.instantiate()
	_check(authored_main.get_node_or_null("Tutorial") != null, "Main must contain an authored Tutorial scene instance")
	authored_main.free()

	_world = TutorialTestWorld.new()
	_world.name = "TutorialTestWorld"
	_players = Node3D.new()
	_players.name = "Players"
	_world.add_child(_players)
	root.add_child(_world)
	# The remote actor enters first to exercise local-owner selection.
	_remote = _add_player(2)
	_local = _add_player(1)
	_tutorial = TUTORIAL_SCENE.instantiate() as CanvasLayer
	_tutorial.set_script(TutorialDisplayFixture)
	_tutorial.set("remember_progress", false)
	_world.add_child(_tutorial)
	await process_frame
	await process_frame
	_advance_timer = _tutorial.get_node("AdvanceTimer") as Timer
	_advance_timer.wait_time = 60.0
	_check(_tutorial.get("_player") == _local, "Tutorial must bind the local actor even when a remote actor enters first")
	_check(not bool(_tutorial.get("remember_progress")), "Observer checks must not modify tutorial preference files")
	_check_authored_content()
	_check_ui_input()
	var initial_game_state: Dictionary = _game_state()

	# Exercise the scene's connected buttons rather than assigning lesson indices.
	_press("PrimaryButton")
	_check(_lesson_id() == "look", "Start button should open the first lesson")
	_press("SkipButton")
	_check(_lesson_id() == "move", "Skip button should advance the current lesson")
	_press("BackButton")
	_check(_lesson_id() == "look", "Back button should return to the previous lesson")
	_press("CloseButton")
	_check(not bool(_status().get("open")), "Hide button should close the guide")
	_check(not _tutorial.is_processing(), "A hidden guide should stop polling gameplay")
	_local.rotation.y += 0.7
	_observe()
	_check(not _completed(), "A hidden guide must ignore player motion")
	_check(_advance_timer.is_stopped(), "Hiding should cancel pending automatic advancement")
	_press("OpenButton")
	_check(bool(_status().get("open")) and _lesson_id() == "look", "Reopening should preserve the current lesson")

	# Model the resulting Player pose; dummy displays cannot perform mouse look.
	_set_capture(false)
	_local.rotation.y += 0.7
	_observe()
	_check(not _completed(), "Visible-cursor input must not advance practice")
	_set_capture(true)
	_local.rotation.y += 0.7
	_observe()
	_check(_completed(), "Observed local Player rotation should complete Look")
	_advance_timer.wait_time = 0.02
	_advance_timer.start()
	await create_timer(0.05).timeout
	_check(_lesson_id() == "move", "Authored timer connection should advance a completed practice lesson")
	_advance_timer.wait_time = 60.0

	_select("move")
	Input.action_press("move_forward")
	# Motion belonging to a remote avatar cannot advance local movement practice.
	_remote.position.x += 4.0
	_observe()
	_check(not _completed(), "Remote movement must not complete the local lesson")
	# Large world-swap displacements must not be mistaken for walking.
	_world.world_changed.emit(0, 1)
	_local.position.x += 100.0
	await process_frame
	_observe()
	_check(not _completed(), "World-change teleport must not count as movement")
	for index: int in range(7):
		_local.position.x += 0.5
		_observe()
	_check(_completed(), "Continuous local movement while a movement action is held should complete Move")
	Input.action_release("move_forward")

	_select("sprint")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	_local.velocity = Vector3.ZERO
	_local.position.x += 0.5
	_observe()
	_check(not _completed(), "Pressing sprint without running speed must not complete Sprint")
	_local.velocity = Vector3(12.0, 0.0, 0.0)
	for index: int in range(5):
		_local.position.x += 0.5
		_observe()
	_check(_completed(), "Actual local displacement at running speed should complete Sprint")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_local.velocity = Vector3.ZERO

	_select("jump")
	_local.velocity.y = 5.0
	_observe()
	_check(not _completed(), "Upward motion without a local jump request must not complete Jump")
	_local.set("terminal_movement_locked", true)
	_observer_action(&"jump", true)
	_observe()
	_check(not _completed(), "Terminal typing/locked input must not count as a jump")
	_local.set("terminal_movement_locked", false)
	var debug_hub: Node = root.get_node("DebugHub")
	debug_hub.call("open_console")
	_check(not (_tutorial.get_node("Screen") as Control).visible, "Debug console should hide the tutorial UI")
	_check(_advance_timer.paused and not _tutorial.is_processing(), "Debug console should suspend tutorial polling and advancement")
	_observer_action(&"jump", true)
	_observe()
	_check(not _completed(), "Console typing must not count as gameplay")
	debug_hub.call("close_console")
	_check((_tutorial.get_node("Screen") as Control).visible and not _advance_timer.paused, "Closing the console should restore the guide")
	_observer_action(&"jump", true)
	_observe()
	_check(_completed(), "Jump input plus actual upward airborne velocity should complete Jump")
	_local.velocity = Vector3.ZERO

	_select("focus")
	var target: Interactable = Interactable.new()
	target.enabled = false
	_local.get_node("Head/Camera3D/Focus").emit_signal("focus_target_changed", target)
	_observe()
	_check(not _completed(), "A disabled target must not complete Focus")
	target.enabled = true
	_observe()
	_check(_completed(), "An enabled locally focused target should complete Focus")
	_local.get_node("Head/Camera3D/Focus").emit_signal("focus_target_changed", null)
	target.free()

	var prop: Node3D = Node3D.new()
	prop.name = "TutorialTestProp"
	_world.add_child(prop)
	var carrier: Carrier = _local.get_node("Carrier") as Carrier
	var remote_carrier: Carrier = _remote.get_node("Carrier") as Carrier
	_select("grab")
	remote_carrier.attach_item(prop)
	_check(not _completed(), "A remote carry signal must not complete local Grab")
	remote_carrier.detach_item()
	carrier.attach_item(prop)
	_check(_completed(), "Confirmed local carry_started should complete Grab")

	_select("drop")
	carrier.detach_item()
	_check(not _completed(), "A forced release without local input must not complete Drop")
	carrier.attach_item(prop)
	_observer_action(&"punch", true)
	_observer_action(&"punch", false)
	_check(not _completed(), "Drop input alone must wait for a confirmed release")
	carrier.detach_item()
	_check(_completed(), "A confirmed release following a local tap should complete Drop")

	_select("throw")
	carrier.attach_item(prop)
	_observer_action(&"punch", true)
	_observer_action(&"punch", false)
	carrier.detach_item()
	_check(not _completed(), "An early drop must not complete Throw")
	carrier.attach_item(prop)
	_observer_action(&"punch", true)
	carrier.is_charging_throw = true
	carrier.throw_charge_time = 0.6
	_observe()
	await create_timer(1.05).timeout
	carrier.detach_item()
	_check(_completed(), "A fully held, charged and confirmed release should complete Throw")
	await _check_combat_practice(prop)
	_check(_game_state() == initial_game_state, "Navigation and control practice must leave wallet, run and day snapshots unchanged")

	# Explicit wallet calls are gameplay stimuli. The tutorial must only observe.
	_select("wager")
	_check(bool(_wallet.call("begin_run", 1000).get("ok")), "Test wallet setup should succeed")
	_check(bool(_wallet.call("open_round", "tutorial_test", "round_1").get("ok")), "Test round setup should succeed")
	var remote_wager: Dictionary = _wallet.call("reserve_wager", 2, "tutorial_test", "round_1", 1, {})
	_check(bool(remote_wager.get("ok")), "Remote test wager should be accepted")
	_check(not _completed(), "Another player's accepted wager must not complete local Wager")
	var local_wager: Dictionary = _wallet.call("reserve_wager", 1, "tutorial_test", "round_1", 1, {})
	_check(bool(local_wager.get("ok")), "Local test wager should be accepted")
	_check(_completed(), "The local player's accepted wager should complete Wager")
	var after_wager_state: Dictionary = _game_state()
	_tutorial.call("_on_wager_changed", str(local_wager.get("wager_id")), "settled")
	_check(_game_state() == after_wager_state, "Tutorial wager observation must never modify the ledger")
	_select("wager")
	_wallet.emit_signal("wager_changed", "unknown_wager", "reserved")
	_check(not _completed(), "Missing wager records must not complete Wager")
	_press("CloseButton")
	_wallet.emit_signal("wager_changed", str(local_wager.get("wager_id")), "reserved")
	_check(not _completed(), "A hidden guide must ignore wager events")
	_press("OpenButton")
	_set_capture(true)

	# Disconnect/rejoin replaces the local avatar but keeps local guide progress.
	_select("look")
	_players.remove_child(_local)
	_local.free()
	_local = _add_player(1)
	await process_frame
	await process_frame
	_check(_tutorial.get("_player") == _local, "Tutorial should bind a replacement local player")
	_local.rotation.y += 0.7
	_observe()
	_check(_completed(), "Replacement local player should continue the existing tutorial")

	_select("casino")
	_world.active_world = 0
	_observe()
	_check(not _completed(), "Apartment should not complete the casino arrival lesson")
	_world.active_world = 1
	_world.world_changed.emit(0, 1)
	_observe()
	_check(_completed(), "Casino arrival should complete its lesson without requesting a transition")
	_select("day_goal")
	_press("PrimaryButton")
	_check(bool(_status().get("finished")), "Continue on the final informational lesson should finish the guide")
	_press("PrimaryButton")
	_check(not bool(_status().get("finished")) and _lesson_id() == "look", "Replay should reset only tutorial progress")
	_check(_game_state() == after_wager_state, "Finishing, replaying and player rebinding must preserve game state")

	_world.free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("TUTORIAL PASS: authored scenes, local observations, input passthrough, navigation and game-state isolation")
	quit(0)


func _add_player(peer_id: int) -> CharacterBody3D:
	var actor: CharacterBody3D = PLAYER_SCENE.instantiate() as CharacterBody3D
	actor.name = str(peer_id)
	actor.set("input_peer_id", peer_id)
	_players.add_child(actor)
	# This suite supplies measured motion and confirmed events deterministically;
	# existing movement/carry suites verify the underlying physics and RPC paths.
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.get_node("Carrier").set_process(false)
	actor.get_node("Head/Camera3D/Focus").set_process(false)
	return actor


func _check_authored_content() -> void:
	var ids: Dictionary = {}
	var lesson_count: int = 0
	for chapter: Node in _tutorial.get_node("Lessons").get_children():
		_check(not chapter.scene_file_path.is_empty(), "Every tutorial chapter must be an authored scene instance")
		for child: Node in chapter.get_children():
			var lesson: TutorialLesson = child as TutorialLesson
			_check(lesson != null, "Curriculum children must be editable TutorialLesson nodes")
			if lesson == null:
				continue
			_check(not lesson.lesson_id.is_empty() and not ids.has(lesson.lesson_id), "Lesson IDs must be nonempty and unique")
			ids[lesson.lesson_id] = true
			_check(not lesson.title.is_empty() and not lesson.instruction.is_empty(), "Lessons must contain their authored player instructions")
			var formatted: String = _tutorial.call("format_lesson_text", lesson.instruction + lesson.tip)
			_check(not formatted.contains("{") and not formatted.contains("}"), "All input/tuning tokens must resolve for lesson %s" % lesson.lesson_id)
			lesson_count += 1
	_check(lesson_count == 20, "Authored curriculum should contain all 20 intended lessons")


func _check_ui_input() -> void:
	var screen: Control = _tutorial.get_node("Screen") as Control
	_check(screen.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Full-screen tutorial root must let gameplay mouse input pass through")
	for node: Node in _tutorial.find_children("*", "Button", true, false):
		var button: Button = node as Button
		_check(button.focus_mode == Control.FOCUS_NONE, "Tutorial buttons must not steal Space/keyboard gameplay actions")
	_set_capture(true)
	for node: Node in _tutorial.find_children("*", "Button", true, false):
		_check((node as Button).mouse_filter == Control.MOUSE_FILTER_IGNORE, "Captured gameplay clicks must pass through tutorial buttons")
	_set_capture(false)
	for node: Node in _tutorial.find_children("*", "Button", true, false):
		_check((node as Button).mouse_filter == Control.MOUSE_FILTER_STOP, "Released-cursor buttons must consume their own clicks")
	_set_capture(true)
	var probe: InputProbe = InputProbe.new()
	_world.add_child(probe)
	var event: InputEventAction = InputEventAction.new()
	event.action = &"move_forward"
	event.pressed = true
	root.push_input(event)
	_check(probe.saw_movement, "Movement input must still reach gameplay's unhandled input phase")
	event = InputEventAction.new()
	event.action = &"move_forward"
	event.pressed = false
	root.push_input(event)
	Input.action_release("move_forward")
	probe.free()


func _check_combat_practice(prop: Node3D) -> void:
	# Supply a safe test floor so the real owner physics can execute a lunge.
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "CombatPracticeFloor"
	floor_body.collision_layer = 1 << (LAYERS.WORLD_STATIC - 1)
	var floor_collision: CollisionShape3D = CollisionShape3D.new()
	var floor_shape: BoxShape3D = BoxShape3D.new()
	floor_shape.size = Vector3(64.0, 1.0, 64.0)
	floor_collision.shape = floor_shape
	floor_body.add_child(floor_collision)
	floor_body.position.y = -0.5
	_world.add_child(floor_body)
	_local.global_position = Vector3(0.0, 0.05, 0.0)
	_local.rotation = Vector3.ZERO
	_local.velocity = Vector3.ZERO
	_remote.global_position = Vector3(24.0, 0.05, 24.0)
	_local.set_process(true)
	_local.set_physics_process(true)
	await physics_frame
	await physics_frame
	var network: Node = root.get_node("Network")
	var hand: Hand = _local.get_node("Head/Camera3D/ViewmodelHands/RightHand") as Hand
	var carrier: Carrier = _local.get_node("Carrier") as Carrier

	_select("jab")
	var jabs_before: int = int(network.get("combat_jabs"))
	_push_gameplay_key(&"punch", true)
	_observe()
	_check(hand.is_punching, "Real punch input should produce the accepted wind-up hand pose")
	_check(not _completed(), "A wind-up alone must not complete the Jab lesson")
	_push_gameplay_key(&"punch", false)
	_observe()
	_check(int(network.get("combat_jabs")) == jabs_before + 1, "Quick key release must reach the actual Network jab validation path")
	_check(_completed(), "Actual accepted jab input/presentation should complete its tutorial lesson")
	await create_timer(TUNING.JAB_COOLDOWN_SECONDS + 0.1).timeout

	_select("charge")
	_push_gameplay_key(&"punch", true)
	_push_gameplay_key(&"punch", false)
	_observe()
	_check(not _completed(), "Releasing punch early must not complete the charged-punch lesson")
	await create_timer(TUNING.JAB_COOLDOWN_SECONDS + 0.1).timeout

	_select("parry")
	carrier.attach_item(prop)
	_push_gameplay_key(&"parry", true)
	_push_gameplay_key(&"parry", false)
	_observe()
	_check(not _completed() and not hand.is_guarding, "Parry input while carrying must not complete the lesson")
	carrier.detach_item()
	_push_gameplay_key(&"parry", true)
	_observe()
	_check(hand.is_guarding and _completed(), "Actual accepted parry input must raise the guard and complete the lesson")
	_push_gameplay_key(&"parry", false)
	await create_timer(TUNING.PARRY_GRACE_SECONDS + 0.1).timeout
	_check(not hand.is_guarding, "The real parry window should expire before charged practice")

	_select("charge")
	var charged_before: int = int(network.get("combat_charged_punches"))
	_push_gameplay_key(&"punch", true)
	await create_timer(0.1).timeout
	_check(not _completed(), "A short held punch must not count as a charged lunge")
	var deadline_ms: int = Time.get_ticks_msec() + 1800
	while not _completed() and Time.get_ticks_msec() < deadline_ms:
		await physics_frame
		_observe()
	_check(int(network.get("combat_charged_punches")) == charged_before + 1, "Holding the actual key must fire the authoritative charged punch")
	_check(_completed(), "Accepted charged punch plus real lunge velocity must complete the lesson")
	_push_gameplay_key(&"punch", false)
	_local.set_process(false)
	_local.set_physics_process(false)
	floor_body.free()


func _push_gameplay_key(action: StringName, pressed: bool) -> void:
	for mapped: InputEvent in InputMap.action_get_events(action):
		if mapped is InputEventKey:
			var key: InputEventKey = mapped.duplicate() as InputEventKey
			key.pressed = pressed
			key.echo = false
			# Dispatch through both the tutorial observer and actual Player input.
			root.push_input(key)
			return
	_check(false, "No mapped keyboard input was available for %s" % action)


func _select(lesson_id: String) -> void:
	_tutorial.call("start_tutorial")
	for index: int in range(20):
		if _lesson_id() == lesson_id:
			_set_capture(true)
			return
		_press("SkipButton")
	_check(false, "Could not navigate to lesson %s" % lesson_id)


func _press(unique_name: String) -> void:
	var button: Button = _tutorial.get_node(NodePath("%" + unique_name)) as Button
	_check(button != null, "Authored %s button must exist" % unique_name)
	if button != null:
		button.pressed.emit()


func _observer_action(action: StringName, pressed: bool) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	_tutorial.call("_input", event)


func _set_capture(captured: bool) -> void:
	_tutorial.set("mouse_captured", captured)
	_tutorial.call("_sync_mouse_controls")


func _observe() -> void:
	_tutorial.call("_process", 1.0 / 60.0)


func _status() -> Dictionary:
	return _tutorial.call("get_status")


func _lesson_id() -> String:
	return str(_status().get("lesson", ""))


func _completed() -> bool:
	return bool(_status().get("step_completed", false))


func _game_state() -> Dictionary:
	return {
		"wallet": _wallet.call("get_snapshot"),
		"run": _run_manager.call("get_snapshot"),
		"day": _day_manager.call("get_snapshot"),
	}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error("TUTORIAL FAIL: " + message)
