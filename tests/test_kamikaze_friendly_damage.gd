extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	root.get_node("SaveManager").set_script(save_probe)
	var endless_probe = GDScript.new()
	endless_probe.source_code = 'extends "res://scripts/EndlessMode.gd"\nfunc _ready(): pass\n'
	assert(endless_probe.reload() == OK)
	var target_probe = GDScript.new()
	target_probe.source_code = 'extends StaticBody2D\nvar received: int = 0\nfunc take_damage(amount: int): received += amount\n'
	assert(target_probe.reload() == OK)
	for endless in [false, true]:
		for full_explosion in [false, true]:
			var field = endless_probe.new() if endless else Node2D.new()
			root.add_child(field)
			var kamikaze = load("res://scenes/Tank/KamikazeEnemy.tscn").instantiate()
			field.add_child(kamikaze)
			kamikaze.set_physics_process(false)
			assert(is_instance_valid(kamikaze._endless_terrain_controller) == endless)
			var targets: Array = []
			for group in ["enemies", "players", "neutral", "enemy_installations"]:
				var target = target_probe.new()
				target.collision_layer = 1
				target.collision_mask = 0
				for offset in [-3, 3]:
					var collision = CollisionShape2D.new()
					var shape = CircleShape2D.new()
					shape.radius = 8
					collision.shape = shape
					collision.position.x = offset
					target.add_child(collision)
				field.add_child(target)
				target.position = Vector2(30 + 30 * targets.size(), 0)
				target.add_to_group(group)
				targets.append(target)
			await physics_frame
			await process_frame
			kamikaze.explode(full_explosion)
			var damage = 50 if full_explosion else 25
			assert(targets[0].received == damage * (2 if endless else 1))
			assert(targets[1].received == damage)
			assert(targets[2].received == damage)
			assert(targets[3].received == damage * (2 if endless else 1))
			print("PASS: ", "endless" if endless else "campaign", " ", "full" if full_explosion else "death", " explosion; allies=", targets[0].received, ", player=", targets[1].received, "; multiple colliders hit only once")
			field.queue_free()
			await process_frame
	quit()
