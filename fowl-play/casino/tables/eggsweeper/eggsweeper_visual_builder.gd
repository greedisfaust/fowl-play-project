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
	_idle_material = _make_material(Color("#171a20"), Color("#242a33"), 0.04)
	_gold_material = _make_material(Color("#f4c85b"), Color("#ffc94d"), 1.7)
	_bomb_material = _make_material(Color("#641923"), Color("#ed3548"), 1.25)
	_start_material = _make_material(Color("#0e543d"), Color("#1b8c60"), 0.24)
	_cashout_material = _make_material(Color("#78501d"), Color("#c58a35"), 0.22)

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

	# Bind by the explicit two-digit scene node suffix, never by child order.
	# Decorative nodes or a missing button can no longer shift tile results.
	tile_buttons.resize(30)
	tile_key_meshes.resize(30)
	for button_variant: Variant in tile_root.get_children():
		var button := button_variant as Node3D
		if not is_instance_valid(button) or not button.has_signal("button_activated"):
			continue
		var suffix: String = str(button.name).trim_prefix("TileButton")
		if not suffix.is_valid_int():
			push_error("Eggsweeper button %s has no numeric tile index." % button.name)
			continue
		var tile_index: int = suffix.to_int() - 1
		if tile_index < 0 or tile_index >= 30:
			push_error("Eggsweeper button %s has an out-of-range tile index." % button.name)
			continue
		if tile_buttons[tile_index] != null:
			push_error("Eggsweeper has duplicate tile index %d." % (tile_index + 1))
			continue
		var key := button.get_node_or_null("Visuals/ButtonKey/KeyMesh") as MeshInstance3D
		var interactable: Node = button.get("interactable")
		if not is_instance_valid(key) or not is_instance_valid(interactable):
			push_error("Eggsweeper tile %s is missing its shared button key or Interactable." % button.name)
			continue
		var expected_id := StringName("TILE_%02d" % (tile_index + 1))
		if StringName(str(button.get("button_id"))) != expected_id:
			push_error("Eggsweeper %s must use button_id %s." % [button.name, expected_id])
			continue
		button.set("display_text", "")
		interactable.set("prompt_text", "REVEAL EGG")
		_configure_tile_hitbox(button)
		button.connect("button_activated", _on_tile_button_activated.bind(tile_index))
		tile_buttons[tile_index] = button
		tile_key_meshes[tile_index] = key
		_apply_key_material(key, _idle_material)

	for tile_index: int in range(30):
		if tile_buttons[tile_index] == null:
			push_error("Eggsweeper is missing TileButton%02d." % (tile_index + 1))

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

func _configure_tile_hitbox(button: Node3D) -> void:
	# The shared prefab is intentionally generous for standalone terminals.
	# Eggsweeper packs 30 keys tightly, so shrink only these per-instance ray
	# targets to stop neighboring keys from occluding one another.
	var collision := button.get_node_or_null("InteractionBody/CollisionShape3D") as CollisionShape3D
	if not is_instance_valid(collision) or not collision.shape is BoxShape3D:
		push_error("Eggsweeper tile %s is missing its box interaction hitbox." % button.name)
		return
	var tile_shape := collision.shape.duplicate() as BoxShape3D
	# Match the visible 0.12 m keycap instead of the oversized shared-terminal
	# hitbox. The old wide/deep volume overlapped neighboring keys at the
	# board's shallow viewing angle, so the ray could select an adjacent tile.
	tile_shape.size = Vector3(0.12, 0.045, 0.12)
	collision.shape = tile_shape
	collision.position.y = 0.047

func _on_tile_button_activated(_button_id: StringName, peer_id: int, tile_index: int) -> void:
	tile_interacted.emit(tile_index, peer_id)

func _on_control_button_activated(button_id: StringName, peer_id: int) -> void:
	control_interacted.emit(button_id, peer_id)

func set_tile_revealed(index: int, is_golden: bool) -> void:
	if index < 0 or index >= tile_buttons.size():
		return
	var button := tile_buttons[index]
	if not is_instance_valid(button) or not is_instance_valid(tile_key_meshes[index]):
		push_error("Eggsweeper tile %d is not bound to a valid physical button." % (index + 1))
		return
	# The tile's material is its state indicator. Keep every physical key face
	# text-free so the board stays clean and the colors do the communication.
	button.set("display_text", "")
	_apply_key_material(tile_key_meshes[index], _gold_material if is_golden else _bomb_material)
	var interactable: Node = button.get("interactable")
	if is_instance_valid(interactable):
		interactable.set("prompt_text", "")
		interactable.set("enabled", false)
	if not is_golden:
		_spawn_bomb_burst(button)

func _apply_key_material(key: MeshInstance3D, material: Material) -> void:
	if not is_instance_valid(key) or material == null:
		return
	key.visible = true
	key.material_override = material
	# Keep a per-instance surface override as a fallback for the authored
	# rounded keycap mesh if its tool script rebuilds the mesh resource.
	if key.mesh != null:
		for surface_index: int in range(key.mesh.get_surface_count()):
			key.set_surface_override_material(surface_index, material)

func _spawn_bomb_burst(button: Node3D) -> void:
	if not is_instance_valid(button):
		return
	# A small CPU particle burst is more predictable across the project's
	# supported render paths than relying on a GPU particle emitter for this
	# short, local feedback effect.
	var particles := CPUParticles3D.new()
	particles.name = "EggsweeperBombBurst"
	particles.amount = 38
	particles.lifetime = 0.58
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-2.0, -2.0, -2.0), Vector3(4.0, 4.0, 4.0))

	# CPUParticles3D exposes simulation settings directly; it does not accept
	# a ParticleProcessMaterial resource (that belongs to GPUParticles3D).
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 2.4
	particles.initial_velocity_max = 5.2
	particles.gravity = Vector3(0.0, -2.8, 0.0)
	particles.scale_amount_min = 0.85
	particles.scale_amount_max = 1.25
	particles.color = Color("#ff3b2f")

	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.065
	particle_mesh.height = 0.13
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.albedo_color = Color("#ff4a32")
	particle_material.emission_enabled = true
	particle_material.emission = Color("#ff2a1b")
	particle_material.emission_energy_multiplier = 1.6
	particle_mesh.material = particle_material
	particles.mesh = particle_mesh

	add_child(particles)
	particles.global_position = button.global_position + Vector3.UP * 0.12
	particles.finished.connect(particles.queue_free)
	particles.restart()
	particles.emitting = true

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
		if not is_instance_valid(button):
			continue
		button.set("display_text", "")
		_apply_key_material(tile_key_meshes[index], _idle_material)
		var interactable: Node = button.get("interactable")
		if is_instance_valid(interactable):
			interactable.set("prompt_text", "REVEAL EGG")
			interactable.set("enabled", true)
