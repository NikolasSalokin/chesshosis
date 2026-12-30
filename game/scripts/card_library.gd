extends RefCounted
## Библиотека карт способностей режима «Карты»: описания, цели и эффекты.
## Пока заглушка-визуал рисуется в main_cards.gd по этим данным.

const CARDS := {
	"lightning": {
		"name": "Удар молнии",
		"kind": "attack",
		"cost": 1,
		"target": "square",
		"desc": "30 урона врагам в 2×2 и шок.",
	},
	"fire_pillar": {
		"name": "Столб огня",
		"kind": "attack",
		"cost": 2,
		"target": "square",
		"desc": "25 урона по линиям до 5 клеток + горение 5×2.",
	},
	"poison_arrow": {
		"name": "Ядовитая стрела",
		"kind": "attack",
		"cost": 2,
		"target": "enemy_piece",
		"desc": "10 урона в начале хода 5 ходов.",
	},
	"catapult": {
		"name": "Катапульта",
		"kind": "attack",
		"cost": 3,
		"target": "square",
		"desc": "50 в центре, 25 по 3×3, отбрасывает. Ряды 3–6.",
	},
	"self_destruct": {
		"name": "Самоподрыв",
		"kind": "attack",
		"cost": 1,
		"target": "own_piece",
		"desc": "Взрыв своей фигуры: 25–100 урона рядом.",
	},
	"shield": {
		"name": "Щит",
		"kind": "defense",
		"cost": 1,
		"target": "own_piece",
		"desc": "Щит с HP как у фигуры.",
	},
	"emergency_castling": {
		"name": "Экстренная рокировка",
		"kind": "defense",
		"cost": 3,
		"target": "own_pair",
		"desc": "Меняет две свои фигуры, обеим пол щита.",
	},
	"thorns": {
		"name": "Шипы",
		"kind": "defense",
		"cost": 2,
		"target": "own_piece",
		"desc": "3 хода: урон отражается в такую же фигуру врага.",
	},
	"push": {
		"name": "Толчок",
		"kind": "defense",
		"cost": 1,
		"target": "any_piece",
		"desc": "Толкает фигуру от своей на 2 клетки, 5 урона.",
	},
	"smoke_bomb": {
		"name": "Дымовая бомба",
		"kind": "defense",
		"cost": 3,
		"target": "square",
		"desc": "Скрывает область 4×4 от врага на 3 хода.",
	},
}

const DECK_COPIES := 3
const HAND_SIZE := 5
const ENERGY_PER_TURN := 3

const SELFDESTRUCT_DMG := {
	"pawn": 25.0, "knight": 35.0, "bishop": 35.0,
	"rook": 50.0, "queen": 70.0, "king": 100.0,
}

const CATAPULT_MIN_ROW := 2
const CATAPULT_MAX_ROW := 5
const FIRE_PILLAR_RANGE := 5
const FIRE_PILLAR_DMG := 25.0
const BURN_DMG := 5.0
const BURN_TURNS := 2
const POISON_DMG := 10.0
const POISON_TURNS := 5
const LIGHTNING_DMG := 30.0
const CATAPULT_CENTER_DMG := 50.0
const CATAPULT_AREA_DMG := 25.0
const THORNS_TURNS := 3
const PUSH_DISTANCE := 2
const PUSH_DMG := 5.0
const SMOKE_SIZE := 4
const SMOKE_TURNS := 3
const CASTLING_SHIELD_FRAC := 0.5


static func card(id: String) -> Dictionary:
	return CARDS.get(id, {})


static func cost(id: String) -> int:
	return int(CARDS.get(id, {}).get("cost", 0))


static func make_deck() -> Array:
	var deck: Array = []
	for id in CARDS.keys():
		for i in DECK_COPIES:
			deck.append(id)
	return deck


