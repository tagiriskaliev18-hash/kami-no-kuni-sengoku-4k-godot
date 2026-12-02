@tool
extends EditorScenePostImport

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — AAA Comic EditorScenePostImport Pipeline
# Automatically transforms Blender 5.3 GLB exports (LOD0..LOD3) into production
# Godot 4.7.2 Forward+ .tscn prefabs with:
#   - okami_comic_master.gdshader preserving embedded PBR textures & smooth normals
#   - Universal hero_hull_outline.gdshader next_pass on ALL opaque 3D models (skipping foliage canopies & glow/FX)
#   - Optional LOD0..LOD3 visibility_range only on explicit *_LOD0..3 meshes
#   - AnimationTree (AnimationNodeStateMachine, inactive so AnimationPlayer drives)
#   - SpringBoneSimulator3D secondary cloth/banner/hair/whisker/tail physics
#   - PickCollider (RTS layer 2) & BoxOccluder3D on monumental buildings
#   - Strict preservation of gameplay node/mesh/bone names
# =============================================================================

const MASTER_SHADER_PATH := "res://shaders/okami_comic_master.gdshader"
const HULL_OUTLINE_SHADER_PATH := "res://shaders/hero_hull_outline.gdshader"
const SPIRIT_FIRE_SHADER_PATH := "res://shaders/spirit_fire.gdshader"

const LOOPING_ANIM_CLIPS := [
	"Idle", "Walk", "Run", "Fly", "Attack", "Attack2",
	"Chop", "Mine", "Farm", "Forage", "Butcher", "Build", "Carry",
	"Eat", "DanceSpin", "Leap"
]

# Legacy procedural textures_4k/ override is disabled for all clean restored GLBs
# so every asset preserves its exact embedded albedo/normal/roughness/metallic/emission
# maps and smooth surface shading.
const ENABLE_LEGACY_4K_TEXTURE_OVERRIDE := false

const OCCLUDER_BUILDING_KEYWORDS := [
	"castle", "wall", "gate", "tc", "dojo", "shrine", "tower",
	"demon_barracks", "stable", "archery"
]

const CANOPY_KEYWORDS := [
	"leaf", "leaves", "foliage", "canopy", "frond", "bush",
	"blossom", "petal", "crown", "needle", "bamboo_leaf"
]

const TRANSLUCENT_FX_KEYWORDS := [
	"shide", "flame", "glow", "aura", "portal", "beam", "spark", "smoke", "chochin_glow", "orb"
]


func _post_import(scene: Node) -> Object:
	return process_imported_scene(scene, get_source_file())


static func process_imported_scene(scene: Node, source_path: String) -> Node:
	var file_name := source_path.get_file().get_basename()
	var master_shader := load(MASTER_SHADER_PATH) as Shader
	var hull_shader := load(HULL_OUTLINE_SHADER_PATH) as Shader

	var is_unit := file_name.begins_with("unit_")
	var is_hero := file_name.begins_with("unit_hero_")
	var is_demon := file_name.begins_with("demon_")
	var is_yokai := file_name.begins_with("yokai_")
	var is_animal := file_name.begins_with("animal_")
	var is_building := file_name.begins_with("bldg_") or file_name.begins_with("era")
	var is_prop := file_name.begins_with("prop_")
	var is_foliage := file_name.begins_with("tree_") or file_name == "res_berry_bush"

	# Matching WorldRenderer.ts: Heroes, Demons, Terracotta, Yokai, Animals keep bespoke palettes
	var allow_player_color := (is_unit or is_building) \
		and not is_hero \
		and not is_demon \
		and not is_yokai \
		and not is_animal \
		and file_name != "unit_terracotta_warrior" \
		and not is_foliage

	# Signature Okami inverted-hull calligraphic Sumi-e ink outline on ALL opaque 3D models
	var attach_hull_outline := true
	var hull_outline_scale := 0.88
	if is_hero or is_demon or is_yokai or file_name == "animal_amaterasu_wolf" or file_name == "unit_daimyo":
		hull_outline_scale = 1.14
	elif is_unit or is_animal:
		hull_outline_scale = 1.04
	elif is_building or is_prop:
		hull_outline_scale = 0.96
	else:
		hull_outline_scale = 0.88

	var bounds := _compute_combined_aabb(scene)

	# 1. Recursively configure meshes, LOD visibility ranges, 4K shaders & outlines
	_process_node(
		scene,
		file_name,
		master_shader,
		hull_shader,
		allow_player_color,
		is_foliage,
		attach_hull_outline,
		hull_outline_scale
	)

	# 2. Auto-build AnimationTree StateMachine preserving all NLA clip names
	var anim_player := _find_first_typed(scene, "AnimationPlayer") as AnimationPlayer
	if anim_player != null:
		_setup_animation_tree(scene, anim_player)

	# 3. Auto-attach SpringBoneSimulator3D for all Spring_* secondary physics chains
	var skeleton := _find_first_typed(scene, "Skeleton3D") as Skeleton3D
	if skeleton != null:
		_setup_spring_bones(scene, skeleton)

	# 4. RTS click / marquee-box selection collider (Collision Layer 2)
	_ensure_pick_collider(scene, is_building, bounds)

	# 5. Occlusion culling volumes on large buildings (castle, wall, gate, tc, dojo, shrine, tower)
	if is_building and _should_add_occluder(file_name):
		_ensure_building_occluder(scene, bounds)

	# 6. Ensure all node owners point to scene root and save clean .tscn prefab
	_assign_owners_recursive(scene, scene)
	_save_prefab_scene(scene, file_name)
	return scene


