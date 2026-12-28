extends RefCounted
## Разбор шахматной партии по истории ходов (в духе шахматных сайтов):
## оценка каждого хода, классификация (блестящий/лучший/хороший/неточность/
## ошибка/зевок), точность сторон, лучшие и худшие ходы, вердикт хранителя.
##
## Работает поверх 3D-логики chess_logic_3d.gd и не портит её состояние:
## партия откатывается к началу, переигрывается через _apply_move/_revert_move
## (без хуков и сигналов), затем всё возвращается как было.

const MATE_CP := 10000.0
const INF := 1.0e9

## Сколько лучших по статике ходов дополнительно проверяем ответом соперника.
const TOP_CANDIDATES := 3

const PIECE_VALUES := {
	"pawn": 100.0,
	"knight": 320.0,
	"bishop": 330.0,
	"rook": 500.0,
	"queen": 900.0,
	"king": 0.0,
}
const DEFAULT_PIECE_VALUE := 300.0

const PIECE_LETTERS := {
	"pawn": "",
	"knight": "N",
	"bishop": "B",
	"rook": "R",
	"queen": "Q",
	"king": "K",
}

const QUALITY_LABELS := {
	"brilliant": "Блестящий",
	"best": "Лучший",
	"good": "Хороший",
	"inaccuracy": "Неточность",
	"mistake": "Ошибка",
	"blunder": "Зевок",
}

## Порядок для выбора лучшего хода при равной потере (чем больше, тем лучше).
const QUALITY_RANK := {
	"blunder": 0,
	"mistake": 1,
	"inaccuracy": 2,
	"good": 3,
	"best": 4,
	"brilliant": 5,
}

const QUALITY_ORDER := ["blunder", "mistake", "inaccuracy", "good", "best", "brilliant"]

# Позиционные таблицы (упрощённые для 3D-доски 8x8x8).
# Для пешек: бонус за продвижение по y и за центральные столбцы.
const PST_PAWN := [
	[0, 0, 0, 0, 0, 0, 0, 0],
	[50, 50, 50, 50, 50, 50, 50, 50],
	[10, 10, 20, 30, 30, 20, 10, 10],
	[5, 5, 10, 25, 25, 10, 5, 5],
	[0, 0, 0, 20, 20, 0, 0, 0],
	[5, -5, -10, 0, 0, -10, -5, 5],
	[5, 10, 10, -20, -20, 10, 10, 5],
	[0, 0, 0, 0, 0, 0, 0, 0],
]

const PST_KNIGHT := [
	[-50, -40, -30, -30, -30, -30, -40, -50],
	[-40, -20, 0, 0, 0, 0, -20, -40],
	[-30, 0, 10, 15, 15, 10, 0, -30],
	[-30, 5, 15, 20, 20, 15, 5, -30],
	[-30, 0, 15, 20, 20, 15, 0, -30],
	[-30, 5, 10, 15, 15, 10, 5, -30],
	[-40, -20, 0, 5, 5, 0, -20, -40],
	[-50, -40, -30, -30, -30, -30, -40, -50],
]

const PST_BISHOP := [
	[-20, -10, -10, -10, -10, -10, -10, -20],
	[-10, 0, 0, 0, 0, 0, 0, -10],
	[-10, 0, 5, 10, 10, 5, 0, -10],
	[-10, 5, 5, 10, 10, 5, 5, -10],
	[-10, 0, 10, 10, 10, 10, 0, -10],
	[-10, 5, 5, 10, 10, 5, 5, -10],
	[-10, 0, 5, 0, 0, 0, 0, -10],
	[-20, -10, -10, -10, -10, -10, -10, -20],
]

const PST_ROOK := [
	[0, 0, 0, 0, 0, 0, 0, 0],
	[5, 10, 10, 10, 10, 10, 10, 5],
	[-5, 0, 0, 0, 0, 0, 0, -5],
	[-5, 0, 0, 0, 0, 0, 0, -5],
	[-5, 0, 0, 0, 0, 0, 0, -5],
	[-5, 0, 0, 0, 0, 0, 0, -5],
	[-5, 0, 0, 0, 0, 0, 0, -5],
	[0, 0, 0, 5, 5, 0, 0, 0],
]