## Тянет count карт из колоды (пустую колоду пополняет и тасует).
static func draw_cards(deck: Array, rng: RandomNumberGenerator, count: int = HAND_SIZE) -> Array:
	var hand: Array = []
	for i in count:
		if deck.is_empty():
			deck.append_array(make_deck())
		var idx := rng.randi_range(0, deck.size() - 1)
		hand.append(deck[idx])
		deck.remove_at(idx)
	return hand


## Можно ли применить карту к клетке target.
static func valid_target(logic, side: int, id: String, target_sq: Vector2i) -> bool:
	if not CARDS.has(id) or not logic.in_bounds(target_sq):
		return false
	if logic.is_hidden_from(target_sq, side):
		return false
	var kind_target: String = CARDS[id]["target"]
	match kind_target:
		"square":
			if id == "catapult":
				return target_sq.y >= CATAPULT_MIN_ROW and target_sq.y <= CATAPULT_MAX_ROW
			if id == "smoke_bomb":
				return target_sq.x <= 7 - SMOKE_SIZE + 1 and target_sq.y <= 7 - SMOKE_SIZE + 1
			return true
		"enemy_piece":
			var p = logic.get_piece_at(target_sq)
			return p != null and p["color"] != side and not _is_king(p)
		"own_piece":
			var p = logic.get_piece_at(target_sq)
			if p == null or p["color"] != side:
				return false
			if id == "self_destruct" and _is_king(p):
				return false
			return true
		"any_piece":
			var target_p = logic.get_piece_at(target_sq)
			if target_p == null:
				return false
			if id == "push":
				if _is_king(target_p):
					return false
				var info: Dictionary = push_info(logic, side, target_sq)
				return not info.is_empty() and int(info["steps"]) >= 1
			return true
		"own_pair":
			var p = logic.get_piece_at(target_sq)
			return p != null and p["color"] == side
	return false


## Направление и клетка, куда сдвинется фигура при толчке от ближайшей
## своей фигуры. Возвращает {} если своей фигуры-опоры нет.
static func push_info(logic, side: int, target_sq: Vector2i) -> Dictionary:
	var target = logic.get_piece_at(target_sq)
	if target == null:
		return {}
	var anchor_sq := Vector2i(-1, -1)
	var best_dist := 99999
	for entry in logic.get_all_pieces():
		var p: Dictionary = entry["piece"]
		if int(p["color"]) != side:
			continue
		var sq: Vector2i = entry["sq"]
		if sq == target_sq:
			continue
		var d: int = absi(sq.x - target_sq.x) + absi(sq.y - target_sq.y)
		if d < best_dist:
			best_dist = d
			anchor_sq = sq
	if anchor_sq == Vector2i(-1, -1):
		return {}
	var dx: int = target_sq.x - anchor_sq.x
	var dy: int = target_sq.y - anchor_sq.y
	var dir := Vector2i.ZERO
	if absi(dx) >= absi(dy):
		dir = Vector2i(signi(dx), 0)
	else:
		dir = Vector2i(0, signi(dy))
	if dir == Vector2i.ZERO:
		return {}
	var to: Vector2i = target_sq
	var steps := 0
	for i in PUSH_DISTANCE:
		var nxt: Vector2i = to + dir
		if not logic.in_bounds(nxt) or logic.get_piece_at(nxt) != null:
			break
		to = nxt
		steps += 1
	return {"anchor": anchor_sq, "to": to, "steps": steps, "dir": dir}


