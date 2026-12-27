extends SceneTree
## Стартовая колода: без купленной базовой колоды у игрока на доске только
## его король, у противника — все фигуры; наклейка только на короле игрока.
## Запуск: godot --headless --path game -s res://tests/test_starter_deck.gd

const Logic2D := preload("res://scripts/chess_logic.gd")
const Logic3D := preload("res://scripts/chess_logic_3d.gd")

var _fail := 0
var _checks := 0
var _gs: Node


func _init() -> void:
	await process_frame
	_gs = root.get_node_or_null("GameState")
	_check(_gs != null, "автолоад GameState доступен")
	if _gs == null:
		_finish()
		return
	var orig_accounts: Array = (_gs.accounts as Array).duplicate(true)
	var orig_current: String = _gs.current_account_id
	var orig_profile_path: String = _gs.profile_path
	var orig_paint_path: String = _gs.paint_path
	var orig_url_deck: bool = _gs.base_deck_bought
	var orig_stickers: Array[String] = (_gs.equipped_stickers as Array[String]).duplicate()
	var orig_placements: Dictionary = (_gs.sticker_placements as Dictionary).duplicate(true)
	var orig_mode: String = _gs.mode
	var orig_variant: String = _gs.variant
	var orig_difficulty: String = _gs.bot_difficulty
	var orig_paint_empty: bool = _gs.paint_empty
	# Не трогаем реальные профили/аккаунты.
	_gs.profile_path = "user://test_starter_deck_profile.json"
	_gs.paint_path = "user://test_starter_deck_paint.png"
	_gs.equipped_stickers.clear()
	_gs.equipped_stickers.append("star")
	_gs.sticker_placements = {}

	await _test_2d()
	await _test_3d()
	await _test_bot_black()

	_gs.accounts = orig_accounts
	_gs.current_account_id = orig_current
	_gs.profile_path = orig_profile_path
	_gs.paint_path = orig_paint_path
	_gs.base_deck_bought = orig_url_deck
	_gs.equipped_stickers = orig_stickers
	_gs.sticker_placements = orig_placements
	_gs.mode = orig_mode
	_gs.variant = orig_variant
	_gs.bot_difficulty = orig_difficulty
	_gs.paint_empty = orig_paint_empty
	_gs.load_profile()
	_gs.load_paint()
	_finish()


func _set_account(color: String) -> void:
	_gs.accounts = [{"id": "TEST", "nickname": "Тест", "color": color}]
	_gs.current_account_id = "TEST"


func _test_2d() -> void:
	# Белый игрок, колоды нет: только его белый король, у противника все 16.
	_gs.mode = "local"
	_gs.variant = "classic"
	_gs.base_deck_bought = false
	_gs.paint_empty = true
	_set_account("white")
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(scene.get("_player_color") == Logic2D.WHITE, "2D: игрок белый")
	var counts := _count_2d(scene)
	_check(counts[0] == 1, "2D без колоды: у белого игрока 1 фигура (сейчас %d)" % counts[0])
	_check(counts[1] == 16, "2D без колоды: у чёрного противника 16 фигур (сейчас %d)" % counts[1])
	_check(scene.get("_piece_nodes").size() == 17, "2D без колоды: на доске 17 фигур")
	_check(_king_has_sticker(scene, Logic2D.WHITE, "star"), "2D: наклейка на белом короле игрока")
	_check(not _king_has_sticker(scene, Logic2D.BLACK, "star"), "2D: на короле противника наклейки нет")
	scene.queue_free()
	await process_frame
	await process_frame

	# Чёрный игрок, колоды нет: только его чёрный король, у белых все 16.
	_set_account("black")
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(scene.get("_player_color") == Logic2D.BLACK, "2D: игрок чёрный")
	counts = _count_2d(scene)
	_check(counts[1] == 1, "2D без колоды: у чёрного игрока 1 фигура (сейчас %d)" % counts[1])
	_check(counts[0] == 16, "2D без колоды: у белого противника 16 фигур (сейчас %d)" % counts[0])
	_check(_king_has_sticker(scene, Logic2D.BLACK, "star"), "2D: наклейка на чёрном короле игрока")
	_check(not _king_has_sticker(scene, Logic2D.WHITE, "star"), "2D: на белом короле противника наклейки нет")
	scene.queue_free()
	await process_frame
	await process_frame

	# Колода куплена: все 32 фигуры.
	_gs.base_deck_bought = true
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	counts = _count_2d(scene)
	_check(counts[0] == 16 and counts[1] == 16, "2D с колодой: все 32 фигуры")
	_check(_king_has_sticker(scene, Logic2D.BLACK, "star"), "2D с колодой: наклейка на короле игрока")
	_check(not _king_has_sticker(scene, Logic2D.WHITE, "star"), "2D с колодой: на короле противника наклейки нет")
	scene.queue_free()
	await process_frame
	await process_frame


