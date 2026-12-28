extends SceneTree
## Тест разбора партии: классификация ходов, точность, SAN, сохранность логики.
## Запуск: godot --headless --path game -s res://tests/test_analysis.gd

const Logic := preload("res://scripts/chess_logic.gd")
const Analysis := preload("res://scripts/game_analysis.gd")

var _fail := 0
var _checks := 0


func _init() -> void:
	_test_fools_mate()
	_test_blunder_and_best()
	_test_san_castling()
	_test_san_disambiguation()
	_test_empty()
	if _fail == 0:
		print("OK: все %d проверок разбора прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок разбора" % [_fail, _checks])
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _play(logic, from: Vector2i, to: Vector2i, promo: String = "") -> bool:
	var m: Dictionary = logic.find_legal_move(from, to, promo)
	if m.is_empty():
		return false
	return logic.make_move(m)


func _test_fools_mate() -> void:
	print("Разбор: мат в 2 (Fool's mate)")
	var logic := Logic.new()
	var ok := true
	ok = _play(logic, Vector2i(5, 6), Vector2i(5, 5)) and ok  # 1. f3
	ok = _play(logic, Vector2i(4, 1), Vector2i(4, 3)) and ok  # 1... e5
	ok = _play(logic, Vector2i(6, 6), Vector2i(6, 4)) and ok  # 2. g4
	ok = _play(logic, Vector2i(3, 0), Vector2i(7, 4)) and ok  # 2... Qh4#
	_check(ok, "ходы мата в 2 сыграны")
	_check(logic.last_result == Logic.RESULT_CHECKMATE, "логика: мат")
	var fen_before: String = logic.get_fen()
	var side_before: int = logic.side_to_move
	var redo_before: int = logic.redo_stack.size()

	var s: Dictionary = Analysis.analyze(logic, Logic.WHITE)
	_check(int(s["total_moves"]) == 4, "разобрано 4 хода")
	var moves: Array = s["moves"]
	_check(moves.size() == 4, "отчёт по каждому ходу")
	_check(str(moves[0]["san"]) == "f3", "SAN 1. f3 (получено %s)" % str(moves[0]["san"]))
	_check(str(moves[1]["san"]) == "e5", "SAN 1... e5")
	_check(str(moves[3]["san"]) == "Qh4#", "SAN 2... Qh4# (получено %s)" % str(moves[3]["san"]))
	_check(str(moves[3]["quality"]) == "brilliant", "мат — блестящий ход")
	_check(str(moves[2]["quality"]) == "blunder", "g4 — зевок мата (получено %s)" % str(moves[2]["quality"]))
	_check(float(moves[2]["loss"]) > 1000.0, "потеря на g4 огромная")
	_check(str(s["white"]["best"]["san"]) != "", "у белых есть лучший ход")
	_check(int(s["white"]["worst"]["index"]) == 2, "худший ход белых — g4")
	_check(int(s["black"]["best"]["index"]) == 3, "лучший ход чёрных — мат")
	_check(float(s["black"]["accuracy"]) > float(s["white"]["accuracy"]), "чёрные точнее белых")
	_check(float(s["black"]["accuracy"]) >= 95.0, "чёрные сыграли точно (%.1f)" % float(s["black"]["accuracy"]))
	_check(str(s["verdict"]) != "", "есть вердикт хранителя")
	_check(str(s["player"]["best"]["san"]) != "", "сводка по игроку заполнена")
	_check(int(s["player"]["color"]) == Logic.WHITE, "цвет игрока в сводке")

	# Логика после разбора не изменилась.
	_check(logic.get_fen() == fen_before, "позиция не изменилась после разбора")
	_check(logic.history.size() == 4, "история цела")
	_check(logic.side_to_move == side_before, "очередь хода та же")
	_check(logic.redo_stack.size() == redo_before, "redo-стек тот же")
	_check(logic.last_result == Logic.RESULT_CHECKMATE, "результат партии тот же")


