extends Node2D

var _musicPlayer: AudioStreamPlayer
var _pauseScene: PackedScene
var _currentPause: Node
var _victory_timer: Timer
var _map_bounds := Rect2()
var _watched_player: Player
var _outside_time := 0.0
var _fate_window: CanvasLayer

@export var current_level: int = 1

func _enter_tree():
	if SaveManager: SaveManager.begin_gameplay_saves(self)

func _ready():
	if SaveManager:
		current_level = SaveManager.current_level

	if name.contains("_"):
		var extracted = name.get_slice("_", 1).to_int()
		if extracted > 0:
			current_level = extracted
			if SaveManager: SaveManager.current_level = current_level

	_musicPlayer = get_node_or_null("MusicPlayer")
	var am = get_node_or_null("/root/AudioManager")

	if _musicPlayer != null:
		_musicPlayer.bus = "Music"
		if current_level % 5 == 0:
			_musicPlayer.stop()
			if am: am.play_boss()
		else:
			if am: am.stop()
			_musicPlayer.play()

	get_tree().node_added.connect(_on_node_added)

	for node in get_tree().get_nodes_in_group("bases"):
		_connect_base(node)

	for node in get_tree().get_nodes_in_group("enemies"):
		_connect_enemy(node)

	_victory_timer = Timer.new()
	_victory_timer.wait_time = 1.0
	_victory_timer.autostart = true
	_victory_timer.timeout.connect(_check_victory_conditions)
	add_child(_victory_timer)

	_pauseScene = load("res://scenes/MenuScenes/PauseScreen.tscn")
	call_deferred("_connect_player_lives")
	PycoLog.log_event_by_type("level_start", {"level": current_level})

	if current_level == 1:
		call_deferred("_launch_tutorial")

func _launch_tutorial():
	var tutorial_scene = load("res://scenes/MenuScenes/TutorialOverlay.tscn")
	if tutorial_scene:
		var tutorial = tutorial_scene.instantiate()
		add_child(tutorial)

		var am = get_node_or_null("/root/AudioManager")
		if am:
			am.play_tutorial()

		if _musicPlayer:
			_musicPlayer.stop()

		tutorial.tutorial_finished.connect(_on_tutorial_finished)

func _on_tutorial_finished():
	var am = get_node_or_null("/root/AudioManager")
	if am:
		am.stop()

	if _musicPlayer and current_level % 5 != 0:
		_musicPlayer.play()

func _on_node_added(node):
	if node.is_in_group("bases"):
		_connect_base(node)
	elif node.is_in_group("enemies"):
		_connect_enemy(node)

func _connect_base(base_node):
	if base_node.has_signal("base_state"):
		if not base_node.base_state.is_connected(_on_base_destroyed):
			base_node.base_state.connect(_on_base_destroyed)

func _connect_enemy(enemy_node):
	if enemy_node.has_signal("enemy_died"):
		if not enemy_node.enemy_died.is_connected(_on_enemy_died):
			enemy_node.enemy_died.connect(_on_enemy_died)

func _connect_player_lives():
	var player = get_node_or_null("PlayerTank")
	if player == null:
		var players = get_tree().get_nodes_in_group("players")
		if players.size() > 0: player = players[0]

	if player and player.has_signal("lives_changed"):
		if not player.lives_changed.is_connected(_on_player_lives_changed):
			player.lives_changed.connect(_on_player_lives_changed)
		_watched_player = player as Player
		if has_node("BorderWalls"):
			_set_map_bounds(self)

