extends RefCounted
## Библиотека карт способностей режима «Карты»: описания, цели и эффекты.
## Пока заглушка-визуал рисуется в main_cards.gd по этим данным.

const CARDS := {
	"lightning": {
		"name": "Удар молнии",
		"kind": "attack",
		"cost": 1,
		"target": "square",
		"desc": "30 урона врагам в области 2×2 (угол — выбранная клетка) и шок на ход.",
	},
	"fire_pillar": {
		"name": "Столб огня",
		"kind": "attack",
		"cost": 2,
		"target": "square",
		"desc": "25 урона первым вражеским фигурам по линии от клетки (до 5 клеток в 4 стороны) и возгорание: 5 урона за 2 хода.",
	},
	"poison_arrow": {
		"name": "Ядовитая стрела",
		"kind": "attack",
		"cost": 2,
		"target": "enemy_piece",
		"desc": "Отравляет вражескую фигуру: 10 урона в начале её хода, 5 ходов.",
	},
	"catapult": {
		"name": "Катапульта",
		"kind": "attack",
		"cost": 3,
		"target": "square",
		"desc": "50 урона центральной фигуре и 25 по области 3×3 врагам, отбрасывает уцелевших. Только по центру рядов 3–6.",
	},
	"self_destruct": {
		"name": "Самоподрыв",
		"kind": "attack",
		"cost": 1,
		"target": "own_piece",
		"desc": "Взрывает свою фигуру и бьёт врагов вокруг: пешка 25, конь/слон 35, ладья 50, ферзь 70, король 100.",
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
	var kind_target: String = CARDS[id]["target"]
	match kind_target:
		"square":
			if id == "catapult":
				return target_sq.y >= CATAPULT_MIN_ROW and target_sq.y <= CATAPULT_MAX_ROW
			return true
		"enemy_piece":
			var p = logic.get_piece_at(target_sq)
			return p != null and p["color"] != side
		"own_piece":
			var p = logic.get_piece_at(target_sq)
			return p != null and p["color"] == side
	return false


## Применяет карту. Возвращает {"ok": bool, "events": Array}.
## События: {"type": "damage"|"effect"|"destroy"|"move"|"knock",
##           "sq": Vector2i, "amount": float, "killed": bool, ...}.
static func play(logic, side: int, id: String, target_sq: Vector2i) -> Dictionary:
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
	return {"ok": false, "events": []}


static func _hit(logic, events: Array, sq: Vector2i, amount: float) -> bool:
	var p = logic.get_piece_at(sq)
	if p == null:
		return false
	var dealt: float = logic.damage(sq, amount)
	var alive = logic.get_piece_at(sq) != null
	events.append({
		"type": "damage", "sq": sq, "amount": dealt, "killed": not alive,
		"hp": (float(logic.get_piece_at(sq)["hp"]) if alive else 0.0),
	})
	return alive


static func _play_lightning(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	for dx in [0, 1]:
		for dy in [0, 1]:
			var c: Vector2i = target_sq + Vector2i(dx, dy)
			if not logic.in_bounds(c):
				continue
			var p = logic.get_piece_at(c)
			if p == null or p["color"] == side:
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
		if p == null or p["color"] == side:
			continue
		if _hit(logic, events, c, FIRE_PILLAR_DMG):
			logic.add_effect(c, "burn", BURN_TURNS, BURN_DMG)
			events.append({"type": "effect", "sq": c, "kind": "burn", "turns": BURN_TURNS})
	return events


static func _play_poison_arrow(logic, side: int, target_sq: Vector2i) -> Array:
	var events: Array = []
	var p = logic.get_piece_at(target_sq)
	if p == null or p["color"] == side:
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
			if p == null or p["color"] == side:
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
	if p == null or p["color"] != side:
		return events
	var dmg: float = float(SELFDESTRUCT_DMG.get(p["type"], 25.0))
	logic.damage(target_sq, 9999.0)
	events.append({"type": "destroy", "sq": target_sq, "amount": dmg})
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var c: Vector2i = target_sq + Vector2i(dx, dy)
			if not logic.in_bounds(c):
				continue
			var q = logic.get_piece_at(c)
			if q == null or q["color"] == side:
				continue
			_hit(logic, events, c, dmg)
	return events
