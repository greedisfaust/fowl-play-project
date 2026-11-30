## Binds the editor-authored Perya assembly and owns only live presentation.
## Static meshes, collision and layout live in perya_table.tscn. Runtime dice, chips and result effects remain dynamic.
extends Node3D
class_name PeryaVisualBuilder

const Rules = preload("res://casino/tables/perya/perya_rules.gd")
const TERMINAL_BUTTON_SCENE: PackedScene = preload("res://casino/terminals/components/terminal_button.tscn")
const TERMINAL_FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")
const COLOR_VALUES: Array[Color] = [
	Color("#e53935"), Color("#2878d0"), Color("#f5c842"),
	Color("#35a765"), Color("#f2eee2"), Color("#ed65a5")
]
const COLOR_NAMES: Array[String] = ["RED", "BLUE", "YELLOW", "GREEN", "WHITE", "PINK"]
const DIE_START_RAMP_Z: float = -0.78

var color_zones: Array[StaticBody3D] = []
var roll_interactable: Interactable
var _dice: Array[RigidBody3D] = []
var _roll_light: OmniLight3D
var _release_holder: Node3D
var _holder_tween: Tween
var _tray_collision: StaticBody3D
var _ramp_root: Node3D
var _ramp_surface: MeshInstance3D
var _holder_collision: AnimatableBody3D
var _chip_stacks: Dictionary = {}
var _stack_tweens: Dictionary = {}
var _color_tweens: Dictionary = {}
var _materials: Dictionary = {}
var _chip_mesh: CylinderMesh
var _chip_rim_mesh: TorusMesh
var _chip_center_mesh: CylinderMesh
var _die_body_mesh: BoxMesh
var _die_face_mesh: BoxMesh
var roll_button: Node3D
var _bound: bool = false


func _ready() -> void:
	_initialize_runtime_meshes()
	_bind_scene()


## Kept as a compatibility entry point; it binds the authored scene and never rebuilds or deletes it.
func build() -> void:
	_bind_scene()


func _initialize_runtime_meshes() -> void:
	_chip_mesh = CylinderMesh.new()
	_chip_mesh.top_radius = 0.056
	_chip_mesh.bottom_radius = 0.062
	_chip_mesh.height = 0.026
	_chip_mesh.radial_segments = 32
	_chip_rim_mesh = TorusMesh.new()
	_chip_rim_mesh.inner_radius = 0.052
	_chip_rim_mesh.outer_radius = 0.064
	_chip_rim_mesh.rings = 8
	_chip_rim_mesh.ring_segments = 32
	_chip_center_mesh = CylinderMesh.new()
	_chip_center_mesh.top_radius = 0.034
	_chip_center_mesh.bottom_radius = 0.034
	_chip_center_mesh.height = 0.006
	_chip_center_mesh.radial_segments = 24
	_die_body_mesh = BoxMesh.new()
	_die_body_mesh.size = Vector3(0.30, 0.30, 0.30)
	_die_face_mesh = BoxMesh.new()
	_die_face_mesh.size = Vector3(0.22, 0.01, 0.22)