## Применяет карту. Возвращает {"ok": bool, "events": Array}.
## События: {"type": "damage"|"effect"|"destroy"|"move"|"knock",
##           "sq": Vector2i, "amount": float, "killed": bool, ...}.
static func play(logic, side: int, id: String, target_sq: Vector2i,
		target2_sq: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if not CARDS.has(id):
		return {"ok": false, "events": []}
	if not valid_target(logic, side, id, target_sq):
		return {"ok": false, "events": []}
	match id:
		"lightning":
			return {"ok": true, "events": _play_lightning(logic, side, target_sq)}
		"fire_pillar":
			return {"ok": true, "events": _play_fire_pillar(logic, side, target_sq)}
		"poison_arrow":
			return {"ok": true, "events": _play_poison_arrow(logic, side, target_sq)}
		"catapult":
			return {"ok": true, "events": _play_catapult(logic, side, target_sq)}
		"self_destruct":
			return {"ok": true, "events": _play_self_destruct(logic, side, target_sq)}
		"shield":
			return {"ok": true, "events": _play_shield(logic, side, target_sq)}
		"emergency_castling":
			var ev: Array = _play_emergency_castling(logic, side, target_sq, target2_sq)
			return {"ok": not ev.is_empty(), "events": ev}
		"thorns":
			return {"ok": true, "events": _play_thorns(logic, side, target_sq)}
		"push":
			var ev2: Array = _play_push(logic, side, target_sq)
			return {"ok": not ev2.is_empty(), "events": ev2}
		"smoke_bomb":
			return {"ok": true, "events": _play_smoke_bomb(logic, side, target_sq)}
	return {"ok": false, "events": []}


## Король не цель заклинаний: карты его не бьют и не двигают.
static func _is_king(p) -> bool:
	return p != null and str(p["type"]) == "king"


static func _hit(logic, events: Array, sq: Vector2i, amount: float) -> bool:
	var p = logic.get_piece_at(sq)
	if p == null:
		return false
	if _is_king(p):
		return true
	var dealt: float = logic.damage(sq, amount)
	var alive = logic.get_piece_at(sq) != null
	events.append({
		"type": "damage", "sq": sq, "amount": dealt, "killed": not alive,
		"hp": (float(logic.get_piece_at(sq)["hp"]) if alive else 0.0),
	})
	events.append_array(logic.take_reflect_events())
	return alive


static func _play_lightning(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	for dx in [0, 1]:
		for dy in [0, 1]:
			var c: Vector2i = target_sq + Vector2i(dx, dy)
			if not logic.in_bounds(c):
				continue
			var p = logic.get_piece_at(c)
			if p == null or p["color"] == side or _is_king(p):
				continue
			if _hit(logic, events, c, LIGHTNING_DMG):
				logic.add_effect(c, "shock", 1)
				events.append({"type": "effect", "sq": c, "kind": "shock", "turns": 1})
	return events


static func _play_fire_pillar(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var cells: Array = [target_sq]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cur: Vector2i = target_sq + d
		var steps := 1
		while logic.in_bounds(cur) and steps <= FIRE_PILLAR_RANGE:
			var p = logic.get_piece_at(cur)
			if p != null:
				cells.append(cur)
				break
			cur += d
			steps += 1
	for c in cells:
		var p = logic.get_piece_at(c)
		if p == null or p["color"] == side or _is_king(p):
			continue
		if _hit(logic, events, c, FIRE_PILLAR_DMG):
			logic.add_effect(c, "burn", BURN_TURNS, BURN_DMG)
			events.append({"type": "effect", "sq": c, "kind": "burn", "turns": BURN_TURNS})
	return events


static func _play_poison_arrow(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var p = logic.get_piece_at(target_sq)
	if p == null or p["color"] == side or _is_king(p):
		return events
	logic.add_effect(target_sq, "poison", POISON_TURNS, POISON_DMG)
	events.append({"type": "effect", "sq": target_sq, "kind": "poison", "turns": POISON_TURNS})
	return events


static func _play_catapult(logic, side: int, center: Vector2i) -> Array:
	var events: Array = []
	var victims: Array = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var c: Vector2i = center + Vector2i(dx, dy)
			if not logic.in_bounds(c):
				continue
			var p = logic.get_piece_at(c)
			if p == null or p["color"] == side or _is_king(p):
				continue
			var dmg: float = CATAPULT_CENTER_DMG if (dx == 0 and dy == 0) else CATAPULT_AREA_DMG
			victims.append({"sq": c, "dx": dx, "dy": dy, "dmg": dmg})
	# Сначала урон, затем отбрасываем уцелевших.
	for v in victims:
		var alive: bool = _hit(logic, events, v["sq"], v["dmg"])
		v["alive"] = alive
	for v in victims:
		if not v["alive"]:
			continue
		var dx: int = v["dx"]
		var dy: int = v["dy"]
		if dx == 0 and dy == 0:
			continue
		var from: Vector2i = v["sq"]
		var to: Vector2i = from + Vector2i(signi(dx), signi(dy))
		if not logic.in_bounds(to) or logic.get_piece_at(to) != null:
			continue
		var p = logic.get_piece_at(from)
		if p == null:
			continue
		logic.board[to.y][to.x] = p
		logic.board[from.y][from.x] = null
		events.append({"type": "knock", "sq": from, "to": to})
	return events


static func _play_self_destruct(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var p = logic.get_piece_at(target_sq)
	if p == null or p["color"] != side or _is_king(p):
		return events
	var dmg: float = float(SELFDESTRUCT_DMG.get(p["type"], 25.0))
	logic.damage(target_sq, 9999.0, false)
	events.append({"type": "destroy", "sq": target_sq, "amount": dmg})
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var c: Vector2i = target_sq + Vector2i(dx, dy)
			if not logic.in_bounds(c):
				continue
			var q = logic.get_piece_at(c)
			if q == null or q["color"] == side or _is_king(q):
				continue
			_hit(logic, events, c, dmg)
	return events


static func _play_shield(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var p = logic.get_piece_at(target_sq)
	if p == null or p["color"] != side:
		return events
	var amount: float = float(p.get("hp", 100.0))
	var total: float = logic.add_shield(target_sq, amount)
	events.append({"type": "shield", "sq": target_sq, "amount": amount, "shield": total})
	return events


static func _play_emergency_castling(logic, side: int, a: Vector2i, b: Vector2i) -> Array:
	var events: Array = []
	if a == b or not logic.in_bounds(b):
		return events
	var pa = logic.get_piece_at(a)
	var pb = logic.get_piece_at(b)
	if pa == null or pb == null or int(pa["color"]) != side or int(pb["color"]) != side:
		return events
	logic.board[a.y][a.x] = pb
	logic.board[b.y][b.x] = pa
	events.append({"type": "swap", "a": a, "b": b})
	var sa: float = float(pb.get("hp", 100.0)) * CASTLING_SHIELD_FRAC
	var sb: float = float(pa.get("hp", 100.0)) * CASTLING_SHIELD_FRAC
	var new_a: float = logic.add_shield(a, sa)
	var new_b: float = logic.add_shield(b, sb)
	events.append({"type": "shield", "sq": a, "amount": sa, "shield": new_a})
	events.append({"type": "shield", "sq": b, "amount": sb, "shield": new_b})
	return events


static func _play_thorns(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var p = logic.get_piece_at(target_sq)
	if p == null or p["color"] != side:
		return events
	logic.add_effect(target_sq, "thorns", THORNS_TURNS)
	events.append({"type": "effect", "sq": target_sq, "kind": "thorns", "turns": THORNS_TURNS})
	return events


static func _play_push(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var info: Dictionary = push_info(logic, side, target_sq)
	if info.is_empty() or int(info["steps"]) <= 0:
		return events
	var alive: bool = _hit(logic, events, target_sq, PUSH_DMG)
	if alive:
		var to: Vector2i = info["to"]
		if to != target_sq:
			var p = logic.get_piece_at(target_sq)
			if p != null and logic.get_piece_at(to) == null:
				logic.board[to.y][to.x] = p
				logic.board[target_sq.y][target_sq.x] = null
				events.append({"type": "knock", "sq": target_sq, "to": to})
	return events


static func _play_smoke_bomb(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	logic.place_smoke(side, target_sq.x, target_sq.y, SMOKE_SIZE, SMOKE_TURNS)
	events.append({
		"type": "smoke", "x": target_sq.x, "y": target_sq.y,
		"size": SMOKE_SIZE, "owner": side, "turns": SMOKE_TURNS,
	})
	return events
