## Deterministic smoke test for the actual Perya rigidbody roll and tray settlement.
extends SceneTree

const PeryaScene: PackedScene = preload("res://casino/tables/perya/perya_table.tscn")
var _failed: bool = false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var table := PeryaScene.instantiate() as Node3D
	_check(is_instance_valid(table), "Perya table scene instantiates for physics")
	if not is_instance_valid(table):
		quit(1)
		return
	root.add_child(table)
	await process_frame
	await physics_frame

	var visuals: Node = table.get_node_or_null("Visuals")
	_check(is_instance_valid(visuals), "Perya visual controller is present")
	if not is_instance_valid(visuals):
		table.queue_free()
		quit(1)
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 739184
	var dice: Array = await visuals.call("roll_dice_with_physics", rng)
	if dice.size() != 3:
		var dice_nodes: Array = visuals.get("_dice")
		if not dice_nodes.is_empty():
			var station: Node3D = dice_nodes[0].get_parent() as Node3D
			for die_index in range(dice_nodes.size()):
				var die: RigidBody3D = dice_nodes[die_index] as RigidBody3D
				var contacts: PackedStringArray = []
				for body: Node3D in die.get_colliding_bodies():
					contacts.append(str(body.name))
				print("PERYA PHYSICS DIAGNOSTIC die=%d local=%s contacts=%s top=%s" % [die_index, str(station.to_local(die.global_position)), ",".join(contacts), str(visuals.call("get_dice_top_colors"))])
	_check(dice.size() == 3, "three physical dice settle successfully inside the landing tray")
	if dice.size() == 3:
		var valid_colors := true
		for color_index_value: Variant in dice:
			var color_index := int(color_index_value)
			if color_index < 0 or color_index >= 6:
				valid_colors = false
		_check(valid_colors, "each settled die resolves to one of the six physical face colors")
		_check(bool(visuals.call("_is_valid_physical_landing")), "settled dice are inside the tray, upright, and in physical contact")
		_check(visuals.call("get_dice_top_colors") == dice, "reported colors match the upward-facing physical die faces")
		var before: Array = visuals.call("get_dice_transforms")
		visuals.call("preserve_dice_result")
		await physics_frame
		var after: Array = visuals.call("get_dice_transforms")
		_check(before.size() == after.size(), "all three landed transforms remain available after preservation")
		for index in range(mini(before.size(), after.size())):
			var first_transform: Transform3D = before[index]
			var final_transform: Transform3D = after[index]
			_check(first_transform.origin.distance_to(final_transform.origin) < 0.001, "preserving a result does not teleport a landed die")

	table.queue_free()
	await process_frame
	if _failed:
		push_error("PERYA PHYSICS FAIL")
		quit(1)
		return
	print("PERYA PHYSICS PASS")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Perya physics check failed: %s" % description)