func _bind_scene() -> void:
	if _bound:
		return
	var assembly: Node3D = get_node_or_null("PeryaAssembly") as Node3D
	if not is_instance_valid(assembly):
		push_error("PeryaVisualBuilder requires the authored Visuals/PeryaAssembly scene.")
		return

	var color_board: Node3D = assembly.get_node_or_null("ColorBoard") as Node3D
	if not is_instance_valid(color_board):
		push_error("PeryaVisualBuilder requires PeryaAssembly/ColorBoard.")
		return
	color_zones.clear()
	for color_index in range(Rules.COLOR_COUNT):
		var color_name: String = COLOR_NAMES[color_index]
		var tile: Node3D = color_board.get_node_or_null("Color_%s" % color_name) as Node3D
		if not is_instance_valid(tile):
			push_error("Perya color pad is missing: %s" % color_name)
			return
		var zone: StaticBody3D = tile.get_node_or_null("ColorZone_%s" % color_name) as StaticBody3D
		var interactable: Interactable = tile.get_node_or_null("Interactable") as Interactable
		if not is_instance_valid(zone) or not is_instance_valid(interactable):
			push_error("Perya color pad requires its authored collision and Interactable: %s" % color_name)
			return
		if not is_instance_valid(tile.get_node_or_null("ChipStacks")):
			push_error("Perya color pad is missing its ChipStacks anchor: %s" % color_name)
			return
		interactable.set_meta("perya_color_index", color_index)
		interactable.prompt_text = "BET ON %s" % color_name
		color_zones.append(zone)

	var station: Node3D = assembly.get_node_or_null("DiceCage") as Node3D
	if not is_instance_valid(station):
		push_error("PeryaVisualBuilder requires PeryaAssembly/DiceCage.")
		return
	_release_holder = station.get_node_or_null("ReleaseHolder") as Node3D
	_tray_collision = station.get_node_or_null("DiceTrayCollision") as StaticBody3D
	_ramp_root = station.get_node_or_null("FixedWoodenRamp") as Node3D
	_ramp_surface = station.get_node_or_null("FixedWoodenRamp/RampRollingSurface") as MeshInstance3D
	_holder_collision = station.get_node_or_null("ReleaseHolder/HolderCollision") as AnimatableBody3D
	_roll_light = station.get_node_or_null("RollGlow") as OmniLight3D
	if not is_instance_valid(_release_holder) or not is_instance_valid(_tray_collision) or not is_instance_valid(_holder_collision) or not is_instance_valid(_ramp_root) or not is_instance_valid(_ramp_surface):
		push_error("Perya dice station is missing its release holder or landing-tray collision.")
		return
	_create_dice(station)

	var roll_anchor: Node3D = assembly.get_node_or_null("RollControl") as Node3D
	if not is_instance_valid(roll_anchor):
		push_error("PeryaVisualBuilder requires PeryaAssembly/RollControl.")
		return
	roll_button = TERMINAL_BUTTON_SCENE.instantiate() as Node3D
	roll_button.name = "StartRollTerminalButton"
	roll_button.position = Vector3.ZERO
	# The authored pedestal is a 0.12 m thick plate. The button housing is
	# 0.025 m thick and scaled 2x, so lift its center 0.085 m along the
	# pedestal normal: 0.06 m to clear the plate + 0.025 m for the housing half.
	# The previous anchor sat below the pedestal's top face, embedding the key.
	var roll_pedestal := assembly.get_node_or_null("RollControlPedestal") as MeshInstance3D
	if is_instance_valid(roll_pedestal):
		roll_anchor.basis = roll_pedestal.transform.basis
		roll_anchor.position = roll_pedestal.position + roll_pedestal.transform.basis * Vector3(0.0, 0.085, 0.0)
	roll_button.scale = Vector3.ONE * 2.0
	roll_button.set("button_id", &"ROLL")
	roll_button.set("display_text", "ROLL")
	roll_anchor.add_child(roll_button)
	_style_roll_button()
	roll_interactable = roll_button.get("interactable") as Interactable
	if is_instance_valid(roll_interactable):
		roll_interactable.prompt_text = "START / ROLL THE DICE"
	_bound = true


func _style_roll_button() -> void:
	if not is_instance_valid(roll_button):
		return
	var root := roll_button.get_node_or_null("Visuals") as Node3D
	if not is_instance_valid(root):
		return
	var housing := root.get_node_or_null("ButtonHousing") as MeshInstance3D
	var key := root.get_node_or_null("ButtonKey/KeyMesh") as MeshInstance3D
	var label := root.get_node_or_null("ButtonKey/ButtonLabel") as MeshInstance3D
	if is_instance_valid(housing):
		housing.material_override = _mat(Color("#171b25"), 0.82, 0.22)
	if is_instance_valid(key):
		key.material_override = _mat(Color("#b52c35"), 0.38, 0.2, Color("#ff263d"), 1.15)
	if is_instance_valid(label):
		label.material_override = _mat(Color("#fff0d0"), 0.12, 0.22, Color("#ffd36a"), 1.5)
	for part in ["Bezel_Front", "Bezel_Back", "Bezel_Left", "Bezel_Right"]:
		var bezel := root.get_node_or_null(part) as MeshInstance3D
		if is_instance_valid(bezel):
			bezel.material_override = _mat(Color("#d3a653"), 0.88, 0.2)
	for part in ["Glow_Front", "Glow_Back", "Glow_Left", "Glow_Right"]:
		var glow := root.get_node_or_null(part) as MeshInstance3D
		if is_instance_valid(glow):
			glow.material_override = _mat(Color("#ffc45e"), 0.12, 0.2, Color("#ff9f36"), 2.8)
	var light := OmniLight3D.new()
	light.name = "RollActionGlow"
	light.position = Vector3(0, 0.15, 0)
	light.light_color = Color("#ffb84d")
	light.light_energy = 0.8
	light.omni_range = 1.1
	light.shadow_enabled = false
	roll_button.add_child(light)


