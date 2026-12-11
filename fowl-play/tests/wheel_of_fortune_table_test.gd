## Scene smoke test for the freestanding Wheel of Fortune attraction and shared controls.
extends SceneTree

const WheelScene = preload("res://casino/tables/wheel_of_fortune/wheel_of_fortune_table.tscn")
const Rules = preload("res://casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var table := WheelScene.instantiate() as WheelOfFortuneTable
	_check(is_instance_valid(table), "Wheel of Fortune scene instantiates with its table controller")
	if not is_instance_valid(table):
		quit(1)
		return
	root.add_child(table)
	await process_frame

	var assembly := table.get_node_or_null("Visuals/WheelAssembly") as Node3D
	var rotor := table.get_node_or_null("Visuals/WheelAssembly/WheelRotor") as Node3D
	var labels := table.get_node_or_null("Visuals/WheelAssembly/WheelRotor/WheelLabels") as Node3D
	_check(is_instance_valid(assembly), "freestanding wheel assembly exists")
	_check(not is_instance_valid(assembly.get_node_or_null("TableBody")), "old gambling table body has been removed")
	_check(is_instance_valid(assembly.get_node_or_null("PedestalBase")) and is_instance_valid(assembly.get_node_or_null("PedestalCollision/BaseCollisionShape")), "wheel stands on a grounded, collidable pedestal")
	_check(rotor.scale.x >= 1.25 and rotor.scale.y >= 1.25, "wheel diameter is enlarged beyond the original design")
	_check(is_instance_valid(assembly.get_node_or_null("FramePost_Left")) and is_instance_valid(assembly.get_node_or_null("FramePost_Right")), "wheel is carried by a pair of freestanding structural supports")
	_check(is_instance_valid(rotor), "physical wheel has a dedicated rotating pivot")
	_check(is_instance_valid(rotor.get_node_or_null("WheelDisk")), "wheel has a real disk mesh")
	_check(is_instance_valid(rotor.get_node_or_null("WheelRim")), "wheel has a brass outer rim")
	_check(is_instance_valid(rotor.get_node_or_null("WheelInnerTrack")) and is_instance_valid(rotor.get_node_or_null("WheelOuterTrack")), "wheel face has layered concentric brass detailing")
	_check(is_instance_valid(rotor.get_node_or_null("WheelHub")), "wheel has a central brass hub")
	_check(is_instance_valid(table.get_node_or_null("Visuals/WheelAssembly/PointerPivot/PointerArrow")), "fixed pointer is physically authored above the wheel")
	_check(is_instance_valid(table.get_node_or_null("Visuals/WheelAssembly/WheelGlow")), "wheel has a dedicated result light")
	_check(is_instance_valid(table.get_node_or_null("Visuals/WheelAssembly/ResultPlaque/ResultText")), "fixed result plaque is present")
	_check(is_instance_valid(table.get_node_or_null("Visuals/WheelAssembly/ResultPlaque/PlaqueBacking")), "result plaque is integrated into the lower wheel frame")
	_check(is_instance_valid(table.get_node_or_null("Visuals/WheelAssembly/SpinControl/TerminalButton")), "SPIN reuses the shared TerminalButton scene")
	_check(is_instance_valid(labels) and labels.get_child_count() == 32, "all thirty-two multiplier labels are authored in the wheel scene")
	if is_instance_valid(labels):
		for index: int in range(Rules.SEGMENT_COUNT):
			var label: MeshInstance3D = labels.get_node_or_null("Label_%02d" % index) as MeshInstance3D
			var label_mesh: TextMesh = null
			if is_instance_valid(label):
				label_mesh = label.mesh as TextMesh
			_check(is_instance_valid(label_mesh) and label_mesh.text == Rules.format_multiplier(Rules.get_multiplier(index)), "visible label %d matches its authoritative payout" % index)

	var segment_count := 0
	for child: Node in rotor.get_children():
		if str(child.name).begins_with("Segment_") and child is CSGPolygon3D:
			segment_count += 1
	_check(segment_count == 32, "all thirty-two colored wedge segments are authored in the scene")

	_check(is_instance_valid(table.proximity_area) and table.proximity_area.collision_mask == 16, "proximity sensor detects healthy player bodies")
	_check(is_instance_valid(table.spin_interactable), "SPIN control has a bound Interactable")
	_check(table.visuals.has_method("finish_spin_immediately") and table.visuals.has_method("wait_for_spin"), "spin animation supports synchronized day-end resolution")
	_check(is_instance_valid(table.terminal_display) and table.terminal_display.has_method("show_game_result"), "table uses the shared result terminal API")
	var keypad_controller := table.get_node_or_null("BettingKeypad/BettingKeypadController")
	_check(is_instance_valid(keypad_controller), "shared betting keypad controller is attached")
	if is_instance_valid(keypad_controller):
		_check(bool(keypad_controller.get("selection_only")), "keypad confirmation selects a wager without reserving funds")
		_check(bool(keypad_controller.get("one_wager_per_player")), "each player has one confirmed wager per spin")
	_check(table.has_method("set_selected_wager") and table.has_method("start_spin"), "table exposes wager selection and spin actions")
	_check(table.has_method("_rpc_begin_spin") and table.has_method("_rpc_show_spin_result"), "wheel start and result presentation have authority RPC paths")
	table.set("_selected_wagers", {1: 250, 2: 500})
	var selected_rows: Array[Dictionary] = table.get_round_wagers()
	_check(selected_rows.size() == 2 and int(selected_rows[0].get("stake", 0)) > 0, "confirmed wagers are visible on the terminal before funds are reserved")
	table.set("_selected_wagers", {})
	table.visuals.show_result(30)
	var result_text := table.get_node("Visuals/WheelAssembly/ResultPlaque/ResultText") as MeshInstance3D
	_check((result_text.mesh as TextMesh).text == "JACKPOT  /  20X", "the single 20x multiplier receives a distinct jackpot reveal")
	table.visuals.clear_result()
	_check((result_text.mesh as TextMesh).text == "READY TO SPIN", "wheel returns to its ready presentation for the next round")
	_check(table.get_wager_limits().get("minimum", 0) >= 0, "table exposes the shared live wager limits")

	table.queue_free()
	await process_frame
	if _failed:
		push_error("WHEEL OF FORTUNE TABLE SCENE FAIL")
		quit(1)
		return
	print("WHEEL OF FORTUNE TABLE SCENE PASS")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Wheel of Fortune table scene check failed: %s" % description)
