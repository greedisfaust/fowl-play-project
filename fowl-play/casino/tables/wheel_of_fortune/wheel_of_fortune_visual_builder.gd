## Binds the authored Wheel of Fortune model and controls only its presentation.
## The wheel, frame, wedges, labels, pointer, cabinet and controls are scene-authored.
extends Node3D
class_name WheelOfFortuneVisualBuilder

const Rules = preload("res://casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd")

signal spin_finished
signal live_multiplier_changed(multiplier: float)

@export var wheel_rotor_path: NodePath = ^"WheelAssembly/WheelRotor"
@export var spin_button_path: NodePath = ^"WheelAssembly/SpinControl/TerminalButton"
@export var pointer_pivot_path: NodePath = ^"WheelAssembly/PointerPivot"
@export var result_text_path: NodePath = ^"WheelAssembly/ResultPlaque/ResultText"
@export var wheel_glow_path: NodePath = ^"WheelAssembly/WheelGlow"

var wheel_rotor: Node3D
var spin_button: Node3D
var spin_interactable: Interactable
var _pointer_pivot: Node3D
var _result_text: MeshInstance3D
var _wheel_glow: OmniLight3D
var _label_nodes: Array[Node3D] = []
var _label_base_rotations: Array[float] = []
var _spin_tween: Tween
var _pointer_tween: Tween
var _spin_was_cancelled: bool = false
var _last_live_segment_index: int = -1
var _bound: bool = false

func _ready() -> void:
	_bind_authored_scene()

func _process(_delta: float) -> void:
	# Keep every multiplier legible while the physical wheel rotates. The
	# labels travel with their wedges but counter-rotate to stay upright.
	if not is_instance_valid(wheel_rotor):
		return
	for index: int in range(_label_nodes.size()):
		var label: Node3D = _label_nodes[index]
		if is_instance_valid(label):
			var base_rotation: float = _label_base_rotations[index] if index < _label_base_rotations.size() else 0.0
			label.rotation.z = base_rotation - wheel_rotor.rotation.z
	if is_spin_running():
		_emit_live_multiplier_for_pointer()

func bind_scene() -> void:
	_bind_authored_scene()

func _bind_authored_scene() -> void:
	if _bound:
		return
	wheel_rotor = get_node_or_null(wheel_rotor_path) as Node3D
	spin_button = get_node_or_null(spin_button_path) as Node3D
	_pointer_pivot = get_node_or_null(pointer_pivot_path) as Node3D
	_result_text = get_node_or_null(result_text_path) as MeshInstance3D
	_wheel_glow = get_node_or_null(wheel_glow_path) as OmniLight3D
	if not is_instance_valid(wheel_rotor):
		push_error("WheelOfFortuneVisualBuilder requires the authored WheelRotor.")
		return
	if not is_instance_valid(spin_button):
		push_error("WheelOfFortuneVisualBuilder requires a shared TerminalButton under SpinControl.")
		return
	spin_interactable = spin_button.get("interactable") as Interactable
	if not is_instance_valid(spin_interactable):
		push_error("Wheel of Fortune SPIN button is missing its Interactable.")
		return
	var labels_root := wheel_rotor.get_node_or_null("WheelLabels") as Node3D
	_label_nodes.clear()
	_label_base_rotations.clear()
	if is_instance_valid(labels_root):
		for child: Node in labels_root.get_children():
			if child is Node3D and str(child.name).begins_with("Label_"):
				var label := child as Node3D
				_label_nodes.append(label)
				_label_base_rotations.append(label.rotation.z)
	if _label_nodes.size() != Rules.SEGMENT_COUNT:
		push_warning("Wheel of Fortune expected %d authored multiplier labels; found %d." % [Rules.SEGMENT_COUNT, _label_nodes.size()])
	spin_interactable.prompt_text = "SPIN THE WHEEL"
	set_spin_ready(false, false)
	clear_result()
	_bound = true

func set_spin_ready(ready: bool, spinning: bool) -> void:
	if not is_instance_valid(spin_interactable):
		return
	spin_interactable.enabled = ready and not spinning
	spin_interactable.prompt_text = "WHEEL SPINNING" if spinning else ("SPIN THE WHEEL" if ready else "CONFIRM A WAGER FIRST")

## One long, deterministic host-selected spin animation is played on every peer.
## The authoritative result is already fixed before this visual tween begins.
func play_spin(final_angle: float, duration: float = 7.2) -> void:
	if not is_instance_valid(wheel_rotor):
		return
	if is_spin_running():
		_spin_tween.kill()
		_spin_tween = null
		_spin_was_cancelled = true
		spin_finished.emit()
	_spin_was_cancelled = false
	_last_live_segment_index = -1
	if _pointer_tween != null and _pointer_tween.is_running():
		_pointer_tween.kill()
	if is_instance_valid(_wheel_glow):
		var glow_tween := create_tween()
		glow_tween.tween_property(_wheel_glow, "light_energy", 2.4, 0.35)
		glow_tween.tween_property(_wheel_glow, "light_energy", 1.1, duration)
	var active_tween := create_tween()
	_spin_tween = active_tween
	active_tween.set_trans(Tween.TRANS_QUINT)
	active_tween.set_ease(Tween.EASE_OUT)
	active_tween.finished.connect(_on_spin_tween_finished.bind(active_tween), CONNECT_ONE_SHOT)
	active_tween.tween_property(wheel_rotor, "rotation:z", final_angle, maxf(duration, 0.5))
	await spin_finished
	if _spin_was_cancelled:
		return
	_play_pointer_settle()

