extends CanvasLayer

signal surrendered
signal finished(result: String)

const COIN = preload("res://scripts/MenuScripts/FateCoin.gd")
const FONT = preload("res://assets/fate/terminal.fnt")
const SHONEN = preload("res://assets/fonts/ofont.ru_Shonen.ttf")
const DESIGN := Vector2(1280,720)
const GREEN := Color("518739")
const RED := Color("ac4537")
const NOISE_DB := -14.0
const LOSS_NOISE_DB := -6.0

var _panel := Control.new()
var _noise := ShaderMaterial.new()
var _sound := AudioStreamPlayer.new()
var _white_noise := AudioStreamPlayer.new()
var _buttons: Array[Button] = []
var _coin: COIN
var _state := "choice"
var _busy := false
var _paused_music := false
var _owns_pause := false
var _rng := RandomNumberGenerator.new()

func _ready():
	name = "FateWindow"
	layer = 300
	process_mode = Node.PROCESS_MODE_ALWAYS
	_owns_pause = true
	get_tree().paused = true
	# Boss tracks are played by an always-processing autoload.
	if AudioManager._player.playing and not AudioManager._player.stream_paused:
		AudioManager._player.stream_paused = true
		_paused_music = true
	var black := ColorRect.new()
	black.color = Color.BLACK
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var screen := TextureRect.new()
	screen.texture = preload("res://assets/fate/screen.png")
	_noise.shader = preload("res://assets/fate/interference.gdshader")
	screen.material = _noise
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	screen.add_child(_panel)
	_panel.size = DESIGN
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_panel.draw.connect(_draw_panel)
	get_viewport().size_changed.connect(_resize)
	_resize()
	_sound.bus = "SFX"
	add_child(_sound)
	_white_noise.bus = "Music"
	_white_noise.stream = preload("res://assets/Music/White Noise.mp3")
	_white_noise.volume_db = NOISE_DB
	add_child(_white_noise)
	_white_noise.play()
	_button("ИСПЫТАТЬ УДАЧУ", Rect2(260,543,361,81), GREEN, _toss)
	_button("ПРИНЯТЬ СУДЬБУ", Rect2(659,543,361,81), RED, _surrender)
	var refresh := Timer.new()
	refresh.wait_time = 0.1
	refresh.autostart = true
	refresh.timeout.connect(_panel.queue_redraw)
	add_child(refresh)

func _resize():
	var screen := _panel.get_parent() as TextureRect
	var viewport := get_viewport().get_visible_rect().size
	var factor := minf(viewport.x / DESIGN.x, viewport.y / DESIGN.y)
	screen.scale = Vector2.ONE * factor
	screen.position = (viewport - DESIGN * factor) / 2

func _style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(2)
	style.border_color = border
	return style

func _button(title: String, rect: Rect2, color: Color, action: Callable):
	var btn := Button.new()
	btn.text = title
	btn.focus_mode = Control.FOCUS_NONE
	btn.position = rect.position
	btn.size = rect.size
	btn.add_theme_font_override("font", SHONEN)
	btn.add_theme_font_size_override("font_size", 46 if title == "..." else 31)
	btn.add_theme_color_override("font_outline_color", color.darkened(0.7))
	btn.add_theme_constant_override("outline_size", 4)
	for kind in ["normal","hover","pressed"]:
		var style := _style(color.lightened(0.08) if kind == "hover" else color, color.lightened(0.38), 16)
		if title == "...": style.content_margin_bottom = 26
		style.shadow_color = color.darkened(0.55)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 6)
		btn.add_theme_stylebox_override(kind, style)
	btn.set_meta("tint", color)
	btn.button_down.connect(func():
		if not _busy:
			btn.create_tween().tween_property(btn,"position:y",rect.position.y + 6,0.085))
	btn.button_up.connect(func():
		if not _busy: btn.position = rect.position)
	btn.pressed.connect(func():
		if _busy: return
		_busy = true
		btn.position.y = rect.position.y + 6
		await get_tree().create_timer(0.065).timeout
		_clear_buttons()
		action.call()
	)
	_panel.add_child(btn)
	_buttons.append(btn)

func _clear_buttons():
	for btn in _buttons:
		btn.hide()
		btn.queue_free()
	_buttons.clear()
	_panel.queue_redraw()

