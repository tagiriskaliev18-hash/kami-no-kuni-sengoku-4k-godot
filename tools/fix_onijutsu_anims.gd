extends SceneTree

func _init() -> void:
	var oni_path := "res://assets/scenes/heroes/unit_hero_onijutsu.tscn"
	var sam_path := "res://assets/scenes/units/unit_samurai.tscn"
	var oni_ps := load(oni_path) as PackedScene
	var sam_ps := load(sam_path) as PackedScene
	if oni_ps == null or sam_ps == null:
		printerr("[FixOnijutsu] Failed to load scenes")
		quit(2)
		return

	var oni_inst := oni_ps.instantiate() as Node3D
	var sam_inst := sam_ps.instantiate() as Node3D
	var oni_ap := oni_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sam_ap := sam_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if oni_ap == null or sam_ap == null:
		printerr("[FixOnijutsu] Missing AnimationPlayer")
		quit(3)
		return

	var lib: AnimationLibrary = oni_ap.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		oni_ap.add_animation_library("", lib)

	# Copy proven full-body 93-track clips from Samurai (identical Biped_hip rest pose, DIFF_REST=0)
	var replace_clips := ["Idle", "Walk", "Run", "Attack", "Attack2", "Death"]
	var replaced := 0
	for cname in replace_clips:
		if sam_ap.has_animation(cname):
			var clip_dup := sam_ap.get_animation(cname).duplicate(true) as Animation
			if lib.has_animation(cname):
				lib.remove_animation(cname)
			lib.add_animation(cname, clip_dup)
			replaced += 1

	# Clamp any excessive vertical hip lift in custom Onijutsu Cast* clips so he never floats unnaturally
	for cast_name in ["CastSlam", "CastDevour", "CastSummon"]:
		if oni_ap.has_animation(cast_name):
			var anim := oni_ap.get_animation(cast_name)
			for ti in range(anim.get_track_count()):
				var p := str(anim.track_get_path(ti))
				if anim.track_get_type(ti) == Animation.TYPE_POSITION_3D and p.ends_with(":hip"):
					for ki in range(anim.track_get_key_count(ti)):
						var v := anim.track_get_key_value(ti, ki) as Vector3
						if v.y > 2.25:
							v.y = 2.25
							anim.track_set_key_value(ti, ki, v)

	# Ensure AnimationTree does not override AnimationPlayer
	var atree := oni_inst.find_child("AnimationTree", true, false) as AnimationTree
	if atree != null:
		atree.active = false

	# Recursively assign owner before saving PackedScene
	var q: Array[Node] = []
	for c in oni_inst.get_children():
		q.append(c)
	while not q.is_empty():
		var n := q.pop_back() as Node
		n.owner = oni_inst
		for c in n.get_children():
			q.append(c)

	var packed := PackedScene.new()
	var perr := packed.pack(oni_inst)
	if perr != OK:
		printerr("[FixOnijutsu] Pack error: ", perr)
		quit(4)
		return
	var serr := ResourceSaver.save(packed, oni_path)
	if serr != OK:
		printerr("[FixOnijutsu] Save error: ", serr)
		quit(5)
		return

	print("[FixOnijutsu] Replaced %d clips in %s cleanly!" % [replaced, oni_path])
	sam_inst.queue_free()
	oni_inst.queue_free()
	quit(0)
