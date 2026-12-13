extends Node

const SAVE_FILE = "user://savegame.json"

var save_data = {
	"money": 0,
	"unlocked_levels": 1,
	"player_stats": {
		"body_type": 1,
		"gun_type": 1,
		"color_type": 0,
		"ammo_type": 0,
		"ammo_slot_0": 2,
		"ammo_slot_1": 0,
		"ammo_slot_2": 1,
		"base_hp_level": 0,
		"base_heal_level": 0,
		"base_bonus_level": 0,
		"base_feature_type": 0
	},
	"purchased": {
		"bodies": [1],
		"guns": [1],
		"colors": [0],
		"ammo_types": [0, 1, 2],
		"base_hp": [0],
		"base_heal": [0],
		"base_bonus": [0],
		"base_features": [0]
	},
	"achievements": {},
	"achievements_unlocked": []
}

var settings_data = {
	"audio": {
		"sfx_volume": 1.0,
		"music_volume": 1.0
	},
	"game": {
		"scope_enabled": true,
		"aim_assist": true,
		"lefty_mode": false,
		"ammo_ui_mode": "popup",
		"camera_fov": 80.0,
		"marker_scale": 1.0,
		"graphics_quality": "high",
		"scope_color_main_idx": 0,
		"scope_color_bounce_idx": 4
	}
}

# Доступные цвета для прицела
const SCOPE_COLORS = [
	Color(1.0, 0.25, 0.25, 0.7), # 0: Красный (базовый)
	Color(0.25, 1.0, 0.25, 0.7), # 1: Зеленый
	Color(0.25, 0.5, 1.0, 0.7),  # 2: Синий
	Color(1.0, 1.0, 0.25, 0.7),  # 3: Желтый
	Color(0.35, 0.92, 1.0, 0.7), # 4: Бирюзовый
	Color(1.0, 0.25, 1.0, 0.7),  # 5: Фиолетовый
	Color(1.0, 1.0, 1.0, 0.7)    # 6: Белый
]

const SETTINGS_FILE = "user://settings.cfg"

signal money_loaded(amount)
signal settings_changed

# Текущий выбранный уровень для логики сложности и спавна
var current_level: int = 1

func _ready():
	load_game()
	load_settings()

func load_settings():
	var config = ConfigFile.new()
	if config.load(SETTINGS_FILE) == OK:
		settings_data["audio"]["sfx_volume"] = config.get_value("audio", "sfx_volume", 1.0)
		settings_data["audio"]["music_volume"] = config.get_value("audio", "music_volume", 1.0)
		settings_data["game"]["scope_enabled"] = config.get_value("game", "scope_enabled", true)
		settings_data["game"]["aim_assist"] = config.get_value("game", "aim_assist", true)
		settings_data["game"]["lefty_mode"] = config.get_value("game", "lefty_mode", false)
		settings_data["game"]["ammo_ui_mode"] = config.get_value("game", "ammo_ui_mode", "popup")
		settings_data["game"]["camera_fov"] = config.get_value("game", "camera_fov", 80.0)
		settings_data["game"]["marker_scale"] = config.get_value("game", "marker_scale", 1.0)
		settings_data["game"]["graphics_quality"] = config.get_value("game", "graphics_quality", "high")
		settings_data["game"]["scope_color_main_idx"] = config.get_value("game", "scope_color_main_idx", 0)
		settings_data["game"]["scope_color_bounce_idx"] = config.get_value("game", "scope_color_bounce_idx", 4)
	_apply_graphics_quality(str(settings_data["game"].get("graphics_quality", "high")))
	settings_changed.emit()

func save_settings():
	var config = ConfigFile.new()
	config.set_value("audio", "sfx_volume", settings_data["audio"]["sfx_volume"])
	config.set_value("audio", "music_volume", settings_data["audio"]["music_volume"])
	config.set_value("game", "scope_enabled", settings_data["game"]["scope_enabled"])
	config.set_value("game", "aim_assist", settings_data["game"]["aim_assist"])
	config.set_value("game", "lefty_mode", settings_data["game"]["lefty_mode"])
	config.set_value("game", "ammo_ui_mode", settings_data["game"]["ammo_ui_mode"])
	config.set_value("game", "camera_fov", settings_data["game"]["camera_fov"])
	config.set_value("game", "marker_scale", settings_data["game"]["marker_scale"])
	config.set_value("game", "graphics_quality", settings_data["game"]["graphics_quality"])
	config.set_value("game", "scope_color_main_idx", settings_data["game"]["scope_color_main_idx"])
	config.set_value("game", "scope_color_bounce_idx", settings_data["game"]["scope_color_bounce_idx"])
	config.save(SETTINGS_FILE)

