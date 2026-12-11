## Local, optional walkthrough. All UI and lesson nodes are authored in .tscn files.
## Observes the existing game; never sends gameplay intents or changes shared state.
extends CanvasLayer

const TUNING = preload("res://core/tuning.gd")
const RUN_RULES = preload("res://core/run_manager.gd")
const SAVE_PATH: String = "user://tutorial_progress.cfg"
const INPUT_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_left", &"move_back", &"move_right", &"sprint",
	&"jump", &"interact", &"primary", &"punch", &"parry", &"ui_cancel",
]

enum Page { WELCOME, LESSON, FINISHED }

## Disable for isolated scene previews/tests. Only tutorial preferences are saved.
@export var remember_progress: bool = true

@onready var _frame: Control = %Frame
@onready var _scroll: ScrollContainer = %GuideScroll
@onready var _chapter_label: Label = %ChapterLabel
@onready var _progress_label: Label = %ProgressLabel
@onready var _progress: ProgressBar = %LessonProgress
@onready var _title: Label = %TitleLabel
@onready var _instruction: Label = %InstructionLabel
@onready var _tip: Label = %TipLabel
@onready var _status_label: Label = %StatusLabel
@onready var _primary_button: Button = %PrimaryButton
@onready var _back_button: Button = %BackButton
@onready var _skip_button: Button = %SkipButton
@onready var _open_button: Button = %OpenButton
@onready var _access_hint: Label = %AccessHint
@onready var _mouse_hint: Label = %MouseHint
@onready var _advance_timer: Timer = %AdvanceTimer
@onready var _buttons: Array[Button] = [_primary_button, _back_button, _skip_button, _open_button, %CloseButton]

var _lessons: Array[TutorialLesson] = []
var _page: Page = Page.WELCOME
var _lesson_index: int = 0
var _active: bool = false
var _started: bool = false
var _finished: bool = false
var _dismissed: bool = false
var _step_completed: bool = false
var _main: Node = null
var _players: Node = null
var _player: CharacterBody3D = null
var _carrier: Carrier = null
var _focus: Node = null
var _focused_target: Interactable = null
var _right_hand: Hand = null
var _head: Node3D = null
var _debug_hub: Node = null
var _wallet: Node = null

var _last_position: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _last_pitch: float = 0.0
var _measured_amount: float = 0.0
var _jump_requested_at: int = -1
var _parry_requested_at: int = -1
var _punch_pressed_at: int = -1
var _punch_released_at: int = -1
var _punch_was_carrying: bool = false
var _punch_held_seconds: float = 0.0
var _windup_seen: bool = false
var _throw_charge_seen: bool = false
var _last_mouse_captured: int = -1


func _ready() -> void:
	for chapter: Node in $Lessons.get_children():
		for child: Node in chapter.get_children():
			if child is TutorialLesson:
				_lessons.append(child as TutorialLesson)
	if _lessons.is_empty():
		push_error("Tutorial requires authored TutorialLesson children under Lessons.")
		visible = false
		set_process(false)
		return
	_main = get_parent()
	_players = get_node_or_null("../Players")
	_debug_hub = get_node_or_null("/root/DebugHub")
	_wallet = get_node_or_null("/root/CasinoWallet")
	_access_hint.text = "%s: cursor" % action_label(&"ui_cancel")
	_mouse_hint.text = "%s: use tutorial buttons\nClick the game to resume looking." % action_label(&"ui_cancel")
	if is_instance_valid(_players):
		_players.child_entered_tree.connect(_on_player_entered)
		_players.child_exiting_tree.connect(_on_player_exiting)
	if is_instance_valid(_main) and _main.has_signal("world_changed"):
		_main.connect("world_changed", _on_world_changed)
	if is_instance_valid(_wallet):
		_wallet.connect("wager_changed", _on_wager_changed)
	if is_instance_valid(_debug_hub):
		_debug_hub.call("watch", &"tutorial/state", get_status)
		_debug_hub.call("command", &"tutorial_status", _debug_status, "Show this peer's optional tutorial progress.", false, false)
		_debug_hub.connect("console_opened", _on_console_opened)
		_debug_hub.connect("console_closed", _on_console_closed)
	get_viewport().size_changed.connect(_fit_frame)
	_load_progress()
	_page = Page.FINISHED if _finished else (Page.LESSON if _started else Page.WELCOME)
	_set_panel_open(not _dismissed and not _started and not _finished)
	_fit_frame()
	_rebind_local_player.call_deferred()
	_sync_mouse_controls.call_deferred()
	if is_instance_valid(_debug_hub) and bool(_debug_hub.call("is_console_open")):
		_on_console_opened()


