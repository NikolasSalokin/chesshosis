extends Node
## Переход между сценами: дождь шахматных фигур закрывает экран,
## сцена меняется в тот момент, когда экран полностью перекрыт фигурами,
## затем фигуры тают и новая сцена проявляется.

const PIECE_FONT := 130
const CELL := 84                 # ячейка сетки покрытия: плотнее, чтобы фигуры перекрывали экран без дыр
const EXTRA := 1.35              # запас фигур, чтобы в перекрытии не было дыр
const REF_W := 2560             # эталонное разрешение: пул фигур покрывает и более крупные экраны
const REF_H := 1440
const FALL_MIN := 0.8
const FALL_MAX := 1.5
const START_DELAY_MAX := 0.6    # разброс задержек старта, чтобы фигуры летели волнами
const COVER_TIMEOUT := 2.6      # если покрытие так и не собралось — меняем сцену по таймауту
const VEIL_FADE := 0.6         # вуаль успевает стать полностью непрозрачной до смены сцены
const REVEAL_TIME := 0.9
const HOLD_FRAMES := 5
const VEIL_COLOR := Color(0.035, 0.045, 0.08)
const SYMBOLS := ["♔", "♕", "♖", "♗", "♘", "♙", "♚", "♛", "♜", "♝", "♞", "♟"]
const WHITE := Color(0.92, 0.92, 0.95)
const ACCENT := Color(0.913, 0.271, 0.376)
const FONT_PATH := "res://assets/fonts/NotoSansSymbols2-Regular.ttf"

var _layer: CanvasLayer
var _veil: ColorRect
var _pieces: Node2D
var _pool: Array[Label] = []
var _rng := RandomNumberGenerator.new()
var _busy := false
var _covered: PackedByteArray
var _cols := 1
var _rows := 1


func _ready() -> void:
	_rng.randomize()
	_build_overlay()
	_build_pool()


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)

	_veil = ColorRect.new()
	_veil.color = Color(VEIL_COLOR, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_veil)

	_pieces = Node2D.new()
	_layer.add_child(_pieces)


## Пул фигур создаётся один раз; количество фиксировано по эталонному разрешению,
## чтобы покрыть экран любого размера (на меньших экранах лишние фигуры просто вне кадра).
func _build_pool() -> void:
	var font: Font = load(FONT_PATH)
	var cols := maxi(1, int(ceil(REF_W / float(CELL))))
	var rows := maxi(1, int(ceil(REF_H / float(CELL))))
	var count := int(cols * rows * EXTRA) + 1
	for i in count:
		var label := Label.new()
		label.text = SYMBOLS[_rng.randi_range(0, SYMBOLS.size() - 1)]
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", PIECE_FONT)
		var tint := WHITE if _rng.randf() < 0.72 else ACCENT
		# Фигуры полностью непрозрачные + тёмная обводка, чтобы экран был
		# реально закрыт, а не просвечивал сквозь полупрозрачные символы.
		label.add_theme_color_override("font_color", tint)
		label.add_theme_color_override("font_outline_color", Color(VEIL_COLOR, 1.0))
		label.add_theme_constant_override("outline_size", 12)
		label.scale = Vector2.ONE * _rng.randf_range(0.9, 1.8)
		label.visible = false
		_pieces.add_child(label)
		_pool.append(label)


## Перезапуск текущей сцены с тем же переходом.
func reload_scene() -> void:
	goto_scene(get_tree().current_scene.scene_file_path)


## Плавный переход на сцену path.
func goto_scene(path: String) -> void:
	if _busy:
		return
	_busy = true

	_spawn_pieces()
	# Вуаль плавно становится полностью непрозрачной: даже в просветах между
	# фигурами смена сцены не видна.
	var veil := create_tween()
	veil.tween_property(_veil, "color:a", 1.0, VEIL_FADE)

	# Ждём, пока экран целиком перекроют падающие фигуры.
	var elapsed := 0.0
	while not _coverage_complete() and elapsed < COVER_TIMEOUT:
		await get_tree().process_frame
		elapsed += get_process_delta_time()

	get_tree().change_scene_to_file(path)
	for i in HOLD_FRAMES:
		await get_tree().process_frame

	var reveal := create_tween()
	reveal.tween_property(_veil, "color:a", 0.0, REVEAL_TIME)
	var fade := create_tween()
	fade.tween_property(_pieces, "modulate:a", 0.0, REVEAL_TIME)
	await reveal.finished
	_hide_pieces()

	_busy = false


func _spawn_pieces() -> void:
	var vp := get_viewport().get_visible_rect().size
	var cols := maxi(1, int(ceil(vp.x / float(CELL))))
	# Прозрачность сбрасывается здесь, а не в _hide_pieces: tween затухания
	# предыдущего перехода может дописать 0.0 после сброса, и следующий
	# переход остался бы с невидимыми фигурами.
	_pieces.modulate.a = 1.0
	for label in _pool:
		var size := float(PIECE_FONT) * label.scale.x
		label.visible = true
		# Столбец привязан к сетке, так что каждый столбец экрана получает свои фигуры.
		var col := label.get_index() % cols
		label.position = Vector2(
			col * CELL + _rng.randf_range(-CELL * 0.5, CELL * 0.5),
			_rng.randf_range(-vp.y - size * 2.0, -size * 2.5)
		)
		var fall := _rng.randf_range(FALL_MIN, FALL_MAX)
		var tw := create_tween()
		tw.tween_interval(_rng.randf_range(0.0, START_DELAY_MAX))
		tw.tween_property(label, "position:y", vp.y + size * 2.0, fall) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(label, "rotation_degrees", \
			_rng.randf_range(-30.0, 30.0), fall)


## Экран полностью перекрыт, если каждая ячейка сетки попала в прямоугольник какой-то фигуры.
func _coverage_complete() -> bool:
	var vp := get_viewport().get_visible_rect().size
	_cols = maxi(1, int(ceil(vp.x / float(CELL))))
	_rows = maxi(1, int(ceil(vp.y / float(CELL))))
	var total := _cols * _rows
	if _covered.size() != total:
		_covered.resize(total)
	_covered.fill(0)
	for label in _pool:
		if not label.visible:
			continue
		var size := float(PIECE_FONT) * label.scale.x
		var x0 := maxi(0, int(label.position.x / float(CELL)))
		var x1 := mini(_cols - 1, int((label.position.x + size) / float(CELL)))
		var y0 := maxi(0, int(label.position.y / float(CELL)))
		var y1 := mini(_rows - 1, int((label.position.y + size) / float(CELL)))
		for cx in range(x0, x1 + 1):
			for cy in range(y0, y1 + 1):
				_covered[cy * _cols + cx] = 1
	var covered := 0
	for v in _covered:
		covered += v
	return covered == total


func _hide_pieces() -> void:
	for label in _pool:
		label.visible = false
	_pieces.modulate.a = 1.0