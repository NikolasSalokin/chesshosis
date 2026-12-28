extends SceneTree
## Тест DMC-шкалы крутизны: очки, серия, ранги, снимки и события ходов.
## Запуск: godot --headless --path game -s res://tests/test_style_meter.gd

const Logic := preload("res://scripts/chess_logic.gd")
const StyleMeter := preload("res://scripts/style_meter.gd")

var _fail := 0
var _checks := 0


func _init() -> void:
	_test_score_and_ranks()
	_test_capture_and_check_events()
	_test_castling_event()
	_test_mate_event()
	_test_promotion_event()
	if _fail == 0:
		print("OK: все %d проверок шкалы стиля прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок шкалы стиля" % [_fail, _checks])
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


func _event_ids(events: Array) -> Array:
	var ids: Array = []
	for e in events:
		ids.append(str(e.get("id", "")))
	return ids


func _test_score_and_ranks() -> void:
	print("Стиль: очки, серия, ранги и снимки")
	var sm := StyleMeter.new()
	_check(sm.score == 0 and sm.combo == 0, "старт с нуля")
	_check(sm.rank_id() == "D", "стартовый ранг D")
	var r: Dictionary = sm.register([{"id": "capture", "label": "ВЗЯТИЕ!", "points": 30}])
	_check(sm.score == 30, "первое взятие +30")
	_check(int(r["combo"]) == 1 and is_equal_approx(float(r["multiplier"]), 1.0), "серия 1, множитель 1.0")
	r = sm.register([{"id": "check", "label": "ШАХ!", "points": 25}])
	_check(sm.score == 61, "серия 2: 25*1.25=31, итого 61 (получено %d)" % sm.score)
	_check(int(r["combo"]) == 2, "серия 2")
	r = sm.register([{"id": "capture", "label": "ВЗЯТИЕ!", "points": 100}])
	_check(sm.score == 211, "серия 3: 100*1.5=150, итого 211 (получено %d)" % sm.score)
	_check(sm.rank_id() == "C", "ранг C при 211 очках")
	_check(bool(r["rank_up"]), "повышение ранга отмечено")
	_check(sm.best_combo == 3, "лучшая серия 3")
	var snap: Dictionary = sm.snapshot()
	r = sm.register([{"id": "capture", "label": "ВЗЯТИЕ!", "points": 80}])
	_check(sm.score == 351, "серия 4: 80*1.75=140, итого 351 (получено %d)" % sm.score)
	_check(sm.rank_id() == "B", "ранг B при 351")
	sm.register([])
	_check(sm.combo == 0, "пустой ход сбрасывает серию")
	_check(sm.score == 351, "сброс серии не отнимает очки")
	sm.restore(snap)
	_check(sm.score == 211 and sm.combo == 3 and sm.rank_id() == "C", "restore возвращает снимок")
	sm.restore({})
	_check(sm.score == 0 and sm.combo == 0 and sm.rank_id() == "D", "restore({}) сбрасывает шкалу")


func _test_capture_and_check_events() -> void:
	print("Стиль: взятие с шахом")
	var logic := Logic.new()
	logic.load_fen("3rk3/8/8/8/8/8/8/3QK3 w - - 0 1")
	_check(_play(logic, Vector2i(3, 7), Vector2i(3, 0)), "Qxd8+ сыгран")
	_check(logic.last_result == Logic.RESULT_PLAYING, "игра продолжается")
	var rec: Dictionary = logic.history.back()
	var events: Array = StyleMeter.events_for_move(rec, logic, Logic.WHITE, false)
	var ids := _event_ids(events)
	_check(ids.has("capture"), "событие взятия")
	_check(ids.has("check"), "событие шаха")
	var points := 0
	for e in events:
		points += int(e["points"])
		_check(_phrase_in_pool(e), "реплика события %s из пула (получено «%s»)" % [e["id"], e.get("phrase", "")])
	_check(points == 65, "взятие ладьи (50) + шах (15) = 65 (получено %d)" % points)
	for id in ["capture", "en_passant", "castling", "promotion", "mate", "check"]:
		_check(StyleMeter.PHRASES.has(id) and not StyleMeter.PHRASES[id].is_empty(), "пул реплик для %s задан" % id)
	_check(StyleMeter.pick_phrase("unknown_event", "ЗАПАС!") == "ЗАПАС!", "для неизвестного события — запасная реплика")


func _phrase_in_pool(event: Dictionary) -> bool:
	var phrase := str(event.get("phrase", ""))
	if phrase.is_empty():
		return false
	var pool: Array = StyleMeter.PHRASES.get(str(event.get("id", "")), [])
	return pool.has(phrase)


func _test_castling_event() -> void:
	print("Стиль: рокировка")
	var logic := Logic.new()
	logic.load_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_check(_play(logic, Vector2i(4, 7), Vector2i(6, 7)), "O-O сыгран")
	var rec: Dictionary = logic.history.back()
	var events: Array = StyleMeter.events_for_move(rec, logic, Logic.WHITE, false)
	var ids := _event_ids(events)
	_check(ids.has("castling"), "событие рокировки")
	_check(_phrase_in_pool(events[0]), "у рокировки есть реплика из пула")
	var points := 0
	for e in events:
		points += int(e["points"])
	_check(points == 10, "рокировка = 10 (получено %d)" % points)


func _test_mate_event() -> void:
	print("Стиль: мат")
	var logic := Logic.new()
	logic.load_fen("rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2")
	_check(_play(logic, Vector2i(3, 0), Vector2i(7, 4)), "Qh4# сыгран")
	_check(logic.last_result == Logic.RESULT_CHECKMATE, "логика: мат")
	var rec: Dictionary = logic.history.back()
	var events: Array = StyleMeter.events_for_move(rec, logic, Logic.BLACK, true)
	var ids := _event_ids(events)
	_check(ids.has("mate"), "событие мата")
	_check(_phrase_in_pool(events[0]), "у мата есть реплика из пула")
	_check(not ids.has("check"), "мат не дублируется шахом")
	var points := 0
	for e in events:
		points += int(e["points"])
	_check(points == 200, "мат = 200 (получено %d)" % points)


func _test_promotion_event() -> void:
	print("Стиль: превращение")
	var logic := Logic.new()
	logic.load_fen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
	_check(_play(logic, Vector2i(0, 1), Vector2i(0, 0), "queen"), "a8=Q сыгран")
	var rec: Dictionary = logic.history.back()
	var events: Array = StyleMeter.events_for_move(rec, logic, Logic.WHITE, false)
	var ids := _event_ids(events)
	_check(ids.has("promotion"), "событие превращения")
	_check(ids.has("check"), "новый ферзь даёт шах")
	for e in events:
		_check(_phrase_in_pool(e), "реплика превращения/шаха из пула")
	var points := 0
	for e in events:
		points += int(e["points"])
	_check(points == 75, "превращение (60) + шах (15) = 75 (получено %d)" % points)
