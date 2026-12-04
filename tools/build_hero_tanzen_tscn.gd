extends SceneTree

func _init() -> void:
	var glb_scene := load("res://assets/raw_glb/heroes/unit_hero_tanzen.glb") as PackedScene
	if glb_scene == null:
		printerr("[BuildTanzen] FAILED to load unit_hero_tanzen.glb")
		quit(2)
		return

	var inst := glb_scene.instantiate() as Node3D
	if inst == null:
		printerr("[BuildTanzen] FAILED to instantiate GLB")
		quit(3)
		return

	inst.name = "unit_hero_tanzen"

	var comic_shader := load("res://shaders/okami_comic_master.gdshader") as Shader
	var outline_shader := load("res://shaders/hero_hull_outline.gdshader") as Shader
	var water_blade_shader := load("res://shaders/tanzen_water_blade.gdshader") as Shader

	var outline_mat := ShaderMaterial.new()
	outline_mat.shader = outline_shader
	outline_mat.set_shader_parameter("highlight_mode", 0)
	outline_mat.set_shader_parameter("outline_scale", 1.12)

	var upgraded_count := 0
	var queue: Array[Node] = [inst]
	while not queue.is_empty():
		var cur := queue.pop_back() as Node
		for c in cur.get_children():
			queue.append(c)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var lname := mi.name.to_lower()
			if "tanzen_demon_growths" in lname or "tanzen_face_markings" in lname:
				mi.visible = false
			if mi.mesh == null:
				continue
			for sidx in range(mi.mesh.get_surface_count()):
				var old_mat := mi.get_active_material(sidx)
				if "tanzen_water_ribbon" in lname and water_blade_shader != null:
					var wmat := ShaderMaterial.new()
					wmat.shader = water_blade_shader
					wmat.set_shader_parameter("blood_mode", 0.0)
					if old_mat != null:
						wmat.resource_name = old_mat.resource_name
					mi.mesh.surface_set_material(sidx, wmat)
					upgraded_count += 1
					continue
				if old_mat is ShaderMaterial:
					var existing := (old_mat as ShaderMaterial).duplicate() as ShaderMaterial
					existing.resource_name = old_mat.resource_name
					existing.set_shader_parameter("use_player_color", false)
					if existing.next_pass == null:
						existing.next_pass = outline_mat
					mi.mesh.surface_set_material(sidx, existing)
					upgraded_count += 1
				elif comic_shader != null and outline_shader != null:
					var cm := ShaderMaterial.new()
					cm.shader = comic_shader
					cm.next_pass = outline_mat
					if old_mat != null:
						cm.resource_name = old_mat.resource_name
					cm.set_shader_parameter("use_player_color", false)
					if old_mat is BaseMaterial3D:
						var bm := old_mat as BaseMaterial3D
						if bm.albedo_texture != null:
							cm.set_shader_parameter("tex_albedo", bm.albedo_texture)
						cm.set_shader_parameter("albedo_tint", bm.albedo_color)
						cm.set_shader_parameter("roughness_default", bm.roughness)
						cm.set_shader_parameter("metallic_default", bm.metallic)
						if bm.emission_enabled:
							cm.set_shader_parameter("emission_tint", bm.emission)
							cm.set_shader_parameter("emission_strength", maxf(1.0, bm.emission_energy_multiplier))
						else:
							cm.set_shader_parameter("emission_strength", 0.0)
					else:
						cm.set_shader_parameter("albedo_tint", Color(0.14, 0.28, 0.34, 1.0))
					var mname := old_mat.resource_name.to_lower() if old_mat != null else ""
					var is_face := ("headskin" in mname) or ("skin" in mname) or ("face" in mname) or ("tanzen_head" in lname)
					var is_mask := ("mask" in mname) or ("tanzen_mask" in lname)
					var is_clean := is_face or is_mask
					cm.set_shader_parameter("hatch_strength", 0.0 if is_clean else 0.20)
					cm.set_shader_parameter("halftone_strength", 0.0 if is_clean else 0.10)
					cm.set_shader_parameter("cavity_ink_strength", 0.14 if is_mask else (0.06 if is_face else 0.42))
					cm.set_shader_parameter("ink_width", 0.003 if is_mask else (0.002 if is_face else 0.012))
					if is_face and not is_mask:
						cm.set_shader_parameter("roughness_default", 0.74)
					mi.mesh.surface_set_material(sidx, cm)
					upgraded_count += 1

	# Add PickCollider for crisp RTS unit picking
	if inst.find_child("PickCollider", true, false) == null:
		var pick := StaticBody3D.new()
		pick.name = "PickCollider"
		var shape_n := CollisionShape3D.new()
		shape_n.name = "Shape"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.56
		cap.height = 2.05
		shape_n.shape = cap
		shape_n.position = Vector3(0.0, 1.0, 0.0)
		pick.add_child(shape_n)
		inst.add_child(pick)

	# Recursively assign owner so PackedScene serializes every node cleanly
	var own_q: Array[Node] = []
	for c in inst.get_children():
		own_q.append(c)
	while not own_q.is_empty():
		var n := own_q.pop_back() as Node
		n.owner = inst
		for c in n.get_children():
			own_q.append(c)

	var packed := PackedScene.new()
	var perr := packed.pack(inst)
	if perr != OK:
		printerr("[BuildTanzen] FAILED to pack scene: ", perr)
		quit(4)
		return

	var out_path := "res://assets/scenes/heroes/unit_hero_tanzen.tscn"
	var serr := ResourceSaver.save(packed, out_path)
	if serr != OK:
		printerr("[BuildTanzen] FAILED to save scene: ", serr)
		quit(5)
		return

	print("[BuildTanzen] Saved %s (upgraded %d surfaces)" % [out_path, upgraded_count])
	quit(0)
