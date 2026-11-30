@tool
## Eggsweeper presentation using the shared production TerminalButton prefab for every physical game key.
class_name EggsweeperVisualBuilder
extends Node3D

const InteractableScript = preload("res://interaction/interactable.gd")
const FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")
const TERMINAL_BUTTON: PackedScene = preload("res://casino/terminals/components/terminal_button.tscn")

@export var rebuild_visuals: bool = false:
	set(value):
		rebuild_visuals = false
		if value and is_inside_tree():
			_rebuild()

signal tile_interacted(tile_index: int, actor: Node)
signal control_interacted(action: StringName, actor: Node)

var tile_buttons: Array[Node3D] = []
var tile_key_meshes: Array[MeshInstance3D] = []
var tile_labels: Array[MeshInstance3D] = []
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
	tile_buttons.clear()
	tile_key_meshes.clear()
	tile_labels.clear()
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
	_idle_material = _mat(Color("#173b35"), 0.42, 0.32, Color("#1d5546"), 0.18)
	_safe_material = _mat(Color("#b78a32"), 0.62, 0.24, Color("#e8b84b"), 1.0)
	_danger_material = _mat(Color("#4a2028"), 0.5, 0.28, Color("#b52d42"), 1.1)
	_gold_material = _mat(Color("#f4c85b"), 0.82, 0.18, Color("#ffc94d"), 1.7)
	_bomb_material = _mat(Color("#261c25"), 0.58, 0.24, Color("#a83245"), 0.9)

