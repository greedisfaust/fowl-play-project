@tool
## Procedural Eggsweeper cabinet: readable 6x5 board, tactile controls and clear round-state lighting.
class_name EggsweeperVisualBuilder
extends Node3D

const InteractableScript = preload("res://interaction/interactable.gd")
const FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")

@export var rebuild_visuals: bool = false:
	set(value):
		rebuild_visuals = false
		if value and is_inside_tree():
			_rebuild()

signal tile_interacted(tile_index: int, actor: Node)
signal control_interacted(action: StringName, actor: Node)

var tile_bodies: Array[StaticBody3D] = []
var tile_meshes: Array[MeshInstance3D] = []
var tile_labels: Array[MeshInstance3D] = []
var tile_interactables: Array[Interactable] = []
var control_interactables: Dictionary = {}
var _status_mesh: MeshInstance3D
var _multiplier_mesh: MeshInstance3D
var _owner_mesh: MeshInstance3D
var _gold_material: StandardMaterial3D
var _bomb_material: StandardMaterial3D
var _idle_material: StandardMaterial3D
var _safe_material: StandardMaterial3D
var _danger_material: StandardMaterial3D
var _generated: Node3D

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	var old := get_node_or_null("_GeneratedEggsweeper")
	if is_instance_valid(old):
		old.free()
	tile_bodies.clear()
	tile_meshes.clear()
	tile_labels.clear()
	tile_interactables.clear()
	control_interactables.clear()
	_generated = Node3D.new()
	_generated.name = "_GeneratedEggsweeper"
	add_child(_generated)
	if Engine.is_editor_hint():
		_generated.owner = get_tree().edited_scene_root
	_create_materials()
	_build_cabinet()
	_build_board()
	_build_controls()
	_build_readout()

func _create_materials() -> void:
	_idle_material = _mat(Color("#8d2338"), 0.28, 0.3, Color("#ff173d"), 0.75)
	_safe_material = _mat(Color("#c18b25"), 0.45, 0.24, Color("#ffc43d"), 0.9)
	_danger_material = _mat(Color("#4d172b"), 0.38, 0.25, Color("#ff183b"), 1.8)
	_gold_material = _mat(Color("#f6c64b"), 0.72, 0.17, Color("#ffbd32"), 2.0)
	_bomb_material = _mat(Color("#222637"), 0.65, 0.22, Color("#fa2453"), 1.2)

func _build_cabinet() -> void:
	var black := _mat(Color("#101522"), 0.72, 0.25)
	var plum := _mat(Color("#35152f"), 0.42, 0.28)
	var brass := _mat(Color("#d5a84e"), 0.88, 0.2)
	var pink := _mat(Color("#ff3e9e"), 0.25, 0.22, Color("#ff168f"), 2.2)
	_add_box(_generated, "Cabinet_Base", Vector3(4.5, 0.38, 3.8), Vector3(0, 0.2, 0), black)
	_add_box(_generated, "Cabinet_Apron", Vector3(4.38, 0.52, 0.14), Vector3(0, 0.55, 1.82), plum)
	_add_box(_generated, "Apron_Brass_Trim", Vector3(4.4, 0.035, 0.17), Vector3(0, 0.82, 1.82), brass)
	_add_box(_generated, "Board_Deck", Vector3(4.22, 0.2, 2.9), Vector3(0, 0.88, -0.28), black)
	_add_box(_generated, "Board_Inner_Felt", Vector3(3.94, 0.035, 2.62), Vector3(0, 1.0, -0.30), _mat(Color("#210d25"), 0.08, 0.86))
	_add_box(_generated, "Front_Rail_Glow", Vector3(4.2, 0.045, 0.045), Vector3(0, 1.02, 1.18), pink)
	_add_box(_generated, "Left_Rail_Glow", Vector3(0.045, 0.045, 2.85), Vector3(-2.08, 1.02, -0.28), pink)
	_add_box(_generated, "Right_Rail_Glow", Vector3(0.045, 0.045, 2.85), Vector3(2.08, 1.02, -0.28), pink)
	_add_box(_generated, "Rear_Rail_Glow", Vector3(4.2, 0.045, 0.045), Vector3(0, 1.02, -1.72), pink)
	_add_box(_generated, "Control_Pedestal", Vector3(4.22, 0.78, 0.62), Vector3(0, 0.48, 2.05), plum)
	_add_box(_generated, "Control_Panel", Vector3(4.0, 0.035, 0.54), Vector3(0, 0.89, 2.05), black)
	for x in [-1.92, 1.92]:
		_add_box(_generated, "Leg_%s" % str(x), Vector3(0.18, 0.92, 0.18), Vector3(x, -0.38, 0.05), brass)

