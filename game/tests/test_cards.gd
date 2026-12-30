extends SceneTree
## Тест режима «Карты способностей»: логика HP/эффектов, карты и сцена.
## Запуск: godot --headless --path game -s res://tests/test_cards.gd

const LogicCards := preload("res://scripts/chess_logic_cards.gd")
const CardLib := preload("res://scripts/card_library.gd")
const Bot := preload("res://scripts/chess_bot.gd")

var _fail := 0
var _checks := 0


func _init() -> void:
	_test_logic()
	_test_cards()
	_test_defense()
	_test_king_immune()
	await _test_scene()
	await _test_scene_defense()
	if _fail == 0:
		print("OK: все %d проверок карт способностей прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок" % [_fail, _checks])
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _test_logic() -> void:
	print("Логика с HP")
	var l = LogicCards.new()
	var wk = l.get_piece_at(Vector2i(4, 7))
	var bk = l.get_piece_at(Vector2i(4, 0))
	_check(wk != null and is_equal_approx(float(wk["hp"]), 100.0), "у белого короля 100 HP")
	_check(bk != null and is_equal_approx(float(bk["hp"]), 100.0), "у чёрного короля 100 HP")
	# Шаха нет: король может встать под бой, is_in_check всегда false.
	_check(l.is_in_check(LogicCards.WHITE) == false, "шаха нет")
	var pawn = l.get_piece_at(Vector2i(4, 1))
	l.damage(Vector2i(4, 1), 30.0)
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 70.0), "урон 30 снимает 30 HP")
	l.heal(Vector2i(4, 1), 20.0)
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 90.0), "лечение возвращает HP")
	l.heal(Vector2i(4, 1), 50.0)
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 100.0), "HP не выше 100")
	l.damage(Vector2i(4, 1), 150.0)
	_check(l.get_piece_at(Vector2i(4, 1)) == null, "при HP <= 0 фигура умирает")
	# Обычное взятие убивает сразу, как раньше.
	var l2 = LogicCards.new()
	var mv: Dictionary = l2.find_legal_move(Vector2i(4, 6), Vector2i(4, 4))
	_check(not mv.is_empty(), "e2-e4 найден")
	l2.make_move(mv)
	_check(l2.get_piece_at(Vector2i(4, 4)) != null and l2.get_piece_at(Vector2i(4, 6)) == null, "пешка сходила")
	_check(l2.side_to_move == LogicCards.WHITE, "после хода фигурой сторона не меняется")
	l2.switch_side()
	_check(l2.side_to_move == LogicCards.BLACK, "switch_side передаёт ход")
	# Возгорание и яд тикают в начале хода своей стороны.
	var l3 = LogicCards.new()
	l3.add_effect(Vector2i(4, 1), "burn", 2, 5.0)
	l3.add_effect(Vector2i(4, 1), "poison", 5, 10.0)
	var ev1: Array = l3.apply_turn_start(LogicCards.BLACK)
	_check(ev1.size() == 2, "в начале хода чёрных сработали горение и яд")
	_check(is_equal_approx(float(l3.get_piece_at(Vector2i(4, 1))["hp"]), 85.0), "снято 5+10 HP")
	_check(l3.effect_turns(Vector2i(4, 1), "burn") == 1 and l3.effect_turns(Vector2i(4, 1), "poison") == 4,
		"счётчики эффектов уменьшились")
	# Оглушение запрещает ходы и снимается в конце хода стороны.
	var l4 = LogicCards.new()
	l4.add_effect(Vector2i(4, 0), "shock", 1)
	_check(l4.get_legal_moves(Vector2i(4, 0)).is_empty(), "оглушённая фигура не ходит")
	l4.apply_turn_end(LogicCards.BLACK)
	_check(l4.effect_turns(Vector2i(4, 0), "shock") == 0, "оглушение спадает в конце хода")
	# Смерть короля (шахматным взятием) завершает партию.
	var l5 = LogicCards.new()
	for row in 8:
		for col in 8:
			l5.board[row][col] = null
	l5.place_piece(Vector2i(4, 7), "king", LogicCards.WHITE)
	l5.place_piece(Vector2i(4, 0), "king", LogicCards.BLACK)
	l5.place_piece(Vector2i(4, 1), "rook", LogicCards.WHITE)
	l5.side_to_move = LogicCards.WHITE
	var cap_mv: Dictionary = l5.find_legal_move(Vector2i(4, 1), Vector2i(4, 0))
	l5.make_move(cap_mv)
	_check(l5.get_result() == LogicCards.RESULT_CHECKMATE, "смерть чёрного короля — конец партии")
	_check(l5.king_alive(LogicCards.BLACK) == false and l5.king_alive(LogicCards.WHITE), "короли: белый жив, чёрный пал")
	# Превращение пешки восстанавливает HP.
	var l6 = LogicCards.new()
	l6.board[0][0] = null
	l6.board[1][0] = null
	l6.place_piece(Vector2i(0, 1), "pawn", LogicCards.WHITE)
	l6.get_piece_at(Vector2i(0, 1))["hp"] = 15.0
	var pm: Dictionary = l6.find_legal_move(Vector2i(0, 1), Vector2i(0, 0), "queen")
	_check(not pm.is_empty(), "ход превращения найден")
	l6.make_move(pm)
	var promoted = l6.get_piece_at(Vector2i(0, 0))
	_check(promoted != null and promoted["type"] == "queen" and is_equal_approx(float(promoted["hp"]), 100.0),
		"превращённая фигура получает 100 HP")


