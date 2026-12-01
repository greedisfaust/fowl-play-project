## Presentation-only controller for the reusable two-column casino betting display.
## Attach to a terminal controller node and assign its BaseTable, ScreenText, and profile.
extends Node

signal display_refreshed

@export_group("References")
@export var table: BaseTable
@export var screen_text: ScreenText
@export var profile: BettingTerminalProfile

var _pending_wager_amount: int = 0
var _wallet: Node = null
var _network: Node = null
var _network_snapshot_active: bool = false
var _network_wagers: Array[Dictionary] = []
var _network_available_balance: int = 0
var _network_nearby_peer_ids: Array[int] = []
var _player_row_colors: Dictionary = {}
var _presentation_override_active: bool = false
var _presentation_override_markup: String = ""
var _presentation_override_horizontal_alignment: int = HORIZONTAL_ALIGNMENT_CENTER
var _presentation_override_vertical_alignment: int = VERTICAL_ALIGNMENT_CENTER
var _result_flash_tween: Tween

func _ready() -> void:
	_wallet = get_node_or_null("/root/CasinoWallet")
	_network = get_node_or_null("/root/Network")
	if not is_instance_valid(table):
		push_warning("BettingTerminalDisplay requires a BaseTable reference.")
	if not is_instance_valid(screen_text):
		push_warning("BettingTerminalDisplay requires a ScreenText reference.")
	if profile == null:
		push_warning("BettingTerminalDisplay requires a BettingTerminalProfile resource.")
	if is_instance_valid(table):
		_connect_table_signals()
	if is_instance_valid(_wallet):
		if _wallet.has_signal("wallet_changed"):
			_wallet.wallet_changed.connect(_on_wallet_changed)
		if _wallet.has_signal("wager_changed"):
			_wallet.wager_changed.connect(_on_wager_changed)
	if is_instance_valid(_network) and _network.has_signal("identity_roster_changed"):
		_network.identity_roster_changed.connect(_on_identity_roster_changed)
	# This controller is an earlier sibling than the nested WorldScreen in some
	# terminal scenes. Defer the first render until every ScreenText child has
	# completed _ready() and its BBCode/font setup.
	call_deferred("refresh_display")

func _exit_tree() -> void:
	_disconnect_table_signals()
	if is_instance_valid(_wallet):
		if _wallet.has_signal("wallet_changed") and _wallet.wallet_changed.is_connected(_on_wallet_changed):
			_wallet.wallet_changed.disconnect(_on_wallet_changed)
		if _wallet.has_signal("wager_changed") and _wallet.wager_changed.is_connected(_on_wager_changed):
			_wallet.wager_changed.disconnect(_on_wager_changed)
	if is_instance_valid(_network) and _network.has_signal("identity_roster_changed") and _network.identity_roster_changed.is_connected(_on_identity_roster_changed):
		_network.identity_roster_changed.disconnect(_on_identity_roster_changed)

## Called by the shared keypad controller whenever any player edits the shared amount.
func set_pending_wager_amount(amount: int) -> void:
	_pending_wager_amount = maxi(amount, 0)
	# As soon as a player starts entering the next wager on an idle table,
	# replace the previous result screen with the normal betting interface.
	if _presentation_override_active and _pending_wager_amount > 0 and is_instance_valid(table):
		if int(table.get("state")) == BaseTable.TableState.IDLE:
			_presentation_override_active = false
			_presentation_override_markup = ""
	refresh_display()

func get_pending_wager_amount() -> int:
	return _pending_wager_amount

## Applies host-published table/wallet data on non-authority peers.
func set_network_snapshot(wagers: Array[Dictionary], available_balance: int, nearby_peer_ids: Array[int] = []) -> void:
	_network_snapshot_active = true
	_network_wagers = wagers.duplicate(true)
	_network_available_balance = maxi(available_balance, 0)
	_network_nearby_peer_ids = nearby_peer_ids.duplicate()
	refresh_display()

func clear_network_snapshot() -> void:
	_network_snapshot_active = false
	_network_wagers.clear()
	_network_available_balance = 0
	_network_nearby_peer_ids.clear()
	refresh_display()

## Call after profile/context changes made at runtime.
func set_profile(next_profile: BettingTerminalProfile) -> void:
	profile = next_profile
	refresh_display()

