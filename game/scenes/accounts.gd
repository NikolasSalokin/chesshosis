extends Control
## Меню выбора аккаунта после кнопки «Старт игры»: до трёх аккаунтов,
## создание нового (уникальный ID, ник, цвет фигур) или вход в существующий.

const ACCENT := Color(0.913, 0.271, 0.376)
const ACCENT_DARK := Color(0.70, 0.19, 0.28)
const TEXT_COLOR := Color(0.94, 0.94, 0.96)
const MUTED := Color(0.62, 0.64, 0.73)

var _slots_box: VBoxContainer
var _list_box: VBoxContainer
var _form_box: VBoxContainer
var _nick_edit: LineEdit
var _color_option: OptionButton
var _form_error: Label
var _create_btn: Button
var _cancel_btn: Button
var _play_buttons: Dictionary = {}
var _delete_buttons: Dictionary = {}
var _create_buttons: Array[Button] = []
var _delete_box: VBoxContainer
var _delete_label: Label
var _delete_target := ""


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Bg"
	bg.color = Color(0.06, 0.065, 0.13, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var title := Label.new()
	title.name = "Title"
	title.text = "Аккаунты"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color.WHITE)
	var black := _load_font("res://assets/fonts/NotoSans-Black.ttf")
	if black != null:
		title.add_theme_font_override("font", black)
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Выберите аккаунт или создайте новый — до трёх"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", MUTED)
	vb.add_child(subtitle)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 14)
	vb.add_child(_list_box)

	_slots_box = VBoxContainer.new()
	_slots_box.name = "Slots"
	_slots_box.add_theme_constant_override("separation", 10)
	_list_box.add_child(_slots_box)

	var back_row := HBoxContainer.new()
	back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_list_box.add_child(back_row)
	var back_btn := Button.new()
	back_btn.name = "BackButton"
	back_btn.text = "Назад"
	back_btn.custom_minimum_size = Vector2(200, 44)
	_style_button(back_btn)
	back_btn.pressed.connect(_on_back_pressed)
	back_row.add_child(back_btn)

	_form_box = VBoxContainer.new()
	_form_box.name = "CreateForm"
	_form_box.add_theme_constant_override("separation", 10)
	_form_box.visible = false
	vb.add_child(_form_box)

	var form_title := Label.new()
	form_title.text = "Новый аккаунт"
	form_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form_title.add_theme_font_size_override("font_size", 24)
	form_title.add_theme_color_override("font_color", Color.WHITE)
	_form_box.add_child(form_title)

	var nick_label := Label.new()
	nick_label.text = "Ник"
	nick_label.add_theme_font_size_override("font_size", 15)
	nick_label.add_theme_color_override("font_color", MUTED)
	_form_box.add_child(nick_label)

	_nick_edit = LineEdit.new()
	_nick_edit.name = "NickEdit"
	_nick_edit.placeholder_text = "Ваш ник"
	_nick_edit.max_length = 24
	_nick_edit.custom_minimum_size = Vector2(0, 42)
	_nick_edit.add_theme_font_size_override("font_size", 18)
	_form_box.add_child(_nick_edit)

	var color_label := Label.new()
	color_label.text = "Цвет фигур"
	color_label.add_theme_font_size_override("font_size", 15)
	color_label.add_theme_color_override("font_color", MUTED)
	_form_box.add_child(color_label)

	_color_option = OptionButton.new()
	_color_option.name = "ColorOption"
	_color_option.add_item("Белые")
	_color_option.add_item("Чёрные")
	_color_option.selected = 0
	_color_option.custom_minimum_size = Vector2(0, 42)
	_color_option.add_theme_font_size_override("font_size", 17)
	_form_box.add_child(_color_option)

	_form_error = Label.new()
	_form_error.name = "FormError"
	_form_error.text = ""
	_form_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form_error.add_theme_font_size_override("font_size", 14)
	_form_error.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))
	_form_box.add_child(_form_error)

	var form_buttons := HBoxContainer.new()
	form_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	form_buttons.add_theme_constant_override("separation", 12)
	_form_box.add_child(form_buttons)

	_create_btn = Button.new()
	_create_btn.name = "CreateButton"
	_create_btn.text = "Создать"
	_create_btn.custom_minimum_size = Vector2(180, 44)
	_style_button(_create_btn)
	_create_btn.pressed.connect(_on_create_pressed)
	form_buttons.add_child(_create_btn)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelButton"
	_cancel_btn.text = "Отмена"
	_cancel_btn.custom_minimum_size = Vector2(160, 44)
	_style_button(_cancel_btn)
	_cancel_btn.pressed.connect(_on_form_cancel_pressed)
	form_buttons.add_child(_cancel_btn)

	_delete_box = VBoxContainer.new()
	_delete_box.name = "DeleteConfirm"
	_delete_box.add_theme_constant_override("separation", 12)
	_delete_box.visible = false
	vb.add_child(_delete_box)

	var delete_title := Label.new()
	delete_title.text = "Удалить аккаунт?"
	delete_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	delete_title.add_theme_font_size_override("font_size", 24)
	delete_title.add_theme_color_override("font_color", Color.WHITE)
	_delete_box.add_child(delete_title)

	_delete_label = Label.new()
	_delete_label.name = "DeleteLabel"
	_delete_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delete_label.add_theme_font_size_override("font_size", 15)
	_delete_label.add_theme_color_override("font_color", MUTED)
	_delete_box.add_child(_delete_label)

	var delete_buttons := HBoxContainer.new()
	delete_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	delete_buttons.add_theme_constant_override("separation", 12)
	_delete_box.add_child(delete_buttons)

	var delete_confirm := Button.new()
	delete_confirm.name = "ConfirmDeleteButton"
	delete_confirm.text = "Удалить"
	delete_confirm.custom_minimum_size = Vector2(160, 44)
	_style_delete_button(delete_confirm)
	delete_confirm.pressed.connect(_on_delete_confirm_pressed)
	delete_buttons.add_child(delete_confirm)

	var delete_cancel := Button.new()
	delete_cancel.name = "CancelDeleteButton"
	delete_cancel.text = "Отмена"
	delete_cancel.custom_minimum_size = Vector2(160, 44)
	_style_button(delete_cancel)
	delete_cancel.pressed.connect(_on_delete_cancel_pressed)
	delete_buttons.add_child(delete_cancel)


