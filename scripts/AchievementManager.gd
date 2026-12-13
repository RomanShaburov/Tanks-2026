extends Node

signal achievement_unlocked(id: String)
signal notification_visibility_changed(visible: bool)

const RANK_COLORS := {
	"bronze": Color("cd7f32"),
	"silver": Color("c0c0c0"),
	"gold": Color("ffd700"),
	"sapphire": Color("4f8fff"),
	"platinum": Color("b9f2ff"),
}

const RANK_NAMES := {
	"bronze": "БРОНЗА",
	"silver": "СЕРЕБРО",
	"gold": "ЗОЛОТО",
	"sapphire": "САПФИР",
	"platinum": "ПЛАТИНА",
}

const ACHIEVEMENTS := [
	{"id": "first_blood", "name": "Первая кровь", "desc": "Уничтожьте первого бота", "rank": "bronze", "event": "enemy_killed", "mode": "sum", "target": 1},
	{"id": "first_mission", "name": "Разведчик", "desc": "Пройдите первую миссию", "rank": "bronze", "event": "levels_unlocked", "mode": "max", "target": 2, "progress_offset": 1},
	{"id": "money_1000", "name": "Первые деньги", "desc": "Заработайте 1000 монет", "rank": "bronze", "event": "money_earned", "mode": "sum", "target": 1000},
	{"id": "kill_100", "name": "Истребитель танков", "desc": "Уничтожьте 100 ботов", "rank": "silver", "event": "enemy_killed", "mode": "sum", "target": 100},
	{"id": "bases_20", "name": "Покоритель баз", "desc": "Уничтожьте 20 вражеских баз", "rank": "silver", "event": "base_destroyed", "mode": "sum", "target": 20},
	{"id": "wave_10", "name": "Волна за волной", "desc": "Продержитесь 10 волн в бесконечном режиме", "rank": "silver", "event": "endless_wave", "mode": "max", "target": 10},
	{"id": "all_missions", "name": "Победитель", "desc": "Пройдите 20 миссий", "rank": "gold", "event": "levels_unlocked", "mode": "max", "target": 21, "progress_offset": 1},
	{"id": "missions_25", "name": "Двойная победа", "desc": "Пройдите все 25 миссий", "rank": "sapphire", "event": "levels_unlocked", "mode": "max", "target": 26, "progress_offset": 1, "hidden": true},
	{"id": "wave_25", "name": "Легенда бесконечности", "desc": "Продержитесь 25 волн в бесконечном режиме", "rank": "gold", "event": "endless_wave", "mode": "max", "target": 25},
	{"id": "boss_kills_5", "name": "Убийца боссов", "desc": "Уничтожьте 5 боссов", "rank": "gold", "event": "boss_killed", "mode": "sum", "target": 5},
	{"id": "bops_double_5", "name": "БОПС-снайпер", "desc": "Убейте 2 противников одним выстрелом БОПС 5 раз", "rank": "silver", "event": "bops_double_kill", "mode": "sum", "target": 5},
	{"id": "bops_double_15", "name": "БОПС-мясник", "desc": "Убейте 2 противников одним выстрелом БОПС 15 раз", "rank": "gold", "event": "bops_double_kill", "mode": "sum", "target": 15},
	{"id": "boss_ricochet_medium", "name": "Рикошетир повержен", "desc": "Уничтожьте босса-рикошетира средним корпусом и пушкой", "rank": "silver", "event": "boss_ricochet_medium", "mode": "sum", "target": 1},
	{"id": "boss_inferno_medium", "name": "Инферно потушен", "desc": "Уничтожьте босса Инферно средним корпусом и пушкой", "rank": "gold", "event": "boss_inferno_medium", "mode": "sum", "target": 1},
	{"id": "level19_light_hull", "name": "Лёгкая победа", "desc": "Пройдите миссию 4.4, используя лёгкий корпус", "rank": "silver", "event": "level19_light_hull", "mode": "sum", "target": 1},
	{"id": "shop_complete", "name": "Всё раскуплено", "desc": "Купите все улучшения и боеприпасы в магазине", "rank": "gold", "event": "shop_purchase", "mode": "custom", "target": 33},
	{"id": "tutorial_skip", "name": "Ветеран", "desc": "Пропустите обучение в миссии 1.1", "rank": "bronze", "event": "tutorial_skipped", "mode": "sum", "target": 1},
	{"id": "platinum", "name": "КОНЕЦ?", "desc": "Получите все остальные достижения", "rank": "platinum", "event": "", "mode": "meta", "target": 0},
]

const SHOP_CATEGORY_TOTALS := {
	"bodies": 5, "guns": 5, "colors": 3, "ammo_types": 6,
	"base_hp": 4, "base_heal": 3, "base_bonus": 3, "base_features": 4,
}