func _test_blunder_and_best() -> void:
	print("Разбор: зевок ферзя и упущенное взятие")
	var logic := Logic.new()
	logic.load_fen("4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1")
	_check(_play(logic, Vector2i(4, 7), Vector2i(5, 7)), "Kf1 сыгран")  # зевок ферзя
	_check(_play(logic, Vector2i(3, 3), Vector2i(3, 7)), "Qxd1+ сыгран")
	var s: Dictionary = Analysis.analyze(logic, Logic.WHITE)
	var moves: Array = s["moves"]
	_check(moves.size() == 2, "2 хода")
	_check(str(moves[0]["quality"]) == "blunder", "Kf1 — зевок (получено %s)" % str(moves[0]["quality"]))
	_check(str(moves[0]["best_san"]) == "Qxd5", "лучшим был Qxd5 (получено %s)" % str(moves[0]["best_san"]))
	_check(float(moves[0]["loss"]) > 900.0, "потеря ферзя > 900 сантипешек")
	_check(str(moves[1]["san"]).begins_with("Qxd1"), "взятие ферзя в SAN (получено %s)" % str(moves[1]["san"]))
	_check(str(s["white"]["worst"]["san"]) == "Kf1", "худший ход белых — Kf1")
	_check(Analysis.format_move(s["white"]["worst"]) == "1. Kf1", "формат записи белого хода")
	_check(Analysis.format_move(s["black"]["best"]) == "1... Qxd1+", "формат записи чёрного хода")
	_check(float(s["white"]["accuracy"]) < 50.0, "точность белых низкая (%.1f)" % float(s["white"]["accuracy"]))


func _test_san_castling() -> void:
	print("Разбор: SAN рокировки")
	var logic := Logic.new()
	_check(_play(logic, Vector2i(4, 6), Vector2i(4, 4)), "1. e4")
	_check(_play(logic, Vector2i(4, 1), Vector2i(4, 3)), "1... e5")
	_check(_play(logic, Vector2i(6, 7), Vector2i(5, 5)), "2. Nf3")
	_check(_play(logic, Vector2i(1, 0), Vector2i(2, 2)), "2... Nc6")
	_check(_play(logic, Vector2i(5, 7), Vector2i(2, 4)), "3. Bc4")
	_check(_play(logic, Vector2i(5, 0), Vector2i(2, 3)), "3... Bc5")
	_check(_play(logic, Vector2i(4, 7), Vector2i(6, 7)), "4. O-O")
	var s: Dictionary = Analysis.analyze(logic, Logic.WHITE)
	var moves: Array = s["moves"]
	_check(moves.size() == 7, "7 ходов")
	_check(str(moves[6]["san"]) == "O-O", "SAN рокировки O-O (получено %s)" % str(moves[6]["san"]))
	_check(str(moves[2]["san"]) == "Nf3", "SAN коня Nf3")
	_check(str(moves[4]["san"]) == "Bc4", "SAN слона Bc4")
	_check(str(moves[0]["quality"]) != "", "качество хода задано")
	_check(float(s["white"]["accuracy"]) >= 0.0 and float(s["white"]["accuracy"]) <= 100.0, "точность в пределах 0..100")


func _test_san_disambiguation() -> void:
	print("Разбор: уточнение SAN для двух коней")
	var logic := Logic.new()
	logic.load_fen("4k3/8/8/8/8/8/8/2N1K1N1 w - - 0 1")
	_check(_play(logic, Vector2i(2, 7), Vector2i(4, 6)), "Nce2 сыгран")
	var s: Dictionary = Analysis.analyze(logic, Logic.WHITE)
	_check(str(s["moves"][0]["san"]) == "Nce2", "SAN Nce2 (получено %s)" % str(s["moves"][0]["san"]))


func _test_empty() -> void:
	print("Разбор: пустая партия")
	var logic := Logic.new()
	var s: Dictionary = Analysis.analyze(logic, Logic.WHITE)
	_check(int(s["total_moves"]) == 0, "0 ходов")
	_check(s["moves"].is_empty(), "список ходов пуст")
	_check(s["white"]["best"].is_empty(), "лучшего хода нет")
	_check(str(s["verdict"]).contains("нечего"), "вердикт для пустой партии")
	_check(logic.board.size() == 8, "логика не испорчена")
