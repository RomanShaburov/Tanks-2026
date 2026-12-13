extends "res://scripts/Field.gd"

const WAVE_RULES = preload("res://scripts/Levels/EndlessWaveRules.gd")
var _special_waves: Array = []
var _last_special_waves: Array = []
var _special_wave_number: int = -1
var _wave_intro: CanvasLayer
var _intro_paused_tree: bool = false
var _intro_music_process_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
var _terrain_tilemap: TileMapLayer
var _terrain_revision: int = 0

const BASE_WAVE_POINTS := 100.0
const WAVE_POINTS_GROWTH := 25.0
const SPAWN_TICK_INTERVAL := 1.0
const MAX_FAILED_SPAWN_TICKS := 6
const MIN_ENEMY_SPAWN_DISTANCE := 600.0
const SPAWN_SPREAD_RADIUS := 150.0
const BLANK_ROUND_CHANCE := 0.2
var _failed_spawn_ticks: int = 0
const INTERMISSION_TIME := 6.0
const BOSS_WAVE_INTERVAL := 5
const WAVE_MONEY_BASE := 50
const WAVE_MONEY_PER_WAVE := 15

const ENEMY_POOL := [
	{"res": "res://resources/enemies/enemy_light.tres", "cost": 10.0, "min_wave": 1},
	{"res": "res://resources/enemies/enemy_medium.tres", "cost": 16.0, "min_wave": 1},
	{"res": "res://resources/enemies/enemy_heavy.tres", "cost": 28.0, "min_wave": 3},
	{"res": "res://resources/enemies/enemy_triple.tres", "cost": 32.0, "min_wave": 4},
	{"res": "res://resources/enemies/enemy_scout.tres", "cost": 24.0, "min_wave": 6},
	{"res": "res://resources/enemies/enemy_kamikaze.tres", "cost": 25.0, "min_wave": 8},
	{"res": "res://resources/enemies/enemy_defender.tres", "cost": 50.0, "min_wave": 10},
]

const REGULAR_MAPS := [
	"res://scenes/Levels/EndlessMode/RegularWaves/SpringMap1.tscn",
	"res://scenes/Levels/EndlessMode/RegularWaves/SummerMap1.tscn",
	"res://scenes/Levels/EndlessMode/RegularWaves/WinterMap1.tscn",
	"res://scenes/Levels/EndlessMode/RegularWaves/PostSummerMap1.tscn"
]

const BOSS_MAPS := [
	"res://scenes/Levels/EndlessMode/BossWaves/BossMap1.tscn",
	"res://scenes/Levels/EndlessMode/BossWaves/BossMap2.tscn",
	"res://scenes/Levels/EndlessMode/BossWaves/BossMap3.tscn",
	"res://scenes/Levels/EndlessMode/BossWaves/BossMap4.tscn",
	"res://scenes/Levels/EndlessMode/BossWaves/BossMap5.tscn"
]

var wave_number: int = 0
var _last_regular_map: String = ""
var _last_boss_map: String = ""
var _wave_points_left: float = 0.0
var _wave_in_progress: bool = false
var _spawn_points: Array = []
var _spawn_timer: Timer
var _wave_check_timer: Timer
var _enemy_scene: PackedScene
var _current_map_node: Node2D = null
var _transition_overlay: ColorRect
var _transition_tween: Tween

func _ready():
	_setup_transition_overlay()
	if SaveManager:
		SaveManager.current_level = 99
	current_level = 99

	_musicPlayer = get_node_or_null("MusicPlayer")
	if _musicPlayer != null:
		_musicPlayer.bus = "Music"

	get_tree().node_added.connect(_on_node_added)

	_pauseScene = load("res://scenes/MenuScenes/PauseScreen.tscn")
	call_deferred("_connect_player_lives")

	_enemy_scene = load("res://scenes/Tank/Enemy.tscn")

	_spawn_timer = Timer.new()
	_spawn_timer.wait_time = SPAWN_TICK_INTERVAL
	add_child(_spawn_timer)
	_spawn_timer.timeout.connect(_on_spawn_tick)

	_wave_check_timer = Timer.new()
	_wave_check_timer.wait_time = 1.0
	_wave_check_timer.autostart = true
	add_child(_wave_check_timer)
	_wave_check_timer.timeout.connect(_check_wave_cleared)

	_start_next_wave()

