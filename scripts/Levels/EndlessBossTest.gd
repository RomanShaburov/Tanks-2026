extends "res://scripts/EndlessMode.gd"

@export_file("*.tscn") var test_map_path: String
@export_range(1, 9999) var test_start_wave: int = 5

func _start_next_wave():
	if wave_number == 0:
		wave_number = test_start_wave
		_load_map(test_map_path)
	else:
		super._start_next_wave()

func _load_map(path: String):
	await super._load_map(path)
	var player = get_tree().get_first_node_in_group("players")
	if player and is_instance_valid(_current_map_node):
		var marker = _current_map_node.get_node_or_null("PlayerStart")
		if marker:
			player._start_position = marker.global_position
