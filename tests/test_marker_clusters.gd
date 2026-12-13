extends SceneTree

func _initialize():
	call_deferred("run")

func marker(point: Vector2, scale_factor: float = 1.0) -> Dictionary:
	return {"position": point, "direction": Vector2.RIGHT, "scale": scale_factor, "count": 1}

func run():
	var clusters = load("res://scripts/MarkerClusters.gd")
	assert(clusters.build([], 80).is_empty())
	var pair = [marker(Vector2(100, 100)), marker(Vector2(120, 100))]
	assert(clusters.build(pair, 80) == pair)
	var trio = pair + [marker(Vector2(140, 100))]
	var result = clusters.build(trio, 80)
	assert(result.size() == 1 and result[0].count == 3)
	assert(result[0].position == Vector2(120, 100))
	var separated = trio + [marker(Vector2(500, 100)), marker(Vector2(520, 100))]
	result = clusters.build(separated, 80)
	assert(result.size() == 3 and result[0].count == 3 and result[1].count == 1 and result[2].count == 1)
	# Adjacent spatial cells must not split a close group.
	result = clusters.build([marker(Vector2(79, 79)), marker(Vector2(81, 79)), marker(Vector2(81, 81))], 80)
	assert(result.size() == 1 and result[0].count == 3)
	# A dense chain around the border must not become one marker at screen center.
	var ring: Array = []
	for x in range(80, 1201, 25):
		ring.append(marker(Vector2(x, 80)))
		ring.append(marker(Vector2(x, 640)))
	for y in range(105, 640, 25):
		ring.append(marker(Vector2(80, y)))
		ring.append(marker(Vector2(1200, y)))
	result = clusters.build(ring, 80)
	assert(result.size() > 10)
	var total_count = 0
	var original_sum = Vector2.ZERO
	var clustered_sum = Vector2.ZERO
	for item in ring: original_sum += item.position
	for item in result:
		total_count += item.count
		clustered_sum += item.position * item.count
		assert(item.position.x <= 160 or item.position.x >= 1120 or item.position.y <= 160 or item.position.y >= 560)
	assert(total_count == ring.size() and clustered_sum.is_equal_approx(original_sum))
	print("PASS: threshold of three, exact centroid/count, separate pairs, grid boundaries and compact groups without perimeter chains")

	var hud_probe = GDScript.new()
	hud_probe.source_code = 'extends "res://scripts/HUD.gd"\nvar drawn: Array = []\nfunc _ready(): pass\nfunc _process(_delta): pass\nfunc _draw_marker_data(data: Dictionary, color: Color, icon: Texture2D, pulse: bool):\n drawn.append({"data": data, "color": color, "icon": icon, "pulse": pulse})\n'
	assert(hud_probe.reload() == OK)
	var hud = hud_probe.new()
	root.add_child(hud)
	var player = Node2D.new()
	root.add_child(player)
	hud._player = player
	var screen_size = root.get_visible_rect().size
	var center = screen_size * 0.5
	var enemy_probe = GDScript.new()
	enemy_probe.source_code = 'extends Node2D\nvar _type_enemy: int = 1\n'
	assert(enemy_probe.reload() == OK)
	var enemies: Array = []
	for offset in [-10, 0, 10]:
		var enemy = enemy_probe.new()
		root.add_child(enemy)
		enemy.global_position = center + Vector2(screen_size.x, offset)
		enemy.add_to_group("enemies")
		enemies.append(enemy)
	var visible_enemy = enemy_probe.new()
	root.add_child(visible_enemy)
	visible_enemy.global_position = center
	visible_enemy.add_to_group("enemies")
	var boss = enemy_probe.new()
	root.add_child(boss)
	boss._type_enemy = 5
	boss.global_position = enemies[0].global_position
	boss.add_to_group("enemies")
	hud._on_marker_overlay_draw()
	assert(hud.drawn.size() == 2)
	assert(hud.drawn[0].data.count == 3 and hud.drawn[0].icon == hud._marker_icons.enemy)
	assert(hud.drawn[1].data.count == 1 and hud.drawn[1].icon == hud._marker_icons.boss)
	var centroid = Vector2.ZERO
	var rect = Rect2(Vector2.ZERO, screen_size)
	for enemy in enemies:
		centroid += hud._get_marker_data(enemy.global_position, rect, 1.0, Transform2D.IDENTITY).position
	assert(hud.drawn[0].data.position.is_equal_approx(centroid / 3.0))
	# Entering the viewport immediately removes a tank from the group count.
	enemies[0].global_position = center
	hud.drawn.clear()
	hud._on_marker_overlay_draw()
	assert(hud.drawn.size() == 3)
	for item in hud.drawn: assert(item.data.count == 1)
	# Pending deletion must not be counted.
	enemies[0].global_position = enemies[1].global_position
	enemies[0].queue_free()
	hud.drawn.clear()
	hud._on_marker_overlay_draw()
	assert(hud.drawn.size() == 3)
	for item in hud.drawn: assert(item.data.count == 1)
	# Two close bases and two bosses retain their individual markers.
	var base_probe = GDScript.new()
	base_probe.source_code = 'extends Node2D\nvar type_base: int = 1\n'
	assert(base_probe.reload() == OK)
	var bases: Array = []
	for offset in [0, 5]:
		var base = base_probe.new()
		root.add_child(base)
		base.global_position = center + Vector2(screen_size.x, offset)
		base.add_to_group("bases")
		bases.append(base)
	var second_boss = enemy_probe.new()
	root.add_child(second_boss)
	second_boss._type_enemy = 5
	second_boss.global_position = boss.global_position
	second_boss.add_to_group("enemies")
	hud._show_base_markers = true
	hud._base_under_attack = true
	hud._player_base_pos = center - Vector2(screen_size.x, 0)
	hud.drawn.clear()
	hud._on_marker_overlay_draw()
	assert(hud.drawn.size() == 5)
	var base_count = 0
	var boss_count = 0
	var warning_count = 0
	for item in hud.drawn:
		assert(item.data.count == 1)
		if item.icon == hud._marker_icons.base: base_count += 1
		if item.icon == hud._marker_icons.boss: boss_count += 1
		if item.icon == hud._marker_icons.warning:
			warning_count += 1
			assert(item.pulse)
	assert(base_count == 2 and boss_count == 2 and warning_count == 1)
	print("PASS: HUD counts only offscreen ordinary tanks, updates after movement/deletion, and keeps bosses and bases separate")
	for enemy in enemies:
		if not enemy.is_queued_for_deletion(): enemy.free()
	for base in bases: base.free()
	visible_enemy.free()
	boss.free()
	second_boss.free()
	player.free()
	hud.free()
	quit()