func _build_board() -> void:
	var spacing_x: float = 0.64
	var spacing_z: float = 0.48
	for row: int in range(5):
		for column: int in range(6):
			var index: int = row * 6 + column
			var x: float = (float(column) - 2.5) * spacing_x
			var z: float = -1.28 + float(row) * spacing_z
			var body := StaticBody3D.new()
			body.name = "Tile_%02d" % (index + 1)
			body.position = Vector3(x, 1.13, z)
			_generated.add_child(body)
			var mesh := MeshInstance3D.new()
			mesh.name = "TileFace"
			var box := BoxMesh.new()
			box.size = Vector3(0.59, 0.16, 0.43)
			mesh.mesh = box
			mesh.material_override = _idle_material
			body.add_child(mesh)
			var shape := CollisionShape3D.new()
			var box_shape := BoxShape3D.new()
			box_shape.size = Vector3(0.59, 0.20, 0.43)
			shape.shape = box_shape
			body.add_child(shape)
			var label := _text_mesh("TileNumber", "%02d" % (index + 1), 30, 0.0018, Color("#fff0f5"), Vector3(0, 0.095, 0))
			body.add_child(label)
			var interactable := InteractableScript.new() as Interactable
			interactable.name = "Interactable"
			interactable.prompt_text = "REVEAL TILE %02d" % (index + 1)
			body.add_child(interactable)
			interactable.interacted.connect(_on_tile_interacted.bind(index))
			tile_bodies.append(body)
			tile_meshes.append(mesh)
			tile_labels.append(label)
			tile_interactables.append(interactable)

func _build_controls() -> void:
	var actions: Array[StringName] = [&"MIN", &"HALF", &"MAX", &"CONFIRM", &"CASH_OUT"]
	var labels: Array[String] = ["MIN", "1/2", "MAX", "CONFIRM", "CASH OUT"]
	var colors: Array[Color] = [Color("#e3a83f"), Color("#e3a83f"), Color("#e3a83f"), Color("#49b66f"), Color("#e0b33d")]
	for index: int in range(actions.size()):
		var x: float = -1.58 + float(index) * 0.79
		var body := StaticBody3D.new()
		body.name = "Control_%s" % String(actions[index])
		body.position = Vector3(x, 1.0, 2.08)
		_generated.add_child(body)
		var housing := MeshInstance3D.new()
		housing.name = "ButtonHousing"
		var housing_mesh := BoxMesh.new()
		housing_mesh.size = Vector3(0.68, 0.13, 0.43)
		housing.mesh = housing_mesh
		housing.material_override = _mat(Color("#090e18"), 0.78, 0.22)
		body.add_child(housing)
		var key := MeshInstance3D.new()
		key.name = "ButtonKey"
		var key_mesh := BoxMesh.new()
		key_mesh.size = Vector3(0.57, 0.10, 0.34)
		key.mesh = key_mesh
		key.position.y = 0.085
		key.material_override = _mat(colors[index], 0.28, 0.2, colors[index], 1.4)
		body.add_child(key)
		var label := _text_mesh("ButtonLabel", labels[index], 19, 0.0016, Color("#171321"), Vector3(0, 0.14, 0))
		body.add_child(label)
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(0.68, 0.24, 0.43)
		shape.shape = box_shape
		body.add_child(shape)
		var interactable := InteractableScript.new() as Interactable
		interactable.name = "Interactable"
		interactable.prompt_text = labels[index]
		body.add_child(interactable)
		interactable.interacted.connect(_on_control_interacted.bind(actions[index]))
		control_interactables[actions[index]] = interactable