## Dice are runtime physics actors; their ramp, retaining frame and tray are authored in the scene.
func _create_dice(station: Node3D) -> void:
	var die_physics: PhysicsMaterial = PhysicsMaterial.new()
	die_physics.friction = 0.82
	die_physics.bounce = 0.04
	for index in range(Rules.DICE_COUNT):
		var die: RigidBody3D = RigidBody3D.new()
		die.name = "Die_%d" % (index + 1)
		die.position = _get_ramp_spawn_position(station, index)
		die.mass = 0.24
		die.gravity_scale = 1.0
		die.linear_damp = 0.45
		die.angular_damp = 1.0
		die.physics_material_override = die_physics
		die.collision_layer = 1
		die.collision_mask = 1
		die.continuous_cd = true
		die.contact_monitor = true
		die.max_contacts_reported = 8
		die.freeze = true
		station.add_child(die)

		var body: MeshInstance3D = MeshInstance3D.new()
		body.name = "DieBody"
		body.mesh = _die_body_mesh
		body.material_override = _mat(Color("#f4f0e6"), 0.04, 0.28)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		die.add_child(body)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		var die_shape: BoxShape3D = BoxShape3D.new()
		die_shape.size = Vector3(0.30, 0.30, 0.30)
		collision.shape = die_shape
		die.add_child(collision)
		_add_die_face(die, 0, Vector3(0, 0.156, 0), Vector3.ZERO)
		_add_die_face(die, 1, Vector3(0, -0.156, 0), Vector3(PI, 0, 0))
		# Face meshes are authored in the local XZ plane with +Y as their normal.
		# Rotate each side face so its visible normal matches get_dice_top_colors().
		_add_die_face(die, 2, Vector3(0, 0, 0.156), Vector3(PI * 0.5, 0, 0))
		_add_die_face(die, 3, Vector3(0, 0, -0.156), Vector3(-PI * 0.5, 0, 0))
		_add_die_face(die, 4, Vector3(0.156, 0, 0), Vector3(0, 0, -PI * 0.5))
		_add_die_face(die, 5, Vector3(-0.156, 0, 0), Vector3(0, 0, PI * 0.5))
		_dice.append(die)