func _test_cards() -> void:
	print("Карты")
	var deck: Array = CardLib.make_deck()
	_check(deck.size() == CardLib.CARDS.size() * CardLib.DECK_COPIES, "колода собрана из копий карт")

	# Молния: 2x2, 30 урона, шок.
	var l = LogicCards.new()
	var res: Dictionary = CardLib.play(l, LogicCards.WHITE, "lightning", Vector2i(4, 0))
	_check(bool(res["ok"]), "молния применяется")
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 0))["hp"]), 100.0), "король (4,0) невредим: заклинания его не берут")
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(5, 0))["hp"]), 70.0), "слон/конь (5,0) получил 30")
	_check(l.effect_turns(Vector2i(5, 0), "shock") == 1, "молния оглушает")
	_check(l.effect_turns(Vector2i(4, 0), "shock") == 0, "короля молния не оглушает")
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 70.0), "пешка (4,1) получила 30")

	# Ядовитая стрела: только вражеская фигура, 10 урона на 5 ходов.
	var l2 = LogicCards.new()
	_check(not CardLib.valid_target(l2, LogicCards.WHITE, "poison_arrow", Vector2i(4, 6)),
		"яд нельзя навести на свою фигуру")
	var r2: Dictionary = CardLib.play(l2, LogicCards.WHITE, "poison_arrow", Vector2i(4, 1))
	_check(bool(r2["ok"]), "яд применяется")
	_check(l2.effect_turns(Vector2i(4, 1), "poison") == 5, "яд на 5 ходов")
	var total := 0.0
	for i in 5:
		var evs: Array = l2.apply_turn_start(LogicCards.BLACK)
		if not evs.is_empty():
			total += float(evs[0]["dmg"])
	_check(is_equal_approx(total, 50.0), "яд суммарно снимает 50 HP")
	_check(l2.get_piece_at(Vector2i(4, 1)) != null, "пешка выжила после яда")

	# Столб огня: 25 урона цели и первым врагам по линии, возгорание 5x2.
	var l3 = LogicCards.new()
	var r3: Dictionary = CardLib.play(l3, LogicCards.WHITE, "fire_pillar", Vector2i(4, 1))
	_check(bool(r3["ok"]), "столб огня применяется")
	_check(is_equal_approx(float(l3.get_piece_at(Vector2i(4, 1))["hp"]), 75.0), "цель столба получила 25")
	_check(is_equal_approx(float(l3.get_piece_at(Vector2i(4, 0))["hp"]), 100.0), "король за целью невредим: заклинание его не берёт")
	_check(l3.effect_turns(Vector2i(4, 1), "burn") == 2, "возгорание на 2 хода")

	# Катапульта: только ряды 2-5, 50 в центре / 25 вокруг, отбрасывание.
	var l4 = LogicCards.new()
	_check(not CardLib.valid_target(l4, LogicCards.WHITE, "catapult", Vector2i(4, 1)),
		"катапультой нельзя бить по краю доски (король в ряд 0 не достаётся)")
	var l5 = LogicCards.new()
	l5.place_piece(Vector2i(4, 3), "pawn", LogicCards.BLACK)
	l5.place_piece(Vector2i(5, 3), "pawn", LogicCards.BLACK)
	l5.board[3][6] = null
	var r5: Dictionary = CardLib.play(l5, LogicCards.WHITE, "catapult", Vector2i(4, 3))
	_check(bool(r5["ok"]), "катапульта применяется в центр")
	var knocked := false
	for ev in r5["events"]:
		if str(ev["type"]) == "knock" and ev["sq"] == Vector2i(5, 3) and ev["to"] == Vector2i(6, 3):
			knocked = true
	_check(knocked, "катапульта отбрасывает уцелевшего соседа")
	_check(l5.get_piece_at(Vector2i(6, 3)) != null, "отброшенная фигура на новой клетке")
	_check(is_equal_approx(float(l5.get_piece_at(Vector2i(4, 3))["hp"]), 50.0), "центр получил 50 урона")
	_check(is_equal_approx(float(l5.get_piece_at(Vector2i(6, 3))["hp"]), 75.0), "сосед получил 25 урона")
	_check(l5.get_piece_at(Vector2i(4, 0)) != null, "король вдалеке не задет катапультой")

	# Самоподрыв: уничтожает свою фигуру и бьёт врагов вокруг.
	var l6 = LogicCards.new()
	l6.board[3][4] = l6.board[6][4]
	l6.board[6][4] = null
	l6.board[2][4] = null
	l6.board[1][4] = null
	l6.place_piece(Vector2i(4, 3), "knight", LogicCards.WHITE)
	l6.place_piece(Vector2i(4, 2), "pawn", LogicCards.BLACK)
	var r6: Dictionary = CardLib.play(l6, LogicCards.WHITE, "self_destruct", Vector2i(4, 3))
	_check(bool(r6["ok"]), "самоподрыв применяется")
	_check(l6.get_piece_at(Vector2i(4, 3)) == null, "подорванная фигура исчезла")
	_check(l6.get_piece_at(Vector2i(4, 2)) != null
		and is_equal_approx(float(l6.get_piece_at(Vector2i(4, 2))["hp"]), 65.0),
		"конь (35) снял 35 HP с соседней пешки")