const PST_QUEEN := [
	[-20, -10, -10, -5, -5, -10, -10, -20],
	[-10, 0, 0, 0, 0, 0, 0, -10],
	[-10, 0, 5, 5, 5, 5, 0, -10],
	[-5, 0, 5, 5, 5, 5, 0, -5],
	[0, 0, 5, 5, 5, 5, 0, -5],
	[-10, 5, 5, 5, 5, 5, 0, -10],
	[-10, 0, 5, 0, 0, 0, 0, -10],
	[-20, -10, -10, -5, -5, -10, -10, -20],
]

const PST_KING := [
	[-30, -40, -40, -50, -50, -40, -40, -30],
	[-30, -40, -40, -50, -50, -40, -40, -30],
	[-30, -40, -40, -50, -50, -40, -40, -30],
	[-30, -40, -40, -50, -50, -40, -40, -30],
	[-20, -30, -30, -40, -40, -30, -30, -20],
	[-10, -20, -20, -20, -20, -20, -20, -10],
	[20, 20, 0, 0, 0, 0, 20, 20],
	[20, 30, 10, 0, 0, 10, 30, 20],
]


## Разобрать партию из истории логики. Возвращает сводку:
## {
##   "total_moves": int,
##   "moves": [ {index, color, move_no, san, quality, quality_label, loss,
##               eval_after, best_san, check, mate, capture, promotion, ...} ],
##   "white": {accuracy, counts, best, worst, moves},
##   "black": {...},
##   "player": {color, accuracy, counts, best, worst, moves} или {},
##   "final_eval": float (в сантипешках, с точки зрения белых),
##   "verdict": String,
## }
static func analyze(logic, player_color: int = -1) -> Dictionary:
	var saved_history: Array = logic.history.duplicate()
	var saved_redo: Array = logic.redo_stack.duplicate()
	var saved_result: int = logic.last_result
	var total: int = saved_history.size()
	var moves_in: Array = []
	for rec in saved_history:
		moves_in.append(rec["move"])

	# Откат к начальной позиции партии.
	while not logic.history.is_empty():
		logic.undo_last_move()

	# Переигрываем партию через _apply_move (без хуков/сигналов/истории):
	# в конце доска снова в исходной конечной позиции, остаётся вернуть
	# только метаданные, которые _apply_move не трогает.
	var reports: Array = []
	for i in total:
		var mv: Dictionary = moves_in[i]
		reports.append(_analyze_move(logic, mv, i))
		logic._apply_move(mv)
	logic.history = saved_history
	logic.redo_stack = saved_redo
	logic.last_result = saved_result

	var white := _side_stats(reports, 0)
	var black := _side_stats(reports, 1)
	var player := {}
	if player_color == 0:
		player = _as_player(white, 0)
	elif player_color == 1:
		player = _as_player(black, 1)

	var final_eval := 0.0
	if not reports.is_empty():
		final_eval = float(reports.back()["eval_after"])

	var acc_for_verdict := float(player.get("accuracy", (float(white["accuracy"]) + float(black["accuracy"])) * 0.5))

	return {
		"total_moves": total,
		"moves": reports,
		"white": white,
		"black": black,
		"player": player,
		"final_eval": final_eval,
		"verdict": _verdict(acc_for_verdict, total),
	}


static func _as_player(side: Dictionary, color: int) -> Dictionary:
	return {
		"color": color,
		"accuracy": side["accuracy"],
		"counts": side["counts"],
		"best": side["best"],
		"worst": side["worst"],
		"moves": side["moves"],
	}


# ---------------------------------------------------------------- оценка позиции

## Статическая оценка позиции в сантипешках с точки зрения белых.
## Для 3D-доски: board[z][y][x], фигура на слое z даёт бонус за высоту.
static func evaluate(logic) -> float:
	var score := 0.0
	for z in 8:
		for y in 8:
			for x in 8:
				var p = logic.board[z][y][x]
				if p == null:
					continue
				var v: float = float(PIECE_VALUES.get(p["type"], DEFAULT_PIECE_VALUE))
				v += _pst(p["type"], x, y, z, int(p["color"]))
				if int(p["color"]) == 0:
					score += v
				else:
					score -= v
	return score


