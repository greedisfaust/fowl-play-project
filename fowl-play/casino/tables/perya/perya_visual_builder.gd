## Static Perya table geometry, pooled player-attributed chip stacks, and physics-driven dice.
## Geometry is built once; only wager stacks and three rigidbody dice change during play.
extends Node3D
class_name PeryaVisualBuilder

const Rules = preload("res://casino/tables/perya/perya_rules.gd")
const TERMINAL_BUTTON_SCENE: PackedScene = preload("res://casino/terminals/components/terminal_button.tscn")
const Layers = preload("res://core/layers.gd")
const TERMINAL_FONT: Font = preload("res://assets/fonts/JetBrainsMonoNL-Regular.ttf")
const COLOR_VALUES: Array[Color] = [
	Color("#e53935"), Color("#2878d0"), Color("#f5c842"),
	Color("#35a765"), Color("#f2eee2"), Color("#ed65a5")
]
const COLOR_DARK: Array[Color] = [
	Color("#781d20"), Color("#173d70"), Color("#78601c"),
	Color("#1a5736"), Color("#77746a"), Color("#762d50")
]
const COLOR_NAMES: Array[String] = ["RED", "BLUE", "YELLOW", "GREEN", "WHITE", "PINK"]

var color_zones: Array[StaticBody3D] = []
var roll_interactable: Interactable
var _dice: Array[RigidBody3D] = []
var _roll_light: OmniLight3D
var _tilt_platform: Node3D
var _tilt_tween: Tween
var _tray_collision: StaticBody3D
var _chip_stacks: Dictionary = {}
var _stack_tweens: Dictionary = {}
var _color_tweens: Dictionary = {}
var _materials: Dictionary = {}
var _chip_mesh: CylinderMesh
var _chip_rim_mesh: TorusMesh
var _die_body_mesh: BoxMesh
var _die_face_mesh: BoxMesh
var roll_button: Node3D


func _ready() -> void:
	build()

func build() -> void:
	cancel_dice_animation()
	for tween_value: Variant in _stack_tweens.values():
		var old_tween := tween_value as Tween
		if is_instance_valid(old_tween) and old_tween.is_running():
			old_tween.kill()
	_stack_tweens.clear()
	for tween_value: Variant in _color_tweens.values():
		var old_color_tween := tween_value as Tween
		if is_instance_valid(old_color_tween) and old_color_tween.is_running():
			old_color_tween.kill()
	_color_tweens.clear()
	for child in get_children():
		child.queue_free()
	color_zones.clear()
	_dice.clear()
	_roll_light = null
	_tilt_platform = null
	_tilt_tween = null
	_tray_collision = null
	_chip_stacks.clear()
	_materials.clear()
	_chip_mesh = CylinderMesh.new()
	_chip_mesh.top_radius = 0.105
	_chip_mesh.bottom_radius = 0.105
	_chip_mesh.height = 0.045
	_chip_mesh.radial_segments = 24
	_chip_rim_mesh = TorusMesh.new()
	_chip_rim_mesh.inner_radius = 0.082
	_chip_rim_mesh.outer_radius = 0.105
	_chip_rim_mesh.rings = 8
	_chip_rim_mesh.ring_segments = 24
	_die_body_mesh = BoxMesh.new()
	_die_body_mesh.size = Vector3(0.30, 0.30, 0.30)
	_die_face_mesh = BoxMesh.new()
	_die_face_mesh.size = Vector3(0.22, 0.01, 0.22)
	_build_table()
	_build_color_board()
	_build_dice_station()
	_build_roll_control()

func _build_table() -> void:
	var root := Node3D.new()
	root.name = "PeryaAssembly"
	add_child(root)
	var dark := _mat(Color("#101923"), 0.72, 0.3)
	var bronze := _mat(Color("#9a6b32"), 0.84, 0.24)
	var felt := _mat(Color("#123c35"), 0.04, 0.88)
	_box(root, "TableApron", Vector3(4.8, 0.72, 2.35), Vector3(0, 0.58, 0.12), dark)
	_box(root, "TableTop", Vector3(4.92, 0.13, 2.48), Vector3(0, 0.99, 0.12), bronze)
	_box(root, "FeltSurface", Vector3(4.72, 0.035, 2.28), Vector3(0, 1.075, 0.12), felt)
	for x in [-2.05, 2.05]:
		for z in [-0.78, 0.96]:
			_box(root, "Leg_%s_%s" % [str(x), str(z)], Vector3(0.16, 0.92, 0.16), Vector3(x, 0.46, z), dark)
	var body := StaticBody3D.new()
	body.name = "TableCollision"
	root.add_child(body)
	_collision(body, Vector3(4.8, 0.72, 2.35), Vector3(0, 0.58, 0.12))