func _test_defense() -> void:
	print("Защита")
	# Щит поглощает урон, потом бьёт по HP.
	var l = LogicCards.new()
	l.add_shield(Vector2i(4, 1), 60.0)
	var lost: float = l.damage(Vector2i(4, 1), 25.0)
	_check(is_equal_approx(lost, 0.0), "щит съел 25 урона целиком")
	_check(is_equal_approx(l.shield_of(Vector2i(4, 1)), 35.0), "щит уменьшился до 35")
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 100.0), "HP не пострадало")
	lost = l.damage(Vector2i(4, 1), 50.0)
	_check(is_equal_approx(lost, 15.0), "излишек 15 прошёл в HP")
	_check(is_equal_approx(l.shield_of(Vector2i(4, 1)), 0.0), "щит кончился")
	_check(is_equal_approx(float(l.get_piece_at(Vector2i(4, 1))["hp"]), 85.0), "HP стало 85")

	# Карта «Щит» даёт щит с HP фигуры.
	var l1 = LogicCards.new()
	var rs: Dictionary = CardLib.play(l1, LogicCards.WHITE, "shield", Vector2i(4, 6))
	_check(bool(rs["ok"]), "щит применяется на свою фигуру")
	_check(is_equal_approx(l1.shield_of(Vector2i(4, 6)), 100.0), "щит = 100 HP у целой пешки")
	_check(not CardLib.valid_target(l1, LogicCards.WHITE, "shield", Vector2i(4, 1)),
		"щит нельзя наложить на врага")

	# Экстренная рокировка меняет две свои фигуры и даёт по пол щита.
	var l2 = LogicCards.new()
	var rc: Dictionary = CardLib.play(l2, LogicCards.WHITE, "emergency_castling",
		Vector2i(4, 6), Vector2i(0, 7))
	_check(bool(rc["ok"]), "рокировка применяется на две свои фигуры")
	var after_a = l2.get_piece_at(Vector2i(4, 6))
	var after_b = l2.get_piece_at(Vector2i(0, 7))
	_check(after_a != null and after_a["type"] == "rook", "на e2 встала ладья")
	_check(after_b != null and after_b["type"] == "pawn", "на a1 встала пешка")
	_check(is_equal_approx(l2.shield_of(Vector2i(4, 6)), 50.0), "ладья получила пол щита")
	_check(is_equal_approx(l2.shield_of(Vector2i(0, 7)), 50.0), "пешка получила пол щита")
	var bad: Dictionary = CardLib.play(l2, LogicCards.WHITE, "emergency_castling",
		Vector2i(4, 6), Vector2i(4, 6))
	_check(not bool(bad["ok"]), "рокировку нельзя на одну и ту же клетку")
	bad = CardLib.play(l2, LogicCards.WHITE, "emergency_castling",
		Vector2i(4, 6), Vector2i(4, 1))
	_check(not bool(bad["ok"]), "рокировка не работает с вражеской фигурой")

	# Шипы: урон по своей фигуре отражается в такую же фигуру врага.
	var l3 = LogicCards.new()
	var rt: Dictionary = CardLib.play(l3, LogicCards.WHITE, "thorns", Vector2i(4, 6))
	_check(bool(rt["ok"]) and l3.effect_turns(Vector2i(4, 6), "thorns") == 3, "шипы на 3 хода")
	var rl: Dictionary = CardLib.play(l3, LogicCards.BLACK, "lightning", Vector2i(3, 5))
	_check(bool(rl["ok"]), "молния чёрных применяется")
	_check(is_equal_approx(float(l3.get_piece_at(Vector2i(4, 6))["hp"]), 70.0), "шипастая пешка получила 30")
	var enemy_pawn = l3.get_piece_at(Vector2i(4, 1))
	_check(enemy_pawn != null and is_equal_approx(float(enemy_pawn["hp"]), 70.0),
		"такая же вражеская пешка получила те же 30")
	var saw_reflect := false
	for ev in rl["events"]:
		if bool(ev.get("thorns", false)) and ev["sq"] == Vector2i(4, 1):
			saw_reflect = true
	_check(saw_reflect, "событие отражения шипов есть")
	l3.apply_turn_start(LogicCards.WHITE)
	_check(l3.effect_turns(Vector2i(4, 6), "thorns") == 2, "шипы тикают: 3→2")
	l3.apply_turn_start(LogicCards.WHITE)
	l3.apply_turn_start(LogicCards.WHITE)
	_check(l3.effect_turns(Vector2i(4, 6), "thorns") == 0, "через 3 хода шипы спадают")

	# Толчок: двигает фигуру от своей и наносит 5 урона.
	var l4 = LogicCards.new()
	for row in 8:
		for col in 8:
			l4.board[row][col] = null
	l4.place_piece(Vector2i(4, 7), "king", LogicCards.WHITE)
	l4.place_piece(Vector2i(4, 0), "king", LogicCards.BLACK)
	l4.place_piece(Vector2i(4, 6), "pawn", LogicCards.WHITE)
	l4.place_piece(Vector2i(4, 4), "pawn", LogicCards.BLACK)
	var rp: Dictionary = CardLib.play(l4, LogicCards.WHITE, "push", Vector2i(4, 4))
	_check(bool(rp["ok"]), "толчок применяется")
	var pushed = l4.get_piece_at(Vector2i(4, 2))
	_check(pushed != null and pushed["color"] == LogicCards.BLACK, "вражеская пешка отлетела на 2 клетки")
	_check(l4.get_piece_at(Vector2i(4, 4)) == null, "старая клетка освободилась")
	_check(pushed != null and is_equal_approx(float(pushed["hp"]), 95.0), "толчок нанёс 5 урона")
	var saw_knock := false
	for ev in rp["events"]:
		if ev.get("type", "") == "knock" and ev["to"] == Vector2i(4, 2):
			saw_knock = true
	_check(saw_knock, "событие сдвига есть")

	# Дымовая бомба: область 4×4 скрыта от врага 3 хода.
	var l5 = LogicCards.new()
	_check(not CardLib.valid_target(l5, LogicCards.WHITE, "smoke_bomb", Vector2i(5, 5)),
		"область 4×4 должна влезать в доску")
	var rsm: Dictionary = CardLib.play(l5, LogicCards.WHITE, "smoke_bomb", Vector2i(2, 0))
	_check(bool(rsm["ok"]) and l5.smoke_zones.size() == 1, "дым поставлен")
	_check(l5.is_hidden_from(Vector2i(4, 1), LogicCards.BLACK), "враг не видит клетку в дыму")
	_check(not l5.is_hidden_from(Vector2i(4, 1), LogicCards.WHITE), "свой видит свою дымовую завесу")
	_check(not l5.is_hidden_from(Vector2i(4, 6), LogicCards.BLACK), "вне области всё видно")
	_check(not CardLib.valid_target(l5, LogicCards.BLACK, "lightning", Vector2i(4, 1)),
		"враг не может навести карту в скрытую область")
	_check(CardLib.valid_target(l5, LogicCards.WHITE, "lightning", Vector2i(4, 1)),
		"владелец дыма может целиться в свою область")
	for i in 3:
		l5.apply_turn_start(LogicCards.WHITE)
	_check(l5.smoke_zones.is_empty(), "через 3 хода дым рассеивается")
	_check(not l5.is_hidden_from(Vector2i(4, 1), LogicCards.BLACK), "после дыма клетка снова видна")


