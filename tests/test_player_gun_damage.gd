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
	var world = Node2D.new()
	root.add_child(world)
	var player = load("res://scenes/Tank/Player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	player.position = Vector2(50, 50)
	var shop = load("res://scripts/MenuScripts/Shop.gd").new()
	var damage_by_gun = [
		[17, 28, 10, 21, 18, 15],
		[25, 40, 15, 30, 26, 22],
		[75, 120, 45, 90, 78, 66],
		[28, 46, 17, 34, 29, 25],
		[40, 64, 24, 48, 41, 35],
	]
	var base_damage = [25, 40, 15, 30, 26, 22]
	for gun in range(5):
		player.select_type(player.BODY_MEDIUM, gun, player.COLOR_BROWN)
		assert(is_equal_approx(player._gun_damage_mult, shop.guns[gun].dmg_mod))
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
				var expected = damage_by_gun[gun][ammo] if buff == 1.0 else int(base_damage[ammo] * (shop.guns[gun].dmg_mod * buff))
				assert(bullet._damage == expected, "Gun %d ammo %d: expected %d, received %d" % [gun, ammo, expected, bullet._damage])
				assert(is_equal_approx(player._shoot_timer.wait_time, player._get_reload_time()))
				if ammo == player.RICOCHET:
					assert(bullet._bounces_left == 2 and not bullet._is_explosive)
					assert(bullet._splash_damage == int(14 * (shop.guns[gun].dmg_mod * buff)))
					bullet.reflect_from_shield(Vector2.LEFT, Vector2(600, 400), RID())
					assert(bullet._damage == expected + 6, "Ricochet still adds the agreed flat six damage")
				else:
					assert(bullet._max_range == [650, 300, 1000, 550, 1100][ammo])
					if ammo == player.BOPS: assert(bullet._pierce_left == 1 and bullet.BOPS_THIRD_TARGET_CHANCE == 0.5)
					if ammo == player.HE: assert(bullet._aoe_radius == 105 and bullet._aoe_damage_multiplier == 0.65)
				bullet.free()
	shop.free()
	print("PASS: all five guns scale real projectiles for all six ammo types, combine with base buffs, preserve medium-gun damage and ammo properties")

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
		assert(targets[0].received == (90 if gun == player.GUN_HEAVY else 30))
		assert(targets[1].received == (58 if gun == player.GUN_HEAVY else 19))
		for target in targets: target.free()
		await process_frame
	print("PASS: real HE impacts apply gun scaling to both the direct hit and explosion damage")
	world.free()
	quit()
