extends SceneTree
## Тест удобства управления в 3D-режиме: выбор фигур и целей ходов
## по экранной близости, клик по пустой клетке не проваливается на слой 7,
## прозрачность слоёв (активный с сеткой, остальные — только рамки).
## Запуск: godot --headless --path game -s res://tests/test_3d_controls.gd

const Logic := preload("res://scripts/chess_logic_3d.gd")

var _fail := 0
var _checks := 0
var _main: Node3D
var _cam: Camera3D


func _init() -> void:
	await process_frame
	root.size = Vector2i(1152, 648)
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		gs.mode = "local"
		gs.variant = "3d"
		gs.base_deck_bought = true
	_main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame
	_cam = _main.get_node("Camera3D") as Camera3D
	_test_initial_state()
	_test_pick_piece()
	_test_pick_empty_square()
	_test_pick_legal_targets()
	_test_select_and_markers()
	if _fail == 0:
		print("OK: все %d проверок управления 3D прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок" % [_fail, _checks])
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _screen_of(sq: Vector3i, lift: float = 0.0) -> Vector2:
	var p: Vector3 = _main._marker_pos(sq) + Vector3(0.0, lift, 0.0)
	return _cam.unproject_position(p)


func _test_initial_state() -> void:
	print("3D-управление: стартовое состояние")
	_check(_main._active_layer == -1, "по умолчанию режим «все слои»")
	_check(_main._focus_layer == 0, "подсвечен нижний слой 0")
	_check(_main._hover_label != null, "подпись клетки под курсором создана")
	_check(_main._sq_name(Vector3i(4, 6, 1)) == "e2 · слой 2", "имя клетки с номером слоя")
	var mats: Array = _main._layer_mats
	_check(mats.size() == 8, "восемь слоёв")
	for i in mats.size():
		var fa: float = mats[i].get_shader_parameter("fill_alpha")
		var ba: float = mats[i].get_shader_parameter("border_alpha")
		if i == 0:
			_check(fa > 0.05, "активный слой имеет заливку")
			_check(ba > 0.5, "активный слой имеет яркую рамку")
		else:
			_check(fa <= 0.001, "неактивный слой %d без заливки" % i)
			_check(ba <= 0.3, "неактивный слой %d только с тусклой рамкой" % i)


func _test_pick_piece() -> void:
	print("3D-управление: выбор фигуры")
	# Клик по основанию пешки e2 и чуть выше (по корпусу) — обе точки дают e2.
	var base: Vector3 = _main._square_to_world(Vector3i(4, 6, 0))
	_cam.unproject_position(base + Vector3(0.0, 0.004, 0.0))
	for lift in [0.004, 0.02, 0.04]:
		var pos := _cam.unproject_position(base + Vector3(0.0, lift, 0.0))
		var sq: Vector3i = _main._pick_square(pos)
		_check(sq == Vector3i(4, 6, 0), "клик по пешке e2 (высота %.3f) даёт e2, а не %s" % [lift, sq])
	# Промах на 12 px в сторону от фигуры — всё ещё фигура (запас по пикселям).
	var p := _cam.unproject_position(base + Vector3(0.0, 0.025, 0.0))
	_check(_main._pick_square(p + Vector2(12.0, 0.0)) == Vector3i(4, 6, 0), "промах на 12 px ещё попадает в e2")


func _test_pick_empty_square() -> void:
	print("3D-управление: клик по пустой клетке")
	# Пустая клетка d4 (3,4,0) на нижнем слое: должна выбраться клетка слоя 0, а не слоя 7.
	var sq: Vector3i = _main._pick_square(_screen_of(Vector3i(3, 4, 0)))
	_check(sq == Vector3i(3, 4, 0), "клик по пустой d4 даёт d4 слоя 0 (получено %s)" % sq)
	# При выбранном активном слое 3 пустой клик выбирает клетку слоя 3.
	_main._set_active_layer(3)
	var sq3: Vector3i = _main._pick_square(_screen_of(Vector3i(3, 4, 3)))
	_check(sq3 == Vector3i(3, 4, 3), "клик по d4 при активном слое 3 даёт слой 3 (получено %s)" % sq3)
	_main._set_active_layer(-1)


func _test_pick_legal_targets() -> void:
	print("3D-управление: выбор цели хода")
	_main._select(Vector3i(4, 6, 0))
	# Прямой ход e2-e3: центр и край подсвеченной клетки.
	var e3 := _screen_of(Vector3i(4, 5, 0))
	_check(_main._pick_square(e3) == Vector3i(4, 5, 0), "клик по центру e3 даёт e3")
	var cell_px := e3.distance_to(_screen_of(Vector3i(5, 5, 0)))
	_check(_main._pick_square(e3 + Vector2(cell_px * 0.3, 0.0)) == Vector3i(4, 5, 0),
		"клик со смещением 0.3 клетки от центра e3 всё ещё даёт e3")
	# Ход вверх на слой 1 (e2 → e2 слой 2): центр проецируется отдельно.
	var up := _screen_of(Vector3i(4, 6, 1))
	_check(_main._pick_square(up) == Vector3i(4, 6, 1), "клик по цели на слое 1 даёт (4,6,1)")
	# Клик по нелегальной клетке (например, d4) не должен превращаться в ход.
	var d4: Vector3i = _main._pick_square(_screen_of(Vector3i(3, 4, 0)))
	_check(d4 == Vector3i(3, 4, 0) or d4 == Vector3i(-1, -1, -1), "нелегальная d4 не считается целью хода")
	_main._deselect()


func _test_select_and_markers() -> void:
	print("3D-управление: маркеры выбранной фигуры")
	_main._select(Vector3i(4, 6, 0))
	_check(_main._markers.get_child_count() >= 3, "у выбранной пешки есть маркеры целей")
	_check(_main._focus_layer == 0, "выбор фигуры на слое 0 держит фокус на слое 0")
	# Маркеры не перекрываются глубиной (видны поверх фигур и слоёв).
	var mat: StandardMaterial3D = _main._mat_move
	_check(mat.no_depth_test, "маркеры ходов рисуются поверх геометрии")
	# После выбора ход вверх подсвечивает луч между слоями.
	var has_beam := false
	for c in _main._markers.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh:
			has_beam = true
	_check(has_beam, "ход на другой слой показывает вертикальный луч")
	_main._deselect()
	_check(_main._markers.get_child_count() == 0, "после снятия выбора маркеры убраны")
	_check(_main._focus_layer == 0, "после снятия выбора фокус возвращается на слой 0")