func add_or_update_chip_stack(color_index: int, peer_id: int, _nickname: String, player_color: Color, bet_count: int, _total_stake: int) -> void:
	if color_index < 0 or color_index >= color_zones.size() or peer_id <= 0:
		return
	var key := "%d:%d" % [color_index, peer_id]
	var tile := color_zones[color_index].get_parent() as Node3D
	var anchor := tile.get_node("ChipStacks") as Node3D
	var stack := _chip_stacks.get(key) as Node3D
	if not is_instance_valid(stack):
		stack = Node3D.new()
		stack.name = "PlayerStack_%d" % peer_id
		anchor.add_child(stack)
		_chip_stacks[key] = stack
		var chip_material := _mat(Color("#17212b"), 0.72, 0.24)
		var rim_material := _mat(Color("#d6ad62"), 0.88, 0.2, Color("#d6ad62"), 0.35)
		var center_material := _mat(player_color, 0.28, 0.24, player_color, 0.45)
		var chip_multimesh := MultiMesh.new()
		chip_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		chip_multimesh.mesh = _chip_mesh
		chip_multimesh.instance_count = 0
		var rim_multimesh := MultiMesh.new()
		rim_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		rim_multimesh.mesh = _chip_rim_mesh
		rim_multimesh.instance_count = 0
		var center_multimesh := MultiMesh.new()
		center_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		center_multimesh.mesh = _chip_center_mesh
		center_multimesh.instance_count = 0
		var chips := MultiMeshInstance3D.new()
		chips.name = "ChipStack"
		chips.multimesh = chip_multimesh
		chips.material_override = chip_material
		chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.add_child(chips)
		var rims := MultiMeshInstance3D.new()
		rims.name = "PlayerColorRims"
		rims.multimesh = rim_multimesh
		rims.material_override = rim_material
		rims.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.add_child(rims)
		var medallions := MultiMeshInstance3D.new()
		medallions.name = "PlayerColorMedallions"
		medallions.multimesh = center_multimesh
		medallions.material_override = center_material
		medallions.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.add_child(medallions)
	var chips := stack.get_node_or_null("ChipStack") as MultiMeshInstance3D
	var rims := stack.get_node_or_null("PlayerColorRims") as MultiMeshInstance3D
	var medallions := stack.get_node_or_null("PlayerColorMedallions") as MultiMeshInstance3D
	var visible_chips := maxi(bet_count, 0)
	if is_instance_valid(chips) and is_instance_valid(chips.multimesh):
		_resize_chip_multimesh(chips.multimesh, visible_chips)
	if is_instance_valid(rims) and is_instance_valid(rims.multimesh):
		_resize_chip_multimesh(rims.multimesh, visible_chips)
	if is_instance_valid(medallions) and is_instance_valid(medallions.multimesh):
		_resize_chip_multimesh(medallions.multimesh, visible_chips, true)
	_reposition_color_stacks(color_index)
	stack.scale = Vector3.ONE * 0.72
	var previous_tween := _stack_tweens.get(key) as Tween
	if is_instance_valid(previous_tween) and previous_tween.is_running():
		previous_tween.kill()
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(stack, "scale", Vector3.ONE, 0.22)
	_stack_tweens[key] = tween
	tween.finished.connect(_on_stack_tween_finished.bind(key, tween), CONNECT_ONE_SHOT)

func _resize_chip_multimesh(multimesh: MultiMesh, chip_count: int, is_center: bool = false) -> void:
	multimesh.instance_count = chip_count
	multimesh.visible_instance_count = chip_count
	for chip_index in range(chip_count):
		var height := 0.013 + float(chip_index) * 0.032
		if is_center:
			height += 0.016
		multimesh.set_instance_transform(chip_index, Transform3D(Basis.IDENTITY, Vector3(0, height, 0)))

func _reposition_color_stacks(color_index: int) -> void:
	# Reposition every stack when membership changes; network peer IDs are not
	# guaranteed to arrive in ascending order or be consecutive.
	var peer_ids: Array[int] = []
	var color_prefix := "%d:" % color_index
	for stack_key_value: Variant in _chip_stacks.keys():
		var stack_key := str(stack_key_value)
		if stack_key.begins_with(color_prefix):
			peer_ids.append(int(stack_key.get_slice(":", 1)))
	peer_ids.sort()
	var slot_x := [-0.195, -0.065, 0.065, 0.195]
	for slot_index in range(mini(peer_ids.size(), slot_x.size())):
		var key := "%d:%d" % [color_index, peer_ids[slot_index]]
		var player_stack := _chip_stacks.get(key) as Node3D
		if is_instance_valid(player_stack):
			player_stack.position.x = slot_x[slot_index]

func _on_stack_tween_finished(key: String, finished_tween: Tween) -> void:
	var current_tween := _stack_tweens.get(key) as Tween
	if current_tween == finished_tween and is_instance_valid(finished_tween) and not finished_tween.is_running():
		_stack_tweens.erase(key)

func animate_color_selection(color_index: int) -> void:
	if color_index < 0 or color_index >= color_zones.size():
		return
	var tile := color_zones[color_index].get_parent() as Node3D
	var inlay := tile.get_node_or_null("ColorInlay") as MeshInstance3D
	if not is_instance_valid(inlay):
		return
	_kill_color_tween(color_index)
	var tween := create_tween()
	_color_tweens[color_index] = tween
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(inlay, "scale", Vector3(1.035, 1.0, 1.035), 0.10)
	tween.tween_property(inlay, "scale", Vector3.ONE, 0.16)
	tween.finished.connect(_on_color_tween_finished.bind(color_index, tween), CONNECT_ONE_SHOT)

