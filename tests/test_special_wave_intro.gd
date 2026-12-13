extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var save_probe = GDScript.new()
	save_probe.source_code = 'extends "res://scripts/SaveManager.gd"\nfunc _write_save_file(path, data): return true\nfunc _get_money_from_active_player(): return -1\n'
	assert(save_probe.reload() == OK)
	root.get_node("SaveManager").set_script(save_probe)
	var field_probe = GDScript.new()
	field_probe.source_code = 'extends "res://scripts/EndlessMode.gd"\nvar spawns: int = 0\nfunc _ready():\n _musicPlayer = get_node("MusicPlayer")\n _spawn_timer = Timer.new()\n _spawn_timer.wait_time = 0.1\n add_child(_spawn_timer)\n _spawn_timer.timeout.connect(_on_spawn_tick)\n _spawn_points = [Node2D.new()]\n add_child(_spawn_points[0])\nfunc _spawn_from_resource(_path: String) -> bool:\n spawns += 1\n return true\nfunc _count_all_enemies() -> int: return 1\n'
	assert(field_probe.reload() == OK)
	for wave in [4, 24]:
		var field = field_probe.new()
		var music = AudioStreamPlayer.new()
		music.name = "MusicPlayer"
		music.stream = load("res://assets/Music/68. Sad Eyes.mp3")
		field.add_child(music)
		root.add_child(field)
		field.wave_number = wave
		field._begin_wave_logic()
		var intro = field._wave_intro
		assert(paused and not field._wave_in_progress and field._spawn_timer.is_stopped())
		assert(field._special_waves.size() == (1 if wave == 4 else 2))
		var cards = intro.find_child("ModifierCards", true, false)
		assert(cards.get_child_count() == field._special_waves.size())
		var initial_budget = field._wave_points_left
		field._on_spawn_tick()
		field._check_wave_cleared()
		await create_timer(1.1).timeout
		assert(field.spawns == 0 and field._wave_points_left == initial_budget)
		assert(music.playing and not music.stream_paused and music.process_mode == Node.PROCESS_MODE_ALWAYS)
		var playback = music.get_playback_position()
		await create_timer(0.15).timeout
		assert(music.get_playback_position() > playback, "Music must advance while the intro pauses gameplay")
		assert(is_instance_valid(field._wave_intro), "Intro must remain until explicitly closed")
		if wave == 4:
			intro.find_child("Close", true, false).pressed.emit()
		else:
			# Exercise an actual UI click while the tree is paused.
			var button = intro.find_child("Confirm", true, false)
			var point = button.get_global_rect().get_center()
			var click = InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.pressed = true
			root.push_input(click, true)
			click = click.duplicate()
			click.pressed = false
			root.push_input(click, true)
		assert(not paused and field._wave_in_progress and not field._spawn_timer.is_stopped())
		assert(music.process_mode == Node.PROCESS_MODE_INHERIT and not music.stream_paused)
		await create_timer(0.15).timeout
		assert(field.spawns > 0 and field._wave_points_left < initial_budget)
		var selected = field._special_waves.duplicate()
		field._begin_wave_logic()
		assert(not paused and not is_instance_valid(field._wave_intro) and field._special_waves == selected)
		field.free()
		print("PASS: wave ", wave, "; correct card count, no spawns before close, music advances, close starts spawning, recovery does not repeat intro")
	# Unloading a scene with an open intro must not leave the next scene paused.
	var field = field_probe.new()
	var music = AudioStreamPlayer.new()
	music.name = "MusicPlayer"
	music.stream = load("res://assets/Music/68. Sad Eyes.mp3")
	field.add_child(music)
	root.add_child(field)
	field.wave_number = 29
	field._begin_wave_logic()
	assert(paused and field._special_waves.size() == 2)
	field.queue_free()
	await process_frame
	assert(not paused)
	print("PASS: leaving an open intro restores the scene tree pause state")
	quit()
