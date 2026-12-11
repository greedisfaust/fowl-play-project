## Persistent, deliberately small set of user-facing settings.
extends Node

const CONFIG_PATH: String = "user://settings.cfg"
const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_MOUSE_SENSITIVITY: float = 0.003

var master_volume: float = DEFAULT_MASTER_VOLUME
var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var fullscreen: bool = false
var vsync_enabled: bool = true


func _ready() -> void:
	_load_settings()
	_apply_all()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	var bus_index: int = AudioServer.get_bus_index("Master")
	if bus_index >= 0:
		AudioServer.set_bus_volume_linear(bus_index, master_volume)
	_save_settings()


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, 0.001, 0.010)
	_save_settings()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	_save_settings()


func set_vsync_enabled(enabled: bool) -> void:
	vsync_enabled = enabled
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	_save_settings()


func reset_defaults() -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	fullscreen = false
	vsync_enabled = true
	_apply_all()
	_save_settings()


func _apply_all() -> void:
	var bus_index: int = AudioServer.get_bus_index("Master")
	if bus_index >= 0:
		AudioServer.set_bus_volume_linear(bus_index, master_volume)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	master_volume = clampf(float(config.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(config.get_value("input", "mouse_sensitivity", DEFAULT_MOUSE_SENSITIVITY)), 0.001, 0.010)
	fullscreen = bool(config.get_value("display", "fullscreen", false))
	vsync_enabled = bool(config.get_value("display", "vsync_enabled", true))


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("display", "vsync_enabled", vsync_enabled)
	var error: Error = config.save(CONFIG_PATH)
	if error != OK:
		push_warning("Could not save Fowl Play settings: %s" % error_string(error))