static func _process_node(
	node: Node,
	asset_name: String,
	master_shader: Shader,
	hull_shader: Shader,
	allow_player_color: bool,
	is_foliage: bool,
	attach_hull_outline: bool,
	hull_outline_scale: float
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mname := mi.name
		_apply_lod_range(mi, mname)

		var is_canopy := is_foliage and _is_canopy_name(mname)
		var is_fx_card := _is_fx_name(mname)
		var mat_count := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()

		for s in range(mat_count):
			var orig_mat := mi.get_active_material(s)
			var orig_name := orig_mat.resource_name.to_lower() if orig_mat != null else ""

			# Living animated spirit-fire shader for Kitsunebi foxfire orbs, solar flames & hero orb flares
			var lower_mname := mname.to_lower()
			var is_solar_flame := lower_mname.contains("solarflame") or orig_name.contains("orbflare")
			if orig_name.contains("kitsunebi") or is_solar_flame:
				var fire_sh := load(SPIRIT_FIRE_SHADER_PATH) as Shader
				if fire_sh != null:
					var fmat := ShaderMaterial.new()
					fmat.shader = fire_sh
					var is_core_part := orig_name.contains("core")
					fmat.set_shader_parameter("is_core", is_core_part)
					if is_solar_flame:
						fmat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.80))
						fmat.set_shader_parameter("mid_color", Color(1.0, 0.68, 0.18))
						fmat.set_shader_parameter("outer_color", Color(0.95, 0.28, 0.08))
						fmat.set_shader_parameter("emission_strength", 3.4)
					else:
						fmat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.84))
						fmat.set_shader_parameter("mid_color", Color(0.30, 0.94, 1.0))
						fmat.set_shader_parameter("outer_color", Color(0.14, 0.54, 0.98))
						fmat.set_shader_parameter("emission_strength", 3.6 if is_core_part else 2.8)
					fmat.set_shader_parameter("flame_speed", 4.8 if not is_core_part else 3.4)
					fmat.set_shader_parameter("wobble_amp", 0.018 if is_core_part else 0.048)
					if mi.mesh != null:
						mi.mesh.surface_set_material(s, fmat)
						mi.set_surface_override_material(s, null)
					else:
						mi.set_surface_override_material(s, fmat)
					continue

			if orig_mat is ShaderMaterial and orig_mat.shader == master_shader:
				if mi.mesh != null:
					mi.mesh.surface_set_material(s, orig_mat)
					mi.set_surface_override_material(s, null)
				continue

			var comic_mat := ShaderMaterial.new()
			comic_mat.shader = master_shader

			var has_alpha_cutout := is_canopy
			var is_translucent_glow := _is_fx_name(orig_name)
			var orig_has_albedo_tex := false
			if orig_mat is BaseMaterial3D:
				var bm := orig_mat as BaseMaterial3D
				comic_mat.set_shader_parameter("albedo_tint", bm.albedo_color)
				comic_mat.set_shader_parameter("roughness_default", clampf(bm.roughness, 0.12, 0.96))
				comic_mat.set_shader_parameter("metallic_default", clampf(bm.metallic, 0.0, 1.0))

				if bm.albedo_texture != null:
					comic_mat.set_shader_parameter("tex_albedo", bm.albedo_texture)
					orig_has_albedo_tex = true
				if bm.normal_texture != null:
					comic_mat.set_shader_parameter("tex_normal", bm.normal_texture)
					comic_mat.set_shader_parameter("normal_scale", bm.normal_scale)
				if bm.emission_enabled:
					comic_mat.set_shader_parameter("emission_tint", bm.emission)
					comic_mat.set_shader_parameter("emission_strength", maxf(bm.emission_energy_multiplier, 1.0))
					if bm.emission_texture != null:
						comic_mat.set_shader_parameter("tex_emission", bm.emission_texture)
					else:
						var white_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
						white_img.fill(Color.WHITE)
						comic_mat.set_shader_parameter("tex_emission", ImageTexture.create_from_image(white_img))
				if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
					has_alpha_cutout = true
					comic_mat.set_shader_parameter("alpha_scissor_threshold", bm.alpha_scissor_threshold)
				if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
					is_translucent_glow = true

			# Preserve embedded PBR textures & smooth normals for ALL clean restored assets
			if ENABLE_LEGACY_4K_TEXTURE_OVERRIDE:
				_bind_4k_textures_if_exist(comic_mat, asset_name)

			# Preserve clean 0 A.D. team-color alpha masking (only if albedo texture is present on unit/building)
			var use_pc := allow_player_color and not is_canopy and not has_alpha_cutout and orig_has_albedo_tex
			comic_mat.set_shader_parameter("use_player_color", use_pc)
			comic_mat.set_shader_parameter("use_alpha_scissor", has_alpha_cutout)
			comic_mat.set_shader_parameter("wind_sway", is_canopy)

			if is_canopy:
				var glow_spec := _get_foliage_glow_spec(asset_name)
				comic_mat.set_shader_parameter("canopy_glow_color", glow_spec["color"])
				comic_mat.set_shader_parameter("canopy_glow_strength", glow_spec["strength"])
				comic_mat.set_shader_parameter("sss_color", glow_spec["color"])
				comic_mat.set_shader_parameter("sss_strength", 0.55)
				comic_mat.set_shader_parameter("cavity_ink_strength", 0.20)
				comic_mat.set_shader_parameter("hatch_strength", 0.10)
				comic_mat.set_shader_parameter("halftone_strength", 0.0)
			else:
				var is_wing := lower_mname.contains("wing") or lower_mname.contains("hagoromo") or lower_mname.contains("lantern") or lower_mname.contains("chochin")
				comic_mat.set_shader_parameter("sss_strength", 0.42 if is_wing else 0.0)
				comic_mat.set_shader_parameter("cavity_ink_strength", 0.42)
				comic_mat.set_shader_parameter("hatch_strength", 0.22)
				comic_mat.set_shader_parameter("halftone_strength", 0.12)

			# Calligraphic Inverted-Hull next_pass on ALL opaque 3D models (skipping canopies, FX cards & translucent/glow surfaces)
			if attach_hull_outline and not has_alpha_cutout and not is_fx_card and not is_translucent_glow and hull_shader != null:
				var hull_mat := ShaderMaterial.new()
				hull_mat.shader = hull_shader
				hull_mat.set_shader_parameter("highlight_mode", 0)
				hull_mat.set_shader_parameter("outline_scale", hull_outline_scale)
				comic_mat.next_pass = hull_mat

			# Replace mesh surface material directly so GLB embedded BaseMaterial3D &
			# 512px WEBP textures are completely dropped from .tscn and never uploaded to VRAM.
			if mi.mesh != null:
				mi.mesh.surface_set_material(s, comic_mat)
				mi.set_surface_override_material(s, null)
			else:
				mi.set_surface_override_material(s, comic_mat)

	for child in node.get_children():
		_process_node(
			child,
			asset_name,
			master_shader,
			hull_shader,
			allow_player_color,
			is_foliage,
			attach_hull_outline,
			hull_outline_scale
		)