## Temporarily replaces the betting layout with game-result content.
## The override remains active across wallet/table refreshes until explicitly cleared.
func set_presentation_override(markup: String, horizontal_alignment: int = HORIZONTAL_ALIGNMENT_CENTER, vertical_alignment: int = VERTICAL_ALIGNMENT_CENTER) -> void:
	_presentation_override_active = true
	_presentation_override_markup = markup
	_presentation_override_horizontal_alignment = horizontal_alignment
	_presentation_override_vertical_alignment = vertical_alignment
	if is_instance_valid(screen_text):
		screen_text.modulate = Color.WHITE
	refresh_display()

func clear_presentation_override() -> void:
	if not _presentation_override_active:
		return
	_presentation_override_active = false
	_presentation_override_markup = ""
	refresh_display()

## Live pointer readout during Wheel of Fortune spins.
## Live pointer readout during Wheel of Fortune spins.
func show_live_multiplier(multiplier: float) -> void:
	if not is_instance_valid(screen_text):
		return
	var color_hex: String = "f6c85f"
	if multiplier >= 20.0:
		color_hex = "ffd45c"
	elif multiplier >= 2.0:
		color_hex = "72e0a4"
	elif multiplier > 1.0:
		color_hex = "70d8ff"
	elif multiplier == 0.0:
		color_hex = "f05a62"
	var label: String = "JACKPOT 20X" if multiplier >= 20.0 else _format_live_multiplier(multiplier)
	var markup: String = "[center][color=#%s][font_size=72][b]CURRENT[/b][/font_size][/color][/center]\n" % color_hex
	markup += "[center][color=#%s][font_size=220][b]%s[/b][/font_size][/color][/center]" % [color_hex, label]
	set_presentation_override(markup, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)

func _format_live_multiplier(multiplier: float) -> String:
	if is_equal_approx(multiplier, roundf(multiplier)):
		return "%dX" % roundi(multiplier)
	var value: String = "%.2f" % multiplier
	if value.ends_with("0"):
		value = value.trim_suffix("0")
	return value + "X"

## Standard result treatment shared by every casino terminal.
## multiplier < 0 hides the multiplier line; amount_text is already formatted.
func show_game_result(title: String, detail: String = "", multiplier: float = -1.0, amount_text: String = "", outcome: StringName = &"success") -> void:
	if not is_instance_valid(screen_text):
		return
	var markup: String = ScreenText.build_game_result_markup(title, detail, multiplier, amount_text, outcome)
	set_presentation_override(markup, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)
	_flash_game_result(outcome)

func _flash_game_result(outcome: StringName) -> void:
	if not is_instance_valid(screen_text):
		return
	if _result_flash_tween != null and _result_flash_tween.is_running():
		_result_flash_tween.kill()
	var flash_color: Color = Color("#e0ad3d")
	if outcome == &"failure":
		flash_color = Color("#e34b55")
	elif outcome == &"warning":
		flash_color = Color("#d58b37")
	var background: ColorRect = screen_text.get_parent().get_node_or_null("Background") as ColorRect
	if is_instance_valid(background):
		var base_color: Color = screen_text.background_color
		background.color = base_color
		_result_flash_tween = background.create_tween()
		_result_flash_tween.tween_property(background, "color", base_color.lerp(flash_color, 0.96), 0.18)
		_result_flash_tween.tween_property(background, "color", base_color, 0.85)
	else:
		screen_text.modulate = Color.WHITE
		_result_flash_tween = screen_text.create_tween()
		var peak: Color = Color(2.0, 1.65, 0.8, 1.0) if outcome != &"failure" else Color(2.0, 0.7, 0.75, 1.0)
		_result_flash_tween.tween_property(screen_text, "modulate", peak, 0.18)
		_result_flash_tween.tween_property(screen_text, "modulate", Color.WHITE, 0.85)