func _start_next_wave():
	_special_waves = []
	_terrain_revision += 1
	wave_number += 1

	var is_boss_wave = (wave_number % BOSS_WAVE_INTERVAL == 0)
	var was_boss_wave = ((wave_number - 1) % BOSS_WAVE_INTERVAL == 0 and wave_number > 1)

	if wave_number == 1 or is_boss_wave or was_boss_wave:
		_switch_to_random_map()
	else:
		_begin_wave_logic()

func _switch_to_random_map():
	if wave_number % BOSS_WAVE_INTERVAL == 0:
		_last_boss_map = _pick_without_repeat(BOSS_MAPS, _last_boss_map)
		_load_map(_last_boss_map)
	else:
		_last_regular_map = _pick_without_repeat(REGULAR_MAPS, _last_regular_map)
		_load_map(_last_regular_map)

func _pick_without_repeat(pool: Array, last: String) -> String:
	var options = pool.filter(func(p): return p != last)
	if options.is_empty():
		options = pool
	return options[randi() % options.size()]

func _load_map(path: String):
	# The first frame is already covered; later maps fade out the existing field.
	if _current_map_node:
		await _fade_screen(true)
	# Draw the opaque cover before synchronous resource loading can block a frame.
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var map_scene = load(path) as PackedScene
	if not map_scene:
		push_error("Unable to load endless map: " + path)
		await _fade_screen(false)
		return
	if _current_map_node:
		_current_map_node.queue_free()
		_current_map_node = null

	_current_map_node = map_scene.instantiate()
	var container = get_node_or_null("MapContainer")
	if container:
		container.add_child(_current_map_node)
	else:
		add_child(_current_map_node)
		move_child(_current_map_node, 0)

	_terrain_tilemap = _current_map_node.get_node_or_null("TileMapLayer") as TileMapLayer
	_terrain_revision += 1
	_spawn_points.clear()
	var spawn_root = _current_map_node.get_node_or_null("EnemySpawnPoints")
	if spawn_root:
		_spawn_points = spawn_root.get_children()

	var player = get_tree().get_first_node_in_group("players")
	if player:
		var cam = player.get_node_or_null("Camera2D")
		if cam:
			cam.limit_right = _current_map_node.get("limit_right") if "limit_right" in _current_map_node else 3967
			cam.limit_bottom = _current_map_node.get("limit_bottom") if "limit_bottom" in _current_map_node else 3044

		var start_pos = _current_map_node.get_node_or_null("PlayerStart")
		if start_pos:
			player.global_position = start_pos.global_position
			player._start_position = start_pos.global_position
		if cam:
			cam.reset_smoothing()
			cam.force_update_scroll()

	# Let TileMaps, navigation and the camera settle underneath the opaque cover.
	await get_tree().physics_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await _fade_screen(false)
	_begin_wave_logic()

func _begin_wave_logic():
	if is_instance_valid(_wave_intro): return
	_spawn_timer.stop()
	_wave_in_progress = false
	_failed_spawn_ticks = 0
	_update_wave_music()

	_wave_points_left = BASE_WAVE_POINTS + (wave_number - 1) * WAVE_POINTS_GROWTH
	var announce := _prepare_special_wave()
	_update_wave_hud()
	if announce:
		_show_special_wave_intro()
	else:
		_start_wave_spawning()

func _start_wave_spawning():
	_wave_in_progress = true
	# Босс уже стоит на своей карте; обычные враги спавнятся, только если на карте есть точки спавна
	_spawn_timer.start()