func _build_cabinet() -> void:
	# One continuous casino cabinet supports both the playfield and the
	# operator controls. Button transforms are deliberately owned by their
	# existing layout functions below; this function only builds the furniture.
	var obsidian := _mat(Color("#111820"), 0.72, 0.24)
	var walnut := _mat(Color("#38251f"), 0.34, 0.34)
	var walnut_light := _mat(Color("#51352a"), 0.28, 0.38)
	var brass := _mat(Color("#bd9250"), 0.86, 0.23)
	var brass_dark := _mat(Color("#79572f"), 0.82, 0.3)
	var emerald := _mat(Color("#12372f"), 0.12, 0.58)
	var gold_glow := _mat(Color("#d4aa5b"), 0.62, 0.24, Color("#d9a84d"), 0.7)

	# Heavy, continuous top and lower plinth: the front controls now sit on
	# the same substantial tabletop as the 6x5 playfield.
	_add_box(_generated, "Cabinet_Lower_Plinth", Vector3(4.56, 0.42, 4.76), Vector3(0, 0.19, 0.30), obsidian)
	_add_box(_generated, "Cabinet_Walnut_Body", Vector3(4.42, 0.58, 4.62), Vector3(0, 0.54, 0.30), walnut)
	_add_box(_generated, "Continuous_Tabletop", Vector3(4.52, 0.20, 4.78), Vector3(0, 0.88, 0.30), obsidian)
	_add_box(_generated, "Tabletop_Edge_Front", Vector3(4.56, 0.035, 0.045), Vector3(0, 0.985, 2.67), brass)
	_add_box(_generated, "Tabletop_Edge_Back", Vector3(4.56, 0.035, 0.045), Vector3(0, 0.985, -2.07), brass)
	_add_box(_generated, "Tabletop_Edge_Left", Vector3(0.045, 0.035, 4.74), Vector3(-2.24, 0.985, 0.30), brass)
	_add_box(_generated, "Tabletop_Edge_Right", Vector3(0.045, 0.035, 4.74), Vector3(2.24, 0.985, 0.30), brass)

	# Recessed control-field inlay, aligned beneath the existing START and
	# CASH OUT keys without moving or rotating either button.
	_add_box(_generated, "Control_Field_Inlay", Vector3(3.72, 0.026, 0.78), Vector3(0, 0.976, 2.05), emerald)
	_add_box(_generated, "Control_Field_Border_Front", Vector3(3.82, 0.025, 0.035), Vector3(0, 0.986, 2.46), brass_dark)
	_add_box(_generated, "Control_Field_Border_Back", Vector3(3.82, 0.025, 0.035), Vector3(0, 0.986, 1.64), brass_dark)
	_add_box(_generated, "Control_Field_Border_Left", Vector3(0.035, 0.025, 0.82), Vector3(-1.91, 0.986, 2.05), brass_dark)
	_add_box(_generated, "Control_Field_Border_Right", Vector3(0.035, 0.025, 0.82), Vector3(1.91, 0.986, 2.05), brass_dark)

	# Playfield felt and its slim illuminated perimeter remain in their
	# original positions, preserving the board/button layout.
	_add_box(_generated, "Board_Inner_Felt", Vector3(3.94, 0.035, 2.62), Vector3(0, 1.0, -0.30), _mat(Color("#102d29"), 0.04, 0.9))
	_add_box(_generated, "Front_Rail_Glow", Vector3(4.2, 0.045, 0.045), Vector3(0, 1.02, 1.18), gold_glow)
	_add_box(_generated, "Left_Rail_Glow", Vector3(0.045, 0.045, 2.85), Vector3(-2.08, 1.02, -0.28), gold_glow)
	_add_box(_generated, "Right_Rail_Glow", Vector3(0.045, 0.045, 2.85), Vector3(2.08, 1.02, -0.28), gold_glow)
	_add_box(_generated, "Rear_Rail_Glow", Vector3(4.2, 0.045, 0.045), Vector3(0, 1.02, -1.72), gold_glow)

	# Deep front fascia with inset walnut panels and restrained brass reveals.
	_add_box(_generated, "Front_Fascia", Vector3(4.36, 0.64, 0.16), Vector3(0, 0.53, 2.55), walnut)
	_add_box(_generated, "Front_Fascia_Inset", Vector3(3.74, 0.36, 0.035), Vector3(0, 0.52, 2.646), obsidian)
	_add_box(_generated, "Front_Fascia_Wood_Inlay", Vector3(3.62, 0.27, 0.018), Vector3(0, 0.52, 2.67), walnut_light)
	_add_box(_generated, "Front_Fascia_Top_Trim", Vector3(4.42, 0.035, 0.19), Vector3(0, 0.86, 2.55), brass)
	_add_box(_generated, "Front_Fascia_Bottom_Trim", Vector3(4.42, 0.035, 0.19), Vector3(0, 0.20, 2.55), brass_dark)

	# Framed side panels make the large cabinet read as finished furniture,
	# rather than a stack of floating boxes.
	for side in [-1.0, 1.0]:
		var x: float = side * 2.17
		_add_box(_generated, "Side_Walnut_Panel_%s" % str(side), Vector3(0.16, 0.56, 4.42), Vector3(x, 0.53, 0.30), walnut_light)
		_add_box(_generated, "Side_Inset_%s" % str(side), Vector3(0.035, 0.32, 3.62), Vector3(side * 2.258, 0.52, 0.30), walnut)
		_add_box(_generated, "Side_Upper_Trim_%s" % str(side), Vector3(0.19, 0.035, 4.50), Vector3(x, 0.84, 0.30), brass_dark)
		_add_box(_generated, "Side_Lower_Trim_%s" % str(side), Vector3(0.19, 0.035, 4.50), Vector3(x, 0.22, 0.30), brass_dark)

	# Four substantial feet tie the cabinet to the floor and visually carry
	# its weight. Their positions do not affect any button placement.
	for x in [-1.92, 1.92]:
		for z in [-1.62, 1.95]:
			_add_box(_generated, "Foot_%s_%s" % [str(x), str(z)], Vector3(0.24, 0.62, 0.24), Vector3(x, -0.32, z), brass_dark)
	_add_box(_generated, "Lower_Front_Accent", Vector3(4.32, 0.045, 0.045), Vector3(0, 0.03, 2.40), brass)