const TOAST_FONT_PATH := "res://assets/fonts/ofont.ru_Shonen.ttf"
const TOAST_VISIBLE_TIME := 4.0

var _toast_layer: CanvasLayer
var _toast_queue: Array = []
var _toast_active: bool = false

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS

	if SaveManager:
		if not SaveManager.save_data.has("achievements"):
			SaveManager.save_data["achievements"] = {}
		if not SaveManager.save_data.has("achievements_unlocked"):
			SaveManager.save_data["achievements_unlocked"] = []

	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = 200
	_toast_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child.call_deferred(_toast_layer)
	if SaveManager and int(SaveManager.save_data.get("campaign_achievement_version", 0)) < 1:
		_sync_campaign_achievements.call_deferred()

func _sync_campaign_achievements():
	# Открытая миссия N означает, что пройдены N - 1 миссий. Учитываем старые сохранения.
	report("levels_unlocked", maxi(1, int(SaveManager.save_data.get("unlocked_levels", 1))))
	SaveManager.save_data["campaign_achievement_version"] = 1
	SaveManager.save_game()

func _get_definition(id: String):
	for ach in ACHIEVEMENTS:
		if ach.id == id: return ach
	return null

func is_unlocked(id: String) -> bool:
	if not SaveManager: return false
	return id in SaveManager.save_data.get("achievements_unlocked", [])

func _shop_completion_progress() -> Dictionary:
	var total = 0
	var current = 0
	if SaveManager:
		for cat in SHOP_CATEGORY_TOTALS:
			total += SHOP_CATEGORY_TOTALS[cat]
			current += SaveManager.save_data.get("purchased", {}).get(cat, []).size()
	return {"current": current, "target": total}

func get_progress(id: String) -> Dictionary:
	var ach = _get_definition(id)
	if not ach: return {"current": 0, "target": 0, "unlocked": false}

	if ach.mode == "custom" and ach.id == "shop_complete":
		var p = _shop_completion_progress()
		p["unlocked"] = is_unlocked(id)
		return p

	var current = 0
	if SaveManager:
		current = int(SaveManager.save_data.get("achievements", {}).get(id, 0))
	if is_unlocked(id):
		current = ach.target
	# Порог выдачи остаётся номером следующей миссии, в карточке считаем пройденные.
	var offset = int(ach.get("progress_offset", 0))
	var target = int(ach.target) - offset
	return {"current": clampi(current - offset, 0, target), "target": target, "unlocked": is_unlocked(id)}

func report(event: String, amount: int = 1):
	if not SaveManager or event == "": return
	var progress_dict = SaveManager.save_data.get("achievements", {})
	var changed = false

	for ach in ACHIEVEMENTS:
		if ach.event != event: continue
		if is_unlocked(ach.id): continue

		if ach.mode == "custom":
			if ach.id == "shop_complete":
				var p = _shop_completion_progress()
				if p.current >= p.target: _unlock(ach.id)
			continue

		var current = int(progress_dict.get(ach.id, 0))
		var updated = current
		match ach.mode:
			"sum": updated = current + amount
			"max": updated = max(current, amount)
		if updated != current:
			progress_dict[ach.id] = updated
			changed = true
		if updated >= ach.target:
			_unlock(ach.id)

	if changed:
		SaveManager.save_data["achievements"] = progress_dict
		SaveManager.save_game()

func _unlock(id: String):
	if is_unlocked(id): return
	if not SaveManager: return

	var unlocked_list = SaveManager.save_data.get("achievements_unlocked", [])
	unlocked_list.append(id)
	SaveManager.save_data["achievements_unlocked"] = unlocked_list
	SaveManager.save_game()

	achievement_unlocked.emit(id)
	_queue_toast(id)
	_check_platinum()

func _check_platinum():
	if is_unlocked("platinum"): return
	for ach in ACHIEVEMENTS:
		if ach.id == "platinum": continue
		if not is_unlocked(ach.id): return
	_unlock("platinum")

# region Shared notifications
var _active_notice: MarginContainer
var _active_notice_data: Dictionary = {}
var _toast_tween: Tween
var _toast_closing: bool = false

func _queue_toast(id: String):
	var definition = _get_definition(id)
	if not definition: return
	_enqueue_notice({
		"heading": "ДОСТИЖЕНИЕ — " + str(RANK_NAMES.get(definition.rank, "")),
		"name": definition.name,
		"desc": definition.desc,
		"color": RANK_COLORS.get(definition.rank, Color.WHITE),
		"duration": TOAST_VISIBLE_TIME,
	})

