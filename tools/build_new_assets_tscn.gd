extends SceneTree

# Converts the 3 newly generated GLBs into stylized Okami .tscn scenes:
#   1. assets/raw_glb/buildings/bldg_jp_siege_workshop.glb -> assets/scenes/buildings/bldg_jp_siege_workshop.tscn
#   2. assets/raw_glb/units/unit_ram_bomb_cart.glb          -> assets/scenes/units/unit_ram_bomb_cart.tscn
#   3. assets/raw_glb/heroes/unit_hero_yukihime.glb        -> assets/scenes/heroes/unit_hero_yukihime.tscn

var _comic_shader: Shader
var _outline_shader: Shader
var _frost_blade_shader: Shader
var _outline_mat: ShaderMaterial
var _team_alpha_tex: ImageTexture


func _init() -> void:
	_comic_shader = load("res://shaders/okami_comic_master.gdshader") as Shader
	_outline_shader = load("res://shaders/hero_hull_outline.gdshader") as Shader
	_frost_blade_shader = load("res://shaders/yukihime_frost_blade.gdshader") as Shader

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = _outline_shader
	_outline_mat.set_shader_parameter("highlight_mode", 0)
	_outline_mat.set_shader_parameter("outline_scale", 1.08)

	var timg := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	timg.fill(Color(1.0, 1.0, 1.0, 0.0))
	_team_alpha_tex = ImageTexture.create_from_image(timg)

	var jobs := [
		{
			"glb": "res://assets/raw_glb/buildings/bldg_jp_siege_workshop.glb",
			"out": "res://assets/scenes/buildings/bldg_jp_siege_workshop.tscn",
			"root_name": "bldg_jp_siege_workshop",
			"is_building": true,
			"col_r": 3.4,
			"col_h": 4.2,
		},
		{
			"glb": "res://assets/raw_glb/units/unit_ram_bomb_cart.glb",
			"out": "res://assets/scenes/units/unit_ram_bomb_cart.tscn",
			"root_name": "unit_ram_bomb_cart",
			"is_building": false,
			"col_r": 0.72,
			"col_h": 1.65,
		},
		{
			"glb": "res://assets/raw_glb/heroes/unit_hero_yukihime.glb",
			"out": "res://assets/scenes/heroes/unit_hero_yukihime.tscn",
			"root_name": "unit_hero_yukihime",
			"is_building": false,
			"col_r": 0.56,
			"col_h": 2.05,
		},
	]

	for j in jobs:
		if not _convert_one(j):
			quit(2)
			return

	quit(0)


