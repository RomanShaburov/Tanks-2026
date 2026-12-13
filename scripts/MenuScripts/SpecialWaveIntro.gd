extends CanvasLayer

signal closed

const RULES = preload("res://scripts/Levels/EndlessWaveRules.gd")
const ACCENT = Color(0.74, 0.82, 0.56)
var _panel: PanelContainer
var _modifier_count: int = 0
var _closed: bool = false

func _init():
	layer = 250
	process_mode = Node.PROCESS_MODE_ALWAYS

func show_wave(_wave: int, modifiers: Array):
	_modifier_count = modifiers.size()
	var font = load(AchievementManager.TOAST_FONT_PATH)
	var backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.03, 0.02, 0.72)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "SpecialWavePanel"
	_panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.12, 0.1), Color(0.4, 0.47, 0.34), 24))
	center.add_child(_panel)
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	_panel.add_child(column)
	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	var header_spacer = Control.new()
	header_spacer.custom_minimum_size.x = 60
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(header_spacer)
	var heading = Label.new()
	heading.text = "ОСОБАЯ ВОЛНА"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_override("font", font)
	heading.add_theme_font_size_override("font_size", 30)
	heading.add_theme_color_override("font_color", ACCENT)
	header.add_child(heading)
	var cross = _button("×", font, Vector2(60, 56))
	cross.name = "Close"
	cross.tooltip_text = "Закрыть и начать волну"
	header.add_child(cross)
	var cards = VBoxContainer.new()
	cards.name = "ModifierCards"
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 14)
	column.add_child(cards)
	for modifier in modifiers:
		var info: Dictionary = RULES.SPECIALS[modifier]
		var card = PanelContainer.new()
		card.name = modifier
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _style(Color(0.16, 0.19, 0.14), ACCENT, 20))
		cards.add_child(card)
		var text_column = VBoxContainer.new()
		text_column.add_theme_constant_override("separation", 12)
		card.add_child(text_column)
		var title = Label.new()
		title.text = info.name
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_override("font", font)
		title.add_theme_font_size_override("font_size", 32)
		title.add_theme_color_override("font_color", Color(0.94, 0.96, 0.92))
		text_column.add_child(title)
		var description = Label.new()
		description.text = info.desc
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.add_theme_font_size_override("font_size", 24)
		description.add_theme_color_override("font_color", Color(0.8, 0.84, 0.76))
		text_column.add_child(description)
	var confirm = _button("ПОНЯТНО", font, Vector2(280, 68))
	confirm.name = "Confirm"
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(confirm)
	_fit_panel()
	get_viewport().size_changed.connect(_fit_panel)

func _style(background: Color, border: Color, padding: int) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(padding)
	return style

func _button(text: String, font: Font, minimum_size: Vector2) -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_stylebox_override("normal", _style(Color(0.22, 0.27, 0.19), Color(0.4, 0.47, 0.34), 8))
	button.add_theme_stylebox_override("hover", _style(Color(0.29, 0.35, 0.24), ACCENT, 8))
	button.add_theme_stylebox_override("pressed", _style(Color(0.16, 0.2, 0.14), ACCENT, 8))
	button.pressed.connect(close)
	return button

func _fit_panel():
	var viewport_size = get_viewport().get_visible_rect().size
	_panel.custom_minimum_size = Vector2(minf(900, viewport_size.x - 48), minf(540 if _modifier_count > 1 else 400, viewport_size.y - 48))

func _unhandled_key_input(event):
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func close():
	if _closed: return
	_closed = true
	visible = false
	closed.emit()
	queue_free()