func _set_map_bounds(arena: Node):
	_outside_time = 0.0
	_map_bounds = Rect2()
	if not arena: return
	var walls = arena.get_node_or_null("BorderWalls")
	if not walls: return
	# Some missions split a side into several segments. Ignore the overhang
	# at the ends of each segment when measuring the perpendicular sides.
	var left := INF
	var right := -INF
	var top := INF
	var bottom := -INF
	for wall in walls.get_children():
		var shape := wall.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if not shape or not shape.shape or shape.disabled: continue
		var rect: Rect2 = shape.global_transform * shape.shape.get_rect()
		if rect.size.y > rect.size.x:
			left = minf(left, rect.position.x)
			right = maxf(right, rect.end.x)
		else:
			top = minf(top, rect.position.y)
			bottom = maxf(bottom, rect.end.y)
	if right > left and bottom > top:
		_map_bounds = Rect2(left, top, right - left, bottom - top)

func _physics_process(delta: float):
	if not _map_bounds.has_area() or is_instance_valid(_fate_window): return
	if not is_instance_valid(_watched_player) or _watched_player.is_queued_for_deletion(): return
	if _map_bounds.has_point(_watched_player.global_position):
		_outside_time = 0.0
		return
	# Give physics a chance to resolve brief overlaps.
	_outside_time += delta
	if _outside_time < 0.2: return
	_outside_time = 0.0
	_watched_player.release_controls()
	_fate_window = load("res://scripts/MenuScripts/FateWindow.gd").new()
	_fate_window.surrendered.connect(_watched_player._destroy)
	_fate_window.finished.connect(_finish_fate)
	add_child(_fate_window)

func _finish_fate(result: String):
	_fate_window = null
	if result == "surrender":
		# The life was deducted on the red button while the game was paused.
		if not is_instance_valid(_watched_player) or _watched_player.get_lives() <= 0:
			_on_player_lives_changed(0)
	elif result == "skull":
		_watched_player._destroy()
	else:
		_watched_player.return_to_spawn()

func _on_player_lives_changed(lives: int):
	if lives <= 0:
		_show_game_over_screen(false, "У вас закончились жизни")

func _on_enemy_died(_type: int):
	if _type == Enemy.TypeEnemy.BOSS: _report_boss_achievement()
	PycoLog.log_event_by_type("enemy_killed", {"level": current_level})
	call_deferred("_check_victory_conditions")

func _report_boss_achievement():
	if not AchievementManager: return
	if current_level != 10 and current_level != 15: return
	var player = get_tree().get_first_node_in_group("players")
	if not is_instance_valid(player): return
	if player.get("_type_body") != Player.BODY_MEDIUM or player.get("_type_gun") != Player.GUN_MEDIUM: return
	if current_level == 10: AchievementManager.report("boss_ricochet_medium")
	elif current_level == 15: AchievementManager.report("boss_inferno_medium")

func _on_base_destroyed(type: int):
	if type == 1:
		PycoLog.log_event_by_type("enemy_base_destroyed", {"level": current_level})
		var players = get_tree().get_nodes_in_group("players")
		if players.size() > 0 and players[0].has_method("add_money"):
			players[0].add_money(200)

		var huds = get_tree().get_nodes_in_group("hud")
		if huds.size() > 0: huds[0].update_bases_count()

	if type == 0:
		_show_game_over_screen(false, "Ваша база уничтожена!")
	else:
		call_deferred("_check_victory_conditions")

func _check_victory_conditions():
	if get_tree().paused: return
	if _count_enemy_bases() == 0 and _count_all_enemies() == 0:
		_show_game_over_screen(true, "Миссия выполнена!")

func _count_enemy_bases() -> int:
	var count = 0
	for b in get_tree().get_nodes_in_group("bases"):
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			if b.get("type_base") == 1: count += 1
	return count

func _count_all_enemies() -> int:
	var count = 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion(): count += 1
	return count

func _reward_boss_life():
	var player = get_tree().get_first_node_in_group("players")
	if is_instance_valid(player) and player.has_method("add_life"):
		player.add_life()

