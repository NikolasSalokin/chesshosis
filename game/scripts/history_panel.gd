class_name HistoryPanel
extends PanelContainer
## Панель обзора истории ходов: список ходов с переходом по клику,
## кнопки «в начало / назад / вперёд / в конец» и отмена хода.
## Используется в локальном режиме и против бота; в онлайн-режиме скрыта.

signal history_changed          ## партия изменилась после отката/повтора (снять выделение, обновить статус)
signal undo_requested           ## игрок просит отменить ход (решает сцена: в режиме бота — два хода)

const TYPE_LETTERS := {
	"pawn": "", "knight": "К", "bishop": "С", "rook": "Л",
	"queen": "Ф", "king": "Кр",
}

var _logic: RefCounted
var _list: VBoxContainer
var _status: Label
var _nav: Dictionary = {}       # имя -> Button
var _undo_btn: Button
var _enabled := true


func bind(logic: RefCounted) -> void:
	_logic = logic
	_build()
	refresh()


func _build() -> void:
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	add_child(h)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	h.add_child(nav)
	for spec in [["«", "_first"], ["‹", "_prev"], ["›", "_next"], ["»", "_last"]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(34, 34)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(Callable.create(self, spec[1]))
		nav.add_child(b)
		_nav[spec[1]] = b

	_undo_btn = Button.new()
	_undo_btn.text = "↩ Отменить"
	_undo_btn.add_theme_font_size_override("font_size", 14)
	_undo_btn.pressed.connect(_undo)
	h.add_child(_undo_btn)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(220, 96)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_status.add_theme_constant_override("outline_size", 4)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(240, 0)
	h.add_child(_status)


func set_enabled(on: bool) -> void:
	_enabled = on
	modulate.a = 1.0 if on else 0.45
	for b in _nav.values():
		b.disabled = not on
	_undo_btn.disabled = not on


func refresh() -> void:
	if _logic == null:
		return
	_clear_list()
	var applied: Array = _logic.history
	var undone: Array = _logic.redo_stack
	# Полный список ходов: сыгранные + отменённые (в хронологическом порядке).
	var full: Array = applied.duplicate()
	for i in range(undone.size() - 1, -1, -1):
		full.append(undone[i])
	var current: int = applied.size()
	for i in range(full.size()):
		var b := Button.new()
		b.text = _move_text(full[i], i)
		b.add_theme_font_size_override("font_size", 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(110, 26)
		if i < current:
			b.add_theme_color_override("font_color", Color(0.92, 0.92, 0.96))
		else:
			b.add_theme_color_override("font_color", Color(0.55, 0.55, 0.62))
		if i == current - 1:
			b.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
		b.pressed.connect(_jump.bind(i))
		_list.add_child(b)
	if current == 0:
		_status.text = "Начальная позиция"
	elif current == full.size():
		_status.text = "Текущий ход: %d из %d" % [current, full.size()]
	else:
		_status.text = "Просмотр: ход %d из %d" % [current, full.size()]
	_scroll_to_end()


func _jump(index: int) -> void:
	if not _enabled:
		return
	var current: int = _logic.history.size()
	if index == current:
		return
	if index < current:
		_logic.undo_to(index)
	else:
		_logic.redo_to(index)
	refresh()
	history_changed.emit()


func _undo() -> void:
	if not _enabled:
		return
	undo_requested.emit()


func _first() -> void:
	_jump(0)


func _prev() -> void:
	_jump(_logic.history.size() - 1)


func _next() -> void:
	_jump(_logic.history.size() + 1)


func _last() -> void:
	_jump(_logic.history.size() + _logic.redo_stack.size())


func _clear_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()


func _scroll_to_end() -> void:
	# Вызывается со сцены через один кадр, чтобы список уже успел перестроиться.
	if not is_inside_tree():
		return
	call_deferred("_defer_scroll_end")


func _defer_scroll_end() -> void:
	var scroll: ScrollContainer = _list.get_parent()
	if scroll == null:
		return
	var bar := scroll.get_v_scroll_bar()
	if bar != null:
		bar.value = bar.max_value


func _move_text(move: Dictionary, index: int) -> String:
	var letter: String = TYPE_LETTERS.get(move.get("type", ""), "")
	var from_s := _sq_name(move.get("from", Vector2i.ZERO))
	var to_s := _sq_name(move.get("to", Vector2i.ZERO))
	var head := ""
	if index % 2 == 0:
		head = "%d. " % [index / 2 + 1]
	else:
		head = "… "
	var sep := "→"
	if not (move.get("captures", []) as Array).is_empty():
		sep = "×"
	var s := head + letter + from_s + sep + to_s
	if move.get("special", "") == "castling":
		var f: Vector2i = move.get("from", Vector2i.ZERO)
		var t: Vector2i = move.get("to", Vector2i.ZERO)
		s = head + ("0-0" if t.x > f.x else "0-0-0")
	if not (move.get("captures", []) as Array).is_empty() and move.get("special", "") == "en_passant":
		s += " e.p."
	var promo: String = move.get("promotion", "")
	if promo != "":
		s += "=" + TYPE_LETTERS.get(promo, promo)
	return s


func _sq_name(sq: Vector2i) -> String:
	return String.chr(97 + sq.x) + str(8 - sq.y)