func get_setting(section: String, key: String, default):
	if settings_data.has(section) and settings_data[section].has(key):
		return settings_data[section][key]
	return default

func set_setting(section: String, key: String, value):
	if not settings_data.has(section):
		settings_data[section] = {}

	settings_data[section][key] = value
	if section == "game" and key == "graphics_quality":
		_apply_graphics_quality(str(value))
	save_settings()
	settings_changed.emit()

func _apply_graphics_quality(quality: String):
	var viewport = get_viewport()

	if viewport == null:
		return

	match quality:
		"low":
			viewport.msaa_2d = Viewport.MSAA_DISABLED
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		"medium":
			viewport.msaa_2d = Viewport.MSAA_2X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		_:
			viewport.msaa_2d = Viewport.MSAA_4X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

var _save_batch_depth: int = 0
var _save_pending: bool = false
var _gameplay_save_owner: WeakRef
var _gameplay_save_owner_id: int = 0
var _save_checkpoint_pending: bool = false

func begin_gameplay_saves(owner: Node):
	if _gameplay_save_owner_id == owner.get_instance_id(): return
	if _gameplay_save_owner_id != 0:
		_on_gameplay_scene_exiting(_gameplay_save_owner_id)
	_gameplay_save_owner = weakref(owner)
	_gameplay_save_owner_id = owner.get_instance_id()
	owner.tree_exiting.connect(_on_gameplay_scene_exiting.bind(_gameplay_save_owner_id), CONNECT_ONE_SHOT)

func _is_gameplay_save_active() -> bool:
	return _gameplay_save_owner != null and is_instance_valid(_gameplay_save_owner.get_ref())

func checkpoint_gameplay_progress():
	_save_checkpoint_pending = true
	save_game()

func _on_gameplay_scene_exiting(owner_id: int):
	if _gameplay_save_owner_id != owner_id: return
	_gameplay_save_owner = null
	_gameplay_save_owner_id = 0
	if _save_pending: save_game()

func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _is_gameplay_save_active() and _save_pending:
		checkpoint_gameplay_progress()

func _exit_tree():
	if _is_gameplay_save_active() and _save_pending:
		checkpoint_gameplay_progress()

func begin_save_batch():
	_save_batch_depth += 1

func end_save_batch():
	assert(_save_batch_depth > 0)
	_save_batch_depth -= 1
	if _save_batch_depth == 0 and _save_pending:
		save_game()

func save_game():
	var gameplay_active = _is_gameplay_save_active()
	# Keep live money in memory even if the player is freed before the scene exits.
	if gameplay_active: _sync_player_money()
	if _save_batch_depth > 0 or (gameplay_active and not _save_checkpoint_pending):
		_save_pending = true
		return
	if not gameplay_active: _sync_player_money()
	var saved = _write_save_file(SAVE_FILE, save_data)
	_save_pending = not saved
	_save_checkpoint_pending = false

func _sync_player_money():
	var player_money = _get_money_from_active_player()
	if player_money != -1:
		save_data["money"] = player_money

func _read_save_file(path: String):
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parser = JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return null
	var data = parser.data
	if not data is Dictionary or data.is_empty():
		return null
	# Reject malformed structures before merging into the live progress.
	if not data.get("player_stats", {}) is Dictionary or not data.get("purchased", {}) is Dictionary:
		return null
	if not data.get("money", 0) is float and not data.get("money", 0) is int:
		return null
	return data

