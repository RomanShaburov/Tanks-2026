extends SceneTree

var save: Node
var campaign_script: GDScript
var endless_script: GDScript

func _initialize():
	call_deferred("run")

func make_battle(endless: bool, level: int = 2) -> Node2D:
	var field = (endless_script if endless else campaign_script).new()
	field.current_level = level
	var player = load("res://scenes/Tank/Player.tscn").instantiate()
	player.name = "PlayerTank"
	field.add_child(player)
	root.add_child(field)
	player.set_physics_process(false)
	field._connect_player_lives()
	return field

func persisted() -> Dictionary:
	return save._read_save_file(save.test_path)

func run():
	save = root.get_node("SaveManager")
	var writer_probe = GDScript.new()
	writer_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nvar writes: Array = []\nvar attempts: int = 0\nvar settings_writes: int = 0\nvar fail_write: bool = false\nvar test_path: String\nfunc _write_save_file(_path: String, data: Dictionary) -> bool:\n attempts += 1\n if fail_write: return false\n var ok = super._write_save_file(test_path, data)\n if ok: writes.append(data.duplicate(true))\n return ok\nfunc _load_save_file(_path: String): return super._load_save_file(test_path)\nfunc save_settings(): settings_writes += 1\n'
	assert(writer_probe.reload() == OK)
	save.set_script(writer_probe)
	save.test_path = ProjectSettings.globalize_path("res://../builds/save-checkpoint-tests/savegame.json").simplify_path()
	assert(DirAccess.make_dir_recursive_absolute(save.test_path.get_base_dir()) == OK)
	await process_frame
	save.save_data.money = 1000
	save.save_game()
	save.writes.clear()

	campaign_script = GDScript.new()
	campaign_script.source_code = 'extends "res://scripts/Field.gd"\nfunc _ready(): pass\n'
	assert(campaign_script.reload() == OK)
	endless_script = GDScript.new()
	endless_script.source_code = 'extends "res://scripts/EndlessMode.gd"\nvar enemies_left: int = 0\nfunc _ready():\n _spawn_timer = Timer.new()\n add_child(_spawn_timer)\nfunc _count_all_enemies() -> int: return enemies_left\nfunc _start_next_wave(): pass\n'
	assert(endless_script.reload() == OK)

	# Existing menu transactions must still write immediately, once per batch.
	var shop_probe = GDScript.new()
	shop_probe.source_code = 'extends "res://scripts/MenuScripts/Shop.gd"\nfunc _ready(): pass\nfunc update_ui(): pass\n'
	assert(shop_probe.reload() == OK)
	var shop = shop_probe.new()
	root.add_child(shop)
	shop.money = 1000
	shop._handle_buy("bodies", 0, 100, "body_type")
	assert(save.writes.size() == 1 and persisted().money == 900)
	assert(save.is_purchased("bodies", 0) and persisted().player_stats.body_type == 0)
	save.writes.clear()
	shop.ammo_loadout_slots = [2, 0, 1]
	shop.current_ammo_idx = 0
	shop._on_equip_to_slot(0)
	assert(save.writes.size() == 1)
	assert(persisted().player_stats.ammo_slot_0 == 0 and persisted().player_stats.ammo_slot_1 == 2)
	shop.free()
	save.writes.clear()
	save.set_player_stat("ammo_type", 1)
	assert(save.writes.size() == 1 and persisted().player_stats.ammo_type == 1)
	var settings_count: int = save.settings_writes
	save.set_setting("game", "aim_assist", false)
	assert(save.settings_writes == settings_count + 1 and not save.get_setting("game", "aim_assist", true))
	print("PASS: shop purchase/equipment swaps and menu progress still save immediately; settings still use their independent save path")

	var field = make_battle(false, 19)
	var player = field.get_node("PlayerTank")
	save.writes.clear()
	var original_money: int = player.get_money()
	for event in range(20):
		player.add_money(10)
		root.get_node("AchievementManager").report("enemy_killed")
	player._on_ammo_selected(2)
	assert(save.writes.is_empty() and persisted().money == original_money)
	var live_data: Dictionary = save.save_data.duplicate(true)
	save.load_game()
	assert(save.save_data == live_data, "Loading must not overwrite live, unsaved achievements")
	field._show_game_over_screen(true)
	assert(save.writes.size() == 1)
	assert(persisted().money == original_money + 200 and persisted().unlocked_levels >= 20)
	assert("level19_light_hull" in persisted().achievements_unlocked)
	assert(persisted().player_stats.ammo_type == 2)
	paused = false
	field.free()
	assert(save.writes.size() == 1 and not save._is_gameplay_save_active())
	print("PASS: campaign kill/money/ammo events make zero writes; victory writes once after currency, unlocks and mission achievements; exit adds no duplicate")

	field = make_battle(true)
	player = field.get_node("PlayerTank")
	save.writes.clear()
	original_money = player.get_money()
	field.wave_number = 9
	field._wave_in_progress = true
	player.add_money(25)
	field._spawn_timer.start()
	field._check_wave_cleared()
	assert(save.writes.is_empty())
	field._spawn_timer.stop()
	field.enemies_left = 1
	field._check_wave_cleared()
	assert(save.writes.is_empty())
	field.enemies_left = 0
	field._check_wave_cleared()
	assert(save.writes.size() == 1 and persisted().money == original_money + 25 + 185)
	field._check_wave_cleared()
	assert(save.writes.size() == 1)
	field.wave_number = 10
	field._wave_in_progress = true
	player.add_money(15)
	field._check_wave_cleared()
	assert(save.writes.size() == 2 and "wave_10" in persisted().achievements_unlocked)
	assert(persisted().money == original_money + 25 + 185 + 15 + 200)
	field.wave_number = 11
	field._wave_in_progress = true
	player.add_money(77)
	var exit_money = player.get_money()
	player.free()
	field.free()
	assert(save.writes.size() == 3 and persisted().money == exit_money)
	assert(not save._is_gameplay_save_active())
	print("PASS: only a cleared endless wave writes, includes its reward and wave achievement; unfinished-wave exit retains money after the player was already freed")

	for endless in [false, true]:
		field = make_battle(endless)
		player = field.get_node("PlayerTank")
		save.writes.clear()
		player.add_money(31)
		var defeat_money = player.get_money()
		player._lives = 1
		player._is_invulnerable = false
		if player._invul_tween: player._invul_tween.kill()
		player.take_damage(99999)
		assert(paused and save.writes.size() == 1 and persisted().money == defeat_money)
		paused = false
		field.free()
		assert(save.writes.size() == 1)
	print("PASS: campaign/endless defeat saves partial earnings once, without another write when leaving the defeat screen")

	field = make_battle(true)
	player = field.get_node("PlayerTank")
	save.writes.clear()
	save.begin_save_batch()
	player.add_money(5)
	save.checkpoint_gameplay_progress()
	assert(save.writes.is_empty())
	save.end_save_batch()
	assert(save.writes.size() == 1)
	save.fail_write = true
	player.add_money(9)
	var attempts: int = save.attempts
	save.checkpoint_gameplay_progress()
	assert(save.attempts == attempts + 1 and save._save_pending)
	player.add_money(11)
	assert(save.attempts == attempts + 1, "A failed checkpoint must not trigger writes on every following kill")
	save.fail_write = false
	save.checkpoint_gameplay_progress()
	assert(not save._save_pending and persisted().money == player.get_money())
	player.add_money(13)
	var close_money = player.get_money()
	save.writes.clear()
	save._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert(save.writes.size() == 1 and persisted().money == close_money)
	field.free()
	assert(save.writes.size() == 1)
	assert(save._read_save_file(save.test_path + ".bak") != null)
	print("PASS: nested batches retain checkpoint requests; failed saves retry at the next boundary; application close saves once; atomic backup remains valid")
	quit()