func _build_readout() -> void:
	var panel := MeshInstance3D.new()
	panel.name = "StatusPanel"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.1, 0.025, 0.58)
	panel.mesh = mesh
	panel.position = Vector3(0, 1.02, 2.62)
	panel.material_override = _mat(Color("#080d17"), 0.7, 0.2)
	_generated.add_child(panel)
	_status_mesh = _text_mesh("RoundStatus", "INSERT WAGER  /  CONFIRM TO BEGIN", 20, 0.0018, Color("#f8e8d2"), Vector3(0, 0.045, 2.62))
	_generated.add_child(_status_mesh)
	_multiplier_mesh = _text_mesh("Multiplier", "0.00X", 34, 0.002, Color("#ffd36a"), Vector3(-1.42, 1.12, 1.56))
	_generated.add_child(_multiplier_mesh)
	_owner_mesh = _text_mesh("RoundOwner", "NO ACTIVE ROUND", 17, 0.0018, Color("#e4c8ef"), Vector3(1.42, 1.12, 1.56))
	_generated.add_child(_owner_mesh)

func set_tile_revealed(index: int, is_golden: bool) -> void:
	if index < 0 or index >= tile_meshes.size():
		return
	var mesh: MeshInstance3D = tile_meshes[index]
	mesh.material_override = _gold_material if is_golden else _bomb_material
	var label: MeshInstance3D = tile_labels[index]
	var text_mesh: TextMesh = label.mesh as TextMesh
	if text_mesh != null:
		text_mesh.text = "GOLDEN EGG" if is_golden else "BOMB!"
		text_mesh.font_size = 20
		label.position.y = 0.095
	if is_golden:
		var egg := MeshInstance3D.new()
		egg.name = "GoldenEgg"
		var sphere := SphereMesh.new()
		sphere.radius = 0.115
		sphere.height = 0.30
		sphere.radial_segments = 20
		sphere.rings = 12
		egg.mesh = sphere
		egg.position = Vector3(0, 0.20, 0)
		egg.material_override = _gold_material
		tile_bodies[index].add_child(egg)
	else:
		var burst := MeshInstance3D.new()
		burst.name = "BombMark"
		var bomb := SphereMesh.new()
		bomb.radius = 0.12
		bomb.height = 0.24
		bomb.radial_segments = 12
		bomb.rings = 8
		burst.mesh = bomb
		burst.position = Vector3(0, 0.20, 0)
		burst.material_override = _danger_material
		tile_bodies[index].add_child(burst)

func set_round_readout(status: String, multiplier: float, owner_text: String) -> void:
	if _status_mesh != null:
		(_status_mesh.mesh as TextMesh).text = status
	if _multiplier_mesh != null:
		(_multiplier_mesh.mesh as TextMesh).text = "%.2fX" % multiplier
	if _owner_mesh != null:
		(_owner_mesh.mesh as TextMesh).text = owner_text

func clear_board() -> void:
	for index: int in range(tile_meshes.size()):
		tile_meshes[index].material_override = _idle_material
		(tile_labels[index].mesh as TextMesh).text = "%02d" % (index + 1)
		for child in tile_bodies[index].get_children():
			if child.name == "GoldenEgg" or child.name == "BombMark":
				child.queue_free()

func _on_tile_interacted(actor: Node, action: StringName, index: int) -> void:
	if action == &"use":
		tile_interacted.emit(index, actor)

func _on_control_interacted(actor: Node, action: StringName, control: StringName) -> void:
	if action == &"use":
		control_interacted.emit(control, actor)

func _text_mesh(node_name: String, value: String, size: int, pixel: float, color: Color, position: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var text_mesh := TextMesh.new()
	text_mesh.text = value
	text_mesh.font = FONT
	text_mesh.font_size = size
	text_mesh.pixel_size = pixel
	text_mesh.depth = 0.001
	text_mesh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_mesh.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	instance.mesh = text_mesh
	instance.material_override = _mat(color, 0.08, 0.35, color, 0.3)
	instance.position = position
	instance.rotation.x = -PI * 0.5
	return instance

func _add_box(parent: Node3D, node_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _mat(color: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = energy
	return material
