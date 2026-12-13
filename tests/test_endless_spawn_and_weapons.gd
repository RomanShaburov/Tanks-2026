extends SceneTree

func _initialize():
	call_deferred("run")

func player_bullets(field: Node) -> Array:
	return field.get_children().filter(func(node): return node.has_method("is_player") and node.is_player())

func enemy_bullets(field: Node) -> Array:
	return field.get_children().filter(func(node): return node.has_method("is_player") and not node.is_player())

func run():
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	root.get_node("SaveManager").set_script(save_probe)
	var field_probe = GDScript.new()
	field_probe.source_code = 'extends "res://scripts/EndlessMode.gd"\nfunc _ready():\n _enemy_scene = load("res://scenes/Tank/Enemy.tscn")\nfunc _is_pos_on_nav_mesh(_pos: Vector2) -> bool: return true\nfunc _is_pos_safe(_pos: Vector2) -> bool: return true\n'
	assert(field_probe.reload() == OK)
	var field = field_probe.new()
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	var player_position = Node2D.new()
	field.add_child(player_position)
	player_position.add_to_group("players")
	var near_marker = Marker2D.new()
	near_marker.position = Vector2(100, 0)
	field.add_child(near_marker)
	var far_marker = Marker2D.new()
	far_marker.position = Vector2(1500, 100)
	field.add_child(far_marker)
	field._spawn_points = [near_marker, far_marker]
	var polygon = NavigationPolygon.new()
	polygon.vertices = PackedVector2Array([Vector2(-2000, -2000), Vector2(2000, -2000), Vector2(2000, 2000), Vector2(-2000, 2000)])
	polygon.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region = NavigationRegion2D.new()
	region.process_mode = Node.PROCESS_MODE_ALWAYS
	region.navigation_polygon = polygon
	field.add_child(region)
	for frame in range(12):
		await physics_frame
		await process_frame
		if NavigationServer2D.map_get_iteration_id(field.get_world_2d().get_navigation_map()) > 0: break
	assert(NavigationServer2D.map_get_iteration_id(field.get_world_2d().get_navigation_map()) > 0)
	seed(734)
	assert(not field._is_spawn_far_from_players(Vector2(599, 0)))
	assert(field._is_spawn_far_from_players(Vector2(600, 0)))
	assert(field._get_safe_spawn_pos(near_marker.position) == Vector2.ZERO)
	for attempt in range(20):
		assert(field._spawn_from_resource("res://resources/enemies/enemy_light.tres"))
		var enemies = get_nodes_in_group("enemies")
		assert(enemies.size() == 1)
		var enemy = enemies[0]
		assert(enemy.position.distance_to(far_marker.position) <= field.SPAWN_SPREAD_RADIUS)
		assert(enemy.position.distance_to(player_position.position) >= field.MIN_ENEMY_SPAWN_DISTANCE)
		enemy.free()
	for attempt in range(100):
		var candidate = field._get_safe_spawn_pos(Vector2(600, 0))
		assert(candidate == Vector2.ZERO or candidate.distance_to(player_position.position) >= field.MIN_ENEMY_SPAWN_DISTANCE)
		var fallback = field._get_fallback_spawn_pos()
		assert(fallback != Vector2.ZERO and field._is_spawn_far_from_players(fallback))
	field._spawn_points = [near_marker]
	for attempt in range(50):
		var fallback = field._get_fallback_spawn_pos()
		assert(fallback != Vector2.ZERO and field._is_spawn_far_from_players(fallback))
	player_position.position = far_marker.position
	assert(field._get_safe_spawn_pos(far_marker.position) == Vector2.ZERO)
	player_position.free()
	print("PASS: nearby marker is skipped, jitter and both fallback paths keep 600 units from the player, movement blocks the newly approached marker")

	field._special_waves = ["ammo_crisis", "rifled_barrels"]
	field._wave_in_progress = true
	seed(2026)
	var blanks = 0
	for attempt in range(10000):
		if field.should_fire_blank_round(): blanks += 1
	assert(blanks > 1850 and blanks < 2150)
	var blank_seed = -1
	var live_seed = -1
	for value in range(100):
		seed(value)
		if field.should_fire_blank_round(): blank_seed = value
		else: live_seed = value
	assert(blank_seed >= 0 and live_seed >= 0)
	var player = load("res://scenes/Tank/Player.tscn").instantiate()
	field.add_child(player)
	for ammo in range(6):
		player._type_bullet = ammo
		for blank in [false, true]:
			player._shoot_timer.stop()
			seed(blank_seed if blank else live_seed)
			player.fire_touch()
			var bullets = player_bullets(field)
			assert(bullets.size() == (0 if blank else 1))
			assert(not player._shoot_timer.is_stopped())
			assert(is_equal_approx(player._shoot_timer.wait_time, player._get_reload_time() * player._base_rof_mult))
			var effect = player.get_node("BlankShotAnimation" if blank else "ShotAnimation")
			assert(effect.animation == ("Blank" if blank else "Fire") and effect.is_playing())
			player.fire_touch()
			assert(player_bullets(field).size() == bullets.size(), "Cooldown must block another attempt, including after a blank")
			for bullet in bullets: bullet.free()
	field._wave_in_progress = false
	assert(not field.should_fire_blank_round())
	assert(field.get_enemy_range_multiplier() == 1.0)
	player._shoot_timer.stop()
	seed(blank_seed)
	player.fire_touch()
	assert(player_bullets(field).size() == 1)
	for bullet in player_bullets(field): bullet.free()
	print("PASS: blank rate is ", blanks, "/10000; all six ammo types use smoke for blanks and flash for live shots, preserve reload, and create no projectile on a blank; effects end between waves")

	for type in ["light", "medium", "heavy", "stationary", "triple", "scout", "defender"]:
		var enemy = load("res://scenes/Tank/" + ("BossDefender" if type == "defender" else "Enemy") + ".tscn").instantiate()
		enemy.enemy_data = load("res://resources/enemies/enemy_" + type + ".tres")
		field.add_child(enemy)
		enemy.position = Vector2(3000, 0)
		for active in [false, true]:
			field._wave_in_progress = active
			var multiplier = 1.2 if active else 1.0
			assert(is_equal_approx(enemy._get_attack_range(), enemy.enemy_data.attack_range * multiplier))
			enemy._shoot_timer.stop()
			enemy._fire_at_pos(enemy.position + Vector2(1000, 0))
			var bullets = enemy_bullets(field)
			assert(bullets.size() == (3 if type == "triple" else 1))
			var original_range = enemy.enemy_data.attack_range if type == "defender" else (300.0 if type == "triple" else (1000.0 if type == "stationary" else 650.0))
			for bullet in bullets:
				assert(is_equal_approx(bullet._max_range, original_range * multiplier))
				bullet.free()
		# The AI must actually fire from the extra 20%, not just expose a changed stat.
		if type == "light":
			player.position = enemy.position + Vector2(enemy.enemy_data.attack_range * 1.1, 0)
			enemy._player = player
			enemy._target_in_sight = true
			for active in [false, true]:
				field._wave_in_progress = active
				enemy._shoot_timer.stop()
				enemy._check_and_fire()
				assert(enemy_bullets(field).size() == (1 if active else 0))
				for bullet in enemy_bullets(field): bullet.free()
		enemy.free()
	var kamikaze_probe = GDScript.new()
	kamikaze_probe.source_code = 'extends "res://scripts/Tank/KamikazeEnemy.gd"\nvar explosion_radius: float = 0\nfunc _spawn_explosion_damage(radius: float, _damage_value: int): explosion_radius = radius\n'
	assert(kamikaze_probe.reload() == OK)
	field._wave_in_progress = true
	for full in [false, true]:
		var kamikaze = load("res://scenes/Tank/KamikazeEnemy.tscn").instantiate()
		kamikaze.set_script(kamikaze_probe)
		field.add_child(kamikaze)
		assert(kamikaze._get_range_multiplier() == 1.0 and kamikaze._get_attack_range() == 100.0)
		kamikaze.explode(full)
		assert(kamikaze.explosion_radius == (280.0 if full else 165.0))
	print("PASS: enemy engagement and real projectile ranges increase exactly 20%, triple shots and defenders included; kamikaze trigger/explosion radii unchanged")
	field.free()
	var campaign_player = load("res://scenes/Tank/Player.tscn").instantiate()
	root.add_child(campaign_player)
	campaign_player.set_physics_process(false)
	seed(blank_seed)
	campaign_player.fire_touch()
	assert(player_bullets(root).size() == 1)
	for bullet in player_bullets(root): bullet.free()
	campaign_player.free()
	print("PASS: campaign player has no blank-shot penalty")
	quit()