func _build_color_board() -> void:
	var root := get_node("PeryaAssembly") as Node3D
	var board := Node3D.new()
	board.name = "ColorBoard"
	board.position = Vector3(-1.18, 1.11, 0.05)
	root.add_child(board)
	var frame := _mat(Color("#26323c"), 0.82, 0.26)
	_box(board, "BoardBase", Vector3(1.55, 0.045, 1.98), Vector3.ZERO, frame)
	var felt := _mat(Color("#071a1b"), 0.08, 0.78)
	_box(board, "BoardInset", Vector3(1.46, 0.018, 1.89), Vector3(0, 0.031, 0), felt)
	for index in range(Rules.COLOR_COUNT):
		var col := index % 2
		var row := index / 2
		var x := -0.36 + float(col) * 0.72
		var z := -0.64 + float(row) * 0.64
		var color := COLOR_VALUES[index]
		var tile := Node3D.new()
		tile.name = "Color_%s" % COLOR_NAMES[index]
		tile.position = Vector3(x, 0.055, z)
		board.add_child(tile)
		var tile_mat := _mat(COLOR_DARK[index], 0.28, 0.38)
		var inset_mat := _mat(color, 0.18, 0.3, color, 0.45)
		_box(tile, "TileBase", Vector3(0.62, 0.065, 0.62), Vector3.ZERO, tile_mat)
		_box(tile, "ColorInlay", Vector3(0.52, 0.012, 0.52), Vector3(0, 0.04, 0), inset_mat)
		_text(tile, "ColorLabel", COLOR_NAMES[index], Vector3(-0.25, 0.052, 0.12), 0.0023, Color("#fff8e8"))
		var zone := StaticBody3D.new()
		zone.name = "ColorZone_%s" % COLOR_NAMES[index]
		zone.position = Vector3(0, 0.07, 0)
		zone.collision_layer = 1 << (Layers.DEVICES - 1)
		zone.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.62, 0.16, 0.62)
		shape.shape = box
		zone.add_child(shape)
		var interactable := Interactable.new()
		interactable.name = "Interactable"
		interactable.prompt_text = "BET ON %s" % COLOR_NAMES[index]
		interactable.set_meta("perya_color_index", index)
		tile.add_child(interactable)
		tile.add_child(zone)
		color_zones.append(zone)
		# Chip stacks sit inside the square pad, leaving the color name visible.
		var stack_anchor := Node3D.new()
		stack_anchor.name = "ChipStacks"
		stack_anchor.position = Vector3(0, 0.065, 0.10)
		tile.add_child(stack_anchor)