func _surrender():
	_raise_noise()
	surrendered.emit()
	_play_click()
	_result("surrender")

func _toss():
	_state = "flip"
	_coin = COIN.new()
	_coin.won = _rng.randf() < 0.5
	if not _coin.won:
		_coin.landed.connect(_raise_noise, CONNECT_ONE_SHOT)
	_coin.position = DESIGN / 2
	_coin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_panel.add_child(_coin)
	_sound.stream = preload("res://assets/fate/luck.wav") if _coin.won else preload("res://assets/fate/loss.wav")
	_sound.play()
	_busy = false

func _raise_noise():
	create_tween().tween_property(_white_noise, "volume_db", LOSS_NOISE_DB, 0.35)

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return
	if _state != "flip" or _busy: return
	# Finish on release so this same touch cannot press the new result button.
	var tap: bool = (event is InputEventScreenTouch and not event.pressed) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed)
	if not tap and not event.is_action_pressed("ui_accept"): return
	get_viewport().set_input_as_handled()
	if _coin.elapsed < COIN.DURATION: return
	var won := _coin.won
	_coin.queue_free()
	_play_click()
	_result("wings" if won else "skull")

func _play_click():
	_sound.stream = preload("res://assets/fate/click.wav")
	_sound.play()

func _result(outcome: String):
	_state = outcome
	_noise.set_shader_parameter("loss", outcome == "skull")
	_busy = false
	_button("...", Rect2(503,545,274,79), GREEN if outcome == "wings" else RED, _finish)
	_panel.queue_redraw()

func _finish():
	hide()
	_resume()
	finished.emit(_state)
	queue_free()

func _resume():
	if not _owns_pause: return
	_owns_pause = false
	_white_noise.stop()
	if _paused_music and is_instance_valid(AudioManager._player):
		AudioManager._player.stream_paused = false
	get_tree().paused = false

func _exit_tree():
	_resume()

func _box(rect: Rect2):
	_panel.draw_style_box(_style(Color("020202"), Color("555555"),16),rect)

func _line(text: String, y: float, size := 30):
	_panel.draw_string(FONT,Vector2(0,y + FONT.get_ascent(size)),text,HORIZONTAL_ALIGNMENT_CENTER,1280,size)

func _draw_panel():
	match _state:
		"choice":
			_box(Rect2(146,146,988,316))
			_line("ОЙ... ТЫ ПОПАЛ ТУДА, КУДА НЕ НАДО.",181,40)
			_line("МОЖЕТ, Я ГДЕ-ТО ОСТАВИЛ ЛАЗЕЙКУ, МОЖЕТ, ЭТО",254)
			_line("СЛУЧАЙНОСТЬ, А МОЖЕТ, ТЫ САМ ШЁЛ К ТАКОМУ ИСХОДУ.",292)
			_line("ХОЧЕШЬ ПРИНЯТЬ СУДЬБУ ИЛИ ПОПЫТАЕШЬ УДАЧУ",359)
			_line("ВЕРНУТЬСЯ НЕВРЕДИМЫМ?",397)
		"surrender":
			_box(Rect2(236,232,808,154))
			_line("ЗАБУДЬ ЭТО МЕСТО.",287,40)
		"wings":
			_panel.draw_texture_rect(COIN.WINGS,Rect2(516,75,248,248),false)
			_box(Rect2(235,349,810,164))
			_line("ХМ. ТЕБЕ ПОВЕЗЛО.",372)
			_line("БОЛЬШЕ НЕ ПРИХОДИ В ЭТО МЕСТО.",414)
			_line("ТЫ НИЧЕГО НЕ ВИДЕЛ...",456)
		"skull":
			_box(Rect2(550,247,180,124))
			_line("...",261,60)
	for btn in _buttons:
		var tint: Color = btn.get_meta("tint")
		var rect := btn.get_rect()
		for i in (170 if _state == "skull" else 60):
			var side := 1 if i%2 else -1
			var x := rect.get_center().x + side*(rect.size.x/2 + _rng.randf_range(-32,30))
			var width := _rng.randf_range(3,120 if _state == "skull" else 57)
			var y := rect.position.y + _rng.randf_range(-5,rect.size.y+11)
			var strip := Rect2(x,y,side*width,_rng.randf_range(1,5)).abs()
			_panel.draw_rect(strip, Color(tint,_rng.randf_range(0.2,0.75)))