func _test_3d() -> void:
	_gs.mode = "local"
	_gs.variant = "3d"
	_gs.base_deck_bought = false
	_gs.paint_empty = true
	_set_account("white")
	var scene: Node3D = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(scene.get("_player_color") == Logic2D.WHITE, "3D: игрок белый")
	var counts := _count_3d(scene)
	_check(counts[0] == 1, "3D без колоды: у белого игрока 1 фигура (сейчас %d)" % counts[0])
	_check(counts[1] == 16, "3D без колоды: у чёрного противника 16 фигур (сейчас %d)" % counts[1])
	_check(_king_has_sticker(scene, Logic2D.WHITE, "star"), "3D: наклейка на белом короле игрока")
	_check(not _king_has_sticker(scene, Logic2D.BLACK, "star"), "3D: на короле противника наклейки нет")
	scene.queue_free()
	await process_frame
	await process_frame

	_set_account("black")
	scene = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	_check(scene.get("_player_color") == Logic2D.BLACK, "3D: игрок чёрный")
	counts = _count_3d(scene)
	_check(counts[1] == 1, "3D без колоды: у чёрного игрока 1 фигура (сейчас %d)" % counts[1])
	_check(counts[0] == 16, "3D без колоды: у белого противника 16 фигур (сейчас %d)" % counts[0])
	_check(_king_has_sticker(scene, Logic2D.BLACK, "star"), "3D: наклейка на чёрном короле игрока")
	_check(not _king_has_sticker(scene, Logic2D.WHITE, "star"), "3D: на белом короле противника наклейки нет")
	scene.queue_free()
	await process_frame
	await process_frame


func _test_bot_black() -> void:
	# Игрок чёрный, бот — белый; без колоды у игрока только король, у бота все.
	_gs.mode = "bot"
	_gs.variant = "classic"
	_gs.bot_difficulty = "easy"
	_gs.base_deck_bought = false
	_gs.paint_empty = true
	_set_account("black")
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	_check(scene.get("_bot_color") == Logic2D.WHITE, "бот играет белыми против чёрного игрока")
	var counts := _count_2d(scene)
	_check(counts[1] == 1, "бот: у чёрного игрока 1 фигура (сейчас %d)" % counts[1])
	_check(counts[0] == 16, "бот: у белого бота 16 фигур (сейчас %d)" % counts[0])
	scene.queue_free()
	await process_frame
	await process_frame


func _count_2d(scene: Node3D) -> Array:
	var white := 0
	var black := 0
	for entry in scene.get("_logic").get_all_pieces():
		if entry["piece"]["color"] == Logic2D.WHITE:
			white += 1
		else:
			black += 1
	return [white, black]


func _count_3d(scene: Node3D) -> Array:
	var white := 0
	var black := 0
	for entry in scene.get("_logic").get_all_pieces():
		if entry["piece"]["color"] == Logic3D.WHITE:
			white += 1
		else:
			black += 1
	return [white, black]


func _king_has_sticker(scene: Node3D, color: int, id: String) -> bool:
	for entry in scene.get("_logic").get_all_pieces():
		var piece: Dictionary = entry["piece"]
		if piece["type"] != "king" or piece["color"] != color:
			continue
		var node: Node3D = scene.get("_piece_nodes").get(entry["sq"])
		if node == null:
			return false
		return node.get_node_or_null("Sticker_" + id) != null
	return false


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _finish() -> void:
	if _fail == 0:
		print("OK: все %d проверок стартовой колоды прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок стартовой колоды" % [_fail, _checks])
		quit(1)