## Rebuilds the readout as paired rows: each column owns a fixed character budget.
## The longest column determines row count; no blank-line positioning is used.
func refresh_display() -> void:
	if not is_instance_valid(screen_text) or profile == null:
		return

	if _presentation_override_active:
		screen_text.clear_screen()
		screen_text.scroll_active = false
		screen_text.scroll_following = false
		screen_text.horizontal_alignment = _presentation_override_horizontal_alignment
		screen_text.vertical_alignment = _presentation_override_vertical_alignment
		screen_text.append_text(_presentation_override_markup)
		display_refreshed.emit()
		return

	screen_text.modulate = Color.WHITE
	screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	screen_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	screen_text.clear_screen()
	# This is a fixed physical readout, not a scrollable document. Following the
	# newest appended row would scroll the title and headings out of view.
	screen_text.scroll_active = false
	screen_text.scroll_following = false
	var left_width: int = maxi(profile.left_column_width, 12)
	var right_width: int = maxi(profile.right_column_width, 12)
	var total_width: int = left_width + right_width + 3

	screen_text.header_color = profile.accent_color
	screen_text.body_color = profile.body_color
	screen_text.prompt_color = profile.accent_color
	# Keep the game identity in a dedicated, full-width header area.
	# The title stays large/bold and left-aligned; the description is capped at
	# two wrapped lines so it can never consume the betting columns' space.
	screen_text.append_header(_fit_text(profile.game_title, total_width))
	for description_line: String in _build_description_lines(profile.game_description, total_width, 2):
		screen_text.append_paragraph(description_line)
	screen_text.append_paragraph("-".repeat(mini(total_width, 64)))

	# The two betting columns begin only after the complete header block.
	var left_rows: Array[String] = _build_pending_rows()
	var right_rows: Array[String] = _build_player_rows()
	var row_count: int = maxi(left_rows.size(), right_rows.size() + 1)
	var available_balance: int = _get_available_balance()
	var limits: Dictionary = _get_wager_limits()
	var minimum_value: int = int(limits["minimum"])
	var maximum_value: int = int(limits["maximum"])
	var shared_wager: int = int(table.call("get_shared_selected_wager")) if is_instance_valid(table) and table.has_method("get_shared_selected_wager") else 0
	var displayed_amount: int = _pending_wager_amount if _pending_wager_amount > 0 else shared_wager
	var valid: bool = _is_pending_wager_valid(minimum_value, maximum_value, available_balance, displayed_amount)
	var amount_color: Color = profile.valid_color if valid else profile.invalid_color
	var pending_amount_text: String = _format_compact_money(displayed_amount)
	var amount_font_size: int = _pending_amount_font_size(pending_amount_text, screen_text.terminal_font_size)
	var columns_markup: String = _build_columns_table(left_rows, right_rows, row_count, left_width, right_width, amount_color, amount_font_size, valid)
	screen_text.append_text(columns_markup)

	screen_text.body_color = profile.body_color
	screen_text.fit_font_size_to_columns(total_width)
	display_refreshed.emit()

static func _pending_amount_font_size(amount_text: String, base_font_size: int) -> int:
	# The entered wager is a readout, not a headline. Keep ordinary amounts at
	# the terminal's normal type size and scale only unusually long values down.
	var scale: float = 1.0
	if amount_text.length() >= 8:
		scale = 0.78
	elif amount_text.length() >= 6:
		scale = 0.88
	return maxi(12, roundi(float(base_font_size) * scale))

func _build_columns_table(left_rows: Array[String], right_rows: Array[String], row_count: int, left_width: int, right_width: int, amount_color: Color, amount_font_size: int, valid: bool) -> String:
	var left_ratio: int = maxi(left_width, 1)
	var right_ratio: int = maxi(right_width, 1)
	var header_color_hex: String = profile.accent_color.to_html(false)
	var divider_color_hex: String = profile.accent_color.to_html(false)
	var output: String = "[table=3]"
	output += "[cell=%d][color=#%s][b]%s[/b][/color][/cell]" % [left_ratio, header_color_hex, _escape_display_markup(_fit_text(profile.pending_heading, left_width))]
	output += "[cell=1][color=#%s]|[/color][/cell]" % divider_color_hex
	output += "[cell=%d][color=#%s][b]%s[/b][/color][/cell]" % [right_ratio, header_color_hex, _escape_display_markup(_fit_text(profile.player_list_heading, right_width))]
	output += "[cell=%d][color=#%s]%s[/color][/cell]" % [left_ratio, divider_color_hex, "-".repeat(mini(left_width, 24))]
	output += "[cell=1][color=#%s]|[/color][/cell]" % divider_color_hex
	output += "[cell=%d][color=#%s]%s[/color][/cell]" % [right_ratio, divider_color_hex, "-".repeat(mini(right_width, 32))]
	for row_index: int in range(row_count):
		var left_value: String = left_rows[row_index] if row_index < left_rows.size() else ""
		var right_index: int = row_index - 1
		var right_value: String = right_rows[right_index] if right_index >= 0 and right_index < right_rows.size() else ""
		var left_color: Color = profile.body_color
		var left_font_size: int = 0
		if row_index == 0:
			left_color = amount_color
			left_font_size = amount_font_size
		elif row_index == 1:
			left_color = profile.valid_color if valid else profile.invalid_color
		var left_markup: String = "[center][color=#%s]" % left_color.to_html(false)
		if left_font_size > 0:
			left_markup += "[font_size=%d]" % left_font_size
		left_markup += _escape_display_markup(_fit_text(left_value, left_width))
		if left_font_size > 0:
			left_markup += "[/font_size]"
		left_markup += "[/color][/center]"
		output += "[cell=%d]%s[/cell]" % [left_ratio, left_markup]
		output += "[cell=1][color=#%s]|[/color][/cell]" % divider_color_hex
		var right_markup: String = _escape_display_markup(_fit_text(right_value, right_width))
		if _player_row_colors.has(right_index):
			var player_color: Color = _player_row_colors[right_index]
			right_markup = "[color=#%s]%s[/color]" % [player_color.to_html(false), right_markup]
		output += "[cell=%d]%s[/cell]" % [right_ratio, right_markup]
	output += "[/table]\n"
	return output