func _build_board() -> void:
	# The 6x5 playfield is made from the shared physical TerminalButton scene.
	var spacing_x: float = 0.64
	var spacing_z: float = 0.48
	for row: int in range(5):
		for column: int in range(6):
			var index: int = row * 6 + column
			var button := TERMINAL_BUTTON.instantiate() as Node3D
			button.name = "TileButton_%02d" % (index + 1)
			button.position = Vector3((float(column) - 2.5) * spacing_x, 1.015, -1.28 + float(row) * spacing_z)
			button.scale = Vector3.ONE * 3.0
			button.set("button_id", StringName("TILE_%02d" % (index + 1)))
			button.set("display_text", "")
			_generated.add_child(button)
			_style_terminal_button(button, Color("#174b3d"), Color("#e2b85f"))
			var interactable := button.get("interactable") as Interactable
			var key_mesh := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
			var label := button.get_node_or_null("Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
			if not is_instance_valid(interactable) or not is_instance_valid(key_mesh) or not is_instance_valid(label):
				push_error("Eggsweeper tile requires the complete shared TerminalButton scene.")
				button.queue_free()
				continue
			interactable.prompt_text = "REVEAL EGG"
			button.connect("button_activated", _on_tile_button_activated.bind(index))
			tile_buttons.append(button)
			tile_key_meshes.append(key_mesh)
			tile_labels.append(label)

func _build_controls() -> void:
	for action_data: Dictionary in [
		{"id": &"START", "label": "START", "x": -0.52, "key": Color("#d5a64e")},
		{"id": &"CASH_OUT", "label": "CASH OUT", "x": 0.52, "key": Color("#247b58")},
	]:
		var button := TERMINAL_BUTTON.instantiate() as Node3D
		button.name = "%sButton" % String(action_data["id"])
		button.position = Vector3(float(action_data["x"]), 1.0, 2.08)
		button.scale = Vector3.ONE * 2.65
		button.set("button_id", action_data["id"])
		button.set("display_text", str(action_data["label"]))
		_generated.add_child(button)
		_style_terminal_button(button, action_data["key"], Color("#e2b85f"))
		var interactable := button.get("interactable") as Interactable
		if is_instance_valid(interactable):
			interactable.prompt_text = str(action_data["label"])
			button.connect("button_activated", _on_control_button_activated)
			control_interactables[action_data["id"]] = interactable

func _style_terminal_button(button: Node3D, key_color: Color, glow_color: Color) -> void:
	var housing := button.get_node_or_null("Visuals/ButtonHousing") as MeshInstance3D
	var key := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
	var label := button.get_node_or_null("Visuals/ButtonKey/ButtonLabel") as MeshInstance3D
	if is_instance_valid(housing):
		housing.material_override = _mat(Color("#171b20"), 0.78, 0.24)
	if is_instance_valid(key):
		key.material_override = _mat(key_color, 0.42, 0.2, key_color, 0.28)
	if is_instance_valid(label):
		label.material_override = _mat(Color("#fff3d7"), 0.08, 0.22, Color("#fff0c8"), 0.45)
	for part in ["Bezel_Front", "Bezel_Back", "Bezel_Left", "Bezel_Right"]:
		var bezel := button.get_node_or_null("Visuals/" + part) as MeshInstance3D
		if is_instance_valid(bezel):
			bezel.material_override = _mat(Color("#c39a53"), 0.88, 0.2)
	for part in ["Glow_Front", "Glow_Back", "Glow_Left", "Glow_Right"]:
		var glow := button.get_node_or_null("Visuals/" + part) as MeshInstance3D
		if is_instance_valid(glow):
			glow.material_override = _mat(glow_color, 0.12, 0.2, glow_color, 1.25)

func _on_tile_button_activated(_button_id: StringName, peer_id: int, tile_index: int) -> void:
	tile_interacted.emit(tile_index, peer_id)

func _on_control_button_activated(button_id: StringName, peer_id: int) -> void:
	control_interacted.emit(button_id, peer_id)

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
	if index < 0 or index >= tile_buttons.size():
		return
	var button: Node3D = tile_buttons[index]
	button.set("display_text", "GOLD" if is_golden else "BOMB")
	var key: MeshInstance3D = tile_key_meshes[index]
	key.material_override = _gold_material if is_golden else _bomb_material
	for part in ["Bezel_Front", "Bezel_Back", "Bezel_Left", "Bezel_Right"]:
		var bezel := button.get_node_or_null("Visuals/" + part) as MeshInstance3D
		if is_instance_valid(bezel):
			bezel.material_override = _mat(Color("#e8bd60") if is_golden else Color("#6e3039"), 0.86, 0.2)
	for part in ["Glow_Front", "Glow_Back", "Glow_Left", "Glow_Right"]:
		var glow := button.get_node_or_null("Visuals/" + part) as MeshInstance3D
		if is_instance_valid(glow):
			var tint := Color("#ffc94d") if is_golden else Color("#d34250")
			glow.material_override = _mat(tint, 0.12, 0.2, tint, 2.0)
	var interactable := button.get("interactable") as Interactable
	if is_instance_valid(interactable):
		interactable.prompt_text = "GOLDEN EGG FOUND" if is_golden else "BOMB REVEALED"

func set_round_readout(status: String, multiplier: float, owner_text: String) -> void:
	if _status_mesh != null:
		(_status_mesh.mesh as TextMesh).text = status
	if _multiplier_mesh != null:
		(_multiplier_mesh.mesh as TextMesh).text = "%.2fX" % multiplier
	if _owner_mesh != null:
		(_owner_mesh.mesh as TextMesh).text = owner_text

func clear_board() -> void:
	for index: int in range(tile_buttons.size()):
		var button: Node3D = tile_buttons[index]
		button.set("display_text", "")
		_style_terminal_button(button, Color("#174b3d"), Color("#e2b85f"))
		var interactable := button.get("interactable") as Interactable
		if is_instance_valid(interactable):
			interactable.prompt_text = "REVEAL EGG"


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
