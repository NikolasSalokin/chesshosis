extends "res://scripts/chess_logic.gd"
## Логика шахмат для режима «Карты способностей»: у фигур есть HP и эффекты,
## шаха/мата нет — партия кончается, когда погибает король.

const MAX_HP := 100.0

## Зоны дыма: {"x","y","size","owner","turns"}.
var smoke_zones: Array = []
## События отражения шипов, накопленные в damage(); забирает карта/сцена.
var _reflect_events: Array = []


func place_piece(sq: Vector2i, type: String, color: int, moved: bool = false) -> void:
	super.place_piece(sq, type, color, moved)
	if in_bounds(sq):
		var p = board[sq.y][sq.x]
		if p != null:
			p["hp"] = MAX_HP
			p["shield"] = 0.0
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


## Поиск бота тоже не должен считать шахи/связки: атаки не ограничивают ходы.
func _is_attacked(_b: Array, _sq: Vector2i, _by_color: int) -> bool:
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


## Король неуязвим к заклинаниям: карты и их эффекты не наносят ему урон
## и не ослабляют его (взять короля можно только обычным шахматным ходом).
func is_spell_immune(sq: Vector2i) -> bool:
	var p = get_piece_at(sq)
	return p != null and str(p["type"]) == "king"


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


## Наносит урон фигуре на клетке; сначала снимается щит, затем HP.
## При HP <= 0 фигура умирает. Возвращает потерю HP (без урона по щиту).
## Шипы на фигуре отражают тот же урон в такую же фигуру врага.
func damage(sq: Vector2i, amount: float, allow_reflect: bool = true) -> float:
	var p = get_piece_at(sq)
	if p == null or amount <= 0.0:
		return 0.0
	if str(p["type"]) == "king":
		return 0.0
	if not p.has("hp"):
		p["hp"] = MAX_HP
	var incoming: float = amount
	var had_thorns: bool = _effect_turns(p, "thorns") > 0
	var ptype: String = str(p["type"])
	var pcolor: int = int(p["color"])
	var shield: float = float(p.get("shield", 0.0))
	if shield > 0.0:
		var absorbed: float = minf(shield, amount)
		p["shield"] = shield - absorbed
		amount -= absorbed
	var before: float = float(p["hp"])
	if amount > 0.0:
		p["hp"] = maxf(0.0, before - amount)
		if p["hp"] <= 0.0:
			board[sq.y][sq.x] = null
	last_result = get_result()
	if allow_reflect and had_thorns and incoming > 0.0:
		var target_sq: Vector2i = _find_same_type_enemy(ptype, pcolor, sq)
		if target_sq != Vector2i(-1, -1) and not is_spell_immune(target_sq):
			var reflected: float = damage(target_sq, incoming, false)
			var alive: bool = get_piece_at(target_sq) != null
			_reflect_events.append({
				"type": "damage", "sq": target_sq, "amount": reflected,
				"killed": not alive, "thorns": true, "source": sq,
				"hp": (float(get_piece_at(target_sq)["hp"]) if alive else 0.0),
			})
	return before - maxf(0.0, before - minf(amount, before))


func _find_same_type_enemy(ptype: String, color: int, from_sq: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_dist := 99999
	for row in 8:
		for col in 8:
			var q = board[row][col]
			if q == null or int(q["color"]) == color or str(q["type"]) != ptype:
				continue
			var sq := Vector2i(col, row)
			var d: int = absi(sq.x - from_sq.x) + absi(sq.y - from_sq.y)
			if d < best_dist:
				best_dist = d
				best = sq
	return best


## Возвращает и очищает события отражения шипов, накопленные с прошлого вызова.
func take_reflect_events() -> Array:
	var out: Array = _reflect_events.duplicate()
	_reflect_events.clear()
	return out


func add_shield(sq: Vector2i, amount: float) -> float:
	var p = get_piece_at(sq)
	if p == null or amount <= 0.0:
		return 0.0
	if not p.has("shield"):
		p["shield"] = 0.0
	p["shield"] = float(p["shield"]) + amount
	return float(p["shield"])


func shield_of(sq: Vector2i) -> float:
	var p = get_piece_at(sq)
	if p == null:
		return 0.0
	return float(p.get("shield", 0.0))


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
	if kind in ["shock", "burn", "poison"] and is_spell_immune(sq):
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
				events.append_array(take_reflect_events())
				if not alive:
					break
				e["turns"] = int(e["turns"]) - 1
				if int(e["turns"]) <= 0:
					effects.erase(kind)
	# Шипы живут 3 хода владельца: тикают в начале его хода.
	for row in 8:
		for col in 8:
			var p = board[row][col]
			if p == null or p["color"] != color or not p.has("effects"):
				continue
			var effects: Dictionary = p["effects"]
			if effects.has("thorns"):
				var e: Dictionary = effects["thorns"]
				e["turns"] = int(e["turns"]) - 1
				if int(e["turns"]) <= 0:
					effects.erase("thorns")
	# Дым живет 3 хода владельца.
	var kept: Array = []
	for z in smoke_zones:
		if int(z["owner"]) == color:
			z["turns"] = int(z["turns"]) - 1
		if int(z["turns"]) > 0:
			kept.append(z)
	smoke_zones = kept
	return events


## Ставит зону дыма size×size с левым нижним углом (x, y), скрытую от врага.
func place_smoke(owner: int, x: int, y: int, size: int, turns: int) -> void:
	smoke_zones.append({"x": x, "y": y, "size": size, "owner": owner, "turns": turns})


## Скрыта ли клетка от стороны viewer (дым, поставленный противником).
func is_hidden_from(sq: Vector2i, viewer: int) -> bool:
	for z in smoke_zones:
		if int(z["owner"]) == viewer or int(z["turns"]) <= 0:
			continue
		if sq.x >= int(z["x"]) and sq.x < int(z["x"]) + int(z["size"]) \
				and sq.y >= int(z["y"]) and sq.y < int(z["y"]) + int(z["size"]):
			return true
	return false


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