static func _apply_lod_range(mi: MeshInstance3D, mname: String) -> void:
	if mname.ends_with("_LOD0"):
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 45.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mname.ends_with("_LOD1"):
		mi.visibility_range_begin = 45.0
		mi.visibility_range_end = 110.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mname.ends_with("_LOD2"):
		mi.visibility_range_begin = 110.0
		mi.visibility_range_end = 210.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mname.ends_with("_LOD3"):
		mi.visibility_range_begin = 210.0
		mi.visibility_range_end = 420.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func _bind_4k_textures_if_exist(mat: ShaderMaterial, asset_name: String) -> void:
	var dir_path := "res://assets/textures_4k/%s/" % asset_name
	var map_defs := {
		"tex_albedo": "albedo",
		"tex_normal": "normal",
		"tex_orm": "orm",
		"tex_comic_mask": "comic_mask",
		"tex_emission": "emission",
	}
	for param: String in map_defs.keys():
		var stem: String = map_defs[param]
		for ext: String in [".png", ".webp"]:
			var full_path: String = dir_path + stem + ext
			if ResourceLoader.exists(full_path):
				var tex := load(full_path)
				if tex != null:
					mat.set_shader_parameter(param, tex)
					if param == "tex_albedo":
						mat.set_shader_parameter("albedo_tint", Color(1.0, 1.0, 1.0, 1.0))
					elif param == "tex_normal":
						mat.set_shader_parameter("normal_scale", 1.0)
					elif param == "tex_orm":
						mat.set_shader_parameter("has_orm_map", true)
					elif param == "tex_emission":
						mat.set_shader_parameter("emission_tint", Color(1.0, 1.0, 1.0))
						var cur_em: Variant = mat.get_shader_parameter("emission_strength")
						var cur_strength: float = float(cur_em) if cur_em != null else 0.0
						mat.set_shader_parameter("emission_strength", maxf(cur_strength, 1.8))
				break


