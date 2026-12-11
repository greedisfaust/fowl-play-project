## Main menu, connection flow, and lightweight in-game reference.
extends CanvasLayer

const FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")
const FONT_BOLD: Font = preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const GAME_SCENE_PATH: String = "res://world/main.tscn"
const PANEL_WIDTH: float = 680.0

var _network: Node
var _settings: Node
var _main: Node
var _body: VBoxContainer
var _status_label: Label
var _address_input: LineEdit
var _mode: String = "menu"
var _game_started: bool = false


func _ready() -> void:
	layer = 50
	_network = get_node_or_null("/root/Network")
	_settings = get_node_or_null("/root/SettingsManager")
	_main = get_parent()
	if is_instance_valid(_network):
		if _network.has_signal("session_started"):
			_network.session_started.connect(_on_session_started)
		if _network.has_signal("session_ended"):
			_network.session_ended.connect(_on_session_ended)
	_build_shell()
	_show_main_menu()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _input(event: InputEvent) -> void:
	if not _game_started or not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if _mode == "playing":
		_show_pause_menu()
	elif _mode == "pause":
		_resume_game()
	elif _mode == "settings" or _mode == "how_to_play":
		_show_pause_menu()


func _process(_delta: float) -> void:
	if _game_started or not is_instance_valid(_network):
		return
	var status: String = str(_network.get("status"))
	if _mode == "host_starting":
		if status == "hosting":
			_show_host_ready()
		elif status == "failed":
			_show_error("HOST COULD NOT START. CHECK THE PORT OR NETWORK.")
	elif _mode == "joining":
		if status == "connected":
			_start_game()
		elif status == "failed":
			_show_error("COULD NOT CONNECT. CHECK THE HOST IP AND TRY AGAIN.")


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.012, 0.018, 0.024, 1.0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var top_rule := ColorRect.new()
	top_rule.color = Color(0.72, 0.49, 0.20, 0.9)
	top_rule.anchor_left = 0.08
	top_rule.anchor_right = 0.92
	top_rule.offset_top = 48.0
	top_rule.offset_bottom = 50.0
	add_child(top_rule)

	# Keep the menu inside the usable viewport and allow vertical scrolling
	# on smaller screens or pages with more content.
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var panel_width: float = minf(PANEL_WIDTH, maxf(280.0, viewport_size.x - 40.0))
	var content_margin: float = clampf(panel_width * 0.062, 16.0, 42.0)

	var scroll := ScrollContainer.new()
	scroll.name = "MenuScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 64.0
	scroll.offset_bottom = -42.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "MenuPanel"
	panel.custom_minimum_size = Vector2(panel_width, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.033, 0.040, 0.96)
	panel_style.border_color = Color(0.47, 0.34, 0.18, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = content_margin
	panel_style.content_margin_right = content_margin
	panel_style.content_margin_top = minf(34.0, content_margin)
	panel_style.content_margin_bottom = minf(34.0, content_margin)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	panel.add_child(margin)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 14)
	margin.add_child(_body)

	var footer := Label.new()
	footer.text = "A CO-OP CASINO NIGHTMARE  •  UP TO 4 PLAYERS"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_override("font", FONT)
	footer.add_theme_font_size_override("font_size", 12)
	footer.add_theme_color_override("font_color", Color(0.52, 0.55, 0.56))
	footer.anchor_left = 0.08
	footer.anchor_right = 0.92
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -34.0
	footer.offset_bottom = -14.0
	add_child(footer)


func _clear_body() -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


func _add_title(heading: String = "FOWL PLAY", subtitle: String = "") -> void:
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_BOLD)
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.91, 0.75, 0.46))
	_body.add_child(title)
	if not subtitle.is_empty():
		var sub := Label.new()
		sub.text = subtitle
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_override("font", FONT)
		sub.add_theme_font_size_override("font_size", 13)
		sub.add_theme_color_override("font_color", Color(0.69, 0.70, 0.68))
		_body.add_child(sub)


func _add_separator() -> void:
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1.0
	rule.color = Color(0.42, 0.32, 0.20, 0.8)
	_body.add_child(rule)


