extends SceneTree

var bullet_scene: PackedScene
var enemy_probe: GDScript
var world: Node2D

func _initialize():
	call_deferred("run")

func make_bullet(type: int = 4):
	var bullet = bullet_scene.instantiate()
	world.add_child(bullet)
	bullet.set_physics_process(false)
	bullet.init(type, true, 26)
	return bullet

func make_target(position: Vector2 = Vector2.ZERO):
	var target = enemy_probe.new()
	target.position = position
	target.collision_layer = 1
	target.collision_mask = 0
	var collision = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 15
	collision.shape = shape
	target.add_child(collision)
	world.add_child(target)
	target.set_physics_process(false)
	return target

func run():
	world = Node2D.new()
	root.add_child(world)
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	var save = root.get_node("SaveManager")
	save.set_script(save_probe)
	enemy_probe = GDScript.new()
	enemy_probe.source_code = 'extends "res://scripts/Tank/Enemy.gd"\nvar hits: int = 0\nvar received: int = 0\nvar die_on_hit: bool = false\nfunc _ready(): pass\nfunc take_damage(amount: int):\n hits += 1\n received += amount\n if die_on_hit: queue_free()\n'
	assert(enemy_probe.reload() == OK)
	bullet_scene = load("res://scenes/Tank/Bullet.tscn")
	var targets: Array = []
	for index in range(4): targets.append(make_target())
	seed(9514)
	var third_hits = 0
	for shot in range(2000):
		for target in targets:
			target.hits = 0
			target.received = 0
		var bullet = make_bullet()
		bullet._on_body_entered(targets[0])
		assert(not bullet.is_queued_for_deletion())
		bullet._on_body_entered(targets[0])
		assert(targets[0].hits == 1)
		bullet._on_body_entered(targets[1])
		var survived = not bullet.is_queued_for_deletion()
		bullet._on_body_entered(targets[1])
		assert((not bullet.is_queued_for_deletion()) == survived, "Duplicate callbacks must not reroll the chance")
		bullet._on_body_entered(targets[2])
		bullet._on_body_entered(targets[3])
		assert(targets[0].received == 26 and targets[1].received == 26)
		assert(targets[2].received == (26 if survived else 0))
		assert(targets[3].received == 0 and bullet.is_queued_for_deletion())
		if survived: third_hits += 1
		assert(bullet._max_range == 1100 and bullet._bullet_speed == 8)
		bullet.free()
	assert(third_hits > 920 and third_hits < 1080)
	print("PASS: ", third_hits, "/2000 shots hit a third tank; first two always take full damage, fourth never does, and duplicate callbacks cannot reroll")
	for target in targets: target.free()
	var success_seed = -1
	var failure_seed = -1
	for value in range(100):
		seed(value)
		if randf() < 0.5: success_seed = value
		else: failure_seed = value
	assert(success_seed >= 0 and failure_seed >= 0)
	# A successful extra penetration still stops at a wall.
	targets = [make_target(), make_target(), make_target()]
	var bullet = make_bullet()
	seed(success_seed)
	bullet._on_body_entered(targets[0])
	bullet._on_body_entered(targets[1])
	assert(not bullet.is_queued_for_deletion())
	var wall = StaticBody2D.new()
	world.add_child(wall)
	bullet._on_body_entered(wall)
	bullet._on_body_entered(targets[2])
	assert(bullet.is_queued_for_deletion() and targets[2].hits == 0)
	bullet.free()
	wall.free()
	for target in targets: target.free()
	# Three kills count as one double-kill shot for existing achievements.
	targets = [make_target(), make_target(), make_target()]
	for target in targets: target.die_on_hit = true
	bullet = make_bullet()
	seed(success_seed)
	for target in targets: bullet._on_body_entered(target)
	assert(bullet._bops_kills_this_shot == 3)
	assert(save.save_data.achievements.bops_double_5 == 1 and save.save_data.achievements.bops_double_15 == 1)
	bullet.free()
	for target in targets: target.free()
	print("PASS: walls still block the shot; a triple kill reports the existing double-kill achievement event only once")
	# Confirm the same behavior through actual Area2D/physics collisions.
	for continued in [false, true]:
		targets = []
		for index in range(4): targets.append(make_target(Vector2(120 + index * 120, 250)))
		bullet = make_bullet()
		bullet.global_position = Vector2(0, 250)
		bullet.rotation = PI / 2
		bullet._velocity = Vector2.RIGHT
		seed(success_seed if continued else failure_seed)
		bullet.set_physics_process(true)
		await create_timer(1.3).timeout
		assert(targets[0].hits == 1 and targets[1].hits == 1)
		assert(targets[2].hits == (1 if continued else 0) and targets[3].hits == 0)
		for target in targets: target.free()
		if is_instance_valid(bullet): bullet.free()
	print("PASS: real moving projectiles hit exactly two or three aligned tanks according to the roll")
	world.free()
	quit()
