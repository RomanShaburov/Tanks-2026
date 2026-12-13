extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var probe = GDScript.new()
	probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(probe.reload() == OK)
	root.get_node("SaveManager").set_script(probe)
	var path = "res://scenes/Tank/Player.tscn"
	var player = load(path).instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	player._finish_shot(true)
	var effect = player.get_node("BlankShotAnimation")
	assert(effect.animation == "Blank" and effect.sprite_frames.has_animation("Blank"))
	# Reproduce the editor refreshing an already loaded player scene/resource.
	for refresh in range(3):
		var refreshed = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
		assert(refreshed != null and effect.sprite_frames.has_animation("Blank"))
		player._finish_shot(true)
		assert(effect.is_playing() and effect.animation == "Blank")
	# Simulate a stale instance retaining only the old animation resource.
	effect.stop()
	if not effect.sprite_frames.has_animation("default"): effect.sprite_frames.add_animation("default")
	effect.animation = &"default"
	effect.sprite_frames = SpriteFrames.new()
	player._finish_shot(true)
	assert(effect.sprite_frames.has_animation("Blank") and effect.animation == "Blank")
	assert(effect.sprite_frames != player.get_node("ShotAnimation").sprite_frames)
	effect.free()
	player._finish_shot(true)
	assert(player.get_node("BlankShotAnimation").sprite_frames.has_animation("Blank"))
	player.free()
	print("PASS: blank smoke animation survives reloads and repairs a missing animation in a stale instance")
	quit()