static func _pst(type: String, x: int, y: int, z: int, color: int) -> float:
	var table: Array
	match type:
		"pawn": table = PST_PAWN
		"knight": table = PST_KNIGHT
		"bishop": table = PST_BISHOP
		"rook": table = PST_ROOK
		"queen": table = PST_QUEEN
		"king": table = PST_KING
		_: return 0.0
	var r: int = y if color == 0 else 7 - y
	var base: float = float(table[r][x])
	# Бонус за высоту на слое (центральные слои ценнее).
	var z_bonus: float = 0.0
	if z >= 2 and z <= 5:
		z_bonus = 5.0
	elif z == 0 or z == 7:
		z_bonus = -2.0
	return base + z_bonus


static func _from_perspective(white_eval: float, color: int) -> float:
	return white_eval if color == 0 else -white_eval


static func _material_balance(logic, color: int) -> float:
	var own := 0.0
	var enemy := 0.0
	for z in 8:
		for y in 8:
			for x in 8:
				var p = logic.board[z][y][x]
				if p == null:
					continue
				var v: float = float(PIECE_VALUES.get(p["type"], DEFAULT_PIECE_VALUE))
				if int(p["color"]) == color:
					own += v
				else:
					enemy += v
	return own - enemy


# ---------------------------------------------------------------- генерация ходов

static func _all_legal_moves(logic) -> Array:
	var side: int = logic.side_to_move
	var out: Array = []
	for z in 8:
		for y in 8:
			for x in 8:
				var p = logic.board[z][y][x]
				if p != null and int(p["color"]) == side:
					out.append_array(logic.get_legal_moves(Vector3i(x, y, z)))
	return out


static func _move_key(m: Dictionary) -> String:
	return "%s>%s|%s|%s|%s" % [
		str(m.get("from", "")),
		str(m.get("to", "")),
		str(m.get("promotion", "")),
		str(m.get("special", "")),
		str(m.get("type", "")),
	]


static func _same_move(a: Dictionary, b: Dictionary) -> bool:
	return _move_key(a) == _move_key(b)


static func _contains_move(list: Array, move: Dictionary) -> bool:
	var key := _move_key(move)
	for c in list:
		if _move_key(c["move"]) == key:
			return true
	return false


# ---------------------------------------------------------------- оценка хода

## Оценка хода с точки зрения color: применяем ход, затем соперник выбирает
## свой лучший ответ (2 полухода). Возвращает {"eval", "reply", "material_delta"}.
static func _eval_move_with_reply(logic, move: Dictionary, color: int) -> Dictionary:
	var mat_before := _material_balance(logic, color)
	var rec: Dictionary = logic._apply_move(move)
	var info := _eval_for_mover(logic, color)
	var mat_after := _material_balance(logic, color)
	logic._revert_move(rec)
	info["material_delta"] = mat_after - mat_before
	return info


## Позиция после хода игрока color (сейчас ход соперника): соперник выбирает
## ответ, минимизирующий оценку для color. Учитывает мат в ответ.
static func _eval_for_mover(logic, color: int) -> Dictionary:
	var opp: int = 1 - color
	var replies: Array = _all_legal_moves(logic)
	if replies.is_empty():
		if logic.is_in_check(opp):
			return {"eval": MATE_CP, "reply": {}}
		return {"eval": 0.0, "reply": {}}
	var best_val := INF
	var best_reply: Dictionary = {}
	for r in replies:
		var rec: Dictionary = logic._apply_move(r)
		var v := _from_perspective(evaluate(logic), color)
		if logic.is_in_check(color) and not logic.has_any_legal_move():
			v = -MATE_CP
		logic._revert_move(rec)
		if v < best_val:
			best_val = v
			best_reply = r
			if best_val <= -MATE_CP:
				break
	return {"eval": best_val, "reply": best_reply}