func _kill_color_tween(color_index: int) -> void:
	var previous := _color_tweens.get(color_index) as Tween
	if is_instance_valid(previous) and previous.is_running():
		previous.kill()
	_color_tweens.erase(color_index)
	if color_index >= 0 and color_index < color_zones.size():
		var tile := color_zones[color_index].get_parent() as Node3D
		var inlay := tile.get_node_or_null("ColorInlay") as MeshInstance3D
		if is_instance_valid(inlay):
			inlay.scale = Vector3.ONE
			var material := inlay.material_override as StandardMaterial3D
			if is_instance_valid(material):
				material.emission_energy_multiplier = 0.45

func _on_color_tween_finished(color_index: int, finished_tween: Tween) -> void:
	var current_tween := _color_tweens.get(color_index) as Tween
	if current_tween == finished_tween and is_instance_valid(finished_tween) and not finished_tween.is_running():
		_color_tweens.erase(color_index)

func set_roll_ready(ready: bool, rolling: bool = false) -> void:
	if is_instance_valid(roll_interactable):
		roll_interactable.enabled = not rolling
		roll_interactable.prompt_text = "DICE ARE ROLLING" if rolling else ("START / ROLL THE DICE" if ready else "PLACE A COLOR BET FIRST")

func animate_roll_button() -> void:
	# The shared TerminalButton prefab owns its own press-down and return animation.
	pass

func clear_chip_stacks() -> void:
	for tween_value: Variant in _stack_tweens.values():
		var stack_tween := tween_value as Tween
		if is_instance_valid(stack_tween) and stack_tween.is_running():
			stack_tween.kill()
	_stack_tweens.clear()
	for value: Variant in _chip_stacks.values():
		var stack := value as Node
		if is_instance_valid(stack):
			# Detach immediately so a same-frame snapshot rebuild can safely
			# recreate a stack with the same player-specific node name.
			var parent := stack.get_parent()
			if is_instance_valid(parent):
				parent.remove_child(stack)
			stack.queue_free()
	_chip_stacks.clear()

func _add_die_face(die: Node3D, color_index: int, position: Vector3, rotation: Vector3) -> void:
	var face := MeshInstance3D.new()
	face.name = "Face_%s" % COLOR_NAMES[color_index]
	face.mesh = _die_face_mesh
	face.position = position
	face.rotation = rotation
	face.material_override = _mat(COLOR_VALUES[color_index], 0.12, 0.28, COLOR_VALUES[color_index], 0.8)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	die.add_child(face)


func _die_station() -> Node3D:
	return _dice[0].get_parent() as Node3D if not _dice.is_empty() else null


func _get_ramp_spawn_position(station: Node3D, index: int, jitter_x: float = 0.0, jitter_z: float = 0.0) -> Vector3:
	# Derive the spawn point from the actual authored ramp transform and rolling
	# surface. This keeps the dice on the ramp if its angle or placement changes.
	var ramp_to_station: Transform3D = _ramp_root.transform * _ramp_surface.transform
	var local_point := Vector3(
		(float(index) - 1.0) * 0.36 + jitter_x,
		0.0225 + 0.15 + 0.008,
		DIE_START_RAMP_Z + jitter_z
	)
	return ramp_to_station * local_point