func _test_king_immune() -> void:
	print("Король неуязвим к заклинаниям")
	var l = LogicCards.new()
	var bk := Vector2i(4, 0)
	# Прямой урон, тики и вредные эффекты на короля не действуют.
	_check(is_equal_approx(l.damage(bk, 50.0), 0.0) and
		is_equal_approx(float(l.get_piece_at(bk)["hp"]), 100.0),
		"урон заклинанием не снимает HP короля")
	l.add_effect(bk, "burn", 2, 10.0)
	l.add_effect(bk, "poison", 2, 10.0)
	l.add_effect(bk, "shock", 1)
	_check(l.effect_turns(bk, "burn") == 0 and l.effect_turns(bk, "poison") == 0
		and l.effect_turns(bk, "shock") == 0, "горение, яд и шок на короля не ложатся")
	# Молния по 2×2 рядом с королём бьёт соседа, но не короля.
	var rl: Dictionary = CardLib.play(l, LogicCards.WHITE, "lightning", Vector2i(4, 0))
	_check(bool(rl["ok"]), "молния применяется рядом с королём")
	_check(is_equal_approx(float(l.get_piece_at(bk)["hp"]), 100.0), "молния не ранит короля")
	var pawn_hit := true
	for ev in rl["events"]:
		if ev.get("sq", Vector2i(-1, -1)) == bk:
			pawn_hit = false
	_check(pawn_hit, "в событиях молнии нет урона по королю")
	# Огонь и катапульта короля не задевают.
	CardLib.play(l, LogicCards.WHITE, "fire_pillar", Vector2i(4, 0))
	_check(is_equal_approx(float(l.get_piece_at(bk)["hp"]), 100.0), "столб огня не ранит короля")
	CardLib.play(l, LogicCards.WHITE, "catapult", Vector2i(4, 1))
	_check(l.get_piece_at(bk) != null and is_equal_approx(float(l.get_piece_at(bk)["hp"]), 100.0),
		"катапульта не ранит и не сдвигает короля")
	_check(l.get_piece_at(bk) != null, "король на месте после катапульты")
	# Целевые карты на короля не наводятся.
	_check(not CardLib.valid_target(l, LogicCards.WHITE, "poison_arrow", bk),
		"ядовитую стрелу нельзя навести на короля")
	_check(not CardLib.valid_target(l, LogicCards.WHITE, "push", bk),
		"толчок нельзя применить к королю")
	_check(not CardLib.valid_target(l, LogicCards.WHITE, "self_destruct", Vector2i(4, 7)),
		"самоподрыв нельзя применить к своему королю")
	_check(CardLib.valid_target(l, LogicCards.WHITE, "shield", Vector2i(4, 7)),
		"щит на своего короля наложить можно")
	# Отражение шипов не бьёт короля.
	var l2 = LogicCards.new()
	var refl: Dictionary = CardLib.play(l2, LogicCards.WHITE, "thorns", Vector2i(4, 7))
	_check(bool(refl["ok"]), "шипы на своего короля ставятся")
	CardLib.play(l2, LogicCards.BLACK, "lightning", Vector2i(3, 6))
	_check(is_equal_approx(float(l2.get_piece_at(Vector2i(4, 0))["hp"]), 100.0),
		"отражение шипов не ранит вражеского короля")
	# Обычное шахматное взятие по-прежнему убивает короля.
	var l3 = LogicCards.new()
	for row in 8:
		for col in 8:
			l3.board[row][col] = null
	l3.place_piece(Vector2i(4, 7), "king", LogicCards.WHITE)
	l3.place_piece(Vector2i(4, 0), "king", LogicCards.BLACK)
	l3.place_piece(Vector2i(4, 1), "rook", LogicCards.WHITE)
	l3.side_to_move = LogicCards.WHITE
	var mv: Dictionary = l3.find_legal_move(Vector2i(4, 1), Vector2i(4, 0))
	_check(not mv.is_empty(), "ладья может взять короля ходом")
	l3.make_move(mv)
	_check(l3.get_piece_at(Vector2i(4, 0)) != null and l3.get_piece_at(Vector2i(4, 0))["type"] == "rook",
		"шахматное взятие убивает короля")
	_check(l3.get_result() != LogicCards.RESULT_PLAYING, "после смерти короля партия окончена")


