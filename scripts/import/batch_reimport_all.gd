extends SceneTree

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Batch GLB Reimport & Prefab Audit CLI Tool
# Usage:
#   # 1. Stamp VRAM Compressed (S3TC/BPTC + mipmaps) on textures_4k & lossless on icons:
#   Godot_v4.7.2-stable_mono_win64_console.exe --headless --path "<godot_remaster>" -s res://scripts/import/batch_reimport_all.gd -- --configure-vram --vram-only
#   # 2. Import all textures & GLBs with Godot's native importer:
#   Godot_v4.7.2-stable_mono_win64_console.exe --headless --path "<godot_remaster>" --import
#   # 3. Audit all generated .tscn prefabs & gameplay contracts:
#   Godot_v4.7.2-stable_mono_win64_console.exe --headless --path "<godot_remaster>" -s res://scripts/import/batch_reimport_all.gd
# =============================================================================

const RAW_GLB_ROOT := "res://assets/raw_glb"
const SCENES_ROOT := "res://assets/scenes"
const TEXTURES_4K_ROOT := "res://assets/textures_4k"
const ICONS_ROOT := "res://assets/icons"
const POST_IMPORT_SCRIPT_PATH := "res://scripts/import/aaa_comic_post_import.gd"

const CONTRACT_CHECKS := {
	"unit_hero_shiro": ["Shiro_Rider", "Kansai_Dragon"],
	"unit_hero_onijutsu": ["ForearmL", "Head", "Jaw"],
	"unit_hero_dzumamoto": ["SolarHalo", "OrbRing", "Hagoromo_L", "Hagoromo_R"],
	"demon_jorogumo": ["Jorogumo_Body", "Jorogumo_MaidenSkirt", "Jorogumo_SpiderParts"],
	"bldg_jp_gate": ["GateDoor_L", "GateDoor_R"],
	"unit_villager": ["Era1_Gear", "Era2_Gear", "Era3_Gear", "Era4_Gear", "ricehat", "Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife"],
}


func _init() -> void:
	print("====================================================================")
	print(" Kami no Kuni 4K — Batch GLB Reimport & Prefab Contract Auditor")
	print("====================================================================")

	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--configure-vram"):
		var use_bc7 := user_args.has("--bc7")
		_configure_vram_texture_imports(use_bc7)
		if user_args.has("--vram-only"):
			quit(0)
			return

	var post_import_script: GDScript = load(POST_IMPORT_SCRIPT_PATH) as GDScript
	if post_import_script == null:
		push_error("[BatchReimport] Could not load %s" % POST_IMPORT_SCRIPT_PATH)
		quit(1)
		return

	var glb_files: Array[String] = []
	_collect_files(RAW_GLB_ROOT, ".glb", glb_files)
	glb_files.sort()

	print("[BatchReimport] Discovered %d .glb asset(s) in %s" % [glb_files.size(), RAW_GLB_ROOT])

	var rebuilt_count := 0
	var verified_count := 0
	var warnings := 0

	for glb_path in glb_files:
		var file_name := glb_path.get_file().get_basename()
		var expected_tscn := _get_target_tscn_path(file_name)

		if not ResourceLoader.exists(expected_tscn) and ResourceLoader.exists(glb_path):
			var loaded := ResourceLoader.load(glb_path)
			if loaded is PackedScene:
				var inst := (loaded as PackedScene).instantiate()
				if inst != null:
					post_import_script.process_imported_scene(inst, glb_path)
					inst.free()
					rebuilt_count += 1
					print("  [GENERATED] %s -> %s" % [glb_path, expected_tscn])

		if ResourceLoader.exists(expected_tscn):
			var audit := _audit_prefab(expected_tscn, file_name)
			verified_count += 1
			if not audit["missing_contracts"].is_empty():
				warnings += 1
				print("  [CONTRACT WARN] %s missing: %s" % [file_name, ", ".join(audit["missing_contracts"])])
			else:
				print("  [OK] %-28s | meshes=%2d | anims=%2d | springs=%d | occ=%s" % [
					file_name,
					audit["meshes"],
					audit["anims"],
					audit["springs"],
					"Y" if audit["has_occluder"] else "-"
				])
		else:
			warnings += 1
			print("  [PENDING IMPORT] %s (run `godot --headless --path ... --import` first)" % glb_path)

	var all_prefabs: Array[String] = []
	_collect_files(SCENES_ROOT, ".tscn", all_prefabs)
	print("--------------------------------------------------------------------")
	print("[BatchReimport] Summary: GLBs=%d | Rebuilt=%d | Verified=%d | Total .tscn=%d | Warnings=%d" % [
		glb_files.size(), rebuilt_count, verified_count, all_prefabs.size(), warnings
	])
	print("====================================================================")
	quit(0)


