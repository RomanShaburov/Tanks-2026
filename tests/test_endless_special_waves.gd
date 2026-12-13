extends SceneTree

# Run with: godot --headless --path . --script res://tests/test_endless_special_waves.gd
func _initialize():
	call_deferred("run")

func run():
	var save = root.get_node("SaveManager")
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	save.set_script(save_probe)
	var rules = load("res://scripts/Levels/EndlessWaveRules.gd")
	var endless_script = load("res://scripts/EndlessMode.gd")
	for wave in range(1, 202):
		assert(rules.available(wave).is_empty() == (wave % 5 != 4))
		assert(("emp_interference" in rules.available(wave)) == (wave % 5 == 4))
	var previous: Array = []
	for wave in range(4, 202, 5):
		var chosen = rules.choose(wave, previous)
		assert(chosen.size() == (2 if wave >= 24 else 1))
		if chosen.size() == 2: assert(chosen[0] != chosen[1])
		for special in chosen: assert(special not in previous)
		if wave == 4: assert("kamikaze_swarm" not in chosen)
		previous = chosen
	var pool: Array = endless_script.ENEMY_POOL
	assert(rules.candidates(pool, 4, 1000).size() == 4)
	assert(rules.candidates(pool, 9, 1000).size() == 6)
	assert(rules.candidates(pool, 14, 1000).size() == 7)
	assert(rules.candidates(pool, 4, 27).size() == 2)
	for entry in pool:
		var defender = entry.res.ends_with("enemy_defender.tres")
		assert(rules.weight(entry, ["kamikaze_swarm"], 14) == (0.5 if defender else (3.0 if entry.res.ends_with("enemy_kamikaze.tres") else 1.0)))
		assert(rules.weight(entry, ["ambush"], 14) == (0.5 if defender else (2.0 if entry.res.get_file() in ["enemy_light.tres", "enemy_scout.tres"] else 1.0)))
		for wave in [10, 19, 20, 29, 101]:
			var expected = (0.5 if wave < 20 else 1.0) if defender else 1.0
			var cavalry_boosted = entry.res.get_file() in ["enemy_heavy.tres", "enemy_medium.tres", "enemy_defender.tres"]
			assert(rules.weight(entry, [], wave) == expected)
			assert(rules.weight(entry, ["heavy_cavalry"], wave) == expected * (2 if cavalry_boosted else 1))
			var swarm_boost = 3 if entry.res.ends_with("enemy_kamikaze.tres") else 1
			assert(rules.weight(entry, ["heavy_cavalry", "kamikaze_swarm"], wave) == expected * (2 if cavalry_boosted else 1) * swarm_boost)
	for special in rules.SPECIALS:
		var candidates = rules.candidates(pool, 14, 60)
		for pick in range(100):
			assert(rules.pick(candidates, [special], 14) in candidates)
	seed(12345)
	for pair in [["kamikaze_swarm", "enemy_kamikaze.tres", "enemy_light.tres", 0.72, 0.78], ["ambush", "enemy_light.tres", "enemy_heavy.tres", 0.63, 0.70]]:
		var sample_pool = pool.filter(func(entry): return entry.res.get_file() in [pair[1], pair[2]])
		var preferred = 0
		for sample in range(6000):
			if rules.pick(sample_pool, [pair[0]], 14).res.get_file() == pair[1]: preferred += 1
		var ratio = float(preferred) / 6000.0
		assert(ratio > pair[3] and ratio < pair[4], "Weighted selection must respect relative chances")
	var defender_pool = pool.filter(func(entry): return entry.res.get_file() in ["enemy_defender.tres", "enemy_heavy.tres"])
	for sample in [[19, "", 1.0 / 3.0], [20, "", 0.5], [19, "heavy_cavalry", 1.0 / 3.0], [24, "heavy_cavalry", 0.5]]:
		var defenders = 0
		for attempt in range(6000):
			if rules.pick(defender_pool, [] if sample[1].is_empty() else [sample[1]], sample[0]).res.ends_with("enemy_defender.tres"): defenders += 1
		assert(absf(float(defenders) / 6000.0 - sample[2]) < 0.03)
	print("PASS: special-wave schedule, eligibility, no repeats, exact selection weights and affordability")
	print("PASS: cavalry doubles medium/heavy/defender weights without excluding others; modifiers combine and defender threshold remains at wave 20")

	var probe = GDScript.new()
	probe.source_code = 'extends "res://scripts/EndlessMode.gd"\nvar reloads = 0\nfunc _ready():\n _spawn_timer = Timer.new()\n add_child(_spawn_timer)\nfunc _switch_to_random_map(): reloads += 1\n'
	assert(probe.reload() == OK)
	var field = probe.new()
	root.add_child(field)
	field.wave_number = 4
	field._begin_wave_logic()
	var chosen_special = field._special_waves.duplicate()
	assert(paused and not field._wave_in_progress and field._spawn_timer.is_stopped())
	field._begin_wave_logic()
	assert(field._special_waves == chosen_special)
	field._wave_intro.close()
	assert(not paused and field._wave_in_progress)
	field._begin_wave_logic()
	assert(not is_instance_valid(field._wave_intro) and field._special_waves == chosen_special)
	assert(field._wave_points_left == 175)
	field._start_next_wave()
	assert(field.wave_number == 5 and field._special_waves.is_empty() and not field.has_soft_ground())
	field._spawn_timer.stop()
	print("PASS: wave budget unchanged, recovery does not reroll, boss transition clears modifiers")

	for name in ["SpringMap1", "SummerMap1", "WinterMap1", "PostSummerMap1"]:
		var map = load("res://scenes/Levels/EndlessMode/RegularWaves/" + name + ".tscn").instantiate()
		field.add_child(map)
		field._current_map_node = map
		field._terrain_tilemap = map.get_node("TileMapLayer")
		field._terrain_revision += 1
		field._special_waves = ["soft_ground", "emp_interference"]
		field._wave_in_progress = true
		var road_cell = Vector2i.ZERO
		var ground_cell = Vector2i.ZERO
		var road_found = false
		var ground_found = false
		for cell in field._terrain_tilemap.get_used_cells():
			var data = field._terrain_tilemap.get_cell_tile_data(cell)
			if data.get_custom_data("is_road"):
				road_cell = cell
				road_found = true
			else:
				ground_cell = cell
				ground_found = true
		assert(road_found and ground_found)
		var player = load("res://scenes/Tank/Player.tscn").instantiate()
		field.add_child(player)
		player.set_physics_process(false)
		player._speed = 250
		player.global_position = field._terrain_tilemap.to_global(field._terrain_tilemap.map_to_local(ground_cell))
		assert(is_equal_approx(player.get_movement_speed(), 187.5))
		var cached = player._terrain_cached_cell
		assert(player._get_terrain_speed_multiplier() == 0.75 and player._terrain_cached_cell == cached)
		player.global_position = field._terrain_tilemap.to_global(field._terrain_tilemap.map_to_local(road_cell))
		assert(player.get_movement_speed() == 250)
		player.global_position = field._terrain_tilemap.to_global(field._terrain_tilemap.map_to_local(ground_cell))
		for file in ["Enemy", "KamikazeEnemy", "BossDefender"]:
			var enemy = load("res://scenes/Tank/" + file + ".tscn").instantiate()
			var resource = "light" if file == "Enemy" else ("kamikaze" if file == "KamikazeEnemy" else "defender")
			enemy.enemy_data = load("res://resources/enemies/enemy_" + resource + ".tres")
			field.add_child(enemy)
			enemy.set_physics_process(false)
			enemy.global_position = player.global_position
			assert(enemy._get_terrain_speed_multiplier() == 0.75)
			enemy.global_position = field._terrain_tilemap.to_global(field._terrain_tilemap.map_to_local(road_cell))
			assert(enemy._get_terrain_speed_multiplier() == 1.0)
			enemy.free()
		field._wave_in_progress = false
		assert(player.get_movement_speed() == 250)
		field._wave_in_progress = true
		field._special_waves = ["ambush"]
		assert(player.get_movement_speed() == 250)
		player.free()
		map.free()
		await process_frame
	print("PASS: all four maps distinguish road and ground; player, ordinary enemies, kamikazes and defenders use terrain; intermission restores speed")

	field._special_waves = ["emp_interference", "soft_ground"]
	field._wave_in_progress = true
	assert(field.has_emp_interference() and field.has_soft_ground())
	var emp_player = load("res://scenes/Tank/Player.tscn").instantiate()
	field.add_child(emp_player)
	emp_player.set_physics_process(false)
	emp_player._armor = 0.0
	emp_player._base_armor_bonus = 0.0
	emp_player._hp = 500
	emp_player._max_hp = 500
	assert(emp_player._is_invulnerable, "Spawn protection remains during EMP")
	emp_player.take_damage(20)
	assert(emp_player._hp == 500)
	emp_player._is_invulnerable = false
	if emp_player._invul_tween: emp_player._invul_tween.kill()
	emp_player.take_damage(20)
	emp_player.take_damage(20)
	assert(emp_player._hp == 460 and not emp_player._is_invulnerable)
	emp_player._hp = 10
	emp_player._lives = 3
	emp_player.take_damage(20)
	assert(emp_player._lives == 2 and emp_player._hp == 500 and emp_player._is_invulnerable, "Respawn protection remains during EMP")
	emp_player._is_invulnerable = false
	if emp_player._invul_tween: emp_player._invul_tween.kill()
	field._wave_in_progress = false
	assert(not field.has_emp_interference())
	emp_player.take_damage(20)
	emp_player.take_damage(20)
	assert(emp_player._hp == 480 and emp_player._is_invulnerable, "Hit protection returns after EMP ends")
	emp_player.free()
	var campaign_player = load("res://scenes/Tank/Player.tscn").instantiate()
	root.add_child(campaign_player)
	campaign_player.set_physics_process(false)
	campaign_player._hp = 500
	campaign_player._armor = 0.0
	campaign_player._base_armor_bonus = 0.0
	campaign_player._is_invulnerable = false
	if campaign_player._invul_tween: campaign_player._invul_tween.kill()
	campaign_player.take_damage(20)
	campaign_player.take_damage(20)
	assert(campaign_player._hp == 480 and campaign_player._is_invulnerable)
	campaign_player.free()
	print("PASS: EMP blocks hit invulnerability; spawn/respawn protection, intermission and campaign remain intact")

	var manager = root.get_node("AchievementManager")
	manager._toast_queue.clear()
	manager._dismiss_notice()
	await create_timer(0.3).timeout
	field._special_waves = ["ambush"]
	field.wave_number = 4
	field._wave_in_progress = true
	manager._queue_toast("first_blood")
	manager.show_wave_notice("ЗАСАДА", "Лёгкие и разведчики выбираются вдвое чаще.", field, 4)
	manager._queue_toast("first_mission")
	await process_frame
	assert(manager._toast_queue.size() == 2)
	assert(manager._active_notice_data.name == "Первая кровь")
	manager._active_notice.find_child("Close", true, false).pressed.emit()
	await create_timer(0.3).timeout
	assert(manager._active_notice_data.name == "ЗАСАДА")
	var visible = 0
	for child in manager._toast_layer.get_children():
		if child.visible and not child.is_queued_for_deletion(): visible += 1
	assert(visible == 1)
	var card = manager._active_notice.get_node("Card")
	var point = card.global_position + Vector2(70, 50)
	var touch = InputEventScreenTouch.new()
	touch.index = 4
	touch.position = point
	touch.pressed = true
	root.push_input(touch, true)
	await process_frame
	var drag = InputEventScreenDrag.new()
	drag.index = 4
	drag.position = point + Vector2(110, 0)
	drag.relative = Vector2(110, 0)
	root.push_input(drag, true)
	await create_timer(0.3).timeout
	assert(manager._active_notice_data.name == "Разведчик")
	manager.show_wave_notice("УСТАРЕВШАЯ ВОЛНА", "Не должна появиться", field, 4)
	field.wave_number = 5
	manager._active_notice.find_child("Close", true, false).pressed.emit()
	await create_timer(0.3).timeout
	assert(not manager._toast_active and manager._toast_queue.is_empty())
	manager._enqueue_notice({"heading": "ТЕСТ", "name": "ТАЙМЕР", "desc": "Автозакрытие", "color": Color.WHITE, "duration": 0.05})
	await create_timer(0.5).timeout
	assert(not manager._toast_active)
	field.wave_number = 9
	manager.show_wave_notice("АКТИВНАЯ ВОЛНА", "Убирается при переходе", field, 9)
	await process_frame
	field.wave_number = 10
	await create_timer(0.3).timeout
	assert(not manager._toast_active)
	print("PASS: one shared notification queue; close button and real touch swipe advance it; stale wave notices are discarded")
	field.free()
	quit()