func _make_button(label: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", FONT_BOLD)
	button.add_theme_font_size_override("font_size", 16)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.34, 0.24, 0.13, 1.0) if primary else Color(0.055, 0.070, 0.078, 1.0)
	normal.border_color = Color(0.77, 0.58, 0.29, 1.0) if primary else Color(0.22, 0.26, 0.28, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 10.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.46, 0.33, 0.17, 1.0) if primary else Color(0.10, 0.13, 0.14, 1.0)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.25, 0.18, 0.10, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", Color(0.94, 0.91, 0.84))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.pressed.connect(callback)
	return button


func _add_status(message: String, warning: bool = false) -> void:
	_status_label = Label.new()
	_status_label.text = message
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_override("font", FONT)
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.96, 0.40, 0.34) if warning else Color(0.77, 0.72, 0.61))
	_body.add_child(_status_label)


func _show_main_menu() -> void:
	_mode = "menu"
	_clear_body()
	_add_title("FOWL PLAY", "THE HOUSE ALWAYS WINS. PROVE IT WRONG.")
	_add_separator()
	_body.add_child(_make_button("HOST GAME", _on_host_pressed, true))
	_body.add_child(_make_button("JOIN GAME", _show_join_menu))
	_body.add_child(_make_button("HOW TO PLAY", _show_how_to_play))
	_body.add_child(_make_button("SETTINGS", _show_settings))
	_body.add_child(_make_button("QUIT", _quit_game))
	_add_status("HOST A SESSION FOR FRIENDS OR ENTER A HOST'S IPv4 ADDRESS.")


func _on_host_pressed() -> void:
	if not is_instance_valid(_network):
		_show_error("NETWORK SERVICE IS UNAVAILABLE.")
		return
	# Reuse an existing host, or clear any stale/client session before hosting.
	if _network.get("peer") != null:
		if bool(_network.get("is_host")) and str(_network.get("status")) == "hosting":
			_show_host_ready()
			return
		_network.call("shutdown")
	_mode = "host_starting"
	_clear_body()
	_add_title("OPENING THE HOUSE")
	_add_status("STARTING HOST SESSION. PLEASE WAIT...")
	var result: String = str(_network.call("_request_session", true, ""))
	if not result.begins_with("Starting host"):
		_show_error(result.to_upper())


func _show_host_ready() -> void:
	if _mode != "host_starting":
		return
	_mode = "host_ready"
	_clear_body()
	_add_title("THE HOUSE IS OPEN")
	_add_separator()
	var addresses: PackedStringArray = PackedStringArray()
	for address: String in IP.get_local_addresses():
		if address.is_valid_ip_address() and address.contains(".") and not address.begins_with("127.") and not addresses.has(address):
			addresses.append(address)
	var address_text: String = "\n".join(addresses)
	if address_text.is_empty():
		address_text = "NO LAN IPv4 ADDRESS FOUND"
	_add_status("SHARE THIS ADDRESS WITH YOUR FRIENDS:\n\n%s\n\nPORT: %d" % [address_text, int(_network.get("port"))])
	_body.add_child(_make_button("COPY FIRST IP", _copy_host_address))
	_body.add_child(_make_button("ENTER GAME", _start_game, true))
	_body.add_child(_make_button("BACK TO MENU", _cancel_session))


func _copy_host_address() -> void:
	for address: String in IP.get_local_addresses():
		if address.is_valid_ip_address() and address.contains(".") and not address.begins_with("127."):
			DisplayServer.clipboard_set("%s:%d" % [address, int(_network.get("port"))])
			_add_status("HOST ADDRESS COPIED: %s:%d" % [address, int(_network.get("port"))])
			return


func _show_join_menu() -> void:
	_mode = "join_form"
	_clear_body()
	_add_title("JOIN THE HOUSE")
	_add_separator()
	var prompt := Label.new()
	prompt.text = "ENTER THE HOST'S LOCAL IPv4 ADDRESS."
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_override("font", FONT)
	prompt.add_theme_font_size_override("font_size", 13)
	prompt.add_theme_color_override("font_color", Color(0.72, 0.73, 0.70))
	_body.add_child(prompt)
	_address_input = LineEdit.new()
	_address_input.placeholder_text = "e.g. 192.168.1.25"
	_address_input.custom_minimum_size.y = 46.0
	_address_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_address_input.add_theme_font_override("font", FONT)
	_address_input.add_theme_font_size_override("font_size", 18)
	_address_input.text_submitted.connect(_on_join_submitted)
	_body.add_child(_address_input)
	_body.add_child(_make_button("CONNECT", _on_join_pressed, true))
	_body.add_child(_make_button("BACK", _show_main_menu))