func _prepare_special_wave() -> bool:
	# Re-loading an arena for a blocked spawn must not re-roll the same wave.
	if _special_wave_number == wave_number: return false
	_special_wave_number = wave_number
	var aim_assist_enabled = bool(SaveManager.get_setting("game", "aim_assist", true)) if SaveManager else true
	_special_waves = WAVE_RULES.choose(wave_number, _last_special_waves, aim_assist_enabled)
	_terrain_revision += 1
	if _special_waves.is_empty(): return false
	_last_special_waves = _special_waves.duplicate()
	return true

func _show_special_wave_intro():
	_wave_intro = preload("res://scripts/MenuScripts/SpecialWaveIntro.gd").new()
	add_child(_wave_intro)
	_wave_intro.show_wave(wave_number, _special_waves)
	_wave_intro.closed.connect(_on_special_wave_intro_closed)
	if is_instance_valid(_musicPlayer):
		_intro_music_process_mode = _musicPlayer.process_mode
		_musicPlayer.process_mode = Node.PROCESS_MODE_ALWAYS
	for player in get_tree().get_nodes_in_group("players"):
		for joystick in [player.get("_joystick"), player.get("_aim")]:
			if is_instance_valid(joystick) and joystick.has_method("_reset_joystick"):
				joystick._active_touch_index = -1
				joystick._is_joystick_active = false
				joystick._reset_joystick()
	_intro_paused_tree = true
	get_tree().paused = true

func _on_special_wave_intro_closed():
	if not _intro_paused_tree: return
	_wave_intro = null
	_restore_intro_pause()
	_start_wave_spawning()

func _restore_intro_pause():
	if not _intro_paused_tree: return
	_intro_paused_tree = false
	get_tree().paused = false
	if is_instance_valid(_musicPlayer):
		_musicPlayer.process_mode = _intro_music_process_mode

func _exit_tree():
	_restore_intro_pause()

func has_soft_ground() -> bool:
	return _wave_in_progress and "soft_ground" in _special_waves

func has_emp_interference() -> bool:
	return _wave_in_progress and "emp_interference" in _special_waves

func has_broken_electronics() -> bool:
	return _wave_in_progress and "broken_electronics" in _special_waves

func should_fire_blank_round() -> bool:
	return _wave_in_progress and "ammo_crisis" in _special_waves and randf() < BLANK_ROUND_CHANCE

func get_enemy_range_multiplier() -> float:
	return 1.2 if _wave_in_progress and "rifled_barrels" in _special_waves else 1.0

func _setup_transition_overlay():
	var canvas = CanvasLayer.new()
	canvas.name = "MapTransition"
	canvas.layer = 90
	add_child(canvas)
	_transition_overlay = ColorRect.new()
	_transition_overlay.name = "FadeOverlay"
	_transition_overlay.color = Color.BLACK
	_transition_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_transition_overlay)

func _fade_screen(out: bool):
	if _transition_tween and _transition_tween.is_running():
		_transition_tween.kill()
	_transition_tween = create_tween()
	_transition_tween.tween_property(_transition_overlay, "color:a", 1.0 if out else 0.0, 0.4)
	await _transition_tween.finished

func _on_spawn_tick():
	if not _wave_in_progress or is_instance_valid(_wave_intro): return
	var navigation_map = get_world_2d().get_navigation_map()
	# Navigation can still be synchronizing after a map change; this is not a failed spawn.
	if not NavigationServer2D.map_get_regions(navigation_map).is_empty() and NavigationServer2D.map_get_iteration_id(navigation_map) == 0:
		return
	if _wave_points_left <= 0 or _spawn_points.is_empty():
		_spawn_timer.stop()
		return

	var candidates = WAVE_RULES.candidates(ENEMY_POOL, wave_number, _wave_points_left)
	if candidates.is_empty():
		_spawn_timer.stop()
		return

	var pick = WAVE_RULES.pick(candidates, _special_waves, wave_number)
	if _spawn_from_resource(pick.res):
		_wave_points_left -= pick.cost
		_failed_spawn_ticks = 0
	else:
		_failed_spawn_ticks += 1
		if _failed_spawn_ticks >= MAX_FAILED_SPAWN_TICKS:
			_failed_spawn_ticks = 0
			# Existing enemies may be occupying spawn areas: let the fight continue.
			if _count_all_enemies() == 0:
				_spawn_timer.stop()
				_wave_in_progress = false
				# Recover automatically on another arena, without advancing or rewarding the wave.
				_switch_to_random_map()

