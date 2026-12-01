## Static geometry checks for the editor-generated casino capsule vault.
extends SceneTree

const BuilderScript = preload("res://world/casino/casino_ceiling_builder.gd")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var builder: CasinoCeilingBuilder = BuilderScript.new() as CasinoCeilingBuilder
	root.add_child(builder)
	var profile: PackedVector2Array = builder._make_vault_profile(builder.ceiling_thickness, 0.0)
	_check(profile.size() == (builder.vault_profile_segments + 1) * 2, "vault shell profile contains matching outer and inner arch curves")
	if profile.size() > builder.vault_profile_segments:
		var crown: Vector2 = profile[int(builder.vault_profile_segments / 2)]
		_check(is_equal_approx(crown.x, 0.0), "vault crown is centered over the gaming floor")
		_check(is_equal_approx(crown.y - builder.ceiling_thickness, builder.ceiling_height), "vault crown reaches the configured ceiling height")
		_check(profile[0].y > builder.vault_spring_height, "vault shell has a raised spring edge with material thickness")

	var generated: Node3D = Node3D.new()
	root.add_child(generated)
	builder._build_vault_shell(generated, StandardMaterial3D.new(), root)
	builder._build_vault_ribs(generated, StandardMaterial3D.new(), root)
	var vault: CSGPolygon3D = generated.get_node_or_null("Ceiling_MuseumCapsuleVault") as CSGPolygon3D
	_check(is_instance_valid(vault), "continuous museum-style vault shell is generated")
	if is_instance_valid(vault):
		_check(is_equal_approx(vault.depth, builder.vault_length), "vault spans the configured casino length")
		_check(not vault.use_collision, "large decorative vault shell does not add unnecessary collision")
	var rib_count: int = 0
	for child: Node in generated.get_children():
		if str(child.name).begins_with("Vault_Bronze_Rib_") and child is CSGPolygon3D:
			rib_count += 1
	_check(rib_count == builder.vault_rib_count, "bronze vault ribs match the configured count")

	builder._build_perimeter_closure(generated, root)
	var closure_count: int = 0
	for child: Node in generated.get_children():
		if str(child.name).begins_with("Vault_Perimeter_Closure_") and child is MeshInstance3D:
			var closure_mesh: Mesh = (child as MeshInstance3D).mesh
			_check(closure_mesh != null and closure_mesh.get_surface_count() == 1, "each perimeter return has a closed visual surface")
			closure_count += 1
	_check(closure_count == 5, "vault has continuous closure panels across three solid walls and both panoramic facade edges")
	_check(is_equal_approx(builder.solid_wall_top, 4.2), "solid wall closure begins at the authored perimeter wall height")
	_check(is_equal_approx(builder.facade_header_top, 4.02), "facade closure meets the existing charcoal window header")
	_check(builder.vault_spring_height > 4.76, "vault spring line clears the wheel's authored frame height")

	builder.queue_free()
	generated.queue_free()
	await process_frame
	if _failed:
		push_error("CASINO CEILING BUILDER FAIL")
		quit(1)
		return
	print("CASINO CEILING BUILDER PASS: raised vault profile, shell, ribs, and clearance")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Casino ceiling builder check failed: %s" % description)