func _exit_tree() -> void:
	_unbind_player()
	_disconnect(_players, &"child_entered_tree", _on_player_entered)
	_disconnect(_players, &"child_exiting_tree", _on_player_exiting)
	_disconnect(_main, &"world_changed", _on_world_changed)
	_disconnect(_wallet, &"wager_changed", _on_wager_changed)
	_disconnect(_debug_hub, &"console_opened", _on_console_opened)
	_disconnect(_debug_hub, &"console_closed", _on_console_closed)
	if is_instance_valid(_debug_hub):
		_debug_hub.call("unwatch", &"tutorial/state")
		_debug_hub.call("unregister_command", &"tutorial_status")


func start_tutorial() -> void:
	_started = true
	_finished = false
	_dismissed = true
	_lesson_index = 0
	_page = Page.LESSON
	_set_panel_open(true)
	_begin_lesson()
	_log("Started local walkthrough.")


func get_status() -> Dictionary:
	return {
		"open": _active,
		"started": _started,
		"finished": _finished,
		"lesson": str(_current_lesson().lesson_id) if not _lessons.is_empty() else "",
		"index": _lesson_index,
		"total": _lessons.size(),
		"step_completed": _step_completed,
	}


func _debug_status(_args: Array[Variant]) -> Dictionary:
	return get_status()


func _current_lesson() -> TutorialLesson:
	return _lessons[_lesson_index]


func _on_primary_pressed() -> void:
	if _page == Page.WELCOME or _page == Page.FINISHED:
		start_tutorial()
	elif _step_completed:
		_advance_lesson()


func _on_back_pressed() -> void:
	if _page != Page.LESSON or _lesson_index == 0:
		return
	_lesson_index -= 1
	_begin_lesson()


func _on_skip_pressed() -> void:
	if _page != Page.LESSON:
		_on_close_pressed()
		return
	_log("Skipped lesson %s." % _current_lesson().lesson_id)
	_advance_lesson()


func _on_close_pressed() -> void:
	_dismissed = true
	_set_panel_open(false)
	_save_progress()


func _on_open_pressed() -> void:
	_set_panel_open(true)
	_reset_observation()
	# Opening a guide leaves the cursor available for its buttons.


func _set_panel_open(open: bool) -> void:
	_active = open
	_frame.visible = open
	_open_button.visible = not open
	_access_hint.visible = not open
	_advance_timer.stop()
	_refresh_view()


func _begin_lesson() -> void:
	_advance_timer.stop()
	_scroll.scroll_vertical = 0
	_step_completed = _current_lesson().goal == TutorialLesson.Goal.READ
	_reset_observation()
	_refresh_view()
	_save_progress()
	_log("Lesson: %s." % _current_lesson().lesson_id)


func _advance_lesson() -> void:
	_advance_timer.stop()
	if _lesson_index + 1 < _lessons.size():
		_lesson_index += 1
		_begin_lesson()
		return
	_finished = true
	_page = Page.FINISHED
	_refresh_view()
	_save_progress()
	_log("Reached the end of the local walkthrough.")


func _complete_step() -> void:
	if not _active or _page != Page.LESSON or _step_completed:
		return
	_step_completed = true
	_refresh_view()
	_advance_timer.start()
	_log("Practiced lesson %s." % _current_lesson().lesson_id)


