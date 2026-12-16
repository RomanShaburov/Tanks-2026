extends SceneTree

func _initialize():
	call_deferred("run")

func projectiles(world: Node) -> Array:
	return world.get_children().filter(func(node): return node.has_method("is_player"))

func run():
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	root.get_node("SaveManager").set_script(save_probe)
	# Avoid starting menu music and 180 simultaneous shot sounds in the test.
	var audio_probe = GDScript.new()
	audio_probe.source_code = 'extends "res://scripts/AudioManager.gd"\nfunc play_menu(): pass\nfunc play_bullet_sound(_type: int, _pos: Vector2 = Vector2.ZERO): pass\n'
	assert(audio_probe.reload() == OK)
	root.get_node("AudioManager").set_script(audio_probe)
	var world = Node2D.new()
	root.add_child(world)
	var player = load("res://scenes/Tank/Player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	player.position = Vector2(50, 50)
	var shop = load("res://scenes/MenuScenes/Shop.tscn").instantiate()
	root.add_child(shop)
	var damage_by_gun = [
		[17, 24, 10, 21, 18, 15],
		[25, 35, 15, 30, 26, 22],
		[57, 80, 34, 69, 59, 50],
		[28, 40, 17, 34, 29, 25],
		[35, 49, 21, 42, 36, 30],
	]
	var base_damage = [25, 35, 15, 30, 26, 22]
	for ammo in range(6):
		shop.current_ammo_idx = ammo
		shop._update_ammo_ui()
		assert(shop._ammo_stats_label.text.get_slice("\n", 0) == "БАЗОВЫЙ УРОН: %d" % base_damage[ammo])
	for gun in range(5):
		var dps = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		var multiplier = [0.7, 1.0, 2.3, 1.15, 1.4][gun]
		for color in range(3):
			var reload_sec = [0.65, 1.0, 1.8, 0.9, 1.15][gun] + [0.0, 0.1, 0.05][color]
			player.select_type(player.BODY_MEDIUM, gun, color)
			shop.current_gun_idx = gun
			shop.current_color_idx = color
			shop._update_tank_ui()
			assert(is_equal_approx(player._gun_damage_mult, multiplier))
			assert(is_equal_approx(player._shoot_timer.wait_time, reload_sec))
			assert(shop.damage_label.text == "УРОН: x" + str(multiplier))
			assert(shop.rof_label.text == "ПЕРЕЗАРЯДКА: " + str(reload_sec) + " сек")
			for buff in [1.0, 1.35]:
				player.apply_base_buffs(buff, 0, 1)
				for ammo in range(6):
					player._type_bullet = ammo
					player._shoot_timer.stop()
					player.fire_touch()
					var bullets = projectiles(world)
					assert(bullets.size() == 1)
					var bullet = bullets[0]
					bullet.set_physics_process(false)
					var expected = damage_by_gun[gun][ammo] if buff == 1.0 else int(base_damage[ammo] * (multiplier * buff))
					assert(bullet._damage == expected, "Gun %d ammo %d: expected %d, received %d" % [gun, ammo, expected, bullet._damage])
					assert(is_equal_approx(player._shoot_timer.wait_time, reload_sec))
					if buff == 1.0:
						dps[ammo] += float(bullet._damage) / player._shoot_timer.wait_time / 3.0
					if ammo == player.RICOCHET:
						assert(bullet._bounces_left == 2 and not bullet._is_explosive)
						assert(bullet._splash_damage == int(14 * (multiplier * buff)))
						bullet.reflect_from_shield(Vector2.LEFT, Vector2(600, 400), RID())
						assert(bullet._damage == expected + 6, "Ricochet still adds the agreed flat six damage")
					else:
						assert(bullet._max_range == [650, 300, 1000, 550, 1100][ammo])
						if ammo == player.BOPS: assert(bullet._pierce_left == 1 and bullet.BOPS_THIRD_TARGET_CHANCE == 0.5)
						if ammo == player.HE: assert(bullet._aoe_radius == 105 and bullet._aoe_damage_multiplier == 0.65)
					bullet.free()
		assert("%.2f" % dps[player.BOPS] == ["25.80", "24.80", "31.91", "30.58", "30.03"][gun])
		print("Gun ", gun, " damage ", damage_by_gun[gun], " mean DPS ", dps)
	shop.free()
	print("PASS: 90 gun/color/ammo combinations, shop labels, reload timers, base buffs and ammo properties")

	var enemy_probe = GDScript.new()
	enemy_probe.source_code = 'extends "res://scripts/Tank/Enemy.gd"\nvar received: int = 0\nfunc _ready(): pass\nfunc take_damage(amount: int): received += amount\n'
	assert(enemy_probe.reload() == OK)
	for gun in [player.GUN_MEDIUM, player.GUN_HEAVY]:
		var targets: Array = []
		for x in [600, 650]:
			var target = enemy_probe.new()
			target.position = Vector2(x, 400)
			var collision = CollisionShape2D.new()
			var shape = CircleShape2D.new()
			shape.radius = 12
			collision.shape = shape
			target.add_child(collision)
			world.add_child(target)
			target.set_physics_process(false)
			targets.append(target)
		player.select_type(player.BODY_MEDIUM, gun, player.COLOR_BROWN)
		player.apply_base_buffs(1, 0, 1)
		player._type_bullet = player.HE
		player._shoot_timer.stop()
		player.fire_touch()
		var bullet = projectiles(world)[0]
		bullet.set_physics_process(false)
		bullet.monitoring = false
		bullet.global_position = targets[0].global_position
		await physics_frame
		await process_frame
		bullet._on_body_entered(targets[0])
		assert(targets[0].received == (69 if gun == player.GUN_HEAVY else 30))
		assert(targets[1].received == (44 if gun == player.GUN_HEAVY else 19))
		for target in targets: target.free()
		await process_frame
	print("PASS: real HE impacts apply gun scaling to both the direct hit and explosion damage")
	world.free()
	quit()
