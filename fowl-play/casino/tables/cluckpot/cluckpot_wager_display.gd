## Large, high-contrast cabinet readout for Cluckpot's keypad wager and spin result.
extends Node

@export var profile: BettingTerminalProfile
@export var table: BaseTable
@export var screen: WorldScreen

var pending_wager_amount: int = 0
var _status_header: String = "READY"
var _status_detail: String = ""
var _status_valid: bool = false
var _refresh_queued: bool = false
var _last_rendered_content: String = ""
var _result_override_markup: String = ""
var _result_flash_tween: Tween


func set_pending_wager_amount(amount: int) -> void:
	pending_wager_amount = maxi(amount, 0)
	if pending_wager_amount > 0:
		_result_override_markup = ""
	# Keypad snapshots clear their draft immediately after Confirm. Do not let
	# that bookkeeping overwrite the active spin or its completed result.
	if pending_wager_amount == 0 and _status_header not in ["READY", "WAGER CHECK"]:
		refresh_display()
		return
	_status_header = "WAGER CHECK"
	_status_detail = ""
	var limits: Dictionary = _get_limits()
	_status_valid = pending_wager_amount > 0 and pending_wager_amount >= int(limits.get("minimum", 0)) and pending_wager_amount <= int(limits.get("maximum", 0))
	refresh_display()


func get_pending_wager_amount() -> int:
	return pending_wager_amount


func set_status(header: String, detail: String = "", valid: bool = false) -> void:
	_result_override_markup = ""
	_status_header = header
	_status_detail = detail
	_status_valid = valid
	refresh_display()

func show_game_result(title: String, detail: String = "", multiplier: float = -1.0, amount_text: String = "", outcome: StringName = &"success") -> void:
	if not is_instance_valid(screen):
		return
	_result_override_markup = ScreenText.build_game_result_markup(title, detail, multiplier, amount_text, outcome)
	refresh_display()
	_flash_game_result(outcome)

func _flash_game_result(outcome: StringName) -> void:
	if not is_instance_valid(screen):
		return
	var screen_text: ScreenText = screen.get_screen_text()
	if not is_instance_valid(screen_text):
		return
	if _result_flash_tween != null and _result_flash_tween.is_running():
		_result_flash_tween.kill()
	var flash_color: Color = Color("#e0ad3d") if outcome != &"failure" else Color("#e34b55")
	var background: ColorRect = screen_text.get_parent().get_node_or_null("Background") as ColorRect
	if is_instance_valid(background):
		var base_color: Color = screen_text.background_color
		background.color = base_color
		_result_flash_tween = background.create_tween()
		_result_flash_tween.tween_property(background, "color", base_color.lerp(flash_color, 0.96), 0.18)
		_result_flash_tween.tween_property(background, "color", base_color, 0.85)


## Coalesce multiple wallet/keypad signals into one display rebuild per frame.
func refresh_display() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	call_deferred("_flush_display_refresh")


func _flush_display_refresh() -> void:
	_refresh_queued = false
	if not is_instance_valid(screen):
		return
	var screen_text: ScreenText = screen.get_screen_text()
	if screen_text == null:
		return
	if not _result_override_markup.is_empty():
		screen_text.scroll_active = false
		screen_text.scroll_following = false
		screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		screen_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		screen_text.clear_screen()
		screen_text.append_text(_result_override_markup)
		_last_rendered_content = _result_override_markup
		screen.request_update()
		return

	var limits: Dictionary = _get_limits()
	var minimum: int = int(limits.get("minimum", profile.get_effective_minimum() if profile != null else 0))
	var maximum: int = int(limits.get("maximum", profile.get_effective_maximum() if profile != null else 0))
	var selected_wager: int = int(table.call("get_shared_selected_wager")) if is_instance_valid(table) and table.has_method("get_shared_selected_wager") else 0
	var displayed_wager: int = pending_wager_amount if pending_wager_amount > 0 else selected_wager
	var wager_valid: bool = displayed_wager > 0 and displayed_wager >= minimum and displayed_wager <= maximum
	var header: String = _status_header
	var detail: String = _status_detail
	var state_color: String = "#54e58b" if _status_valid else "#ff525c"
	var title_color: String = "#e7d5ad"
	var content: String = ""

	if header == "READY" or header == "WAGER CHECK" or header == "WAGER SELECTED":
		state_color = "#54e58b" if wager_valid else "#ff525c"
		var wager_text: String = _format_money(displayed_wager) if displayed_wager > 0 else "--"
		content = (
			"[center][color=%s][font_size=124][b]CLUCKPOT[/b][/font_size][/color][/center]\n" % title_color
			+ "[center][color=#f4eee2][font_size=108]MIN  $%s     MAX  $%s[/font_size][/color][/center]\n" % [_format_money(minimum), _format_money(maximum)]
			+ "[center][color=%s][font_size=224][b]WAGER  $%s[/b][/font_size][/color][/center]\n" % [state_color, wager_text]
			+ "[center][color=%s][font_size=84][b]%s[/b][/font_size][/color]" % [state_color, "VALID WAGER" if wager_valid else "INVALID / SET WAGER"]
		)
	else:
		content = "[center][color=%s][font_size=136][b]%s[/b][/font_size][/color][/center]\n" % [title_color, _escape(header)]
		if not detail.is_empty():
			var detail_lines: PackedStringArray = detail.split("\n")
			for line: String in detail_lines:
				var safe_line: String = _escape(line)
				var line_color: String = state_color if header.begins_with("WIN") or header.begins_with("GOLDEN") else "#f4eee2"
				var font_size: int = 68 if line.begins_with("WAGER") or line.begins_with("STAKE") else 116
				content += "[center][color=%s][font_size=%d][b]%s[/b][/font_size][/color][/center]\n" % [line_color, font_size, safe_line]

	# Identical snapshots are common (wallet, table-state and keypad signals can
	# all publish the same values); avoid needless RichTextLabel layout/redraw.
	if content == _last_rendered_content:
		return
	_last_rendered_content = content
	screen_text.scroll_active = false
	screen_text.scroll_following = false
	screen_text.clear_screen()
	# Parse the complete BBCode document once rather than appending many fragments.
	screen_text.append_text(content)
	screen.request_update()


func clear_network_snapshot() -> void:
	pending_wager_amount = 0
	_status_header = "READY"
	_status_detail = ""
	_status_valid = false
	refresh_display()


func _get_limits() -> Dictionary:
	if is_instance_valid(table):
		return table.get_wager_limits()
	return {}


func _format_money(amount: int) -> String:
	var digits: String = str(maxi(amount, 0))
	var result: String = ""
	for index: int in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += ","
		result += digits.substr(index, 1)
	return result


func _escape(value: String) -> String:
	return value.replace("[", "[lb]").replace("]", "[rb]")