func _on_join_submitted(_text: String) -> void:
	_on_join_pressed()


func _on_join_pressed() -> void:
	if not is_instance_valid(_network):
		_show_error("NETWORK SERVICE IS UNAVAILABLE.")
		return
	var entered_address: String = _address_input.text.strip_edges()
	var address_parts: PackedStringArray = entered_address.split(":")
	var address: String = address_parts[0] if not address_parts.is_empty() else ""
	var requested_port: int = int(_network.get("port"))
	if address_parts.size() == 2:
		if not address_parts[1].is_valid_int():
			_add_status("PORT MUST BE A NUMBER BETWEEN 1 AND 65535.", true)
			return
		requested_port = int(address_parts[1])
	elif address_parts.size() > 2:
		_add_status("ENTER AN IPv4 ADDRESS, OPTIONALLY FOLLOWED BY :PORT.", true)
		return
	if not address.is_valid_ip_address() or not address.contains("."):
		_add_status("ENTER A VALID IPv4 ADDRESS.", true)
		return
	if requested_port < 1 or requested_port > 65535:
		_add_status("PORT MUST BE A NUMBER BETWEEN 1 AND 65535.", true)
		return
	_network.set("port", requested_port)
	_mode = "joining"
	_clear_body()
	_add_title("CONTACTING THE HOUSE")
	_add_status("CONNECTING TO %s:%d..." % [address, int(_network.get("port"))])
	var result: String = str(_network.call("_request_session", false, address))
	if not result.begins_with("Joining "):
		_show_error(result.to_upper())


func _show_error(message: String) -> void:
	_mode = "error"
	_clear_body()
	_add_title("CONNECTION FAILED")
	_add_status(message, true)
	_body.add_child(_make_button("TRY AGAIN", _show_join_menu, true))
	_body.add_child(_make_button("MAIN MENU", _show_main_menu))


func _show_how_to_play() -> void:
	_mode = "how_to_play"
	_clear_body()
	_add_title("HOW TO PLAY", "A QUICK GUIDE BEFORE YOU ENTER.")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 330.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	_add_guide_section(content, "01  GET MOVING", "WASD  Move\nMOUSE  Look around\nSPACE  Jump\nSHIFT  Sprint\nE  Interact with nearby devices\nLEFT CLICK  Use the focused object")
	_add_guide_section(content, "02  PLAY THE TABLES", "Approach a casino table and interact. Set your wager on its keypad, confirm it, then make the table's game selection. Read each table's instructions before committing your money.")
	_add_guide_section(content, "03  THE GAMES", "Try Chicken Cross, Egg Plinko, Cluckpot, Eggsweeper, Perya, and Wheel of Fortune. Each game has its own risk and payout rules. Your team's wallet is shared.")
	_add_guide_section(content, "04  BEAT THE QUOTA", "Every casino day has a money quota and a five-minute timer. The timer begins when the first player leaves the elevator. Reach the quota, then get the whole team back to the elevator before time runs out.")
	_add_guide_section(content, "05  REST AND REPEAT", "Returning to the Apartment ends the casino day. Use the Apartment to regroup, then take the elevator back for the next day. Survive the ten-day contract and settle the debt.")
	_add_guide_section(content, "06  WATCH YOUR BACK", "Q  Quick punch; hold Q to charge a stronger punch\nF  Parry an incoming punch\nYou can knock other players down, but a fight can cost your team precious time.")
	_body.add_child(_make_button("BACK", _show_pause_menu if _game_started else _show_main_menu))


func _add_guide_section(parent: VBoxContainer, heading: String, body: String) -> void:
	var title := Label.new()
	title.text = heading
	title.add_theme_font_override("font", FONT_BOLD)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.91, 0.73, 0.43))
	parent.add_child(title)
	var description := Label.new()
	description.text = body
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_override("font", FONT)
	description.add_theme_font_size_override("font_size", 13)
	description.add_theme_color_override("font_color", Color(0.82, 0.83, 0.80))
	parent.add_child(description)


