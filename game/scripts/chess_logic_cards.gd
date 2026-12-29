extends "res://scripts/chess_logic.gd"
## Логика шахмат для режима «Карты способностей»: у фигур есть HP и эффекты,
## шаха/мата нет — партия кончается, когда погибает король.

const MAX_HP := 100.0


func place_piece(sq: Vector2i, type: String, color: int, moved: bool = false) -> void:
	super.place_piece(sq, type, color, moved)
	if in_bounds(sq):
		var p = board[sq.y][sq.x]
		if p != null:
			p["hp"] = MAX_HP
			p["effects"] = {}


func load_fen(fen: String) -> void:
	super.load_fen(fen)
	for row in 8:
		for col in 8:
			var p = board[row][col]
			if p != null:
				p["hp"] = MAX_HP
				p["effects"] = {}


## В этом режиме шаха нет: король — обычная фигура, под бой вставать можно.
func is_in_check(_color: int) -> bool:
	return false


## Ход фигурой в этом режиме не заканчивает ход стороны: игрок ещё может
## сыграть карты и нажать «Завершить ход». Поиск бота использует _apply_move
## напрямую, поэтому для него сторона переключается как обычно.
func make_move(move: Dictionary) -> bool:
	var mover: int = int(move["color"])
	var ok: bool = super.make_move(move)
	if ok:
		side_to_move = mover
		if move["promotion"] != "":
			var p = get_piece_at(move["to"])
			if p != null:
				p["hp"] = MAX_HP
				p["effects"] = {}
	return ok


## Передать ход другой стороне (кнопка «Завершить ход» / конец хода бота).
func switch_side() -> void:
	side_to_move = opposite(side_to_move)
	en_passant_target = null


func king_alive(color: int) -> bool:
	return _find_king(board, color) != Vector2i(-1, -1)


## Ходы без проверки на шах; оглушённая (шок) фигура не ходит.
func get_legal_moves(sq: Vector2i) -> Array:
	var piece = get_piece_at(sq)
	if piece == null or piece["color"] != side_to_move:
		return []
	if _effect_turns(piece, "shock") > 0:
		return []
	return get_pseudo_moves(sq)


func get_result() -> int:
	var wk := _find_king(board, WHITE)
	var bk := _find_king(board, BLACK)
	if wk == Vector2i(-1, -1) or bk == Vector2i(-1, -1):
		return RESULT_CHECKMATE
	return RESULT_PLAYING


## Наносит урон фигуре на клетке; при HP <= 0 фигура умирает.
## Возвращает реально нанесённый урон.
func damage(sq: Vector2i, amount: float) -> float:
	var p = get_piece_at(sq)
	if p == null or amount <= 0.0:
		return 0.0
	if not p.has("hp"):
		p["hp"] = MAX_HP
	var before: float = p["hp"]
	p["hp"] = maxf(0.0, before - amount)
	if p["hp"] <= 0.0:
		board[sq.y][sq.x] = null
	last_result = get_result()
	return before - maxf(0.0, p["hp"])


func heal(sq: Vector2i, amount: float) -> float:
	var p = get_piece_at(sq)
	if p == null or amount <= 0.0:
		return 0.0
	var before: float = p.get("hp", MAX_HP)
	p["hp"] = minf(MAX_HP, before + amount)
	return p["hp"] - before


func add_effect(sq: Vector2i, kind: String, turns: int, dmg: float = 0.0) -> void:
	var p = get_piece_at(sq)
	if p == null:
		return
	if not p.has("effects"):
		p["effects"] = {}
	var effects: Dictionary = p["effects"]
	if effects.has(kind):
		var e: Dictionary = effects[kind]
		e["turns"] = int(e["turns"]) + turns
		e["dmg"] = maxf(float(e["dmg"]), dmg)
	else:
		effects[kind] = {"turns": turns, "dmg": dmg}


func _effect_turns(piece, kind: String) -> int:
	if piece == null or not piece.has("effects"):
		return 0
	var effects: Dictionary = piece["effects"]
	if not effects.has(kind):
		return 0
	return int(effects[kind]["turns"])


func effect_turns(sq: Vector2i, kind: String) -> int:
	return _effect_turns(get_piece_at(sq), kind)


## Начало хода стороны: тикают возгорание и яд.
## Возвращает список событий [{sq, kind, dmg, hp, killed}].
func apply_turn_start(color: int) -> Array:
	var events: Array = []
	for row in 8:
		for col in 8:
			var p = board[row][col]
			if p == null or p["color"] != color:
				continue
			if not p.has("effects"):
				continue
			var effects: Dictionary = p["effects"]
			for kind in ["burn", "poison"]:
				if not effects.has(kind):
					continue
				var e: Dictionary = effects[kind]
				var dmg: float = float(e["dmg"])
				var sq := Vector2i(col, row)
				var dealt: float = damage(sq, dmg)
				var alive = board[row][col] != null
				events.append({
					"sq": sq, "kind": kind, "dmg": dealt,
					"hp": (float(board[row][col]["hp"]) if alive else 0.0),
					"killed": not alive,
				})
				if not alive:
					break
				e["turns"] = int(e["turns"]) - 1
				if int(e["turns"]) <= 0:
					effects.erase(kind)
	return events


## Конец хода стороны: уменьшаются оглушения (шок).
func apply_turn_end(color: int) -> void:
	for row in 8:
		for col in 8:
			var p = board[row][col]
			if p == null or p["color"] != color:
				continue
			if not p.has("effects"):
				continue
			var effects: Dictionary = p["effects"]
			if not effects.has("shock"):
				continue
			var e: Dictionary = effects["shock"]
			e["turns"] = int(e["turns"]) - 1
			if int(e["turns"]) <= 0:
				effects.erase("shock")
