extends RefCounted
## DMC-подобная шкала крутизны: очки за эффектные ходы, серия (комбо) и ранг.
## Сцена сама решает, какие ходы игрока учитывать, и передаёт события хода.

const RANKS := [
	{"id": "D", "title": "Скромный", "min": 0},
	{"id": "C", "title": "Дерзкий", "min": 80},
	{"id": "B", "title": "Лихой", "min": 220},
	{"id": "A", "title": "Блистательный", "min": 450},
	{"id": "S", "title": "Король стиля", "min": 800},
]

const CAPTURE_POINTS := {
	"pawn": 15,
	"knight": 30,
	"bishop": 30,
	"rook": 50,
	"queen": 80,
}
const DEFAULT_CAPTURE_POINTS := 25
const CHECK_POINTS := 25
const MATE_POINTS := 200
const CASTLE_POINTS := 30
const EN_PASSANT_POINTS := 25
const PROMOTION_POINTS := 60
const COMBO_STEP := 0.25
const COMBO_MAX_MULT := 3.0

var score := 0
var best_score := 0
var combo := 0
var best_combo := 0
var rank_index := 0


func reset() -> void:
	score = 0
	best_score = 0
	combo = 0
	best_combo = 0
	rank_index = 0


func snapshot() -> Dictionary:
	return {
		"score": score,
		"best_score": best_score,
		"combo": combo,
		"best_combo": best_combo,
		"rank_index": rank_index,
	}


func restore(s: Dictionary) -> void:
	if s.is_empty():
		reset()
		return
	score = int(s.get("score", 0))
	best_score = int(s.get("best_score", score))
	combo = int(s.get("combo", 0))
	best_combo = int(s.get("best_combo", combo))
	rank_index = int(s.get("rank_index", _rank_for_score(score)))


func rank_id() -> String:
	return str(RANKS[rank_index]["id"])


func rank_title() -> String:
	return str(RANKS[rank_index]["title"])


func combo_multiplier() -> float:
	if combo <= 1:
		return 1.0
	return minf(1.0 + COMBO_STEP * float(combo - 1), COMBO_MAX_MULT)


func _rank_for_score(value: int) -> int:
	var idx := 0
	for i in RANKS.size():
		if value >= int(RANKS[i]["min"]):
			idx = i
	return idx


## Зарегистрировать события хода. Пустой список сбрасывает серию.
## Возвращает начисление: points, combo, total, rank, rank_title, rank_up.
func register(events: Array) -> Dictionary:
	if events.is_empty():
		combo = 0
		return {
			"points": 0,
			"events": events,
			"total": score,
			"combo": 0,
			"rank": rank_id(),
			"rank_title": rank_title(),
			"rank_up": false,
		}
	combo += 1
	if combo > best_combo:
		best_combo = combo
	var base := 0
	for e in events:
		base += int(e.get("points", 0))
	var mult := combo_multiplier()
	var gained := int(round(float(base) * mult))
	var prev_rank := rank_index
	score += gained
	if score > best_score:
		best_score = score
	rank_index = _rank_for_score(score)
	return {
		"points": gained,
		"base": base,
		"multiplier": mult,
		"events": events,
		"total": score,
		"combo": combo,
		"rank": rank_id(),
		"rank_title": rank_title(),
		"rank_up": rank_index > prev_rank,
	}


## События хода для шкалы стиля. rec — запись хода из history (с captured),
## logic — состояние УЖЕ ПОСЛЕ хода, color — цвет ходившего, mate — мат.
static func events_for_move(rec: Dictionary, logic, color: int, mate: bool) -> Array:
	var events: Array = []
	var move: Dictionary = rec.get("move", {})
	if move.is_empty():
		return events
	var cap_points := 0
	for cap in rec.get("captured", []):
		var piece = cap.get("piece")
		cap_points += _capture_value(piece)
	if cap_points > 0:
		events.append({"id": "capture", "label": "ВЗЯТИЕ!", "points": cap_points})
	if str(move.get("special", "")) == "en_passant":
		events.append({"id": "en_passant", "label": "НА ПРОХОДЕ!", "points": EN_PASSANT_POINTS})
	if str(move.get("special", "")) == "castling":
		events.append({"id": "castling", "label": "РОКИРОВКА!", "points": CASTLE_POINTS})
	if str(move.get("promotion", "")) != "":
		events.append({"id": "promotion", "label": "ПРЕВРАЩЕНИЕ!", "points": PROMOTION_POINTS})
	if mate:
		events.append({"id": "mate", "label": "МАТ!", "points": MATE_POINTS})
	elif logic.is_in_check(1 - color):
		events.append({"id": "check", "label": "ШАХ!", "points": CHECK_POINTS})
	return events


static func _capture_value(piece) -> int:
	if piece is Dictionary:
		var t := str(piece.get("type", ""))
		return int(CAPTURE_POINTS.get(t, DEFAULT_CAPTURE_POINTS))
	return 0