func show_wave_notice(title: String, description: String, controller: Node, wave: int):
	_enqueue_notice({
		"heading": "ОСОБАЯ ВОЛНА " + str(wave),
		"name": title,
		"desc": description,
		"color": Color(0.74, 0.82, 0.56),
		"duration": 6.0,
		"scope": weakref(controller),
		"wave": wave,
	})

func _enqueue_notice(notice: Dictionary):
	_toast_queue.append(notice)
	if not _toast_active: _process_toast_queue()

func _notice_is_current(notice: Dictionary) -> bool:
	if not notice.has("scope"): return true
	var controller = notice.scope.get_ref()
	return is_instance_valid(controller) and not controller.is_queued_for_deletion() and controller.wave_number == notice.wave and controller._wave_in_progress

func _process(_delta):
	if _toast_active and not _toast_closing and not _notice_is_current(_active_notice_data):
		_dismiss_notice()

func _process_toast_queue():
	if _toast_active: return
	if not is_instance_valid(_toast_layer) or not _toast_layer.is_inside_tree():
		_process_toast_queue.call_deferred()
		return
	while not _toast_queue.is_empty():
		var notice: Dictionary = _toast_queue.pop_front()
		if not _notice_is_current(notice): continue
		_toast_active = true
		_active_notice_data = notice
		_present_notice(notice)
		return
	_active_notice_data = {}

func _show_toast(id: String):
	_queue_toast(id)

func _present_notice(notice: Dictionary):
	var rank_color: Color = notice.color
	var font = load(TOAST_FONT_PATH)
	var width = minf(540.0, get_viewport().get_visible_rect().size.x - 32.0)
	var margin = MarginContainer.new()
	margin.name = "Notification"
	margin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	margin.offset_left = -width - 16.0
	margin.offset_top = 20.0
	margin.offset_right = -16.0
	margin.offset_bottom = 180.0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_layer.add_child(margin)
	_active_notice = margin
	_toast_closing = false
	notification_visibility_changed.emit(true)

	var panel = preload("res://scripts/MenuScripts/ToastCard.gd").new()
	panel.name = "Card"
	margin.add_child(panel)
	panel.dismiss_requested.connect(_dismiss_notice)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.1, 0.96)
	style.set_border_width_all(3)
	style.border_color = rank_color
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	var hbox = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)
	var strip = ColorRect.new()
	strip.color = rank_color
	strip.custom_minimum_size = Vector2(6, 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(strip)
	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	hbox.add_child(vbox)
	for item in [[notice.heading, 18, rank_color], [notice.name, 28, Color(0.94, 0.96, 0.92)], [notice.desc, 18, Color(0.75, 0.78, 0.72)]]:
		var label = Label.new()
		label.text = item[0]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", item[1])
		label.add_theme_color_override("font_color", item[2])
		if item[1] != 18 or item[0] == notice.heading: label.add_theme_font_override("font", font)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if notice.has("scope") and item[0] == notice.name:
			var title_margin = MarginContainer.new()
			title_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title_margin.add_theme_constant_override("margin_top", 12)
			vbox.add_child(title_margin)
			title_margin.add_child(label)
		else:
			vbox.add_child(label)
	var close = Button.new()
	close.name = "Close"
	close.text = "×"
	close.tooltip_text = "Закрыть уведомление"
	close.custom_minimum_size = Vector2(48, 48)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.add_theme_font_size_override("font_size", 28)
	var close_style = StyleBoxFlat.new()
	close_style.bg_color = Color(0.18, 0.22, 0.18)
	close_style.set_corner_radius_all(8)
	close.add_theme_stylebox_override("normal", close_style)
	close.add_theme_stylebox_override("hover", close_style)
	close.add_theme_stylebox_override("pressed", close_style)
	hbox.add_child(close)
	close.pressed.connect(panel.dismiss)
	margin.modulate.a = 0.0
	_toast_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_toast_tween.tween_property(margin, "modulate:a", 1.0, 0.2)
	_toast_tween.tween_interval(float(notice.duration))
	_toast_tween.tween_callback(_dismiss_notice)

func _dismiss_notice():
	if _toast_closing or not is_instance_valid(_active_notice): return
	_toast_closing = true
	if _toast_tween and _toast_tween.is_running(): _toast_tween.kill()
	var notice = _active_notice
	_toast_tween = create_tween()
	_toast_tween.tween_property(notice, "modulate:a", 0.0, 0.15)
	_toast_tween.tween_callback(func():
		if is_instance_valid(notice):
			notice.hide()
			notice.queue_free()
		_active_notice = null
		_active_notice_data = {}
		_toast_closing = false
		_toast_active = false
		notification_visibility_changed.emit(false)
		_process_toast_queue.call_deferred()
	)
# endregion