func _build_pending_rows() -> Array[String]:
	var rows: Array[String] = []
	var limits: Dictionary = _get_wager_limits()
	var minimum_value: int = int(limits["minimum"])
	var maximum_value: int = int(limits["maximum"])
	var available_balance: int = _get_available_balance()
	var shared_wager: int = int(table.call("get_shared_selected_wager")) if is_instance_valid(table) and table.has_method("get_shared_selected_wager") else 0
	var displayed_amount: int = _pending_wager_amount if _pending_wager_amount > 0 else shared_wager
	var valid: bool = _is_pending_wager_valid(minimum_value, maximum_value, available_balance, displayed_amount)
	var status_text: String = profile.valid_message if valid else profile.invalid_message
	if _pending_wager_amount > 0 and shared_wager > 0:
		status_text = "EDITING WAGER"
	elif shared_wager > 0 and valid:
		status_text = "WAGER SAVED"
	if displayed_amount > available_balance and displayed_amount > 0:
		status_text = profile.insufficient_funds_message
	rows.append(_format_compact_money(displayed_amount))
	rows.append(status_text)
	rows.append("%s: %s" % [profile.minimum_label, _format_compact_money(minimum_value)])
	rows.append("%s: %s" % [profile.maximum_label, _format_compact_money(maximum_value)])
	if limits.has("quota_remaining"):
		rows.append("QUOTA GAP: %s" % _format_compact_money(int(limits["quota_remaining"])))
		rows.append("SAFETY HOLD: %s" % _format_compact_money(int(limits.get("safety_reserve", 0))))
	return rows

func _build_player_rows() -> Array[String]:
	var rows: Array[String] = []
	_player_row_colors.clear()
	var wagers: Array[Dictionary] = []
	if _network_snapshot_active:
		wagers = _network_wagers.duplicate(true)
	elif is_instance_valid(table):
		wagers = table.get_round_wagers()
	var capacity: int = table.max_participants if is_instance_valid(table) else 0
	var nearby_peer_ids: Array[int] = _get_nearby_peer_ids()
	rows.append(profile.player_count_format % [nearby_peer_ids.size(), capacity])

	var totals_by_peer: Dictionary = {}
	var total_reserved: int = 0
	for wager: Dictionary in wagers:
		var status: String = str(wager.get("status", ""))
		if status != "reserved" and status != "locked":
			continue
		var peer_id: int = int(wager.get("peer_id", 0))
		var stake: int = int(wager.get("stake", 0))
		if peer_id <= 0 or stake <= 0:
			continue
		totals_by_peer[peer_id] = int(totals_by_peer.get(peer_id, 0)) + stake
		total_reserved += stake

	var peer_ids: Array = totals_by_peer.keys()
	peer_ids.sort()
	if peer_ids.is_empty():
		rows.append(profile.no_wagers_message)
	else:
		var visible_count: int = mini(peer_ids.size(), profile.list_rows)
		for index: int in range(visible_count):
			var peer_id: int = int(peer_ids[index])
			_player_row_colors[rows.size()] = _get_player_color(peer_id)
			rows.append("%s — %s" % [_get_player_label(peer_id), _format_compact_money(int(totals_by_peer[peer_id]))])
		if peer_ids.size() > visible_count:
			rows.append("+ %d MORE" % (peer_ids.size() - visible_count))
	rows.append("%s: %s" % [profile.total_reserved_label, _format_compact_money(total_reserved)])
	return rows

func _is_pending_wager_valid(minimum_value: int, maximum_value: int, available_balance: int, amount: int = -1) -> bool:
	var amount_to_validate: int = _pending_wager_amount if amount < 0 else amount
	return amount_to_validate > 0 and amount_to_validate >= minimum_value and amount_to_validate <= maximum_value and amount_to_validate <= available_balance