func _on_advance_timer_timeout() -> void:
	if _active and _page == Page.LESSON and _step_completed:
		_advance_lesson()


func _refresh_view() -> void:
	_progress.max_value = _lessons.size()
	_progress.value = _lessons.size() if _finished else _lesson_index
	_back_button.visible = _page == Page.LESSON
	_back_button.disabled = _lesson_index == 0
	_skip_button.visible = _page != Page.FINISHED
	_primary_button.disabled = false
	_open_button.text = "Resume tutorial" if _started and not _finished else "Tutorial"
	if _page == Page.WELCOME:
		_chapter_label.text = "FOWL PLAY / FIELD GUIDE"
		_progress_label.text = "LEARN WHILE YOU PLAY"
		_title.text = "New to The House?"
		_instruction.text = "Practice moving, handling objects and combat, then learn the shared wallet and casino games."
		_tip.text = "Practice steps advance when you do them. Skip any step, hide the guide, or replay it later. Your game keeps running."
		_status_label.text = "%s: free the cursor to choose Start or Later." % action_label(&"ui_cancel")
		_primary_button.text = "Start tutorial"
		_skip_button.text = "Later"
	elif _page == Page.FINISHED:
		_chapter_label.text = "FOWL PLAY / FIELD GUIDE"
		_progress_label.text = "GUIDE FINISHED"
		_title.text = "Ready for The House"
		_instruction.text = "Move together, watch the shared wallet, and keep an eye on the quota and timer."
		_tip.text = "Replay whenever you want to practice again, including any steps you skipped. Hide closes this guide."
		_status_label.text = "The Tutorial button stays available in every world."
		_primary_button.text = "Replay tutorial"
	else:
		var lesson: TutorialLesson = _current_lesson()
		_chapter_label.text = "FIELD GUIDE / %s" % str(lesson.get_parent().name).trim_suffix("Lessons").to_upper()
		_progress_label.text = "%02d / %02d" % [_lesson_index + 1, _lessons.size()]
		_title.text = lesson.title
		_instruction.text = format_lesson_text(lesson.instruction)
		_tip.text = format_lesson_text(lesson.tip)
		_primary_button.text = "Continue" if lesson.goal == TutorialLesson.Goal.READ else "Next"
		_primary_button.disabled = not _step_completed
		_skip_button.text = "Skip step"
		if lesson.goal == TutorialLesson.Goal.READ:
			_status_label.text = "%s: free the cursor, then Continue." % action_label(&"ui_cancel")
		elif _step_completed:
			_status_label.text = format_lesson_text(lesson.completion_text)
		else:
			_status_label.text = _practice_status()
	var console_open: bool = is_instance_valid(_debug_hub) and bool(_debug_hub.call("is_console_open"))
	set_process(_active and _page == Page.LESSON and not _step_completed and not console_open)
	# UI mode follows input events even while practice polling is stopped.
	set_process_input(true)
	_sync_mouse_controls()


func _practice_status() -> String:
	if not _is_mouse_captured():
		return "Click the game outside this guide to practice."
	return "Try it in the game. You can skip this step."


func _sync_mouse_controls() -> void:
	var captured: bool = _is_mouse_captured()
	if int(captured) == _last_mouse_captured:
		return
	_last_mouse_captured = int(captured)
	for button: Button in _buttons:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE if captured else Control.MOUSE_FILTER_STOP
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE if captured else Control.MOUSE_FILTER_PASS
	if _active and _page == Page.LESSON and not _step_completed:
		_status_label.text = _practice_status()


func _on_console_opened() -> void:
	$Screen.hide()
	_advance_timer.paused = true
	_reset_observation()
	set_process(false)


func _on_console_closed() -> void:
	$Screen.show()
	_advance_timer.paused = false
	_refresh_view()


func _fit_frame() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_frame.offset_left = -minf(396.0, viewport_size.x - 16.0)