static func _setup_animation_tree(root: Node, anim_player: AnimationPlayer) -> void:
	var existing := root.get_node_or_null("AnimationTree")
	if existing != null:
		existing.queue_free()

	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	root.add_child(tree)
	tree.owner = root
	tree.anim_player = tree.get_path_to(anim_player)

	var sm := AnimationNodeStateMachine.new()
	var first_clip := ""
	var x_pos := 180.0
	var y_pos := 80.0
	var col := 0

	for anim_name in anim_player.get_animation_list():
		if anim_name == "RESET":
			continue
		var anim_res := anim_player.get_animation(anim_name)
		if anim_res != null and LOOPING_ANIM_CLIPS.has(anim_name):
			anim_res.loop_mode = Animation.LOOP_LINEAR
		if first_clip.is_empty():
			first_clip = anim_name
		var clip_node := AnimationNodeAnimation.new()
		clip_node.animation = anim_name
		sm.add_node(anim_name, clip_node, Vector2(x_pos + col * 210.0, y_pos))
		col += 1
		if col >= 5:
			col = 0
			y_pos += 110.0

	var entry_clip := "Idle" if sm.has_node("Idle") else first_clip
	if not entry_clip.is_empty():
		var start_tr := AnimationNodeStateMachineTransition.new()
		start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		sm.add_transition("Start", entry_clip, start_tr)

	tree.tree_root = sm
	# Keep AnimationTree inactive by default so WorldController's AnimationPlayer
	# crossfades & speed scaling are NEVER hijacked by a static Idle state machine!
	tree.active = false


static func _setup_spring_bones(root: Node, skeleton: Skeleton3D) -> void:
	var spring_roots: Array[String] = []
	for i in range(skeleton.get_bone_count()):
		var bname := skeleton.get_bone_name(i)
		if not bname.begins_with("Spring_"):
			continue
		var parent_idx := skeleton.get_bone_parent(i)
		var parent_is_spring := parent_idx != -1 and skeleton.get_bone_name(parent_idx).begins_with("Spring_")
		if bname.ends_with("_01") or not parent_is_spring:
			if not spring_roots.has(bname):
				spring_roots.append(bname)

	if spring_roots.is_empty():
		return

	var existing := skeleton.get_node_or_null("SecondaryClothPhysics")
	if existing != null:
		existing.queue_free()

	var sim := SpringBoneSimulator3D.new()
	sim.name = "SecondaryClothPhysics"
	skeleton.add_child(sim)
	sim.owner = root
	sim.setting_count = spring_roots.size()

	for idx in range(spring_roots.size()):
		var root_bone := spring_roots[idx]
		var end_bone := _find_chain_leaf(skeleton, root_bone)
		var tune := _get_spring_tuning(root_bone)

		sim.set_root_bone_name(idx, root_bone)
		sim.set_end_bone_name(idx, end_bone)
		sim.set_stiffness(idx, tune["stiffness"])
		sim.set_drag(idx, tune["drag"])
		sim.set_gravity(idx, tune["gravity"])
		sim.set_radius(idx, tune["radius"])
		if root_bone == end_bone:
			sim.set_extend_end_bone(idx, true)
			sim.set_end_bone_length(idx, 0.24)