func _build_dice_station() -> void:
	var root := get_node("PeryaAssembly") as Node3D
	var station := Node3D.new()
	station.name = "DiceCage"
	station.position = Vector3(0.92, 1.14, 0.02)
	root.add_child(station)

	var yellow := _mat(Color("#e9b91d"), 0.16, 0.3, Color("#ffcf32"), 0.12)
	var yellow_edge := _mat(Color("#ffd84a"), 0.12, 0.27, Color("#ffd84a"), 0.18)
	var dark_trim := _mat(Color("#292b2d"), 0.72, 0.26)
	var tray_inner := _mat(Color("#29251a"), 0.08, 0.72)

	# Deep catch tray: a continuous floor and four tall walls contain every die.
	_box(station, "TrayOuter", Vector3(1.98, 0.13, 1.58), Vector3(0, 0, 0), yellow)
	_box(station, "TrayLandingSurface", Vector3(1.78, 0.025, 1.38), Vector3(0, 0.078, 0), tray_inner)
	_box(station, "TrayLeft", Vector3(0.10, 0.66, 1.58), Vector3(-0.94, 0.36, 0), yellow_edge)
	_box(station, "TrayRight", Vector3(0.10, 0.66, 1.58), Vector3(0.94, 0.36, 0), yellow_edge)
	_box(station, "TrayFront", Vector3(1.98, 0.66, 0.10), Vector3(0, 0.36, 0.74), yellow_edge)
	_box(station, "TrayBack", Vector3(1.98, 0.66, 0.10), Vector3(0, 0.36, -0.74), yellow_edge)

	var tray_body := StaticBody3D.new()
	tray_body.name = "DiceTrayCollision"
	_tray_collision = tray_body
	tray_body.collision_layer = 1
	tray_body.collision_mask = 0
	var tray_physics := PhysicsMaterial.new()
	tray_physics.friction = 0.82
	tray_physics.bounce = 0.08
	tray_body.physics_material_override = tray_physics
	station.add_child(tray_body)
	_collision(tray_body, Vector3(1.98, 0.13, 1.58), Vector3(0, 0, 0))
	_collision(tray_body, Vector3(0.10, 0.66, 1.58), Vector3(-0.94, 0.36, 0))
	_collision(tray_body, Vector3(0.10, 0.66, 1.58), Vector3(0.94, 0.36, 0))
	_collision(tray_body, Vector3(1.98, 0.66, 0.10), Vector3(0, 0.36, 0.74))
	_collision(tray_body, Vector3(1.98, 0.66, 0.10), Vector3(0, 0.36, -0.74))

	# The authentic-looking mechanism is one broad hinged panel, not a narrow chute.
	# Dice are loaded while it is level; the panel tips up and gravity sends them
	# down its smooth face into the enclosed collection tray.
	var hinge := Node3D.new()
	hinge.name = "TiltPlatform"
	_tilt_platform = hinge
	hinge.position = Vector3(0, 2.35, -1.28)
	station.add_child(hinge)
	_box(hinge, "PlatformDeck", Vector3(1.22, 0.085, 2.56), Vector3(0, 0, 1.28), yellow)
	_box(hinge, "PlatformLeftRail", Vector3(0.09, 0.30, 2.56), Vector3(-0.565, 0.18, 1.28), yellow_edge)
	_box(hinge, "PlatformRightRail", Vector3(0.09, 0.30, 2.56), Vector3(0.565, 0.18, 1.28), yellow_edge)
	_box(hinge, "PlatformEndStop", Vector3(1.22, 0.22, 0.09), Vector3(0, 0.11, 0.045), yellow_edge)
	_box(hinge, "HingeBarrel", Vector3(1.42, 0.16, 0.16), Vector3(0, 0.04, 0), dark_trim)
	_box(hinge, "HingeCapLeft", Vector3(0.13, 0.22, 0.22), Vector3(-0.68, 0.04, 0), yellow_edge)
	_box(hinge, "HingeCapRight", Vector3(0.13, 0.22, 0.22), Vector3(0.68, 0.04, 0), yellow_edge)

	var platform_body := StaticBody3D.new()
	platform_body.name = "TiltPlatformCollision"
	platform_body.collision_layer = 1
	platform_body.collision_mask = 0
	var platform_physics := PhysicsMaterial.new()
	platform_physics.friction = 0.38
	platform_physics.bounce = 0.10
	platform_body.physics_material_override = platform_physics
	hinge.add_child(platform_body)
	_collision(platform_body, Vector3(1.22, 0.085, 2.56), Vector3(0, 0, 1.28))
	_collision(platform_body, Vector3(0.09, 0.30, 2.56), Vector3(-0.565, 0.18, 1.28))
	_collision(platform_body, Vector3(0.09, 0.30, 2.56), Vector3(0.565, 0.18, 1.28))
	_collision(platform_body, Vector3(1.22, 0.22, 0.09), Vector3(0, 0.11, 0.045))

	# Visible hinge supports and a restrained gold status lamp make the mechanism
	# read clearly without decorative labels or a maze of internal ramps.
	_box(station, "HingeSupportLeft", Vector3(0.16, 0.52, 0.20), Vector3(-0.72, 1.98, -1.28), dark_trim)
	_box(station, "HingeSupportRight", Vector3(0.16, 0.52, 0.20), Vector3(0.72, 1.98, -1.28), dark_trim)

	var die_physics := PhysicsMaterial.new()
	die_physics.friction = 0.52
	die_physics.bounce = 0.16
	for index in range(Rules.DICE_COUNT):
		var die := RigidBody3D.new()
		die.name = "Die_%d" % (index + 1)
		die.position = Vector3((float(index) - 1.0) * 0.34, 0.20, 0.62 + float(index % 2) * 0.30)
		die.mass = 0.22
		die.gravity_scale = 1.0
		die.linear_damp = 0.28
		die.angular_damp = 0.48
		die.physics_material_override = die_physics
		die.collision_layer = 1
		die.collision_mask = 1
		die.continuous_cd = true
		die.contact_monitor = true
		die.max_contacts_reported = 8
		die.freeze = true
		hinge.add_child(die)
		var body := MeshInstance3D.new()
		body.name = "DieBody"
		body.mesh = _die_body_mesh
		body.material_override = _mat(Color("#f4f0e6"), 0.04, 0.28)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		die.add_child(body)
		var collision := CollisionShape3D.new()
		var die_shape := BoxShape3D.new()
		die_shape.size = Vector3(0.30, 0.30, 0.30)
		collision.shape = die_shape
		die.add_child(collision)
		_add_die_face(die, 0, Vector3(0, 0.156, 0), Vector3.ZERO)
		_add_die_face(die, 1, Vector3(0, -0.156, 0), Vector3(PI, 0, 0))
		_add_die_face(die, 2, Vector3(0, 0, 0.156), Vector3(-PI * 0.5, 0, 0))
		_add_die_face(die, 3, Vector3(0, 0, -0.156), Vector3(PI * 0.5, 0, 0))
		_add_die_face(die, 4, Vector3(0.156, 0, 0), Vector3(0, 0, -PI * 0.5))
		_add_die_face(die, 5, Vector3(-0.156, 0, 0), Vector3(0, 0, PI * 0.5))
		_dice.append(die)

	_roll_light = OmniLight3D.new()
	_roll_light.name = "RollGlow"
	_roll_light.position = Vector3(0, 0.50, 0.25)
	_roll_light.light_color = Color("#ffd36b")
	_roll_light.light_energy = 1.0
	_roll_light.omni_range = 3.2
	_roll_light.shadow_enabled = false
	station.add_child(_roll_light)