func _on_spin_tween_finished(completed_tween: Tween) -> void:
	if _spin_tween == completed_tween:
		_spin_tween = null
	_emit_live_multiplier_for_pointer()
	spin_finished.emit()

## The pointer is fixed at the top; convert the rotating wheel's local angle
## into the segment currently passing beneath it.
func get_current_pointer_segment_index() -> int:
	if not is_instance_valid(wheel_rotor):
		return -1
	var local_angle: float = fposmod(PI * 0.5 - wheel_rotor.rotation.z, TAU)
	var segment_offset: float = fposmod(local_angle - PI * 0.5, TAU)
	return posmod(roundi(segment_offset / Rules.SEGMENT_ANGLE), Rules.SEGMENT_COUNT)

func _emit_live_multiplier_for_pointer() -> void:
	var segment_index: int = get_current_pointer_segment_index()
	if not Rules.is_valid_segment(segment_index) or segment_index == _last_live_segment_index:
		return
	_last_live_segment_index = segment_index
	live_multiplier_changed.emit(Rules.get_multiplier(segment_index))

func is_spin_running() -> bool:
	return _spin_tween != null and _spin_tween.is_running()

func finish_spin_immediately(final_angle: float) -> void:
	var had_running_tween: bool = is_spin_running()
	if had_running_tween:
		_spin_tween.kill()
	_spin_tween = null
	_spin_was_cancelled = false
	if is_instance_valid(wheel_rotor):
		wheel_rotor.rotation.z = final_angle
	spin_finished.emit()
	if not had_running_tween:
		_play_pointer_settle()

func wait_for_spin() -> void:
	if is_spin_running():
		await spin_finished

func _play_pointer_settle() -> void:
	if not is_instance_valid(_pointer_pivot):
		return
	if _pointer_tween != null and _pointer_tween.is_running():
		_pointer_tween.kill()
	_pointer_pivot.rotation.z = 0.0
	_pointer_tween = create_tween()
	_pointer_tween.set_trans(Tween.TRANS_BACK)
	_pointer_tween.set_ease(Tween.EASE_OUT)
	_pointer_tween.tween_property(_pointer_pivot, "rotation:z", deg_to_rad(7.0), 0.09)
	_pointer_tween.tween_property(_pointer_pivot, "rotation:z", deg_to_rad(-3.0), 0.12)
	_pointer_tween.tween_property(_pointer_pivot, "rotation:z", 0.0, 0.18)

func show_result(segment_index: int) -> void:
	if not Rules.is_valid_segment(segment_index):
		return
	var multiplier: float = Rules.get_multiplier(segment_index)
	if is_instance_valid(_result_text):
		var source_mesh := _result_text.mesh as TextMesh
		if is_instance_valid(source_mesh):
			var unique_mesh := source_mesh.duplicate() as TextMesh
			unique_mesh.text = "JACKPOT  /  20X" if multiplier >= 20.0 else "LANDED  /  " + Rules.format_multiplier(multiplier)
			_result_text.mesh = unique_mesh
	if is_instance_valid(_wheel_glow):
		if multiplier >= 20.0:
			_wheel_glow.light_color = Color("#ffd45c")
			_wheel_glow.light_energy = 2.8
		elif multiplier >= 2.0:
			_wheel_glow.light_color = Color("#70d8ff")
			_wheel_glow.light_energy = 2.0
		elif multiplier > 1.0:
			_wheel_glow.light_color = Color("#72e0a4")
			_wheel_glow.light_energy = 1.7
		elif multiplier < 1.0:
			_wheel_glow.light_color = Color("#f05a62")
			_wheel_glow.light_energy = 1.1
		else:
			_wheel_glow.light_color = Color("#f6c85f")
			_wheel_glow.light_energy = 1.35

func clear_result() -> void:
	if is_instance_valid(_result_text):
		var source_mesh := _result_text.mesh as TextMesh
		if is_instance_valid(source_mesh):
			var unique_mesh := source_mesh.duplicate() as TextMesh
			unique_mesh.text = "READY TO SPIN"
			_result_text.mesh = unique_mesh
	if is_instance_valid(_wheel_glow):
		_wheel_glow.light_color = Color("#ffc45e")
		_wheel_glow.light_energy = 1.1

func cancel_spin() -> void:
	_spin_was_cancelled = true
	if is_spin_running():
		_spin_tween.kill()
	_spin_tween = null
	spin_finished.emit()
	if _pointer_tween != null and _pointer_tween.is_running():
		_pointer_tween.kill()