func _spawn_from_resource(path: String) -> bool:
	if _spawn_points.is_empty():
		return false

	var available = _spawn_points.filter(func(marker):
		return is_instance_valid(marker) and not marker.is_queued_for_deletion() and _is_spawn_far_from_players(marker.global_position)
	)
	var pos = Vector2.ZERO
	if not available.is_empty():
		var marker = available[randi() % available.size()]
		pos = _get_safe_spawn_pos(marker.global_position)
	if pos == Vector2.ZERO:
		pos = _get_fallback_spawn_pos()
	if pos == Vector2.ZERO:
		return false

	var data = load(path)
	var scene_to_use = _enemy_scene

	if data and data.get("enemy_type") == 9: # KAMIKAZE
		scene_to_use = load("res://scenes/Tank/KamikazeEnemy.tscn")
	elif data and data.get("enemy_type") == 10: # DEFENDER
		scene_to_use = load("res://scenes/Tank/BossDefender.tscn")

	var enemy = scene_to_use.instantiate()
	enemy.enemy_data = data
	enemy.global_position = pos
	add_child(enemy)
	return true

func _get_fallback_spawn_pos() -> Vector2:
	# Check every marker, including deterministic rings beyond the normal spawn radius.
	var navigation_map = get_world_2d().get_navigation_map()
	for marker in _spawn_points:
		if not is_instance_valid(marker) or marker.is_queued_for_deletion() or not _is_spawn_far_from_players(marker.global_position): continue
		for radius in [0.0, 250.0, 450.0, 650.0]:
			for direction in range(12):
				var candidate = marker.global_position + Vector2.RIGHT.rotated(TAU * direction / 12.0) * radius
				var pos = NavigationServer2D.map_get_closest_point(navigation_map, candidate)
				if pos.distance_to(candidate) > 80.0: continue
				if not _is_spawn_far_from_players(pos): continue
				if _is_pos_on_nav_mesh(pos) and _is_pos_safe(pos): return pos
	# Last resort: search the whole navigable area, avoiding the player and obstacles.
	for attempt in range(40):
		var pos = NavigationServer2D.map_get_random_point(navigation_map, 1, true)
		if pos == Vector2.ZERO: continue
		if not _is_spawn_far_from_players(pos): continue
		if _is_pos_safe(pos): return pos
	return Vector2.ZERO

func _get_safe_spawn_pos(origin: Vector2) -> Vector2:
	if not _is_spawn_far_from_players(origin): return Vector2.ZERO
	for attempts in range(30):
		var angle = randf_range(0, TAU)
		var pos = origin + Vector2(cos(angle), sin(angle)) * randf_range(0, SPAWN_SPREAD_RADIUS)
		if not _is_spawn_far_from_players(pos): continue
		if _is_pos_on_nav_mesh(pos) and _is_pos_safe(pos):
			return pos
	return Vector2.ZERO

func _is_spawn_far_from_players(pos: Vector2) -> bool:
	for player in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(player) or player.is_queued_for_deletion(): continue
		if pos.distance_squared_to(player.global_position) < MIN_ENEMY_SPAWN_DISTANCE * MIN_ENEMY_SPAWN_DISTANCE:
			return false
	return true

func _is_pos_on_nav_mesh(pos: Vector2) -> bool:
	var map = get_world_2d().get_navigation_map()
	var closest_pos = NavigationServer2D.map_get_closest_point(map, pos)
	return pos.distance_to(closest_pos) < 50.0