func _build_roll_control() -> void:
	var root := get_node("PeryaAssembly") as Node3D
	var control := Node3D.new()
	control.name = "RollControl"
	control.position = Vector3(1.0, 1.13, 1.02)
	root.add_child(control)
	roll_button = TERMINAL_BUTTON_SCENE.instantiate() as Node3D
	roll_button.name = "StartRollTerminalButton"
	roll_button.position = Vector3.ZERO
	roll_button.scale = Vector3(2.0, 2.0, 2.0)
	roll_button.set("button_id", &"ROLL")
	roll_button.set("display_text", "ROLL")
	control.add_child(roll_button)
	roll_interactable = roll_button.get("interactable") as Interactable
	if is_instance_valid(roll_interactable):
		roll_interactable.prompt_text = "START / ROLL THE DICE"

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
		var chip_material := _mat(Color("#202833"), 0.8, 0.22)
		var rim_material := _mat(player_color, 0.24, 0.25, player_color, 1.15)
		var chip_multimesh := MultiMesh.new()
		chip_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		chip_multimesh.mesh = _chip_mesh
		chip_multimesh.instance_count = 4
		var rim_multimesh := MultiMesh.new()
		rim_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		rim_multimesh.mesh = _chip_rim_mesh
		rim_multimesh.instance_count = 4
		var rim_basis := Basis.IDENTITY
		for chip_index in range(4):
			chip_multimesh.set_instance_transform(
				chip_index,
				Transform3D(Basis.IDENTITY, Vector3(0, 0.0225 + float(chip_index) * 0.032, 0))
			)
			rim_multimesh.set_instance_transform(
				chip_index,
				Transform3D(rim_basis, Vector3(0, 0.045 + float(chip_index) * 0.032, 0))
			)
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
	var chips := stack.get_node_or_null("ChipStack") as MultiMeshInstance3D
	var rims := stack.get_node_or_null("PlayerColorRims") as MultiMeshInstance3D
	if is_instance_valid(chips) and is_instance_valid(chips.multimesh):
		chips.multimesh.visible_instance_count = mini(bet_count, 4)
	if is_instance_valid(rims) and is_instance_valid(rims.multimesh):
		rims.multimesh.visible_instance_count = mini(bet_count, 4)
	_reposition_color_stacks(color_index)
	stack.scale = Vector3.ONE * 0.72
	var previous_tween := _stack_tweens.get(key) as Tween
	if is_instance_valid(previous_tween) and previous_tween.is_running():
		previous_tween.kill()
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(stack, "scale", Vector3.ONE, 0.22)
	_stack_tweens[key] = tween
	tween.finished.connect(_on_stack_tween_finished.bind(key), CONNECT_ONE_SHOT)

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
	var slot_x := [-0.19, -0.065, 0.065, 0.19]
	for slot_index in range(mini(peer_ids.size(), slot_x.size())):
		var key := "%d:%d" % [color_index, peer_ids[slot_index]]
		var player_stack := _chip_stacks.get(key) as Node3D
		if is_instance_valid(player_stack):
			player_stack.position.x = slot_x[slot_index]