func _convert_one(j: Dictionary) -> bool:
	var glb_path: String = str(j["glb"])
	var out_path: String = str(j["out"])
	var root_name: String = str(j["root_name"])
	var glb_scene := load(glb_path) as PackedScene
	if glb_scene == null:
		printerr("[BuildNewAssets] FAILED to load ", glb_path)
		return false

	var inst := glb_scene.instantiate() as Node3D
	if inst == null:
		printerr("[BuildNewAssets] FAILED to instantiate ", glb_path)
		return false
	inst.name = root_name

	var upgraded := 0
	var queue: Array[Node] = [inst]
	while not queue.is_empty():
		var cur := queue.pop_back() as Node
		for c in cur.get_children():
			queue.append(c)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var lname := mi.name.to_lower()
			if mi.mesh == null:
				continue
			for sidx in range(mi.mesh.get_surface_count()):
				var old_mat := mi.get_active_material(sidx)
				var old_name := old_mat.resource_name.to_lower() if old_mat != null else ""

				if lname == "yukihime_frost_ribbon" and _frost_blade_shader != null:
					var fmat := ShaderMaterial.new()
					fmat.shader = _frost_blade_shader
					mi.mesh.surface_set_material(sidx, fmat)
					upgraded += 1
					continue

				var is_team_mat := ("teamcloth" in old_name) or ("banners" in lname) or ("teamcloth" in lname)
				if old_mat is ShaderMaterial:
					var existing := (old_mat as ShaderMaterial).duplicate() as ShaderMaterial
					existing.resource_name = old_mat.resource_name
					if is_team_mat:
						existing.set_shader_parameter("use_player_color", true)
						existing.set_shader_parameter("tex_albedo", _team_alpha_tex)
						existing.set_shader_parameter("u_player_color", Color(0.16, 0.36, 0.74, 1.0))
						existing.set_shader_parameter("albedo_tint", Color(1.0, 1.0, 1.0, 1.0))
						existing.set_shader_parameter("roughness_default", 0.78)
					elif "yukihime" in out_path or "ram_bomb_cart" in out_path:
						existing.set_shader_parameter("use_player_color", false)
					if existing.next_pass == null and _outline_mat != null:
						existing.next_pass = _outline_mat
					mi.mesh.surface_set_material(sidx, existing)
					upgraded += 1
				elif _comic_shader != null and _outline_shader != null:
					var cm := ShaderMaterial.new()
					cm.shader = _comic_shader
					cm.next_pass = _outline_mat
					if old_mat != null:
						cm.resource_name = old_mat.resource_name
					if is_team_mat:
						cm.set_shader_parameter("use_player_color", true)
						cm.set_shader_parameter("tex_albedo", _team_alpha_tex)
						cm.set_shader_parameter("u_player_color", Color(0.16, 0.36, 0.74, 1.0))
						cm.set_shader_parameter("albedo_tint", Color(1.0, 1.0, 1.0, 1.0))
						cm.set_shader_parameter("roughness_default", 0.78)
					elif old_mat is BaseMaterial3D:
						cm.set_shader_parameter("use_player_color", false)
						var bm := old_mat as BaseMaterial3D
						if bm.albedo_texture != null:
							cm.set_shader_parameter("tex_albedo", bm.albedo_texture)
						cm.set_shader_parameter("albedo_tint", bm.albedo_color)
						cm.set_shader_parameter("roughness_default", bm.roughness)
						cm.set_shader_parameter("metallic_default", bm.metallic)
						if bm.emission_enabled:
							cm.set_shader_parameter("emission_tint", bm.emission)
							cm.set_shader_parameter("emission_strength", maxf(0.8, bm.emission_energy_multiplier))
						else:
							cm.set_shader_parameter("emission_strength", 0.0)
					else:
						cm.set_shader_parameter("albedo_tint", Color(0.24, 0.22, 0.20, 1.0))
					var is_face := ("headskin" in old_name) or ("skin" in old_name) or ("face" in old_name) or ("yukihime_head" in lname)
					var is_mask := ("mask" in old_name) or ("yukihime_mask" in lname)
					var is_clean := is_face or is_mask
					cm.set_shader_parameter("hatch_strength", 0.0 if is_clean else 0.20)
					cm.set_shader_parameter("halftone_strength", 0.0 if is_clean else 0.10)
					cm.set_shader_parameter("cavity_ink_strength", 0.14 if is_mask else (0.06 if is_face else 0.42))
					cm.set_shader_parameter("ink_width", 0.003 if is_mask else (0.002 if is_face else 0.012))
					if is_face and not is_mask:
						cm.set_shader_parameter("roughness_default", 0.74)
					mi.mesh.surface_set_material(sidx, cm)
					upgraded += 1

	if inst.find_child("PickCollider", true, false) == null:
		var pick := StaticBody3D.new()
		pick.name = "PickCollider"
		var shape_n := CollisionShape3D.new()
		shape_n.name = "Shape"
		if bool(j["is_building"]):
			var box := BoxShape3D.new()
			var r := float(j["col_r"]) * 1.8
			var h := float(j["col_h"])
			box.size = Vector3(r, h, r)
			shape_n.shape = box
			shape_n.position = Vector3(0.0, h * 0.5, 0.0)
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = float(j["col_r"])
			cap.height = float(j["col_h"])
			shape_n.shape = cap
			shape_n.position = Vector3(0.0, cap.height * 0.5, 0.0)
		pick.add_child(shape_n)
		inst.add_child(pick)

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
		printerr("[BuildNewAssets] FAILED to pack ", out_path, ": ", perr)
		return false
	var serr := ResourceSaver.save(packed, out_path)
	if serr != OK:
		printerr("[BuildNewAssets] FAILED to save ", out_path, ": ", serr)
		return false
	print("[BuildNewAssets] Saved -> ", out_path, " (upgraded ", upgraded, " surfaces)")
	return true