func _show_settings() -> void:
	_mode = "settings"
	_clear_body()
	_add_title("SETTINGS", "CHANGES ARE SAVED AUTOMATICALLY.")
	if not is_instance_valid(_settings):
		_add_status("SETTINGS SERVICE IS UNAVAILABLE.", true)
		_body.add_child(_make_button("BACK", _show_main_menu))
		return
	_add_slider_row("MASTER VOLUME", float(_settings.get("master_volume")), 0.0, 1.0, 0.01, func(value: float) -> void: _settings.call("set_master_volume", value), "%.0f%%")
	_add_slider_row("MOUSE SENSITIVITY", float(_settings.get("mouse_sensitivity")), 0.001, 0.010, 0.0005, func(value: float) -> void: _settings.call("set_mouse_sensitivity", value), "%.4f")
	var fullscreen := CheckButton.new()
	fullscreen.text = "FULLSCREEN"
	fullscreen.button_pressed = bool(_settings.get("fullscreen"))
	fullscreen.add_theme_font_override("font", FONT)
	fullscreen.toggled.connect(func(value: bool) -> void: _settings.call("set_fullscreen", value))
	_body.add_child(fullscreen)
	var vsync := CheckButton.new()
	vsync.text = "VERTICAL SYNC"
	vsync.button_pressed = bool(_settings.get("vsync_enabled"))
	vsync.add_theme_font_override("font", FONT)
	vsync.toggled.connect(func(value: bool) -> void: _settings.call("set_vsync_enabled", value))
	_body.add_child(vsync)
	_body.add_child(_make_button("RESET DEFAULTS", func() -> void:
		_settings.call("reset_defaults")
		_show_settings()
	))
	_body.add_child(_make_button("BACK", _show_pause_menu if _game_started else _show_main_menu))


func _add_slider_row(label_text: String, initial: float, minimum: float, maximum: float, step: float, callback: Callable, format: String) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.82, 0.83, 0.80))
	row.add_child(label)
	var controls := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = clampf(initial, minimum, maximum)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(callback)
	controls.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 82.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_override("font", FONT)
	value_label.add_theme_font_size_override("font_size", 12)
	value_label.text = format % initial
	slider.value_changed.connect(func(value: float) -> void: value_label.text = format % value)
	controls.add_child(value_label)
	row.add_child(controls)
	_body.add_child(row)


func _on_session_started() -> void:
	if _mode == "host_starting":
		_show_host_ready()


func _on_session_ended() -> void:
	# _switch_session() intentionally shuts down the previous peer before
	# creating the requested one. That cleanup emits session_ended too;
	# it must not be mistaken for a real host/client disconnection.
	if is_instance_valid(_network) and bool(_network.get("_switching_session")):
		return
	if _mode == "host_starting" or _mode == "joining":
		call_deferred("_show_error", "SESSION ENDED. CHECK YOUR CONNECTION AND TRY AGAIN.")


func _cancel_session() -> void:
	if is_instance_valid(_network):
		_network.call("shutdown")
	_show_main_menu()


func _show_pause_menu() -> void:
	if not _game_started:
		return
	_mode = "pause"
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_clear_body()
	_add_title("GAME PAUSED", "TAKE A BREATHER. THE HOUSE IS WAITING.")
	_add_separator()
	_body.add_child(_make_button("RESUME", _resume_game, true))
	_body.add_child(_make_button("SETTINGS", _show_settings))
	_body.add_child(_make_button("HOW TO PLAY", _show_how_to_play))
	_body.add_child(_make_button("LEAVE SESSION", _leave_session))


func _resume_game() -> void:
	if not _game_started:
		return
	_mode = "playing"
	visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _leave_session() -> void:
	if is_instance_valid(_network):
		_network.call("shutdown")
	_game_started = false
	_mode = "menu"
	get_tree().reload_current_scene()


func _start_game() -> void:
	if _game_started:
		return
	_game_started = true
	_mode = "playing"
	if is_instance_valid(_main) and _main.has_method("start_game"):
		_main.call("start_game")
	visible = false


func _quit_game() -> void:
	get_tree().quit()