func _test_scene() -> void:
	print("Сцена карт")
	await process_frame
	var gs = root.get_node_or_null("GameState")
	_check(gs != null, "GameState доступен")
	if gs != null:
		gs.mode = "bot"
		gs.variant = "classic"
		gs.bot_difficulty = "medium"
		gs.current_account_id = ""
	var main = load("res://scenes/main_cards.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	_check(main._bot != null, "бот создан")
	main._bot = Bot.new(Bot.Difficulty.EASY)
	_check(main._hand.size() == 5, "в руке 5 карт")
	_check(main._energy == 3, "в начале хода 3 энергии")
	_check(main._turn_active == true, "ход игрока активен")
	_check(main._hand_box.get_child_count() == 5, "на экране 5 карточек")
	_check(main._energy_label.text.contains("3 / 3"), "подпись энергии показывает 3/3")

	# Играем молнию по чёрному королю.
	main._hand = ["lightning", "poison_arrow", "self_destruct", "catapult", "fire_pillar"]
	main._update_card_ui()
	main._on_card_clicked(0)
	_check(main._targeting_idx == 0, "карта выбрана для цели")
	main._on_square_clicked(Vector2i(4, 0))
	_check(is_equal_approx(float(main._logic.get_piece_at(Vector2i(4, 0))["hp"]), 100.0),
		"молния из сцены не ранит короля")
	_check(main._energy == 2, "энергия уменьшилась до 2")
	_check(main._hand.size() == 4, "сыгранная карта ушла из руки")
	_check(main._logic.effect_turns(Vector2i(4, 0), "shock") == 0, "король не оглушён")

	# Шахматный ход не завершает ход: сторона та же, второй ход фигурой запрещён.
	var mv: Dictionary = main._logic.find_legal_move(Vector2i(4, 6), Vector2i(4, 4))
	_check(not mv.is_empty(), "e2-e4 доступен в сцене")
	await main._do_move(mv)
	_check(main._logic.side_to_move == LogicCards.WHITE, "после хода фигурой всё ещё ход игрока")
	_check(main._piece_moved == true, "ход фигурой отмечен")
	main._on_square_clicked(Vector2i(3, 7))
	_check(main._selected == Vector2i(-1, -1), "второй фигурой за ход не сходить")

	# Завершаем ход: бот ходит и возвращает ход игроку.
	main._finish_player_turn()
	var waited := 0.0
	while waited < 15.0 and (main._logic.side_to_move != LogicCards.WHITE or not main._turn_active):
		await create_timer(0.1).timeout
		waited += 0.1
	_check(main._logic.side_to_move == LogicCards.WHITE and main._turn_active,
		"после хода бота снова ход игрока")
	_check(main._hand.size() == 5, "к началу нового хода снова 5 карт")
	_check(main._energy == 3, "энергия восстановлена до 3")
	_check(main._logic.history.size() >= 2, "бот сделал шахматный ход")


func _test_scene_defense() -> void:
	print("Сцена: защита")
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		gs.mode = "bot"
		gs.variant = "classic"
		gs.bot_difficulty = "medium"
		gs.current_account_id = ""
	var main = load("res://scenes/main_cards.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._bot = Bot.new(Bot.Difficulty.EASY)
	main._hand = ["emergency_castling", "shield", "thorns", "push", "smoke_bomb"]
	main._update_card_ui()
	main._on_card_clicked(0)
	_check(main._targeting_idx == 0, "рокировка выбрана")
	main._on_square_clicked(Vector2i(4, 6))
	_check(main._pending_first == Vector2i(4, 6), "первая фигура выбрана")
	_check(main._targeting_idx == 0, "карта ещё в режиме выбора второй цели")
	main._on_square_clicked(Vector2i(0, 7))
	_check(main._targeting_idx == -1, "после второй цели выбор закончен")
	_check(main._energy == 0, "рокировка стоила 3 энергии")
	var on_e2 = main._logic.get_piece_at(Vector2i(4, 6))
	_check(on_e2 != null and on_e2["type"] == "rook" and is_equal_approx(main._logic.shield_of(Vector2i(4, 6)), 50.0),
		"в сцене фигуры поменялись местами и получили щит")
	var node_e2 = main._piece_nodes.get(Vector2i(4, 6))
	_check(node_e2 != null, "узел фигуры на новой клетке есть")
	main.queue_free()
	await process_frame