static func _analyze_move(logic, move: Dictionary, index: int) -> Dictionary:
	var color: int = int(move["color"])
	var legal: Array = _all_legal_moves(logic)
	var scored: Array = []
	var played_entry: Dictionary = {}
	for m in legal:
		var rec: Dictionary = logic._apply_move(m)
		var v := _from_perspective(evaluate(logic), color)
		var chk: bool = logic.is_in_check(1 - color)
		var is_mate := false
		if chk and not logic.has_any_legal_move():
			is_mate = true
			v = MATE_CP
		logic._revert_move(rec)
		var entry := {"move": m, "static": v, "check": chk, "mate": is_mate}
		scored.append(entry)
		if played_entry.is_empty() and _same_move(m, move):
			played_entry = entry
	if played_entry.is_empty():
		var rec_fallback: Dictionary = logic._apply_move(move)
		var chk_fallback: bool = logic.is_in_check(1 - color)
		var mate_fallback := false
		if chk_fallback and not logic.has_any_legal_move():
			mate_fallback = true
		logic._revert_move(rec_fallback)
		played_entry = {
			"move": move,
			"static": _from_perspective(evaluate(logic), color),
			"check": chk_fallback,
			"mate": mate_fallback,
		}
		scored.append(played_entry)

	scored.sort_custom(func(a, b): return float(a["static"]) > float(b["static"]))
	var to_eval: Array = []
	for c in scored:
		if to_eval.size() >= TOP_CANDIDATES:
			break
		if not _contains_move(to_eval, c["move"]):
			to_eval.append(c)
	if not _contains_move(to_eval, move):
		to_eval.append(played_entry)

	var best_eval := -INF
	var best_entry: Dictionary = played_entry
	var played_eval := -INF
	var played_mat_delta := 0.0
	for c in to_eval:
		var er := _eval_move_with_reply(logic, c["move"], color)
		var ev := float(er["eval"])
		c["eval"] = ev
		if ev > best_eval:
			best_eval = ev
			best_entry = c
		if _same_move(c["move"], move):
			played_eval = ev
			played_mat_delta = float(er.get("material_delta", 0.0))
	if played_eval <= -INF:
		played_eval = float(played_entry["static"])
		best_eval = maxf(best_eval, played_eval)

	var loss: float = maxf(0.0, best_eval - played_eval)
	if loss > MATE_CP * 2.0:
		loss = MATE_CP * 2.0

	var is_check: bool = bool(played_entry["check"])
	var is_mate: bool = bool(played_entry["mate"])
	var quality := _classify(loss, is_mate, is_check, played_mat_delta)

	var best_move: Dictionary = best_entry["move"]
	var best_san := _san(
		best_move,
		legal,
		bool(best_entry.get("check", false)),
		bool(best_entry.get("mate", false))
	)
	var eval_after_white := _from_perspective(played_eval, color)
	if eval_after_white > MATE_CP:
		eval_after_white = MATE_CP
	elif eval_after_white < -MATE_CP:
		eval_after_white = -MATE_CP

	return {
		"index": index,
		"color": color,
		"move_no": index / 2 + 1,
		"san": _san(move, legal, is_check, is_mate),
		"quality": quality,
		"quality_label": QUALITY_LABELS.get(quality, quality),
		"loss": snappedf(loss, 0.1),
		"eval_after": snappedf(eval_after_white, 0.1),
		"best_san": best_san,
		"check": is_check,
		"mate": is_mate,
		"capture": not move["captures"].is_empty(),
		"promotion": str(move.get("promotion", "")),
		"from": move["from"],
		"to": move["to"],
	}


static func _classify(loss: float, is_mate: bool, is_check: bool, mat_delta: float) -> String:
	if is_mate:
		return "brilliant"
	if loss <= 25.0 and is_check and mat_delta <= -100.0:
		return "brilliant"
	if loss <= 25.0:
		return "best"
	if loss <= 60.0:
		return "good"
	if loss <= 120.0:
		return "inaccuracy"
	if loss <= 300.0:
		return "mistake"
	return "blunder"


# ---------------------------------------------------------------- нотация

static func _file_char(x: int) -> String:
	return String.chr(97 + x)


