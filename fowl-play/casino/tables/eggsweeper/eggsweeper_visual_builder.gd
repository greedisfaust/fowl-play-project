## Runtime interaction and state presentation for the editor-authored Eggsweeper scene.
## All furniture, buttons, transforms, and meshes are authored in eggsweeper_table.tscn.
class_name EggsweeperVisualBuilder
extends Node3D

const InteractableScript = preload("res://interaction/interactable.gd")
const FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")

signal tile_interacted(tile_index: int, actor_peer_id: int)
signal control_interacted(action: StringName, actor_peer_id: int)

var tile_buttons: Array[Node3D] = []
var tile_key_meshes: Array[MeshInstance3D] = []
var control_interactables: Dictionary = {}

var _status_text: MeshInstance3D
var _multiplier_text: MeshInstance3D
var _owner_text: MeshInstance3D
var _idle_material: StandardMaterial3D
var _gold_material: StandardMaterial3D
var _bomb_material: StandardMaterial3D
var _start_material: StandardMaterial3D
var _cashout_material: StandardMaterial3D

func _ready() -> void:
	_create_state_materials()
	_bind_authored_buttons()
	_status_text = get_node_or_null("Readout/StatusPanel/StatusText") as MeshInstance3D
	_multiplier_text = get_node_or_null("Readout/MultiplierText") as MeshInstance3D
	_owner_text = get_node_or_null("Readout/OwnerText") as MeshInstance3D

func _create_state_materials() -> void:
	_idle_material = _make_material(Color("#d5a64e"), Color("#d5a64e"), 0.28)
	_gold_material = _make_material(Color("#f4c85b"), Color("#ffc94d"), 1.7)
	_bomb_material = _make_material(Color("#261c25"), Color("#a83245"), 0.9)
	_start_material = _make_material(Color("#126b4a"), Color("#24d18b"), 1.25)
	_cashout_material = _make_material(Color("#9b6421"), Color("#ffc45a"), 1.15)

func _make_material(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.42
	material.roughness = 0.22
	material.emission_enabled = energy > 0.0
	material.emission = emission
	material.emission_energy_multiplier = energy
	return material

func _bind_authored_buttons() -> void:
	var tile_root := get_node_or_null("TileButtons")
	if not is_instance_valid(tile_root):
		push_error("Eggsweeper scene is missing Visuals/TileButtons.")
		return
	var buttons := tile_root.get_children()
	buttons.sort_custom(func(a: Node, b: Node) -> bool: return a.name < b.name)
	var tile_index: int = 0
	for button_variant: Variant in buttons:
		var button := button_variant as Node3D
		if not is_instance_valid(button) or not button.has_signal("button_activated"):
			continue
		var key := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
		var interactable: Node = button.get("interactable")
		if not is_instance_valid(key) or not is_instance_valid(interactable):
			push_error("Eggsweeper tile %s is missing its shared button key or Interactable." % button.name)
			continue
		button.set("display_text", "")
		interactable.set("prompt_text", "REVEAL EGG")
		button.connect("button_activated", _on_tile_button_activated.bind(tile_index))
		tile_buttons.append(button)
		tile_key_meshes.append(key)
		key.material_override = _idle_material
		tile_index += 1

	var controls_root := get_node_or_null("ControlButtons")
	if not is_instance_valid(controls_root):
		push_error("Eggsweeper scene is missing Visuals/ControlButtons.")
		return
	for button_variant: Variant in controls_root.get_children():
		var button := button_variant as Node3D
		if not is_instance_valid(button):
			continue
		var interactable: Node = button.get("interactable")
		if not is_instance_valid(interactable):
			push_error("Eggsweeper control %s is missing its Interactable." % button.name)
			continue
		var action := StringName(button.get("button_id"))
		interactable.set("prompt_text", str(button.get("display_text")))
		var control_key := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
		if is_instance_valid(control_key):
			if action == &"START":
				control_key.material_override = _start_material
			elif action == &"CASH_OUT":
				control_key.material_override = _cashout_material
		button.connect("button_activated", _on_control_button_activated)
		control_interactables[action] = interactable

func _on_tile_button_activated(_button_id: StringName, peer_id: int, tile_index: int) -> void:
	tile_interacted.emit(tile_index, peer_id)

func _on_control_button_activated(button_id: StringName, peer_id: int) -> void:
	control_interacted.emit(button_id, peer_id)

func set_tile_revealed(index: int, is_golden: bool) -> void:
	if index < 0 or index >= tile_buttons.size():
		return
	var button := tile_buttons[index]
	button.set("display_text", "GOLD" if is_golden else "BOMB")
	tile_key_meshes[index].material_override = _gold_material if is_golden else _bomb_material
	var interactable: Node = button.get("interactable")
	if is_instance_valid(interactable):
		interactable.set("prompt_text", "GOLDEN EGG FOUND" if is_golden else "BOMB REVEALED")

func set_round_readout(status: String, multiplier: float, owner_text: String) -> void:
	_set_text(_status_text, status)
	_set_text(_multiplier_text, "%.2fX" % multiplier)
	_set_text(_owner_text, owner_text)

func _set_text(mesh_instance: MeshInstance3D, value: String) -> void:
	if not is_instance_valid(mesh_instance):
		return
	var text_mesh := mesh_instance.mesh as TextMesh
	if text_mesh != null:
		text_mesh.text = value

func clear_board() -> void:
	for index: int in range(tile_buttons.size()):
		var button := tile_buttons[index]
		button.set("display_text", "")
		tile_key_meshes[index].material_override = _idle_material
		var interactable: Node = button.get("interactable")
		if is_instance_valid(interactable):
			interactable.set("prompt_text", "REVEAL EGG")