func roll_dice_with_physics(rng: RandomNumberGenerator) -> Array[int]:
	if _dice.size() != Rules.DICE_COUNT or not is_instance_valid(_release_holder):
		return []
	if is_instance_valid(_roll_light):
		var glow := create_tween()
		glow.tween_property(_roll_light, "light_energy", 3.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		glow.tween_property(_roll_light, "light_energy", 1.2, 0.9)
	if is_instance_valid(_holder_tween) and _holder_tween.is_running():
		_holder_tween.kill()
	_release_holder.rotation.x = _ramp_root.rotation.x
	_holder_collision.collision_layer = 1
	for index in range(_dice.size()):
		var die := _dice[index]
		die.freeze = true
		die.sleeping = false
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = _get_ramp_spawn_position(
			_die_station(),
			index,
			rng.randf_range(-0.018, 0.018),
			rng.randf_range(-0.018, 0.018)
		)
		die.rotation = Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(-PI, PI), rng.randf_range(-0.10, 0.10))
	_holder_tween = create_tween()
	_holder_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_holder_tween.tween_property(_release_holder, "rotation:x", -1.18, 0.62)
	await _holder_tween.finished
	# Dice are frozen while the retaining frame opens. Remove its collision
	# before releasing them so a moving AnimatableBody cannot trap a die.
	_holder_collision.collision_layer = 0
	await get_tree().physics_frame
	for die in _dice:
		die.freeze = false
		die.apply_central_impulse(Vector3(rng.randf_range(-0.012, 0.012), rng.randf_range(-0.005, 0.015), rng.randf_range(0.10, 0.16)))
		# The previous 0.28 torque impulse produced extreme angular speeds for a
		# 0.24 kg die, launching dice out of the tray. Keep a lively tumble without
		# turning the dice into projectiles.
		die.apply_torque_impulse(Vector3(rng.randf_range(-0.025, 0.025), rng.randf_range(-0.02, 0.02), rng.randf_range(-0.025, 0.025)))
	var still_frames := 0
	var elapsed_frames := 0
	for _physics_frame in range(480):
		await get_tree().physics_frame
		elapsed_frames += 1
		var all_still := true
		for die in _dice:
			if die.linear_velocity.length() > 0.045 or die.angular_velocity.length() > 0.085:
				all_still = false
				break
		if elapsed_frames >= 36 and all_still:
			still_frames += 1
		else:
			still_frames = 0
		if still_frames >= 30:
			break
	var result := get_dice_top_colors()
	var landing_geometry_valid := _is_valid_physical_landing()
	var valid_landing := still_frames >= 30 and landing_geometry_valid
	if not valid_landing:
		var diagnostics := PackedStringArray()
		var station := _die_station()
		for die_index in range(_dice.size()):
			var die := _dice[die_index]
			var local_position := station.to_local(die.global_position)
			diagnostics.append("die%d pos=%s upright=%.3f" % [die_index, str(local_position), _get_die_upright_dot(die)])
		push_warning("Perya roll did not settle: still_frames=%d elapsed_frames=%d geometry_valid=%s %s" % [
			still_frames, elapsed_frames, str(landing_geometry_valid), " | ".join(diagnostics)
		])
	for die in _dice:
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.freeze = true
		die.sleeping = true
	return result if valid_landing else []

func play_remote_roll_preview(rng: RandomNumberGenerator) -> void:
	if _dice.size() != Rules.DICE_COUNT or not is_instance_valid(_release_holder):
		return
	if is_instance_valid(_holder_tween) and _holder_tween.is_running():
		_holder_tween.kill()
	_release_holder.rotation.x = _ramp_root.rotation.x
	_holder_collision.collision_layer = 1
	for index in range(_dice.size()):
		var die := _dice[index]
		die.freeze = true
		die.sleeping = false
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = _get_ramp_spawn_position(
			_die_station(),
			index,
			rng.randf_range(-0.018, 0.018),
			rng.randf_range(-0.018, 0.018)
		)
		die.rotation = Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(-PI, PI), rng.randf_range(-0.10, 0.10))
	_holder_tween = create_tween()
	_holder_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_holder_tween.tween_property(_release_holder, "rotation:x", -1.18, 0.62)
	_holder_tween.tween_callback(_release_preview_dice.bind(rng))

func _release_preview_dice(rng: RandomNumberGenerator) -> void:
	if is_instance_valid(_holder_collision):
		_holder_collision.collision_layer = 0
	for die in _dice:
		if not is_instance_valid(die):
			continue
		die.freeze = false
		die.apply_central_impulse(Vector3(rng.randf_range(-0.012, 0.012), rng.randf_range(-0.005, 0.015), rng.randf_range(0.10, 0.16)))
		# The previous 0.28 torque impulse produced extreme angular speeds for a
		# 0.24 kg die, launching dice out of the tray. Keep a lively tumble without
		# turning the dice into projectiles.
		die.apply_torque_impulse(Vector3(rng.randf_range(-0.025, 0.025), rng.randf_range(-0.02, 0.02), rng.randf_range(-0.025, 0.025)))

