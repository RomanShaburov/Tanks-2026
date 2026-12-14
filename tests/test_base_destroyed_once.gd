extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var probe = GDScript.new()
	probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(probe.reload() == OK)
	var save = root.get_node("SaveManager")
	save.set_script(probe)
	save.current_level = 23
	assert(change_scene_to_file("res://scenes/Levels/Level_23.tscn") == OK)
	while current_scene == null: await process_frame
	var field = current_scene
	field.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	await process_frame
	var hud = get_first_node_in_group("hud")
	var player = get_first_node_in_group("players")
	var base1 = field.get_node("EnemyBase1")
	var base2 = field.get_node("EnemyBase2")
	base1._threshold_50_triggered = true
	base2._threshold_50_triggered = true
	var initial_money = player.get_money()
	save.save_data.achievements["bases_20"] = 0
	save.save_data.achievements_unlocked.erase("bases_20")
	assert(hud._basesLabel.text == "0/2")
	base1._hp = 100
	for body_first in [true, false]:
		var nonlethal = load("res://scenes/Tank/Bullet.tscn").instantiate()
		field.add_child(nonlethal)
		nonlethal.init(4, true, 26)
		if body_first:
			nonlethal._on_body_entered(base1._base_body)
			base1._on_bullet_entered(nonlethal)
		else:
			base1._on_bullet_entered(nonlethal)
			nonlethal._on_body_entered(base1._base_body)
		assert(base1._hp == (74 if body_first else 48), "A single projectile must apply damage once in either callback order")
		assert(hud._basesLabel.text == "0/2" and player.get_money() == initial_money)
	base1._hp = 10
	var bullet = load("res://scenes/Tank/Bullet.tscn").instantiate()
	field.add_child(bullet)
	bullet.init(4, true, 26)
	# A base has an outer Area2D and an inner StaticBody2D. Both can report one impact.
	bullet._on_body_entered(base1._base_body)
	base1._on_bullet_entered(bullet)
	print("First base: counter=", hud._basesLabel.text, "; money gained=", player.get_money() - initial_money)
	assert(hud._basesLabel.text == "1/2" and not base2.is_queued_for_deletion())
	assert(player.get_money() == initial_money + 200)
	assert(save.save_data.achievements.bases_20 == 1)
	# Further damage and re-entrant destruction cannot emit another reward/event.
	base1.take_damage(99999)
	base1._destroy()
	assert(hud._basesLabel.text == "1/2" and player.get_money() == initial_money + 200)
	base2.base_state.connect(func(_type): base2._destroy())
	base2.take_damage(99999)
	base2.take_damage(99999)
	assert(hud._basesLabel.text == "2/2" and player.get_money() == initial_money + 400)
	assert(save.save_data.achievements.bases_20 == 2)
	print("PASS: two enemy bases advance the HUD 0/2 -> 1/2 -> 2/2; each rewards once despite duplicate collision callbacks, repeated damage and re-entrant destruction")
	field.queue_free()
	await process_frame
	quit()