func _load_font(path: String) -> FontFile:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is FontFile:
			return res
	return null


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.110, 0.215, 0.98)
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	sb.border_color = ACCENT
	sb.shadow_size = 10
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.set_content_margin_all(26.0)
	return sb


func _card_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.145, 0.150, 0.285, 0.95)
	sb.set_corner_radius_all(10)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.28, 0.30, 0.50, 1.0)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	return sb


func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb


func _style_button(btn: Button) -> void:
	var bold := _load_font("res://assets/fonts/NotoSans-Bold.ttf")
	if bold != null:
		btn.add_theme_font_override("font", bold)
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", TEXT_COLOR)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _flat(Color(0.145, 0.150, 0.285)))
	btn.add_theme_stylebox_override("hover", _flat(ACCENT))
	btn.add_theme_stylebox_override("pressed", _flat(ACCENT_DARK))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _style_delete_button(btn: Button) -> void:
	var bold := _load_font("res://assets/fonts/NotoSans-Bold.ttf")
	if bold != null:
		btn.add_theme_font_override("font", bold)
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", TEXT_COLOR)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _flat(Color(0.38, 0.13, 0.17)))
	btn.add_theme_stylebox_override("hover", _flat(Color(0.72, 0.20, 0.26)))
	btn.add_theme_stylebox_override("pressed", _flat(Color(0.50, 0.12, 0.16)))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _refresh() -> void:
	_play_buttons.clear()
	_delete_buttons.clear()
	_create_buttons.clear()
	for child in _slots_box.get_children():
		_slots_box.remove_child(child)
		child.queue_free()
	for i in GameState.MAX_ACCOUNTS:
		if i < GameState.accounts.size():
			_slots_box.add_child(_build_account_card(GameState.accounts[i]))
		else:
			_slots_box.add_child(_build_empty_card(i))


