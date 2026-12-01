## Static typography checks for the shared betting terminal's pending wager readout.
extends SceneTree

const DisplayScript = preload("res://casino/terminals/display/betting_terminal_display.gd")

func _initialize() -> void:
	var normal_amount_size: int = DisplayScript._pending_amount_font_size("200$", 24)
	var million_amount_size: int = DisplayScript._pending_amount_font_size("1.25M$", 24)
	var long_amount_size: int = DisplayScript._pending_amount_font_size("123.45M$", 24)
	_check(normal_amount_size == 24, "ordinary pre-confirm wager uses normal terminal font size")
	_check(million_amount_size == 24, "compact million-scale wager remains normal-sized when it fits")
	_check(long_amount_size < normal_amount_size, "unusually long compact wager scales down to protect the readout")
	if get_meta("failed", false):
		push_error("BETTING TERMINAL DISPLAY FAIL")
		quit(1)
		return
	print("BETTING TERMINAL DISPLAY PASS: pending wager typography")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		set_meta("failed", true)
		push_error("Betting terminal display check failed: %s" % description)