func _show_game_over_screen(is_victory: bool, reason: String = ""):
	if get_tree().paused: return
	get_tree().paused = true

	if is_victory and current_level % 5 == 0:
		_reward_boss_life()

	if is_victory and SaveManager: SaveManager.unlock_level(current_level + 1)
	if is_victory:
		PycoLog.log_event_by_type("level_complete", {"level": current_level})
	else:
		PycoLog.log_event_by_type("level_failed", {"level": current_level, "reason": reason})

	if is_victory and current_level == 19 and AchievementManager:
		var player = get_tree().get_first_node_in_group("players")
		if is_instance_valid(player) and player.get("_type_body") == Player.BODY_LIGHT:
			AchievementManager.report("level19_light_hull")

	if SaveManager: SaveManager.checkpoint_gameplay_progress()

	var canvas = CanvasLayer.new()
	canvas.layer = 100
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)

	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.7)
	canvas.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center_container = CenterContainer.new()
	canvas.add_child(center_container)
	center_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	center_container.add_child(panel)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.1, 0.96)
	style.set_border_width_all(4)
	style.border_color = Color(0.2, 0.8, 0.2) if is_victory else Color(0.8, 0.2, 0.2)
	style.set_corner_radius_all(20)
	panel.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30); margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 30); margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var vbox = VBoxContainer.new(); vbox.add_theme_constant_override("separation", 20); margin.add_child(vbox)
	var title = Label.new(); title.text = "ПОБЕДА!" if is_victory else "ПОРАЖЕНИЕ"; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; title.add_theme_font_size_override("font_size", 48); vbox.add_child(title)
	var desc = Label.new(); desc.text = reason; desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; desc.custom_minimum_size = Vector2(400, 0); vbox.add_child(desc)

	var btn_container = VBoxContainer.new(); btn_container.add_theme_constant_override("separation", 12); vbox.add_child(btn_container)

	var style_btn = func(btn: Button):
		btn.custom_minimum_size = Vector2(0, 84)
		var btn_style = StyleBoxFlat.new(); btn_style.bg_color = Color(0.2, 0.22, 0.2); btn_style.set_corner_radius_all(12)
		btn.add_theme_stylebox_override("normal", btn_style); btn.add_theme_font_size_override("font_size", 28)

	if is_victory and current_level < 25:
		var btn_next = Button.new(); btn_next.text = "СЛЕДУЮЩАЯ МИССИЯ"; style_btn.call(btn_next); btn_container.add_child(btn_next)
		btn_next.pressed.connect(func():
			get_tree().paused = false
			var next_lvl = current_level + 1
			if SaveManager: SaveManager.current_level = next_lvl
			var path = "res://scenes/Levels/Level_" + str(next_lvl) + ".tscn"
			if next_lvl % 5 == 0:
				LoadingManager.load_level(path)
			else:
				get_tree().change_scene_to_file(path)
		)

	var btn_retry = Button.new(); btn_retry.text = "ИГРАТЬ СНОВА"; style_btn.call(btn_retry); btn_container.add_child(btn_retry)
	btn_retry.pressed.connect(func(): get_tree().paused = false; get_tree().reload_current_scene())

	var btn_levels = Button.new(); btn_levels.text = "ВЫБОР МИССИИ"; style_btn.call(btn_levels); btn_container.add_child(btn_levels)
	btn_levels.pressed.connect(func(): get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/MenuScenes/LevelSelector.tscn"))

	var btn_menu = Button.new(); btn_menu.text = "В ГЛАВНОЕ МЕНЮ"; style_btn.call(btn_menu); btn_container.add_child(btn_menu)
	btn_menu.pressed.connect(func(): get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/MenuScenes/Menu.tscn"))

func _cleanup_global_objects():
	for node in get_tree().root.get_children():
		if node == get_tree().current_scene: continue
		if node.is_in_group("enemies") or node.name.contains("Bullet"): node.queue_free()

func toggle_pause():
	if get_tree().paused: return
	get_tree().paused = true; var p = _pauseScene.instantiate(); p.process_mode = Node.PROCESS_MODE_ALWAYS; add_child(p)