func _build_account_card(acc: Dictionary) -> Control:
	var id := str(acc.get("id", ""))
	var color_text := "Чёрные" if str(acc.get("color", "white")) == "black" else "Белые"
	var card := PanelContainer.new()
	card.name = "Account_%s" % id
	card.add_theme_stylebox_override("panel", _card_style())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	hb.add_child(info)

	var nick := Label.new()
	nick.name = "Nickname"
	nick.text = str(acc.get("nickname", "Игрок"))
	nick.add_theme_font_size_override("font_size", 20)
	nick.add_theme_color_override("font_color", Color.WHITE)
	info.add_child(nick)

	var meta := Label.new()
	meta.name = "Meta"
	meta.text = "ID: %s  •  %s" % [id, color_text]
	meta.add_theme_font_size_override("font_size", 13)
	meta.add_theme_color_override("font_color", MUTED)
	info.add_child(meta)

	var play := Button.new()
	play.name = "PlayButton"
	play.text = "Играть"
	play.custom_minimum_size = Vector2(110, 40)
	_style_button(play)
	play.pressed.connect(_on_account_pressed.bind(id))
	hb.add_child(play)
	_play_buttons[id] = play

	var del := Button.new()
	del.name = "DeleteButton"
	del.text = "Удалить"
	del.custom_minimum_size = Vector2(110, 40)
	_style_delete_button(del)
	del.pressed.connect(_open_delete_confirm.bind(id))
	hb.add_child(del)
	_delete_buttons[id] = del
	return card


func _build_empty_card(index: int) -> Control:
	var card := PanelContainer.new()
	card.name = "EmptySlot_%d" % index
	card.add_theme_stylebox_override("panel", _card_style())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)

	var label := Label.new()
	label.text = "Слот %d — пусто" % (index + 1)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", MUTED)
	hb.add_child(label)

	var create := Button.new()
	create.name = "CreateAccountButton"
	create.text = "Создать аккаунт"
	create.custom_minimum_size = Vector2(190, 40)
	_style_button(create)
	create.pressed.connect(_open_create_form)
	hb.add_child(create)
	_create_buttons.append(create)
	return card


func _open_create_form() -> void:
	_form_error.text = ""
	_nick_edit.text = ""
	_color_option.selected = 1 if GameState.player_color() == "black" else 0
	_delete_box.visible = false
	_list_box.visible = false
	_form_box.visible = true
	_nick_edit.grab_focus()


func _on_form_cancel_pressed() -> void:
	_form_box.visible = false
	_list_box.visible = true
	_refresh()


func _open_delete_confirm(id: String) -> void:
	var acc: Dictionary = GameState.get_account(id)
	if acc.is_empty():
		return
	_delete_target = id
	_delete_label.text = "Удалить аккаунт «%s»? Его прогресс (колода, наклейки, рисунок) будет потерян." % str(acc.get("nickname", "Игрок"))
	_form_box.visible = false
	_list_box.visible = false
	_delete_box.visible = true


func _on_delete_cancel_pressed() -> void:
	_delete_target = ""
	_delete_box.visible = false
	_list_box.visible = true
	_refresh()


func _on_delete_confirm_pressed() -> void:
	if _delete_target == "":
		return
	GameState.delete_account(_delete_target)
	_delete_target = ""
	_delete_box.visible = false
	_list_box.visible = true
	_refresh()


func _on_create_pressed() -> void:
	_form_error.text = ""
	var color := "black" if _color_option.selected == 1 else "white"
	var acc: Dictionary = GameState.create_account(_nick_edit.text, color)
	if acc.is_empty():
		_form_error.text = "Достигнут лимит аккаунтов (%d)" % GameState.MAX_ACCOUNTS
		return
	_enter_lobby()


func _on_account_pressed(id: String) -> void:
	if GameState.select_account(id):
		_enter_lobby()


func _enter_lobby() -> void:
	Transitions.goto_scene("res://scenes/lobby.tscn")


func _on_back_pressed() -> void:
	Transitions.goto_scene("res://scenes/menu.tscn")