func _is_valid_physical_landing() -> bool:
	if not is_instance_valid(_tray_collision) or _dice.size() != Rules.DICE_COUNT:
		return false
	var station := _dice[0].get_parent() as Node3D
	for die in _dice:
		if not die.get_colliding_bodies().has(_tray_collision):
			return false
		var position := station.to_local(die.global_position)
		if absf(position.x) > 0.68 or position.z < -0.05 or position.z > 1.34:
			return false
		if position.y < 0.30 or position.y > 0.68:
			return false
		if _get_die_upright_dot(die) < 0.90:
			return false
	return true


func _get_die_upright_dot(die: RigidBody3D) -> float:
	var best_dot := -INF
	for local_normal in [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		var world_normal: Vector3 = die.global_basis * local_normal
		best_dot = maxf(best_dot, world_normal.normalized().dot(Vector3.UP))
	return best_dot

func get_dice_top_colors() -> Array[int]:
	var results: Array[int] = []
	const LOCAL_NORMALS: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]
	for die in _dice:
		var best_color := 0
		var best_dot := -INF
		for color_index in range(LOCAL_NORMALS.size()):
			var world_normal: Vector3 = die.global_basis * LOCAL_NORMALS[color_index]
			var up_dot := world_normal.normalized().dot(Vector3.UP)
			if up_dot > best_dot:
				best_dot = up_dot
				best_color = color_index
		results.append(best_color)
	return results

func get_dice_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for die in _dice:
		transforms.append(die.transform)
	return transforms

func apply_authoritative_dice_result(results: Array[int], transforms: Array[Transform3D]) -> void:
	if not Rules.is_valid_dice(results) or transforms.size() != _dice.size():
		return
	if is_instance_valid(_holder_tween) and _holder_tween.is_running():
		_holder_tween.kill()
	if is_instance_valid(_release_holder):
		_release_holder.rotation.x = -1.18
	if is_instance_valid(_holder_collision):
		_holder_collision.collision_layer = 0
	for index in range(_dice.size()):
		var die := _dice[index]
		die.freeze = true
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.transform = transforms[index]
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.2

func preserve_dice_result() -> void:
	if is_instance_valid(_holder_tween) and _holder_tween.is_running():
		_holder_tween.kill()
	if is_instance_valid(_release_holder):
		_release_holder.rotation.x = -1.18
	if is_instance_valid(_holder_collision):
		_holder_collision.collision_layer = 0
	for die in _dice:
		if not is_instance_valid(die):
			continue
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.freeze = true
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.2

func cancel_dice_animation(final_dice: Array[int] = []) -> void:
	if Rules.is_valid_dice(final_dice):
		preserve_dice_result()
		return
	if is_instance_valid(_holder_tween) and _holder_tween.is_running():
		_holder_tween.kill()
	if is_instance_valid(_release_holder):
		_release_holder.rotation.x = _ramp_root.rotation.x
	if is_instance_valid(_holder_collision):
		_holder_collision.collision_layer = 1
	for index in range(_dice.size()):
		var die := _dice[index]
		if not is_instance_valid(die):
			continue
		die.freeze = true
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = _get_ramp_spawn_position(_die_station(), index)
		die.rotation = Vector3.ZERO
		die.scale = Vector3.ONE
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.2

func clear_round_result() -> void:
	for color_index in range(color_zones.size()):
		_kill_color_tween(color_index)
		var tile := color_zones[color_index].get_parent() as Node3D
		var inlay := tile.get_node_or_null("ColorInlay") as MeshInstance3D
		if is_instance_valid(inlay):
			var material := inlay.material_override as StandardMaterial3D
			if is_instance_valid(material):
				material.emission_energy_multiplier = 0.45
		var old_frame := tile.get_node_or_null("WinningFrame")
		if is_instance_valid(old_frame):
			tile.remove_child(old_frame)
			old_frame.queue_free()