static func _get_spring_tuning(bone_name: String) -> Dictionary:
	if bone_name.begins_with("Spring_Sashimono"):
		return { "stiffness": 2.1, "drag": 0.30, "gravity": 0.18, "radius": 0.04 }
	if bone_name.begins_with("Spring_Cloak"):
		return { "stiffness": 1.35, "drag": 0.28, "gravity": 0.45, "radius": 0.05 }
	if bone_name.begins_with("Spring_Whisker") or bone_name.begins_with("Spring_Hagoromo"):
		return { "stiffness": 0.95, "drag": 0.20, "gravity": 0.10, "radius": 0.03 }
	if bone_name.begins_with("Spring_Hair") or bone_name.begins_with("Spring_Tassel"):
		return { "stiffness": 1.15, "drag": 0.24, "gravity": 0.38, "radius": 0.03 }
	if bone_name.begins_with("Spring_Tail"):
		return { "stiffness": 1.50, "drag": 0.26, "gravity": 0.22, "radius": 0.06 }
	return { "stiffness": 1.40, "drag": 0.25, "gravity": 0.35, "radius": 0.04 }


static func _find_chain_leaf(skeleton: Skeleton3D, root_name: String) -> String:
	var idx := skeleton.find_bone(root_name)
	while idx != -1:
		var children := skeleton.get_bone_children(idx)
		if children.is_empty():
			return skeleton.get_bone_name(idx)
		var next_idx := -1
		for c in children:
			if skeleton.get_bone_name(c).begins_with("Spring_"):
				next_idx = c
				break
		if next_idx == -1:
			return skeleton.get_bone_name(idx)
		idx = next_idx
	return root_name


static func _ensure_pick_collider(root: Node, is_building: bool, bounds: AABB) -> void:
	var existing := root.get_node_or_null("PickCollider")
	if existing != null:
		existing.queue_free()

	var body := StaticBody3D.new()
	body.name = "PickCollider"
	body.collision_layer = 2
	body.collision_mask = 0

	var col := CollisionShape3D.new()
	col.name = "Shape"

	var valid_bounds := bounds.size.length_squared() > 0.001
	if is_building:
		var box := BoxShape3D.new()
		if valid_bounds:
			box.size = Vector3(
				clampf(bounds.size.x, 1.5, 18.0),
				clampf(bounds.size.y, 1.5, 22.0),
				clampf(bounds.size.z, 1.5, 18.0)
			)
			col.position = bounds.get_center()
		else:
			box.size = Vector3(4.0, 4.5, 4.0)
			col.position = Vector3(0.0, 2.25, 0.0)
		col.shape = box
	else:
		var cap := CapsuleShape3D.new()
		if valid_bounds:
			var rad := clampf(maxf(bounds.size.x, bounds.size.z) * 0.42, 0.42, 2.4)
			var h := clampf(bounds.size.y, rad * 2.1, 6.5)
			cap.radius = rad
			cap.height = h
			col.position = Vector3(bounds.get_center().x, h * 0.5, bounds.get_center().z)
		else:
			cap.radius = 0.55
			cap.height = 2.0
			col.position = Vector3(0.0, 1.0, 0.0)
		col.shape = cap

	body.add_child(col)
	root.add_child(body)
	body.owner = root
	col.owner = root


static func _should_add_occluder(file_name: String) -> bool:
	var lower := file_name.to_lower()
	for kw: String in OCCLUDER_BUILDING_KEYWORDS:
		if lower.contains(kw):
			return true
	return false