func _on_stack_tween_finished(key: String) -> void:
	var completed_tween := _stack_tweens.get(key) as Tween
	if is_instance_valid(completed_tween) and not completed_tween.is_running():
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
	tween.finished.connect(_on_color_tween_finished.bind(color_index), CONNECT_ONE_SHOT)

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

func _on_color_tween_finished(color_index: int) -> void:
	var completed := _color_tweens.get(color_index) as Tween
	if is_instance_valid(completed) and not completed.is_running():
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

func _face_up_rotation(color_index: int) -> Vector3:
	match color_index:
		0: return Vector3.ZERO
		1: return Vector3(PI, 0, 0)
		2: return Vector3(-PI * 0.5, 0, 0)
		3: return Vector3(PI * 0.5, 0, 0)
		4: return Vector3(0, 0, PI * 0.5)
		5: return Vector3(0, 0, -PI * 0.5)
	return Vector3.ZERO

func roll_dice_with_physics(rng: RandomNumberGenerator) -> Array[int]:
	if _dice.size() != Rules.DICE_COUNT or not is_instance_valid(_tilt_platform):
		return []
	if is_instance_valid(_roll_light):
		var glow := create_tween()
		glow.tween_property(_roll_light, "light_energy", 3.2, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		glow.tween_property(_roll_light, "light_energy", 1.0, 0.8)

	# Reset the hinged deck to level and load all three dice onto its surface.
	_tilt_platform.rotation.x = 0.0
	for index in range(_dice.size()):
		var die := _dice[index]
		die.freeze = true
		die.sleeping = false
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = Vector3(
			(float(index) - 1.0) * 0.31 + rng.randf_range(-0.025, 0.025),
			0.205,
			0.56 + float(index % 2) * 0.28 + rng.randf_range(-0.025, 0.025)
		)
		die.rotation = Vector3(
			rng.randf_range(-0.16, 0.16),
			rng.randf_range(-PI, PI),
			rng.randf_range(-0.16, 0.16)
		)
	# Lift/tip the entire square panel. The dice remain physical bodies and begin
	# sliding only after the deck reaches its release angle.
	if is_instance_valid(_tilt_tween) and _tilt_tween.is_running():
		_tilt_tween.kill()
	_tilt_tween = create_tween()
	_tilt_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tilt_tween.tween_property(_tilt_platform, "rotation:x", 0.96, 0.72)
	await _tilt_tween.finished
	for die in _dice:
		die.freeze = false
		die.apply_central_impulse(Vector3(
			rng.randf_range(-0.025, 0.025),
			rng.randf_range(-0.015, 0.015),
			rng.randf_range(0.025, 0.085)
		))
		die.apply_torque_impulse(Vector3(
			rng.randf_range(-0.16, 0.16),
			rng.randf_range(-0.16, 0.16),
			rng.randf_range(-0.16, 0.16)
		))

	# Wait for a bounded settle window. The deep tray keeps dice inside the
	# physical play area, so no recursive or unbounded roll loop is necessary.
	var still_frames := 0
	var elapsed_frames := 0
	for _physics_frame in range(600):
		await get_tree().physics_frame
		elapsed_frames += 1
		var all_still := true
		for die in _dice:
			if die.linear_velocity.length() > 0.055 or die.angular_velocity.length() > 0.10:
				all_still = false
				break
		if elapsed_frames >= 48 and all_still:
			still_frames += 1
		else:
			still_frames = 0
		if still_frames >= 24:
			break
	var result := get_dice_top_colors()
	var valid_landing := still_frames >= 24 and _is_valid_physical_landing()
	for die in _dice:
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.freeze = true
	if valid_landing:
		return result
	return []

func _release_dice_into_chute(_rng: RandomNumberGenerator, _attempt: int) -> void:
	# Kept as a compatibility shim for older scene/debug callers.
	if is_instance_valid(_tilt_platform):
		_tilt_platform.rotation.x = 0.96

func _is_valid_physical_landing() -> bool:
	if not is_instance_valid(_tray_collision):
		return false
	var station := _tilt_platform.get_parent() as Node3D
	for die in _dice:
		if not die.get_colliding_bodies().has(_tray_collision):
			return false
		var station_position := station.to_local(die.global_position)
		if absf(station_position.x) > 0.78 or station_position.z < -0.62 or station_position.z > 0.62:
			return false
		if station_position.y < 0.12 or station_position.y > 0.72:
			return false
		var best_dot := -INF
		for local_normal in [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
			var world_normal: Vector3 = die.global_basis * local_normal
			best_dot = maxf(best_dot, world_normal.normalized().dot(Vector3.UP))
		if best_dot < 0.92:
			return false
	return true

func get_dice_top_colors() -> Array[int]:
	var results: Array[int] = []
	const LOCAL_NORMALS: Array[Vector3] = [
		Vector3.UP, Vector3.DOWN, Vector3.BACK,
		Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT
	]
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

## Apply the host's final physical positions and color orientations without returning
## dice to a staging point. This is used only to synchronize remote visual copies.
func apply_authoritative_dice_result(results: Array[int], transforms: Array[Transform3D]) -> void:
	if not Rules.is_valid_dice(results) or transforms.size() != _dice.size():
		return
	# The host's transforms are relative to this tilted platform. Finish the
	# local hinge animation before applying them so the parent cannot move later.
	if is_instance_valid(_tilt_tween) and _tilt_tween.is_running():
		_tilt_tween.kill()
	if is_instance_valid(_tilt_platform):
		_tilt_platform.rotation.x = 0.96
	for index in range(_dice.size()):
		var die := _dice[index]
		die.freeze = true
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		# The host transform includes the tilted parent platform basis. Do not
		# overwrite its rotation with a parent-local face-up shortcut.
		die.transform = transforms[index]
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.1

## Keep the landed dice in place. Only the next roll reloads the hinged panel.
func preserve_dice_result() -> void:
	if is_instance_valid(_tilt_tween) and _tilt_tween.is_running():
		_tilt_tween.kill()
	if is_instance_valid(_tilt_platform):
		_tilt_platform.rotation.x = 0.96
	for die in _dice:
		if not is_instance_valid(die):
			continue
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.freeze = true
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.1

## Reset only when a round is cancelled before a physical result exists.
func cancel_dice_animation(final_dice: Array[int] = []) -> void:
	if Rules.is_valid_dice(final_dice):
		preserve_dice_result()
		return
	if is_instance_valid(_tilt_tween) and _tilt_tween.is_running():
		_tilt_tween.kill()
	if is_instance_valid(_tilt_platform):
		_tilt_platform.rotation.x = 0.0
	for index in range(_dice.size()):
		var die := _dice[index]
		if not is_instance_valid(die):
			continue
		die.freeze = true
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = Vector3((float(index) - 1.0) * 0.34, 0.20, 0.30 + float(index) * 0.22)
		die.rotation = Vector3.ZERO
		die.scale = Vector3.ONE
		die.sleeping = true
	if is_instance_valid(_roll_light):
		_roll_light.light_energy = 1.1

func clear_round_result() -> void:
	for color_index in range(color_zones.size()):
		_kill_color_tween(color_index)
		var tile := color_zones[color_index].get_parent() as Node3D
		var inlay := tile.get_node_or_null("ColorInlay") as MeshInstance3D
		if is_instance_valid(inlay):
			var material := inlay.material_override as StandardMaterial3D
			if is_instance_valid(material):
				material.emission_energy_multiplier = 0.45
		var old_badge := tile.get_node_or_null("ResultBadge")
		if is_instance_valid(old_badge):
			tile.remove_child(old_badge)
			old_badge.queue_free()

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
		var tile := color_zones[color_index].get_parent() as Node3D
		var badge := Node3D.new()
		badge.name = "ResultBadge"
		badge.position = Vector3(0.20, 0.16, -0.20)
		tile.add_child(badge)
		var badge_material := _mat(Color("#f8d56b"), 0.2, 0.25, Color("#ffd65a"), 1.6)
		_box(badge, "BadgePlate", Vector3(0.22, 0.035, 0.16), Vector3.ZERO, badge_material)
		_text(badge, "MatchCount", "x%d" % int(counts[color_index]), Vector3(-0.07, 0.025, 0.045), 0.0015, Color("#241b0a"))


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
	tween.finished.connect(_on_color_tween_finished.bind(color_index), CONNECT_ONE_SHOT)

func _mat(color: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s" % [color.to_html(), str(metallic), str(roughness), str(energy)]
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

func _cylinder(parent: Node3D, node_name: String, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _collision(parent: StaticBody3D, size: Vector3, position: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = position
	parent.add_child(collision)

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

func _format_money(amount: int) -> String:
	var digits := str(maxi(amount, 0))
	var formatted := ""
	for index in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			formatted += ","
		formatted += digits.substr(index, 1)
	return formatted