func show_round_result(dice: Array[int]) -> void:
	if not Rules.is_valid_dice(dice):
		return
	clear_round_result()
	var counts: Dictionary = {}
	for color_index in dice:
		counts[color_index] = int(counts.get(color_index, 0)) + 1
	for color_value in counts.keys():
		var color_index := int(color_value)
		highlight_winning_color(color_index)
		_create_winning_frame(color_index, int(counts[color_index]))


func _create_winning_frame(color_index: int, match_count: int) -> void:
	if color_index < 0 or color_index >= color_zones.size():
		return
	var tile := color_zones[color_index].get_parent() as Node3D
	var base := tile.get_node_or_null("TileBase") as MeshInstance3D
	if not is_instance_valid(base) or not (base.mesh is BoxMesh):
		return
	var size: Vector3 = (base.mesh as BoxMesh).size
	var frame := Node3D.new()
	frame.name = "WinningFrame"
	frame.position.y = size.y * 0.5 + 0.012
	tile.add_child(frame)
	var color := COLOR_VALUES[color_index]
	var mat := _mat(color.lightened(0.12), 0.28, 0.18, color, 3.8 + float(match_count - 1) * 1.2)
	var h := 0.018
	var w := 0.022
	var x := size.x * 0.5 + 0.012
	var z := size.z * 0.5 + 0.012
	_box(frame, "WinningEdge_Front", Vector3(size.x + 0.048, h, w), Vector3(0, 0, z), mat)
	_box(frame, "WinningEdge_Back", Vector3(size.x + 0.048, h, w), Vector3(0, 0, -z), mat)
	_box(frame, "WinningEdge_Left", Vector3(w, h, size.z + 0.048), Vector3(-x, 0, 0), mat)
	_box(frame, "WinningEdge_Right", Vector3(w, h, size.z + 0.048), Vector3(x, 0, 0), mat)
	var light := OmniLight3D.new()
	light.name = "WinningColorGlow"
	light.position = Vector3(0, 0.16, 0)
	light.light_color = color
	light.light_energy = 1.25 + float(match_count - 1) * 0.55
	light.omni_range = 0.85
	light.shadow_enabled = false
	frame.add_child(light)


func highlight_winning_color(color_index: int) -> void:
	if color_index < 0 or color_index >= color_zones.size():
		return
	var tile := color_zones[color_index].get_parent() as Node3D
	var inlay := tile.get_node_or_null("ColorInlay") as MeshInstance3D
	if not is_instance_valid(inlay):
		return
	var material := inlay.material_override as StandardMaterial3D
	if not is_instance_valid(material):
		return
	_kill_color_tween(color_index)
	material.emission_enabled = true
	material.emission = COLOR_VALUES[color_index]
	material.emission_energy_multiplier = 2.2
	var tween := create_tween()
	_color_tweens[color_index] = tween
	for _pulse_index in range(3):
		tween.tween_property(inlay, "scale", Vector3(1.04, 1, 1.04), 0.18)
		tween.tween_property(inlay, "scale", Vector3.ONE, 0.18)
	tween.tween_callback(func() -> void: material.emission_energy_multiplier = 0.45)
	tween.finished.connect(_on_color_tween_finished.bind(color_index, tween), CONNECT_ONE_SHOT)


func _mat(color: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s" % [color.to_html(), str(metallic), str(roughness), emission.to_html(), str(energy)]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = energy
	_materials[key] = material
	return material

func _box(parent: Node3D, node_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance



func _text(parent: Node3D, node_name: String, value: String, position: Vector3, pixel_size: float, color: Color) -> void:
	var label := _make_text_mesh(value, pixel_size, color)
	label.name = node_name
	label.position = position
	label.rotation.x = -PI * 0.5
	parent.add_child(label)

func _make_text_mesh(value: String, pixel_size: float, color: Color) -> MeshInstance3D:
	var mesh := TextMesh.new()
	mesh.text = value
	mesh.font = TERMINAL_FONT
	mesh.font_size = 28
	mesh.pixel_size = pixel_size
	mesh.depth = 0.0008
	var material := _mat(color, 0.1, 0.32, color, 0.25)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