static func _ensure_building_occluder(root: Node, bounds: AABB) -> void:
	var existing := root.get_node_or_null("BuildingOccluder")
	if existing != null:
		existing.queue_free()

	var occ_inst := OccluderInstance3D.new()
	occ_inst.name = "BuildingOccluder"
	var box_occ := BoxOccluder3D.new()
	if bounds.size.length_squared() > 0.01:
		box_occ.size = Vector3(
			maxf(1.2, bounds.size.x * 0.82),
			maxf(1.5, bounds.size.y * 0.75),
			maxf(1.2, bounds.size.z * 0.82)
		)
		occ_inst.position = Vector3(bounds.get_center().x, bounds.position.y + box_occ.size.y * 0.5, bounds.get_center().z)
	else:
		box_occ.size = Vector3(3.4, 3.2, 3.4)
		occ_inst.position = Vector3(0.0, 1.6, 0.0)
	occ_inst.occluder = box_occ
	root.add_child(occ_inst)
	occ_inst.owner = root


static func _get_foliage_glow_spec(asset_name: String) -> Dictionary:
	if asset_name.contains("tree_sakura"):
		return { "color": Color(1.0, 0.741, 0.824), "strength": 0.28 }
	if asset_name.contains("tree_maple"):
		return { "color": Color(1.0, 0.447, 0.212), "strength": 0.20 }
	if asset_name.contains("tree_bamboo"):
		return { "color": Color(0.294, 0.878, 0.541), "strength": 0.18 }
	if asset_name.contains("tree_pine"):
		return { "color": Color(0.231, 0.659, 0.420), "strength": 0.10 }
	if asset_name.contains("res_berry_bush"):
		return { "color": Color(0.420, 0.831, 0.400), "strength": 0.12 }
	return { "color": Color(0.85, 0.95, 0.82), "strength": 0.10 }


static func _is_canopy_name(mname: String) -> bool:
	var lower := mname.to_lower()
	for kw: String in CANOPY_KEYWORDS:
		if lower.contains(kw):
			return true
	return false


static func _is_fx_name(mname: String) -> bool:
	var lower := mname.to_lower()
	for kw: String in TRANSLUCENT_FX_KEYWORDS:
		if lower.contains(kw):
			return true
	return false


static func _compute_combined_aabb(root: Node) -> AABB:
	var combined := AABB()
	var has_any := false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null and not mi.name.ends_with("_LOD2") and not mi.name.ends_with("_LOD3"):
				var local_aabb := mi.mesh.get_aabb()
				var xform := _get_relative_transform(root, mi)
				var world_aabb := xform * local_aabb
				if not has_any:
					combined = world_aabb
					has_any = true
				else:
					combined = combined.merge(world_aabb)
		for c in cur.get_children():
			stack.append(c)
	return combined


static func _get_relative_transform(root: Node, target: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


static func _find_first_typed(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var res := _find_first_typed(c, type_name)
		if res != null:
			return res
	return null


static func _assign_owners_recursive(node: Node, owner_root: Node) -> void:
	for c in node.get_children():
		c.owner = owner_root
		_assign_owners_recursive(c, owner_root)


static func _save_prefab_scene(scene: Node, file_name: String) -> void:
	var sub := "units"
	if file_name.begins_with("unit_hero_"):
		sub = "heroes"
	elif file_name.begins_with("demon_"):
		sub = "demons"
	elif file_name.begins_with("bldg_") or file_name.begins_with("era"):
		sub = "buildings"
	elif file_name.begins_with("tree_") or file_name.begins_with("res_") or file_name.begins_with("prop_") or file_name.begins_with("yokai_") or file_name.begins_with("animal_"):
		sub = "nature_props"

	var out_dir := "res://assets/scenes/%s" % sub
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))

	var packed := PackedScene.new()
	var err := packed.pack(scene)
	if err == OK:
		var out_path := "%s/%s.tscn" % [out_dir, file_name]
		var save_err := ResourceSaver.save(packed, out_path)
		if save_err != OK:
			push_error("[AAAComicPostImport] Failed to save prefab %s (err=%d)" % [out_path, save_err])
	else:
		push_error("[AAAComicPostImport] Failed to pack scene for %s (err=%d)" % [file_name, err])