func format_lesson_text(source: String) -> String:
	var result: String = source
	for action: StringName in INPUT_ACTIONS:
		result = result.replace("{%s}" % action, action_label(action))
	result = result.replace("{charge_seconds}", str(TUNING.CHARGED_PUNCH_HOLD_SECONDS))
	result = result.replace("{throw_seconds}", str(TUNING.THROW_AUTO_FIRE_SECONDS))
	return result.replace("{max_days}", str(RUN_RULES.MAX_DAYS))


func action_label(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event: InputEventKey = event as InputEventKey
			var key: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
			return OS.get_keycode_string(key)
		if event is InputEventMouseButton:
			var mouse_event: InputEventMouseButton = event as InputEventMouseButton
			if mouse_event.button_index == MOUSE_BUTTON_LEFT:
				return "Left mouse"
			if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
				return "Right mouse"
			return event.as_text()
	return str(action).replace("_", " ")


func _on_player_entered(_node: Node) -> void:
	_rebind_local_player.call_deferred()


func _on_player_exiting(node: Node) -> void:
	if node == _player:
		_unbind_player()
		_reset_observation()
		_rebind_local_player.call_deferred()


func _rebind_local_player() -> void:
	if not is_instance_valid(_players):
		return
	for child: Node in _players.get_children():
		if child.is_queued_for_deletion() or not child.is_node_ready():
			continue
		var candidate: CharacterBody3D = child as CharacterBody3D
		if candidate == null or not bool(candidate.get("is_local_player")):
			continue
		if candidate == _player:
			return
		_unbind_player()
		_player = candidate
		_carrier = _player.get_node_or_null("Carrier") as Carrier
		_focus = _player.get_node_or_null("Head/Camera3D/Focus")
		_head = _player.get_node_or_null("Head") as Node3D
		_right_hand = _player.get_node_or_null("Head/Camera3D/ViewmodelHands/RightHand") as Hand
		if is_instance_valid(_carrier):
			_carrier.carry_started.connect(_on_carry_started)
			_carrier.carry_ended.connect(_on_carry_ended)
		if is_instance_valid(_focus):
			_focus.connect("focus_target_changed", _on_focus_target_changed)
		_reset_observation()
		return


func _unbind_player() -> void:
	_disconnect(_carrier, &"carry_started", _on_carry_started)
	_disconnect(_carrier, &"carry_ended", _on_carry_ended)
	_disconnect(_focus, &"focus_target_changed", _on_focus_target_changed)
	_player = null
	_carrier = null
	_focus = null
	_head = null
	_right_hand = null
	_focused_target = null


func _disconnect(source: Node, signal_name: StringName, callback: Callable) -> void:
	if is_instance_valid(source) and source.has_signal(signal_name) and source.is_connected(signal_name, callback):
		source.disconnect(signal_name, callback)


func _on_world_changed(_previous: int, _current: int) -> void:
	# Main emits before it repositions persistent players; sample after that move.
	_reset_observation.call_deferred()


func _reset_observation() -> void:
	_measured_amount = 0.0
	_jump_requested_at = -1
	_parry_requested_at = -1
	_punch_pressed_at = -1
	_punch_released_at = -1
	_punch_was_carrying = false
	_punch_held_seconds = 0.0
	_windup_seen = false
	_throw_charge_seen = false
	_sample_baseline()


func _sample_baseline() -> void:
	if is_instance_valid(_player):
		_last_position = _player.global_position
		_last_yaw = _player.rotation.y
	if is_instance_valid(_head):
		_last_pitch = _head.rotation.x


func _can_observe_input() -> bool:
	return _active and _page == Page.LESSON and not _step_completed \
		and is_instance_valid(_player) and not _player.is_queued_for_deletion() \
		and not bool(_player.get("is_limp")) and not bool(_player.get("is_recovering")) \
		and not bool(_player.get("terminal_movement_locked")) \
		and _is_mouse_captured() \
		and not (is_instance_valid(_debug_hub) and bool(_debug_hub.call("is_console_open")))


## Kept separate from action guards so headless tests can model a real display.
func _is_mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	_sync_mouse_controls()
	if not event is InputEventMouseMotion:
		# Player/terminals can change mouse mode later in this event's dispatch.
		_sync_mouse_controls.call_deferred()
	if not _can_observe_input() or event.is_echo():
		return
	# Observe only. Never consume an event or send a second gameplay request.
	if event.is_action_pressed("jump"):
		_jump_requested_at = Time.get_ticks_msec()
	if event.is_action_pressed("parry") and not _player.call("is_carrying"):
		_parry_requested_at = Time.get_ticks_msec()
	if event.is_action_pressed("punch"):
		_punch_pressed_at = Time.get_ticks_msec()
		_punch_released_at = -1
		_punch_was_carrying = is_instance_valid(_carrier) and _carrier.is_holding()
		_windup_seen = false
		_throw_charge_seen = false
	elif event.is_action_released("punch") and _punch_pressed_at >= 0:
		_punch_released_at = Time.get_ticks_msec()
		_punch_held_seconds = float(_punch_released_at - _punch_pressed_at) / 1000.0
		_windup_seen = _windup_seen or (is_instance_valid(_right_hand) and _right_hand.is_punching)


func _process(_delta: float) -> void:
	_sync_mouse_controls()
	var lesson: TutorialLesson = _current_lesson()
	if lesson.goal == TutorialLesson.Goal.CASINO:
		if is_instance_valid(_main) and _main.has_method("get_active_world") and int(_main.get("active_world")) == 1:
			_complete_step()
		return
	if not _can_observe_input():
		# Do not accumulate motion, held keys, or terminal typing while suspended.
		_reset_observation()
		return
	var displacement: Vector3 = _player.global_position - _last_position
	var distance: float = Vector2(displacement.x, displacement.z).length()
	var look_distance: float = absf(angle_difference(_last_yaw, _player.rotation.y))
	if is_instance_valid(_head):
		look_distance += absf(_head.rotation.x - _last_pitch)
	_sample_baseline()
	if is_instance_valid(_right_hand):
		_windup_seen = _windup_seen or (_punch_pressed_at >= 0 and _right_hand.is_punching)
	if is_instance_valid(_carrier) and _carrier.is_charging_throw:
		_throw_charge_seen = _throw_charge_seen or _carrier.get_charge_ratio() >= 0.5
	match lesson.goal:
		TutorialLesson.Goal.LOOK:
			_measured_amount += look_distance
		TutorialLesson.Goal.MOVE, TutorialLesson.Goal.SPRINT:
			var moving: bool = Input.get_vector("move_left", "move_right", "move_forward", "move_back").length_squared() > 0.01
			var sprinting: bool = Input.is_action_pressed("sprint") and Vector2(_player.velocity.x, _player.velocity.z).length() > TUNING.PLAYER_SPEED_MPS
			if moving and distance < 1.0 and (lesson.goal == TutorialLesson.Goal.MOVE or sprinting):
				_measured_amount += distance
		TutorialLesson.Goal.JUMP:
			if _recent(_jump_requested_at, 500) and _player.velocity.y > 0.5 and not _player.is_on_floor():
				_complete_step()
		TutorialLesson.Goal.FOCUS:
			if is_instance_valid(_focused_target) and _focused_target.enabled:
				_complete_step()
		TutorialLesson.Goal.GRAB:
			if is_instance_valid(_carrier) and _carrier.is_holding():
				_complete_step()
		TutorialLesson.Goal.JAB:
			# This is control practice, not proof of a hit on another player.
			if _recent(_punch_released_at, 1500) and not _punch_was_carrying and _punch_held_seconds < TUNING.CHARGED_PUNCH_HOLD_SECONDS and _windup_seen and is_instance_valid(_right_hand) and _right_hand.is_punching:
				_complete_step()
		TutorialLesson.Goal.CHARGE:
			var held_seconds: float = float(Time.get_ticks_msec() - _punch_pressed_at) / 1000.0
			if _recent(_punch_pressed_at, 3000) and not _punch_was_carrying and held_seconds >= TUNING.CHARGED_PUNCH_HOLD_SECONDS and _windup_seen and _player.velocity.length() >= TUNING.LUNGE_SPEED_MPS * 0.9:
				_complete_step()
		TutorialLesson.Goal.PARRY:
			if _recent(_parry_requested_at, 1500) and is_instance_valid(_right_hand) and _right_hand.is_guarding:
				_complete_step()
	var measures_motion: bool = lesson.goal == TutorialLesson.Goal.LOOK or lesson.goal == TutorialLesson.Goal.MOVE or lesson.goal == TutorialLesson.Goal.SPRINT
	if measures_motion and _measured_amount >= lesson.target_amount:
		_complete_step()


func _recent(timestamp: int, window_ms: int) -> bool:
	return timestamp >= 0 and Time.get_ticks_msec() - timestamp <= window_ms


func _on_focus_target_changed(target: Interactable) -> void:
	_focused_target = target


func _on_carry_started(_item: Node3D) -> void:
	if _can_observe_input() and _current_lesson().goal == TutorialLesson.Goal.GRAB:
		_complete_step()


func _on_carry_ended() -> void:
	# Carry signals include forced releases. Require matching local Q input too.
	if not _can_observe_input() or not _punch_was_carrying:
		return
	var goal: TutorialLesson.Goal = _current_lesson().goal
	if goal == TutorialLesson.Goal.DROP and _recent(_punch_released_at, 1500) and _punch_held_seconds < TUNING.THROW_AUTO_FIRE_SECONDS:
		_complete_step()
	elif goal == TutorialLesson.Goal.THROW and _recent(_punch_pressed_at, 3000) and _throw_charge_seen:
		var held_seconds: float = float(Time.get_ticks_msec() - _punch_pressed_at) / 1000.0
		if held_seconds >= TUNING.THROW_AUTO_FIRE_SECONDS and (_punch_released_at < 0 or _punch_held_seconds >= TUNING.THROW_AUTO_FIRE_SECONDS):
			_complete_step()


func _on_wager_changed(wager_id: String, status: String) -> void:
	if not _active or _page != Page.LESSON or _current_lesson().goal != TutorialLesson.Goal.WAGER or not is_instance_valid(_player):
		return
	if status not in ["reserved", "locked", "settled"]:
		return
	var wager: Dictionary = _wallet.call("get_wager", wager_id)
	if int(wager.get("peer_id", -1)) == int(_player.get("input_peer_id")):
		_complete_step()


func _load_progress() -> void:
	if not remember_progress:
		return
	var config: ConfigFile = ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	_dismissed = bool(config.get_value("tutorial", "dismissed", false))
	_started = bool(config.get_value("tutorial", "started", false))
	_finished = bool(config.get_value("tutorial", "finished", false))
	var lesson_id: StringName = StringName(str(config.get_value("tutorial", "lesson", "")))
	for index: int in range(_lessons.size()):
		if _lessons[index].lesson_id == lesson_id:
			_lesson_index = index
			break
	_step_completed = _current_lesson().goal == TutorialLesson.Goal.READ


func _save_progress() -> void:
	if not remember_progress:
		return
	var config: ConfigFile = ConfigFile.new()
	config.set_value("tutorial", "dismissed", _dismissed)
	config.set_value("tutorial", "started", _started)
	config.set_value("tutorial", "finished", _finished)
	config.set_value("tutorial", "lesson", str(_current_lesson().lesson_id))
	var result: Error = config.save(SAVE_PATH)
	if result != OK and is_instance_valid(_debug_hub):
		_debug_hub.call("warn", &"tutorial", "Could not save local tutorial preferences: %s" % error_string(result))


func _log(message: String) -> void:
	if is_instance_valid(_debug_hub):
		_debug_hub.call("log", &"tutorial", message)