func _get_nearby_peer_ids() -> Array[int]:
	if _network_snapshot_active:
		return _network_nearby_peer_ids.duplicate()
	if is_instance_valid(table):
		return table.get_nearby_peer_ids()
	return []

func _get_player_color(peer_id: int) -> Color:
	if is_instance_valid(_network):
		var identities_value: Variant = _network.get("player_identities")
		if typeof(identities_value) == TYPE_DICTIONARY:
			var identities: Dictionary = identities_value
			var identity_value: Variant = identities.get(peer_id)
			if identity_value is Object:
				var identity: Object = identity_value
				if identity.has_method("get_color"):
					var color_value: Variant = identity.call("get_color")
					if typeof(color_value) == TYPE_COLOR:
						return color_value
	return profile.body_color

func _get_wager_limits() -> Dictionary:
	if is_instance_valid(table) and table.has_method("get_wager_limits"):
		var dynamic_limits: Variant = table.call("get_wager_limits")
		if typeof(dynamic_limits) == TYPE_DICTIONARY:
			return dynamic_limits
	return {
		"minimum": profile.get_effective_minimum(),
		"maximum": profile.get_effective_maximum(),
	}


func _get_available_balance() -> int:
	if _network_snapshot_active:
		return _network_available_balance
	if not is_instance_valid(_wallet) or not _wallet.has_method("get_snapshot"):
		return 0
	var snapshot: Dictionary = _wallet.call("get_snapshot")
	return int(snapshot.get("available_balance", 0))

func _get_player_label(peer_id: int) -> String:
	if is_instance_valid(_network):
		var identities_value: Variant = _network.get("player_identities")
		if typeof(identities_value) == TYPE_DICTIONARY:
			var identities: Dictionary = identities_value
			var identity_value: Variant = identities.get(peer_id)
			if identity_value is Object:
				var identity: Object = identity_value
				if identity.has_method("get_display_label"):
					return str(identity.call("get_display_label")).to_upper()
				var nickname_value: Variant = identity.get("nickname")
				if nickname_value != null and not str(nickname_value).is_empty():
					return str(nickname_value).to_upper()
	return "PLAYER %d" % peer_id

func _format_compact_money(amount: int) -> String:
	var negative: bool = amount < 0
	var digits: String = str(-amount if negative else amount)
	var compact_value: String = digits
	var suffixes: Array[String] = ["", "K", "M", "B", "T", "Qa", "Qi"]
	var group_index: int = maxi(floori(float(digits.length() - 1) / 3.0), 0)
	if group_index > 0:
		group_index = mini(group_index, suffixes.size() - 1)
		var leading_length: int = digits.length() - group_index * 3
		var whole: String = digits.left(leading_length)
		var decimal_digits: String = digits.substr(leading_length, 2)
		while decimal_digits.length() < 2:
			decimal_digits += "0"
		while decimal_digits.ends_with("0") and not decimal_digits.is_empty():
			decimal_digits = decimal_digits.left(decimal_digits.length() - 1)
		compact_value = whole
		if not decimal_digits.is_empty():
			compact_value += "." + decimal_digits
		compact_value += suffixes[group_index]
	if negative:
		compact_value = "-" + compact_value
	return compact_value + profile.currency_symbol


func _trim_decimal(value: float) -> String:
	var rounded_value: float = snappedf(value, 0.01)
	var result: String = "%.2f" % rounded_value
	while result.contains(".") and result.ends_with("0"):
		result = result.left(result.length() - 1)
	if result.ends_with("."):
		result = result.left(result.length() - 1)
	return result


func _format_split_row(left_text: String, right_text: String, left_width: int, right_width: int, center_left: bool, left_color: Color, left_font_size: int) -> String:
	var safe_left: String = _fit_text(left_text, left_width)
	var leading_padding: int = 0
	var trailing_padding: int = maxi(left_width - safe_left.length(), 0)
	if center_left:
		leading_padding = maxi(floori(float(left_width - safe_left.length()) / 2.0), 0)
		trailing_padding = maxi(left_width - safe_left.length() - leading_padding, 0)
	var right_value: String = _fit_text(right_text, right_width)
	var right_padding: String = " ".repeat(maxi(right_width - right_value.length(), 0))
	var color_hex: String = left_color.to_html(false)
	var left_markup: String = "[color=#%s]" % color_hex
	if left_font_size > 0:
		left_markup += "[font_size=%d]" % left_font_size
	left_markup += " ".repeat(leading_padding) + _escape_display_markup(safe_left)
	if left_font_size > 0:
		left_markup += "[/font_size]"
	left_markup += "[/color]"
	return left_markup + " ".repeat(trailing_padding) + " | " + right_padding + _escape_display_markup(right_value) + "\n"