func _audit_prefab(tscn_path: String, file_name: String) -> Dictionary:
	var result := {
		"meshes": 0,
		"anims": 0,
		"springs": 0,
		"has_occluder": false,
		"missing_contracts": PackedStringArray(),
	}
	var packed := ResourceLoader.load(tscn_path) as PackedScene
	if packed == null:
		return result
	var inst := packed.instantiate()
	if inst == null:
		return result

	var all_names: Array[String] = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		all_names.append(cur.name)
		if cur is MeshInstance3D:
			result["meshes"] += 1
		elif cur is AnimationPlayer:
			result["anims"] += (cur as AnimationPlayer).get_animation_list().size()
		elif cur is SpringBoneSimulator3D:
			result["springs"] += (cur as SpringBoneSimulator3D).setting_count
		elif cur is OccluderInstance3D:
			result["has_occluder"] = true
		elif cur is Skeleton3D:
			var skel := cur as Skeleton3D
			for bi in range(skel.get_bone_count()):
				all_names.append(skel.get_bone_name(bi))
		for c in cur.get_children():
			stack.append(c)

	if CONTRACT_CHECKS.has(file_name):
		var required: Array = CONTRACT_CHECKS[file_name]
		for req_token in required:
			var found := false
			for n in all_names:
				if n == req_token or n.begins_with(req_token):
					found = true
					break
			if not found:
				(result["missing_contracts"] as PackedStringArray).append(req_token)

	inst.free()
	return result


func _get_target_tscn_path(file_name: String) -> String:
	var sub := "units"
	if file_name.begins_with("unit_hero_"):
		sub = "heroes"
	elif file_name.begins_with("demon_"):
		sub = "demons"
	elif file_name.begins_with("bldg_") or file_name.begins_with("era"):
		sub = "buildings"
	elif file_name.begins_with("tree_") or file_name.begins_with("res_") or file_name.begins_with("prop_") or file_name.begins_with("yokai_") or file_name.begins_with("animal_"):
		sub = "nature_props"
	return "%s/%s/%s.tscn" % [SCENES_ROOT, sub, file_name]


func _collect_files(dir_path: String, ext: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while not item.is_empty():
		if not item.begins_with("."):
			var full := dir_path.path_join(item)
			if dir.current_is_dir():
				_collect_files(full, ext, out)
			elif item.to_lower().ends_with(ext):
				out.append(full)
		item = dir.get_next()
	dir.list_dir_end()


func _configure_vram_texture_imports(high_quality_bc7: bool) -> void:
	var tex_4k: Array[String] = []
	_collect_files(TEXTURES_4K_ROOT, ".png", tex_4k)
	_collect_files(TEXTURES_4K_ROOT, ".webp", tex_4k)
	tex_4k.sort()

	var icons: Array[String] = []
	_collect_files(ICONS_ROOT, ".png", icons)
	icons.sort()

	var updated_4k := 0
	for tex_path in tex_4k:
		var stem := tex_path.get_file().get_basename().to_lower()
		var parent_dir := tex_path.get_base_dir().get_file().to_lower()
		var is_normal := stem == "normal" or stem.ends_with("_normal")
		var is_foliage_albedo := (stem == "albedo" or stem.ends_with("_albedo")) \
			and (parent_dir.begins_with("tree_") or parent_dir.begins_with("res_berry_bush"))
		var params := {
			"compress/mode": 2,
			"compress/high_quality": high_quality_bc7,
			"compress/hdr_compression": 1,
			"compress/normal_map": 1 if is_normal else 0,
			"compress/channel_pack": 0,
			"mipmaps/generate": true,
			"process/fix_alpha_border": is_foliage_albedo,
		}
		if _stamp_texture_import(tex_path, params):
			updated_4k += 1

	var updated_icons := 0
	for icon_path in icons:
		var icon_params := {
			"compress/mode": 0,
			"compress/high_quality": false,
			"compress/hdr_compression": 1,
			"compress/normal_map": 0,
			"compress/channel_pack": 0,
			"mipmaps/generate": false,
			"process/fix_alpha_border": true,
		}
		if _stamp_texture_import(icon_path, icon_params):
			updated_icons += 1

	print("[BatchReimport] VRAM Config: textures_4k=%d (updated=%d, bc7=%s) | icons=%d (updated=%d, lossless UI)" % [
		tex_4k.size(), updated_4k, str(high_quality_bc7), icons.size(), updated_icons
	])


func _stamp_texture_import(tex_res_path: String, params: Dictionary) -> bool:
	var imp_abs := ProjectSettings.globalize_path(tex_res_path + ".import")
	var cfg := ConfigFile.new()
	var existed := FileAccess.file_exists(imp_abs)
	if existed:
		if cfg.load(imp_abs) != OK:
			return false
	else:
		cfg.set_value("remap", "importer", "texture")
		cfg.set_value("remap", "type", "CompressedTexture2D")

	var changed := not existed
	for key: String in params.keys():
		var desired: Variant = params[key]
		if not cfg.has_section_key("params", key) or cfg.get_value("params", key) != desired:
			cfg.set_value("params", key, desired)
			changed = true

	if changed:
		cfg.save(imp_abs)
	return changed