static func _san(move: Dictionary, legal: Array, in_check: bool, is_mate: bool) -> String:
	var suffix := ""
	if is_mate:
		suffix = "#"
	elif in_check:
		suffix = "+"
	if str(move.get("special", "")) == "castling":
		var castle := "O-O"
		if move["to"].x == 2:
			castle = "O-O-O"
		return castle + suffix

	var piece_type: String = str(move["type"])
	var s := ""
	var captures: Array = move.get("captures", [])
	if piece_type == "pawn":
		if not captures.is_empty():
			s += _file_char(move["from"].x) + "x"
	else:
		s += str(PIECE_LETTERS.get(piece_type, "?"))
		# Уточнение при двух однотипных фигурах, могущих пойти на то же поле.
		var need := false
		var same_file := false
		var same_rank := false
		for m in legal:
			if m["from"] == move["from"] or m["to"] != move["to"]:
				continue
			if str(m["type"]) != piece_type or int(m["color"]) != int(move["color"]):
				continue
			need = true
			if m["from"].x == move["from"].x:
				same_file = true
			if m["from"].y == move["from"].y:
				same_rank = true
		if need:
			if not same_file:
				s += _file_char(move["from"].x)
			elif not same_rank:
				s += str(8 - move["from"].y)
			else:
				s += _file_char(move["from"].x) + str(8 - move["from"].y)
		if not captures.is_empty():
			s += "x"
	s += _file_char(move["to"].x) + str(8 - move["to"].y)
	var promo: String = str(move.get("promotion", ""))
	if promo != "":
		s += "=" + str(PIECE_LETTERS.get(promo, "?"))
	return s + suffix


# ---------------------------------------------------------------- сводка

static func _move_accuracy(loss: float) -> float:
	if loss <= 0.0:
		return 100.0
	return clampf(100.0 * exp(-loss / 220.0), 0.0, 100.0)


static func _side_stats(reports: Array, color: int) -> Dictionary:
	var acc_sum := 0.0
	var count := 0
	var counts := {}
	for q in QUALITY_ORDER:
		counts[q] = 0
	var best: Dictionary = {}
	var worst: Dictionary = {}
	for r in reports:
		if int(r["color"]) != color:
			continue
		count += 1
		acc_sum += _move_accuracy(float(r["loss"]))
		var q: String = str(r["quality"])
		counts[q] = int(counts.get(q, 0)) + 1
		if best.is_empty() or _better_than(r, best):
			best = r
		if worst.is_empty() or float(r["loss"]) > float(worst["loss"]) \
				or (is_equal_approx(float(r["loss"]), float(worst["loss"])) \
					and int(QUALITY_RANK.get(r["quality"], 0)) < int(QUALITY_RANK.get(worst["quality"], 0))):
			worst = r
	var acc := 100.0 if count == 0 else acc_sum / float(count)
	return {
		"accuracy": snappedf(acc, 0.1),
		"counts": counts,
		"best": _move_ref(best),
		"worst": _move_ref(worst),
		"moves": count,
	}


static func _better_than(a: Dictionary, b: Dictionary) -> bool:
	var la := float(a["loss"])
	var lb := float(b["loss"])
	if not is_equal_approx(la, lb):
		return la < lb
	return int(QUALITY_RANK.get(a["quality"], 0)) > int(QUALITY_RANK.get(b["quality"], 0))


static func _move_ref(r: Dictionary) -> Dictionary:
	if r.is_empty():
		return {}
	return {
		"index": r["index"],
		"color": r["color"],
		"move_no": r["move_no"],
		"san": r["san"],
		"quality": r["quality"],
		"quality_label": r["quality_label"],
		"loss": r["loss"],
		"best_san": r["best_san"],
	}


## Запись хода для показа: «12. Nf5» (белые) или «12... Qh4» (чёрные).
static func format_move(move_ref: Dictionary) -> String:
	if move_ref.is_empty():
		return "—"
	var prefix := "%d. " % int(move_ref["move_no"])
	if int(move_ref["color"]) == 1:
		prefix = "%d... " % int(move_ref["move_no"])
	return prefix + str(move_ref["san"])


static func _verdict(accuracy: float, total_moves: int) -> String:
	if total_moves == 0:
		return "Партия ещё не началась — хранителю нечего разбирать."
	if accuracy >= 90.0:
		return "Хранитель в восторге: партия сыграна почти безупречно!"
	if accuracy >= 78.0:
		return "Хранитель доволен: уверенная и точная игра."
	if accuracy >= 62.0:
		return "Хранитель кивает: крепкая партия, но без блеска."
	if accuracy >= 45.0:
		return "Хранитель хмурится: заметные ошибки, есть над чем поработать."
	return "Хранитель качает головой: грубых зевков слишком много."