func _write_save_file(path: String, data: Dictionary) -> bool:
	var temporary = path + ".tmp"
	var backup = path + ".bak"
	var file = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_error("Unable to open temporary save: " + temporary)
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var write_error = file.get_error()
	file.close()
	if write_error != OK or _read_save_file(temporary) == null:
		push_error("Unable to verify temporary save")
		return false
	# Never replace a good backup with a corrupted primary file.
	var backup_source = path if _read_save_file(path) != null else temporary
	if backup_source == path or _read_save_file(backup) == null:
		var backup_temporary = backup + ".tmp"
		if DirAccess.copy_absolute(backup_source, backup_temporary) != OK or _read_save_file(backup_temporary) == null:
			push_error("Unable to prepare save backup")
			return false
		if DirAccess.rename_absolute(backup_temporary, backup) != OK:
			push_error("Unable to replace save backup")
			return false
	if DirAccess.rename_absolute(temporary, path) != OK:
		push_error("Unable to replace primary save")
		return false
	return true

func _load_save_file(path: String):
	for candidate in [path, path + ".bak", path + ".tmp"]:
		var data = _read_save_file(candidate)
		if data != null:
			return data
	return null

func load_game():
	if _is_gameplay_save_active() and _save_pending: return
	var data = _load_save_file(SAVE_FILE)
	if data == null:
		return
	_merge_dict(save_data, data)
	if typeof(save_data.purchased.get("ammo_types")) != TYPE_ARRAY:
		save_data.purchased["ammo_types"] = []
	for base_ammo in [0, 1, 2]:
		if not is_purchased("ammo_types", base_ammo):
			save_data.purchased["ammo_types"].append(base_ammo)
	money_loaded.emit(int(save_data.get("money", 0)))

func _merge_dict(target: Dictionary, source: Dictionary):
	for key in source.keys():
		if target.has(key):
			if typeof(source[key]) == TYPE_DICTIONARY and typeof(target[key]) == TYPE_DICTIONARY:
				_merge_dict(target[key], source[key])
			else:
				target[key] = source[key]
		else:
			target[key] = source[key]

func _get_money_from_active_player() -> int:
	var player = get_tree().root.find_child("Player", true, false)
	if player == null: player = get_tree().root.find_child("PlayerTank", true, false)
	if player != null and player.has_method("get_money"):
		return player.get_money()
	return -1

func is_purchased(category: String, item_id: int) -> bool:
	if save_data.purchased.has(category):
		for id in save_data.purchased[category]:
			if int(id) == item_id:
				return true
	return false

func add_purchased(category: String, item_id: int):
	if not save_data.purchased.has(category):
		save_data.purchased[category] = []

	if not is_purchased(category, item_id):
		save_data.purchased[category].append(item_id)
		save_game()

	if AchievementManager: AchievementManager.report("shop_purchase")

func set_player_stat(stat: String, value: int):
	if save_data.player_stats.has(stat):
		save_data.player_stats[stat] = value
		save_game()

func get_player_stat(stat: String, default: int) -> int:
	return int(save_data.player_stats.get(stat, default))

func unlock_level(level_num: int):
	# Только увеличиваем уровень, не позволяем сбрасывать назад через UI
	if level_num > save_data.get("unlocked_levels", 1):
		save_data["unlocked_levels"] = level_num
		save_game()
	if AchievementManager: AchievementManager.report("levels_unlocked", level_num)

func reset_progress():
	save_data = {
		"money": 0,
		"unlocked_levels": 1,
		"player_stats": {
			"body_type": 1,
			"gun_type": 1,
			"color_type": 0,
			"ammo_type": 0,
			"ammo_slot_0": 2,
			"ammo_slot_1": 0,
			"ammo_slot_2": 1,
			"base_hp_level": 0,
			"base_heal_level": 0,
			"base_bonus_level": 0,
			"base_feature_type": 0
		},
		"purchased": {
			"bodies": [1],
			"guns": [1],
			"colors": [0],
			"ammo_types": [0, 1, 2],
			"base_hp": [0],
			"base_heal": [0],
			"base_bonus": [0],
			"base_features": [0]
		},
		"achievements": {},
		"achievements_unlocked": []
	}
	save_game()
	money_loaded.emit(0)

func reset_achievements():
	save_data["achievements"] = {}
	save_data["achievements_unlocked"] = []
	save_game()
