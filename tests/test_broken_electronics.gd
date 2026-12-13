extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var save = root.get_node("SaveManager")
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	save.set_script(save_probe)
	var original_setting = save.settings_data.game.aim_assist
	var rules = load("res://scripts/Levels/EndlessWaveRules.gd")
	for wave in range(1, 202):
		assert(("broken_electronics" in rules.available(wave, true)) == (wave % 5 == 4))
		assert("broken_electronics" not in rules.available(wave, false))
	var probe = GDScript.new()
	probe.source_code = 'extends "res://scripts/EndlessMode.gd"\nfunc _ready(): pass\n'
	assert(probe.reload() == OK)
	var field = probe.new()
	root.add_child(field)
	seed(244)
	for enabled in [false, true]:
		save.settings_data.game.aim_assist = enabled
		var selected = false
		for wave in range(4, 1000, 5):
			field.wave_number = wave
			field._prepare_special_wave()
			if "broken_electronics" in field._special_waves: selected = true
			assert(field._special_waves.size() == (1 if wave < 24 else 2))
			if field._special_waves.size() == 2: assert(field._special_waves[0] != field._special_waves[1])
		assert(selected == enabled)
	print("PASS: selection reads the actual aim-assist setting; broken electronics is excluded when disabled, eligible when enabled, and works in distinct pairs")
	save.settings_data.game.aim_assist = true
	var target = Node2D.new()
	root.add_child(target)
	target.position = Vector2(350, 180)
	target.add_to_group("enemies")
	var player = load("res://scenes/Tank/Player.tscn").instantiate()
	field.add_child(player)
	player.set_physics_process(false)
	player.position = Vector2(100, 100)
	player._type_bullet = player.LIGHT
	field._special_waves = ["broken_electronics", "rifled_barrels"]
	field._wave_in_progress = true
	player.use_move_vector_aim(Vector2.RIGHT)
	assert(is_equal_approx(player._gun.global_rotation, PI / 2), "Broken electronics must keep the manually selected direction")
	assert(save.get_setting("game", "aim_assist", false), "The saved setting must remain enabled")
	field._wave_in_progress = false
	player.use_move_vector_aim(Vector2.RIGHT)
	var assisted_angle = (target.position - player.position).angle() + PI / 2
	assert(is_equal_approx(player._gun.global_rotation, assisted_angle), "Aim assist returns after the wave")
	field._wave_in_progress = true
	field._special_waves = ["soft_ground"]
	player.use_move_vector_aim(Vector2.RIGHT)
	assert(is_equal_approx(player._gun.global_rotation, assisted_angle))
	save.settings_data.game.aim_assist = false
	player.use_move_vector_aim(Vector2.RIGHT)
	assert(is_equal_approx(player._gun.global_rotation, PI / 2))
	field.free()
	var campaign_player = load("res://scenes/Tank/Player.tscn").instantiate()
	root.add_child(campaign_player)
	campaign_player.set_physics_process(false)
	campaign_player.position = Vector2(100, 100)
	campaign_player._type_bullet = campaign_player.LIGHT
	save.settings_data.game.aim_assist = true
	campaign_player.use_move_vector_aim(Vector2.RIGHT)
	assert(is_equal_approx(campaign_player._gun.global_rotation, assisted_angle))
	campaign_player.free()
	target.free()
	save.settings_data.game.aim_assist = original_setting
	print("PASS: actual aiming loses assist only during the modifier, returns afterward, preserves settings and campaign behavior")
	quit()