func _escape_display_markup(value: String) -> String:
	return value.replace("[", "[lb]").replace("]", "[rb]")


func _format_money(amount: int) -> String:
	var absolute_digits: String = str(absi(amount))
	var grouped: String = ""
	for index: int in range(absolute_digits.length()):
		if index > 0 and (absolute_digits.length() - index) % 3 == 0:
			grouped += ","
		grouped += absolute_digits.substr(index, 1)
	var sign: String = "-" if amount < 0 else ""
	return "%s%s%s" % [sign, profile.currency_symbol, grouped]

func _two_columns(left_text: String, right_text: String) -> String:
	var left_width: int = maxi(profile.left_column_width, 12)
	var right_width: int = maxi(profile.right_column_width, 12)
	var left_value: String = _fit_text(left_text, left_width)
	var right_value: String = _fit_text(right_text, right_width)
	return left_value + " ".repeat(left_width - left_value.length()) + " | " + right_value

func _build_description_lines(value: String, width: int, maximum_lines: int) -> Array[String]:
	var lines: Array[String] = []
	if value.strip_edges().is_empty() or width <= 0 or maximum_lines <= 0:
		return lines

	var words: PackedStringArray = value.strip_edges().split(" ", false)
	var current_line: String = ""
	var word_index: int = 0
	while word_index < words.size():
		var word: String = words[word_index]
		if current_line.is_empty():
			current_line = word
		elif current_line.length() + word.length() + 1 <= width:
			current_line += " " + word
		else:
			lines.append(current_line)
			current_line = word
			if lines.size() >= maximum_lines:
				break
		word_index += 1

	if lines.size() < maximum_lines and not current_line.is_empty():
		lines.append(current_line)

	var all_words_consumed: bool = word_index >= words.size()
	if not all_words_consumed and not lines.is_empty():
		var last_line: String = lines[lines.size() - 1]
		lines[lines.size() - 1] = _fit_text(last_line, maxi(width - 1, 1)) + "…"

	# Also protect against unusually long unbroken words.
	for line_index: int in range(lines.size()):
		lines[line_index] = _fit_text(lines[line_index], width)
	return lines


func _fit_text(value: String, width: int) -> String:
	if width <= 0 or value.is_empty():
		return ""
	if value.length() <= width:
		return value
	if width <= 3:
		return value.left(width)
	return value.left(width - 1) + "…"


func _connect_table_signals() -> void:
	var callbacks: Array[Dictionary] = [
		{"signal_name": "participants_changed", "callback": Callable(self, "_on_table_changed")},
		{"signal_name": "state_changed", "callback": Callable(self, "_on_table_changed")},
		{"signal_name": "round_opened", "callback": Callable(self, "_on_table_changed")},
		{"signal_name": "round_started", "callback": Callable(self, "_on_table_changed")},
		{"signal_name": "round_settled", "callback": Callable(self, "_on_table_changed")},
		{"signal_name": "round_cancelled", "callback": Callable(self, "_on_table_changed")}
	]
	for item: Dictionary in callbacks:
		var signal_name: StringName = StringName(item["signal_name"])
		var callback: Callable = item["callback"]
		if table.has_signal(signal_name) and not table.is_connected(signal_name, callback):
			table.connect(signal_name, callback)

func _disconnect_table_signals() -> void:
	if not is_instance_valid(table):
		return
	var signal_names: Array[StringName] = [&"participants_changed", &"state_changed", &"round_opened", &"round_started", &"round_settled", &"round_cancelled"]
	for signal_name: StringName in signal_names:
		var callback: Callable = Callable(self, "_on_table_changed")
		if table.has_signal(signal_name) and table.is_connected(signal_name, callback):
			table.disconnect(signal_name, callback)

func _on_table_changed(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null) -> void:
	refresh_display()

func _on_identity_roster_changed(_arg1: Variant = null, _arg2: Variant = null) -> void:
	refresh_display()

func _on_wallet_changed(_available_balance: int, _reserved_total: int) -> void:
	refresh_display()

func _on_wager_changed(_wager_id: String, _status: String) -> void:
	refresh_display()