func _is_pos_safe(pos: Vector2) -> bool:
	var space_state = get_world_2d().direct_space_state
	var shape = CircleShape2D.new()
	shape.radius = 45.0
	var query = PhysicsShapeQueryParameters2D.new()
	query.set_shape(shape)
	query.transform = Transform2D(0, pos)
	var results = space_state.intersect_shape(query)
	for result in results:
		if result.collider is TileMap or result.collider is StaticBody2D or result.collider is CharacterBody2D:
			return false
	return true

func _check_wave_cleared():
	if not _wave_in_progress: return
	if not _spawn_timer.is_stopped(): return
	if _count_all_enemies() > 0: return

	_wave_in_progress = false
	_terrain_revision += 1
	if wave_number % BOSS_WAVE_INTERVAL == 0:
		_reward_boss_life()
	if AchievementManager:
		AchievementManager.report("endless_wave", wave_number)
	var players = get_tree().get_nodes_in_group("players")
	if players.size() > 0 and players[0].has_method("add_money"):
		players[0].add_money(WAVE_MONEY_BASE + wave_number * WAVE_MONEY_PER_WAVE)

	if SaveManager: SaveManager.checkpoint_gameplay_progress()

	get_tree().create_timer(INTERMISSION_TIME, false).timeout.connect(_start_next_wave)

func _update_wave_music():
	var am = get_node_or_null("/root/AudioManager")
	if not _musicPlayer: return

	if wave_number % BOSS_WAVE_INTERVAL == 0:
		# Волна босса: выключаем обычную музыку, включаем музыку босса
		_musicPlayer.stop()
		if am: am.play_boss()
	else:
		# Обычная волна: выключаем музыку босса, включаем обычную
		if am: am.stop()
		if not _musicPlayer.playing:
			_musicPlayer.play()

func _update_wave_hud():
	var huds = get_tree().get_nodes_in_group("hud")
	if huds.size() > 0 and huds[0].has_method("set_header_label"):
		if wave_number % BOSS_WAVE_INTERVAL == 0:
			huds[0].set_header_label("ВОЛНА " + str(wave_number), Color(1, 0.3, 0.3))
		else:
			huds[0].set_header_label("ВОЛНА " + str(wave_number))

func _on_base_destroyed(type: int):
	if type == 0:
		_show_endless_game_over_screen()

func _on_player_lives_changed(lives: int):
	if lives <= 0:
		_show_endless_game_over_screen()

func _show_endless_game_over_screen():
	if get_tree().paused: return
	get_tree().paused = true
	if SaveManager: SaveManager.checkpoint_gameplay_progress()

	var canvas = CanvasLayer.new()
	canvas.layer = 100
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)

	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.7)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(overlay)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.1, 0.96)
	style.set_border_width_all(4)
	style.border_color = Color(0.8, 0.2, 0.2)
	style.set_corner_radius_all(20)
	panel.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "ПОРАЖЕНИЕ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	vbox.add_child(title)

	var desc = Label.new()
	desc.text = "Вы продержались до волны " + str(wave_number)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(400, 0)
	vbox.add_child(desc)

	var btn_container = VBoxContainer.new()
	btn_container.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_container)

	var style_btn = func(btn: Button):
		btn.custom_minimum_size = Vector2(0, 84)
		var btn_style = StyleBoxFlat.new()
		btn_style.bg_color = Color(0.2, 0.22, 0.2)
		btn_style.set_corner_radius_all(12)
		btn.add_theme_stylebox_override("normal", btn_style)
		btn.add_theme_font_size_override("font_size", 28)

	var btn_retry = Button.new()
	btn_retry.text = "ИГРАТЬ СНОВА"
	style_btn.call(btn_retry)
	btn_container.add_child(btn_retry)
	btn_retry.pressed.connect(func():
		get_tree().paused = false
		get_tree().reload_current_scene()
	)

	var btn_menu = Button.new()
	btn_menu.text = "В ГЛАВНОЕ МЕНЮ"
	style_btn.call(btn_menu)
	btn_container.add_child(btn_menu)
	btn_menu.pressed.connect(func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/MenuScenes/Menu.tscn")
	)

func _check_victory_conditions():
	pass
