## Debug-only rendering counters for comparing the casino view against a low-cost view.
## Press Ctrl+Shift+F8 to show/hide. This does not change rendering settings or gameplay.
extends CanvasLayer

const PANEL_BG := Color(0.012, 0.018, 0.026, 0.90)
const TEXT_COLOR := Color(0.82, 0.88, 0.94)
const ACCENT := Color(0.91, 0.72, 0.39)

var _panel: PanelContainer
var _readout: Label
var _sample_elapsed := 0.0


func _ready() -> void:
	layer = 126
	if not OS.is_debug_build():
		set_process(false)
		return
	_build_overlay()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8 and event.ctrl_pressed and event.shift_pressed:
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_sample_elapsed += delta
	if _sample_elapsed < 0.25:
		return
	_sample_elapsed = 0.0
	_update_readout()


func _build_overlay() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(18.0, 18.0)
	_panel.custom_minimum_size = Vector2(310.0, 142.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = PANEL_BG
	panel_style.border_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.65)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 9
	panel_style.content_margin_bottom = 9
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	_readout = Label.new()
	_readout.add_theme_color_override("font_color", TEXT_COLOR)
	_readout.add_theme_font_size_override("font_size", 13)
	_readout.text = "RENDER DIAGNOSTICS\nSampling..."
	_panel.add_child(_readout)


func _update_readout() -> void:
	var fps := Engine.get_frames_per_second()
	var objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var video_bytes := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var texture_bytes := int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var buffer_bytes := int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
	_readout.text = "RENDER DIAGNOSTICS  [CTRL+SHIFT+F8]\nFPS                 %d\nVISIBLE OBJECTS     %d\nPRIMITIVES          %s\nDRAW CALLS          %d\nVIDEO MEMORY        %.0f MiB\nTEXTURES / BUFFERS  %.0f / %.0f MiB" % [
		fps,
		objects,
		_abbreviate(primitives),
		draw_calls,
		float(video_bytes) / 1048576.0,
		float(texture_bytes) / 1048576.0,
		float(buffer_bytes) / 1048576.0
	]


func _abbreviate(value: int) -> String:
	if value >= 1000000:
		return "%.2f M" % (float(value) / 1000000.0)
	if value >= 1000:
		return "%.1f K" % (float(value) / 1000.0)
	return str(value)
