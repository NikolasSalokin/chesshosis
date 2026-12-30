extends "res://scenes/main.gd"
## Режим «Карты способностей»: 2D-партия с HP у фигур, энергией и рукой карт.
## Обычные шахматные ходы остаются, но шаха/мата нет — побеждает тот, кто
## убьёт короля противника. За свой ход можно сделать один ход фигурой и
## сыграть любое число карт суммарной стоимостью до 3 энергии.

const LogicCards := preload("res://scripts/chess_logic_cards.gd")
const CardLib := preload("res://scripts/card_library.gd")

const ENERGY_MAX := 3
const HAND_SIZE := 5
const HP_BAR_Y := 0.075
const KIND_COLORS := {
	"attack": Color(0.42, 0.13, 0.16),
	"defense": Color(0.12, 0.26, 0.46),
	"utility": Color(0.26, 0.18, 0.44),
}
const TARGET_HINTS := {
	"square": "Выберите клетку на доске",
	"enemy_piece": "Выберите вражескую фигуру",
	"own_piece": "Выберите свою фигуру",
	"any_piece": "Выберите любую фигуру",
	"own_pair": "Выберите свою фигуру",
}

var _cards: RefCounted
var _rng := RandomNumberGenerator.new()
var _deck: Array = []
var _hand: Array = []
var _energy := 0
var _bot_deck: Array = []
var _bot_hand: Array = []
var _bot_energy := 0
var _turn_active := false
var _piece_moved := false
var _targeting_idx := -1
var _pending_first := Vector2i(-1, -1)

var _card_layer: CanvasLayer
var _hand_box: HBoxContainer
var _energy_label: Label
var _card_hint: Label
var _end_turn_btn: Button
var _card_title: Label
var _fx_root: Node3D
var _smoke_root: Node3D


func _make_logic() -> RefCounted:
	_cards = LogicCards.new()
	return _cards


## В этом режиме у обоих игроков полные наборы фигур (колода-стартер не режет армию).
func _apply_starter_deck() -> void:
	pass


func _ready() -> void:
	# Сцену можно запустить напрямую (F6/из консоли): это всегда партия с ботом.
	if GameState.mode != "bot":
		GameState.mode = "bot"
		GameState.variant = "classic"
		GameState.bot_difficulty = "medium"
	super._ready()
	_rng.randomize()
	_deck = CardLib.make_deck()
	_bot_deck = CardLib.make_deck()
	_fx_root = Node3D.new()
	_fx_root.name = "CardFX"
	add_child(_fx_root)
	_smoke_root = Node3D.new()
	_smoke_root.name = "Smoke"
	add_child(_smoke_root)
	_build_card_ui()
	_refresh_hp_widgets()
	_refresh_smoke()
	if _logic.side_to_move == _bot_color:
		_run_bot_turn()
	else:
		_begin_side_turn(_player_color)


func _spawn_piece(piece_type: String, color: int, sq: Vector2i) -> Node3D:
	var node: Node3D = super._spawn_piece(piece_type, color, sq)
	_attach_hp_widget(node)
	return node


func _maybe_bot_turn() -> void:
	pass


func _on_undo_requested() -> void:
	pass


func _do_move(move: Dictionary, dur: float = MOVE_TIME, send: bool = true) -> void:
	if int(move["color"]) == _player_color and _turn_active:
		_piece_moved = true
	await super._do_move(move, dur, send)
	_refresh_hp_widgets()


func _on_square_clicked(sq: Vector2i) -> void:
	if _targeting_idx >= 0 and _targeting_idx < _hand.size():
		_try_target_card(sq)
		return
	if not _turn_active or _piece_moved:
		return
	super._on_square_clicked(sq)


func _check_game_end() -> void:
	_check_cards_end()


func _check_cards_end() -> void:
	if _game_over:
		return
	if _cards.get_result() == Logic.RESULT_PLAYING:
		return
	_game_over = true
	_turn_active = false
	_targeting_idx = -1
	_deselect()
	_build_cards_result()


func _update_status() -> void:
	if _turn_label == null:
		return
	if _game_over:
		_turn_label.text = "Партия окончена"
		return
	var side: int = _logic.side_to_move
	if side == _player_color:
		_turn_label.text = "Ваш ход"
	else:
		_turn_label.text = "Ход бота"


## ---------------------------------------------------------------- ход стороны

func _begin_side_turn(side: int) -> void:
	_targeting_idx = -1
	_pending_first = Vector2i(-1, -1)
	_piece_moved = false
	_clear_children(_markers)
	var events: Array = _cards.apply_turn_start(side)
	_apply_turn_events(events)
	_refresh_hp_widgets()
	_refresh_smoke()
	_check_cards_end()
	if _game_over:
		return
	if side == _player_color:
		_energy = ENERGY_MAX
		_hand = CardLib.draw_cards(_deck, _rng, HAND_SIZE)
		_turn_active = true
		_set_hint("")
	else:
		_bot_energy = ENERGY_MAX
		_bot_hand = CardLib.draw_cards(_bot_deck, _rng, HAND_SIZE)
		_turn_active = false
		_set_hint("Бот думает…")
	_update_status()
	_update_card_ui()


func _on_end_turn_pressed() -> void:
	if not _turn_active or _busy or _game_over:
		return
	_finish_player_turn()


func _finish_player_turn() -> void:
	_turn_active = false
	_targeting_idx = -1
	_pending_first = Vector2i(-1, -1)
	_deselect()
	_cards.apply_turn_end(_player_color)
	_cards.switch_side()
	_update_status()
	_update_card_ui()
	_check_cards_end()
	if _game_over:
		return
	_run_bot_turn()


## ---------------------------------------------------------------- ход бота

func _run_bot_turn() -> void:
	_turn_active = false
	_update_card_ui()
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree() or _game_over:
		return
	_begin_side_turn(_bot_color)
	if _game_over:
		return
	var guard := 0
	while guard < 8:
		guard += 1
		var action := _bot_pick_card_action()
		if action.is_empty():
			break
		var id: String = action["id"]
		var sq: Vector2i = action["sq"]
		var sq2: Vector2i = action.get("sq2", Vector2i(-1, -1))
		var res: Dictionary = CardLib.play(_logic, _bot_color, id, sq, sq2)
		if not bool(res["ok"]):
			break
		_bot_energy -= CardLib.cost(id)
		_bot_hand.erase(id)
		_play_card_fx(id, sq, res["events"], sq2)
		_apply_card_events(res["events"])
		_refresh_hp_widgets()
		_check_cards_end()
		if _game_over:
			return
		await get_tree().create_timer(0.5).timeout
		if not is_inside_tree() or _game_over:
			return
	await get_tree().create_timer(0.3).timeout
	if not is_inside_tree() or _game_over:
		return
	if _bot != null:
		var move: Dictionary = _bot.choose_move(_logic)
		if not move.is_empty():
			await _do_move(move, BOT_MOVE_TIME)
	if _game_over:
		return
	_cards.apply_turn_end(_bot_color)
	_cards.switch_side()
	_check_cards_end()
	if _game_over:
		return
	_begin_side_turn(_player_color)


## Простой ИИ карт: выбирает доступную по энергии карту и лучшую цель.
func _bot_pick_card_action() -> Dictionary:
	var best := {}
	var best_score := -1.0
	var seen := {}
	for id in _bot_hand:
		if seen.has(id):
			continue
		seen[id] = true
		var cost: int = CardLib.cost(id)
		if cost > _bot_energy:
			continue
		var pick := _bot_pick_target(id)
		if pick.is_empty():
			continue
		var score: float = float(pick["score"])
		if score > best_score:
			best_score = score
			best = {"id": id, "sq": pick["sq"]}
			if pick.has("sq2"):
				best["sq2"] = pick["sq2"]
	return best


func _bot_pick_target(id: String) -> Dictionary:
	var info: Dictionary = CardLib.card(id)
	if info.is_empty():
		return {}
	var kind: String = info["target"]
	var best := {}
	var best_score := -1.0
	if kind == "enemy_piece":
		for entry in _logic.get_all_pieces():
			var p: Dictionary = entry["piece"]
			if p["color"] == _bot_color:
				continue
			var sq: Vector2i = entry["sq"]
			if not CardLib.valid_target(_logic, _bot_color, id, sq):
				continue
			var hp: float = float(p.get("hp", 100.0))
			var score := 100.0 - hp * 0.1
			if p["type"] == "king":
				score += 1000.0
			if score > best_score:
				best_score = score
				best = {"sq": sq, "score": score}
		return best
	if kind == "own_pair":
		var picks: Array = []
		for entry in _logic.get_all_pieces():
			var p: Dictionary = entry["piece"]
			if p["color"] != _bot_color:
				continue
			var sq: Vector2i = entry["sq"]
			if not CardLib.valid_target(_logic, _bot_color, id, sq):
				continue
			var hp := float(p.get("hp", 100.0))
			var sc := (100.0 - hp) * 1.5
			if p["type"] == "king":
				sc += 200.0
			if float(p.get("shield", 0.0)) <= 0.0:
				sc += 30.0
			picks.append({"sq": sq, "score": sc})
		if picks.size() < 2:
			return {}
		picks.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
		return {"sq": picks[0]["sq"], "sq2": picks[1]["sq"],
			"score": float(picks[0]["score"]) + float(picks[1]["score"]) * 0.5}
	if kind == "any_piece":
		for entry in _logic.get_all_pieces():
			var p: Dictionary = entry["piece"]
			if p["color"] == _bot_color:
				continue
			var sq: Vector2i = entry["sq"]
			if not CardLib.valid_target(_logic, _bot_color, id, sq):
				continue
			var pinfo: Dictionary = CardLib.push_info(_logic, _bot_color, sq)
			if pinfo.is_empty() or int(pinfo["steps"]) <= 0:
				continue
			var hp: float = float(p.get("hp", 100.0))
			var score := 40.0 - hp * 0.05
			if hp <= CardLib.PUSH_DMG:
				score += 80.0
			if p["type"] == "king":
				score += 250.0
			if score > best_score:
				best_score = score
				best = {"sq": sq, "score": score}
		return best
	if kind == "own_piece":
		if id == "self_destruct":
			for entry in _logic.get_all_pieces():
				var p: Dictionary = entry["piece"]
				if p["color"] != _bot_color or p["type"] == "king":
					continue
				var sq: Vector2i = entry["sq"]
				if not CardLib.valid_target(_logic, _bot_color, id, sq):
					continue
				var enemies := 0
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if dx == 0 and dy == 0:
							continue
						var q = _logic.get_piece_at(sq + Vector2i(dx, dy))
						if q != null and q["color"] != _bot_color:
							enemies += 1
				if enemies == 0:
					continue
				var score := float(enemies) * 50.0 - float(CardLib.SELFDESTRUCT_DMG.get(p["type"], 25.0))
				if score > best_score:
					best_score = score
					best = {"sq": sq, "score": score}
			return best
		if id == "shield":
			for entry in _logic.get_all_pieces():
				var p: Dictionary = entry["piece"]
				if p["color"] != _bot_color:
					continue
				var sq: Vector2i = entry["sq"]
				if not CardLib.valid_target(_logic, _bot_color, id, sq):
					continue
				var hp: float = float(p.get("hp", 100.0))
				var sh: float = float(p.get("shield", 0.0))
				if sh >= hp:
					continue
				var score := (100.0 - hp) * 1.2 + 30.0
				if p["type"] == "king":
					score += 300.0
				if score > best_score:
					best_score = score
					best = {"sq": sq, "score": score}
			return best
		if id == "thorns":
			for entry in _logic.get_all_pieces():
				var p: Dictionary = entry["piece"]
				if p["color"] != _bot_color:
					continue
				var sq: Vector2i = entry["sq"]
				if not CardLib.valid_target(_logic, _bot_color, id, sq):
					continue
				if _logic.effect_turns(sq, "thorns") > 0:
					continue
				var score := 60.0
				match str(p["type"]):
					"king": score += 350.0
					"queen": score += 150.0
					"rook": score += 70.0
					"bishop", "knight": score += 30.0
				if score > best_score:
					best_score = score
					best = {"sq": sq, "score": score}
			return best
		return best
	# square
	for row in 8:
		for col in 8:
			var sq := Vector2i(col, row)
			if not CardLib.valid_target(_logic, _bot_color, id, sq):
				continue
			var score := _bot_square_score(id, sq)
			if score <= 0.0:
				continue
			if score > best_score:
				best_score = score
				best = {"sq": sq, "score": score}
	return best


func _bot_square_score(id: String, sq: Vector2i) -> float:
	var score := 0.0
	if id == "catapult":
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var c: Vector2i = sq + Vector2i(dx, dy)
				if _logic.is_hidden_from(c, _bot_color):
					continue
				var p = _logic.get_piece_at(c)
				if p == null or p["color"] == _bot_color or str(p["type"]) == "king":
					continue
				var dmg: float = CardLib.CATAPULT_CENTER_DMG if (dx == 0 and dy == 0) else CardLib.CATAPULT_AREA_DMG
				score += dmg
				if float(p.get("hp", 100.0)) <= dmg:
					score += 40.0
				if p["type"] == "king":
					score += 500.0
		return score
	if id == "lightning":
		for dy in [0, 1]:
			for dx in [0, 1]:
				var c: Vector2i = sq + Vector2i(dx, dy)
				if _logic.is_hidden_from(c, _bot_color):
					continue
				var p = _logic.get_piece_at(c)
				if p == null or p["color"] == _bot_color or str(p["type"]) == "king":
					continue
				score += CardLib.LIGHTNING_DMG
				if float(p.get("hp", 100.0)) <= CardLib.LIGHTNING_DMG:
					score += 30.0
				if p["type"] == "king":
					score += 500.0
		return score
	if id == "smoke_bomb":
		var count := 0
		for dy in CardLib.SMOKE_SIZE:
			for dx in CardLib.SMOKE_SIZE:
				var c: Vector2i = sq + Vector2i(dx, dy)
				if not _logic.in_bounds(c) or _logic.is_hidden_from(c, _bot_color):
					continue
				var p = _logic.get_piece_at(c)
				if p != null and p["color"] != _bot_color:
					count += 1
		if count == 0:
			return 0.0
		return float(count) * 45.0
	# fire_pillar: цель — первая вражеская фигура по линии/клетка с врагом.
	if not _logic.is_hidden_from(sq, _bot_color):
		var p = _logic.get_piece_at(sq)
		if p != null and p["color"] != _bot_color and str(p["type"]) != "king":
			score += CardLib.FIRE_PILLAR_DMG
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cur: Vector2i = sq + d
		var steps := 1
		while _logic.in_bounds(cur) and steps <= CardLib.FIRE_PILLAR_RANGE:
			if _logic.is_hidden_from(cur, _bot_color):
				break
			var q = _logic.get_piece_at(cur)
			if q != null:
				if q["color"] != _bot_color and str(q["type"]) != "king":
					score += CardLib.FIRE_PILLAR_DMG
				break
			cur += d
			steps += 1
	return score


## ---------------------------------------------------------------- карты игрока

func _is_targeting() -> bool:
	return _targeting_idx >= 0 and _targeting_idx < _hand.size()


func _on_card_clicked(idx: int) -> void:
	if not _turn_active or _busy or _game_over:
		return
	if idx < 0 or idx >= _hand.size():
		return
	if _targeting_idx == idx:
		_cancel_targeting()
		return
	var id: String = _hand[idx]
	if CardLib.cost(id) > _energy:
		_set_hint("Не хватает энергии на «%s»" % str(CardLib.card(id)["name"]))
		return
	_targeting_idx = idx
	_pending_first = Vector2i(-1, -1)
	_clear_children(_markers)
	_deselect()
	_show_target_markers(id)
	var info: Dictionary = CardLib.card(id)
	var hint: String = TARGET_HINTS.get(info["target"], "Выберите цель")
	if id == "smoke_bomb":
		hint = "Выберите угол области 4×4"
	elif id == "emergency_castling":
		hint = "Выберите первую свою фигуру"
	_set_hint("«%s»: %s" % [str(info["name"]), hint])
	_update_card_ui()


func _cancel_targeting() -> void:
	_targeting_idx = -1
	_pending_first = Vector2i(-1, -1)
	_clear_children(_markers)
	_set_hint("")
	_update_card_ui()


func _show_target_markers(id: String) -> void:
	var info: Dictionary = CardLib.card(id)
	if info.is_empty():
		return
	var kind: String = info["target"]
	if kind == "square":
		return
	for entry in _logic.get_all_pieces():
		var sq: Vector2i = entry["sq"]
		if kind == "own_pair":
			var p: Dictionary = entry["piece"]
			if p["color"] != _player_color:
				continue
			if sq == _pending_first:
				_add_square_marker(_markers, sq, _mat_selected, 0.038)
				continue
			if not CardLib.valid_target(_logic, _player_color, id, sq):
				continue
			_add_square_marker(_markers, sq, _mat_selected, 0.036)
			continue
		if not CardLib.valid_target(_logic, _player_color, id, sq):
			continue
		if kind == "own_piece":
			_add_square_marker(_markers, sq, _mat_selected, 0.036)
		elif kind == "any_piece":
			var p: Dictionary = entry["piece"]
			if p["color"] == _player_color:
				_add_square_marker(_markers, sq, _mat_selected, 0.036)
			else:
				_add_square_marker(_markers, sq, _mat_capture, 0.036)
		else:
			_add_square_marker(_markers, sq, _mat_capture, 0.036)


func _try_target_card(sq: Vector2i) -> void:
	var idx := _targeting_idx
	var id: String = _hand[idx]
	var target := sq
	var sq2 := Vector2i(-1, -1)
	if id == "emergency_castling":
		if _pending_first == Vector2i(-1, -1):
			if not CardLib.valid_target(_logic, _player_color, id, sq):
				_set_hint("Нужна своя фигура")
				return
			_pending_first = sq
			_clear_children(_markers)
			_show_target_markers(id)
			_set_hint("«Экстренная рокировка»: выберите вторую свою фигуру")
			return
		if sq == _pending_first:
			_set_hint("Нужна другая фигура")
			return
		var p2 = _logic.get_piece_at(sq)
		if p2 == null or p2["color"] != _player_color:
			_set_hint("Нужна своя фигура")
			return
		target = _pending_first
		sq2 = sq
	elif not CardLib.valid_target(_logic, _player_color, id, sq):
		_set_hint("Сюда нельзя применить «%s»" % str(CardLib.card(id)["name"]))
		return
	if CardLib.cost(id) > _energy:
		_set_hint("Не хватает энергии")
		_cancel_targeting()
		return
	var res: Dictionary = CardLib.play(_logic, _player_color, id, target, sq2)
	if not bool(res["ok"]):
		_set_hint("Не удалось применить карту")
		_pending_first = Vector2i(-1, -1)
		return
	_energy -= CardLib.cost(id)
	_hand.remove_at(idx)
	_targeting_idx = -1
	_pending_first = Vector2i(-1, -1)
	_clear_children(_markers)
	_play_card_fx(id, target, res["events"], sq2)
	_apply_card_events(res["events"])
	_refresh_hp_widgets()
	_set_hint("")
	_update_card_ui()
	_check_cards_end()
	if not _game_over:
		_update_status()


func _apply_card_events(events: Array) -> void:
	for ev in events:
		match str(ev.get("type", "")):
			"damage":
				if bool(ev.get("killed", false)):
					_remove_piece_node(ev["sq"])
			"destroy":
				_remove_piece_node(ev["sq"])
			"knock":
				_knock_piece_node(ev["sq"], ev["to"])
			"swap":
				_swap_piece_nodes(ev["a"], ev["b"])
			"smoke":
				_refresh_smoke()


func _apply_turn_events(events: Array) -> void:
	for ev in events:
		if bool(ev.get("killed", false)):
			_remove_piece_node(ev["sq"])


func _swap_piece_nodes(a: Vector2i, b: Vector2i) -> void:
	var na = _piece_nodes.get(a)
	var nb = _piece_nodes.get(b)
	if na == null or nb == null or not is_instance_valid(na) or not is_instance_valid(nb):
		_piece_nodes[a] = nb
		_piece_nodes[b] = na
		return
	_piece_nodes[a] = nb
	_piece_nodes[b] = na
	var pa: Vector3 = na.position
	var pb: Vector3 = nb.position
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(na, "position", pb, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(nb, "position", pa, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


func _remove_piece_node(sq: Vector2i) -> void:
	var node: Node3D = _piece_nodes.get(sq)
	if node == null or not is_instance_valid(node):
		_piece_nodes.erase(sq)
		return
	_piece_nodes.erase(sq)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(0.01, 0.01, 0.01), 0.28) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)


func _knock_piece_node(from: Vector2i, to: Vector2i) -> void:
	var node: Node3D = _piece_nodes.get(from)
	if node == null or not is_instance_valid(node):
		return
	_piece_nodes.erase(from)
	_piece_nodes[to] = node
	var tw := create_tween()
	tw.tween_property(node, "position", _square_to_world(to), 0.25) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## ---------------------------------------------------------------- дымовая завеса

func _refresh_smoke() -> void:
	if _smoke_root == null:
		return
	_clear_children(_smoke_root)
	for z in _cards.smoke_zones:
		var zx: int = int(z["x"])
		var zy: int = int(z["y"])
		var size: int = int(z["size"])
		var own_view: bool = int(z["owner"]) == _player_color
		for dy in size:
			for dx in size:
				var sq := Vector2i(zx + dx, zy + dy)
				if not _logic.in_bounds(sq):
					continue
				var mi := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2(CELL * 0.96, CELL * 0.96)
				mi.mesh = q
				mi.rotation.x = -PI / 2.0
				var col := Color(0.45, 0.65, 1.0, 0.16) if own_view else Color(0.2, 0.22, 0.26, 0.86)
				var mat := _fx_mat(col, false)
				mat.no_depth_test = false
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.position = _sq_fx_pos(sq, PIECE_Y + 0.002)
				_smoke_root.add_child(mi)
		if not own_view:
			for i in 14:
				var fx := float(zx) + _rng.randf_range(0.0, float(size))
				var fy := float(zy) + _rng.randf_range(0.0, float(size))
				var pos := Vector3((fx - 4.0) * CELL, PIECE_Y + _rng.randf_range(0.012, 0.055), (fy - 4.0) * CELL)
				var sm := SphereMesh.new()
				sm.radius = _rng.randf_range(0.016, 0.028)
				sm.height = sm.radius * 2.0
				sm.radial_segments = 12
				sm.rings = 6
				var cloud := MeshInstance3D.new()
				cloud.mesh = sm
				var cmat := _fx_mat(Color(0.3, 0.32, 0.37, _rng.randf_range(0.5, 0.8)), false)
				cloud.material_override = cmat
				cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cloud.position = pos
				_smoke_root.add_child(cloud)
	# Прячем фигуры в зоне, скрытой от игрока.
	for sq in _piece_nodes.keys():
		var node = _piece_nodes[sq]
		if node == null or not is_instance_valid(node):
			continue
		node.visible = not _logic.is_hidden_from(sq, _player_color)


## ---------------------------------------------------------------- HP над фигурами

func _attach_hp_widget(node: Node3D) -> void:
	if node == null:
		return
	var bar := Node3D.new()
	bar.name = "HPBar"
	# Шкала лежит на доске перед фигурой (со стороны камеры игрока),
	# чтобы её было видно всегда, а не только после урона.
	var side := 1.0 if _player_color == Logic.WHITE else -1.0
	bar.position = Vector3(0.0, 0.0012, side * 0.0165)
	node.add_child(bar)

	var bg := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.038, 0.0065)
	bg.mesh = q
	bg.rotation.x = -PI / 2.0
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.04, 0.04, 0.05, 0.92)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.render_priority = 2
	bg.material_override = bm
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.add_child(bg)

	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	var fq := QuadMesh.new()
	fq.size = Vector2(0.034, 0.0042)
	fill.mesh = fq
	fill.rotation.x = -PI / 2.0
	fill.position = Vector3(0.0, 0.0003, 0.0)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(0.35, 0.9, 0.45)
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.render_priority = 3
	fill.material_override = fm
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.add_child(fill)

	var lbl := Label3D.new()
	lbl.name = "HPLabel"
	lbl.text = "100"
	lbl.font_size = 40
	lbl.pixel_size = 0.00013
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 10
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 1.0, 1.0)
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	lbl.position = Vector3(0.0, HP_BAR_Y, 0.0)
	bar.add_child(lbl)

	# Голубое кольцо под фигурой, когда на ней есть щит.
	var ring := MeshInstance3D.new()
	ring.name = "ShieldRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.0115
	tm.outer_radius = 0.0170
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.45, 0.8, 1.0, 0.9)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0.0, 0.0008, 0.0)
	ring.visible = false
	node.add_child(ring)


func _refresh_hp_widgets() -> void:
	for sq in _piece_nodes.keys():
		var node = _piece_nodes[sq]
		if node == null or not is_instance_valid(node):
			continue
		var bar = node.get_node_or_null("HPBar")
		if bar == null:
			continue
		var p = _logic.get_piece_at(sq)
		if p == null:
			continue
		var hp: float = float(p.get("hp", 100.0))
		var shield: float = float(p.get("shield", 0.0))
		var effects: Dictionary = p.get("effects", {})
		bar.visible = true
		var lbl0 = bar.get_node_or_null("HPLabel") as Label3D
		if lbl0 != null:
			lbl0.visible = hp < 99.99 or shield > 0.0 or not effects.is_empty()
		var ring = node.get_node_or_null("ShieldRing")
		if ring != null:
			ring.visible = shield > 0.0
		var is_enemy: bool = int(p.get("color", _player_color)) != _player_color
		var frac: float = clampf(hp / float(LogicCards.MAX_HP), 0.02, 1.0)
		var fill = bar.get_node_or_null("Fill") as MeshInstance3D
		if fill != null:
			fill.scale = Vector3(frac, 1.0, 1.0)
			fill.visible = frac > 0.0
			var fm = fill.material_override as StandardMaterial3D
			if fm != null:
				if is_enemy:
					# У соперника HP всегда красное, чтобы сразу отличать его шкалы.
					fm.albedo_color = Color(0.95, 0.2, 0.18)
				elif frac > 0.5:
					fm.albedo_color = Color(0.35, 0.9, 0.45)
				elif frac > 0.25:
					fm.albedo_color = Color(1.0, 0.8, 0.25)
				else:
					fm.albedo_color = Color(0.95, 0.3, 0.25)
		var lbl = bar.get_node_or_null("HPLabel") as Label3D
		if lbl != null:
			var text := str(int(ceil(hp)))
			if shield > 0.0:
				text += " +" + str(int(ceil(shield)))
			var parts: Array = []
			if effects.has("burn"):
				parts.append("гор%d" % int(effects["burn"]["turns"]))
			if effects.has("poison"):
				parts.append("яд%d" % int(effects["poison"]["turns"]))
			if effects.has("shock"):
				parts.append("шок")
			if effects.has("thorns"):
				parts.append("шипы%d" % int(effects["thorns"]["turns"]))
			if not parts.is_empty():
				text += " " + " ".join(parts)
			lbl.text = text
			lbl.modulate = Color(1.0, 0.84, 0.8) if is_enemy else Color(1.0, 1.0, 1.0)


## ---------------------------------------------------------------- UI карт

func _build_card_ui() -> void:
	_card_layer = CanvasLayer.new()
	_card_layer.layer = 14
	add_child(_card_layer)

	_card_title = Label.new()
	_card_title.text = "Карты способностей · Энергия"
	_card_title.add_theme_font_size_override("font_size", 18)
	_card_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_card_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_card_title.add_theme_constant_override("outline_size", 5)
	_card_title.offset_left = 132.0
	_card_title.offset_top = 14.0
	_card_title.offset_right = 480.0
	_card_title.offset_bottom = 42.0
	_card_layer.add_child(_card_title)

	_energy_label = Label.new()
	_energy_label.add_theme_font_size_override("font_size", 20)
	_energy_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	_energy_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_energy_label.add_theme_constant_override("outline_size", 6)
	_energy_label.offset_left = 132.0
	_energy_label.offset_top = 46.0
	_energy_label.offset_right = 340.0
	_energy_label.offset_bottom = 78.0
	_card_layer.add_child(_energy_label)

	_card_hint = Label.new()
	_card_hint.add_theme_font_size_override("font_size", 16)
	_card_hint.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_card_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_card_hint.add_theme_constant_override("outline_size", 5)
	_card_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_hint.anchor_left = 0.5
	_card_hint.anchor_right = 0.5
	_card_hint.anchor_top = 1.0
	_card_hint.anchor_bottom = 1.0
	_card_hint.offset_left = -420.0
	_card_hint.offset_right = 420.0
	_card_hint.offset_top = -112.0
	_card_hint.offset_bottom = -88.0
	_card_layer.add_child(_card_hint)

	_hand_box = HBoxContainer.new()
	_hand_box.add_theme_constant_override("separation", 10)
	_hand_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_hand_box.anchor_left = 0.5
	_hand_box.anchor_right = 0.5
	_hand_box.anchor_top = 1.0
	_hand_box.anchor_bottom = 1.0
	_hand_box.offset_left = -430.0
	_hand_box.offset_right = 430.0
	_hand_box.offset_top = -86.0
	_hand_box.offset_bottom = -8.0
	_card_layer.add_child(_hand_box)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "Завершить ход"
	_end_turn_btn.add_theme_font_size_override("font_size", 17)
	_end_turn_btn.focus_mode = Control.FOCUS_NONE
	_end_turn_btn.anchor_left = 1.0
	_end_turn_btn.anchor_right = 1.0
	_end_turn_btn.anchor_top = 0.0
	_end_turn_btn.anchor_bottom = 0.0
	_end_turn_btn.offset_left = -206.0
	_end_turn_btn.offset_right = -16.0
	_end_turn_btn.offset_top = 58.0
	_end_turn_btn.offset_bottom = 102.0
	_end_turn_btn.pressed.connect(_on_end_turn_pressed)
	_card_layer.add_child(_end_turn_btn)


func _set_hint(text: String) -> void:
	if _card_hint != null:
		_card_hint.text = text


func _card_style(idx: int, kind: String, affordable: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var base: Color = KIND_COLORS.get(kind, KIND_COLORS["utility"])
	sb.bg_color = base if affordable else Color(base.r * 0.5, base.g * 0.5, base.b * 0.5, 0.95)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	if idx == _targeting_idx:
		sb.border_color = Color(1.0, 0.86, 0.35)
	else:
		sb.border_color = Color(base.r + 0.25, base.g + 0.25, base.b + 0.25, 0.9)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


func _update_card_ui() -> void:
	if _hand_box == null:
		return
	for c in _hand_box.get_children():
		_hand_box.remove_child(c)
		c.queue_free()
	for i in _hand.size():
		var id: String = _hand[i]
		var info: Dictionary = CardLib.card(id)
		if info.is_empty():
			continue
		var cost: int = int(info["cost"])
		var affordable: bool = _turn_active and cost <= _energy and not _game_over
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(160, 68)
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.add_theme_stylebox_override("panel", _card_style(i, str(info["kind"]), affordable))
		panel.gui_input.connect(_on_card_gui_input.bind(i))
		_hand_box.add_child(panel)
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		panel.add_child(vb)
		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = "%d · %s" % [cost, str(info["name"])]
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85) if affordable else Color(0.7, 0.7, 0.72))
		vb.add_child(name_lbl)
		var desc_lbl := Label.new()
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.text = str(info["desc"])
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_size_override("font_size", 9)
		desc_lbl.add_theme_color_override("font_color", Color(0.88, 0.9, 0.96) if affordable else Color(0.62, 0.64, 0.7))
		vb.add_child(desc_lbl)
	if _energy_label != null:
		_energy_label.text = "Энергия: %d / %d" % [_energy, ENERGY_MAX]
	if _end_turn_btn != null:
		_end_turn_btn.disabled = not _turn_active or _busy or _game_over


func _on_card_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_on_card_clicked(idx)


## ---------------------------------------------------------------- спецэффекты карт

func _sq_fx_pos(sq: Vector2i, y: float = PIECE_Y) -> Vector3:
	return Vector3((sq.x - 3.5) * CELL, y, (sq.y - 3.5) * CELL)


func _fx_mat(color: Color, additive: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _fx_sphere(pos: Vector3, radius: float, mat: StandardMaterial3D, rings: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = rings
	sm.rings = maxi(4, rings / 2)
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	_fx_root.add_child(mi)
	return mi


func _fx_box(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	_fx_root.add_child(mi)
	return mi


func _fx_flat_quad(pos: Vector3, size: Vector2, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.rotation.x = -PI / 2.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	_fx_root.add_child(mi)
	return mi


func _fx_ring(pos: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.002
	cm.radial_segments = 24
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	_fx_root.add_child(mi)
	return mi


func _fx_light(pos: Vector3, color: Color, energy: float, reach: float, dur: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position = pos
	_fx_root.add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, dur)
	tw.tween_callback(l.queue_free)


func _fx_dir_basis(dn: Vector3, y_scale: float = 1.0) -> Basis:
	var yaxis := dn.normalized()
	var xaxis := yaxis.cross(Vector3.UP)
	if xaxis.length() < 0.001:
		xaxis = Vector3.RIGHT
	xaxis = xaxis.normalized()
	var zaxis := xaxis.cross(yaxis).normalized()
	return Basis(xaxis, yaxis * y_scale, zaxis)


func _fx_segment(a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 1.0
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir := b - a
	var length := maxf(dir.length(), 0.0001)
	var dn := dir / length
	mi.transform = Transform3D(_fx_dir_basis(dn, length), (a + b) * 0.5)
	_fx_root.add_child(mi)
	return mi


func _fx_fade_scale(node: Node3D, mat: StandardMaterial3D, to_scale: Vector3, dur: float, delay: float = 0.0) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "scale", to_scale, dur).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	tw.tween_callback(node.queue_free)


## Ломаная с неровностями, сильнее всего гнущаяся в середине.
func _fx_jagged(from: Vector3, to: Vector3, segs: int, jitter: float) -> Array:
	var pts: Array = [from]
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var side2 := dir.cross(side).normalized()
	for i in range(1, segs):
		var t := float(i) / float(segs)
		var env := sin(t * PI)
		var off := side * _rng.randf_range(-jitter, jitter) * env + side2 * _rng.randf_range(-jitter, jitter) * env
		pts.append(from.lerp(to, t) + off)
	pts.append(to)
	return pts


func _fx_polyline(pts: Array, radius: float, mat: StandardMaterial3D) -> Array:
	var out: Array = []
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		out.append(_fx_segment(a, b, radius, mat))
	return out


## Летящие искры-штрихи из точки.
func _fx_sparks(center: Vector3, count: int, color: Color, speed: float, dur: float, up_bias: float = 0.35, len: float = 0.013) -> void:
	for i in count:
		var ang := _rng.randf_range(0.0, TAU)
		var dir := Vector3(cos(ang), _rng.randf_range(up_bias * 0.4, up_bias + 0.9), sin(ang)).normalized()
		var mat := _fx_mat(color)
		var seg := _fx_segment(center, center + dir * len, 0.0014, mat)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(seg, "position", center + dir * _rng.randf_range(speed * 0.55, speed), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_delay(dur * 0.3)
		tw.set_parallel(false)
		tw.tween_callback(seg.queue_free)


## Разряд: жирный ореол + яркое ядро с ответвлениями, мигает и гаснет.
func _fx_bolt(from: Vector3, to: Vector3, radius: float, glow_color: Color, core_color: Color,
		segs: int = 6, jitter: float = 0.018, hold: float = 0.09, fade: float = 0.22, branches: int = 2) -> void:
	var glow_mat := _fx_mat(glow_color)
	var core_mat := _fx_mat(core_color)
	var pts := _fx_jagged(from, to, segs, jitter)
	var nodes: Array = []
	nodes.append_array(_fx_polyline(pts, radius * 2.8, glow_mat))
	nodes.append_array(_fx_polyline(pts, radius, core_mat))
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	for i in branches:
		var idx := _rng.randi_range(1, pts.size() - 2)
		var base: Vector3 = pts[idx]
		var sgn := 1.0 if _rng.randf() > 0.5 else -1.0
		var tip: Vector3 = base + dir * _rng.randf_range(0.025, 0.06) + side * sgn * _rng.randf_range(0.018, 0.042)
		var bpts := _fx_jagged(base, tip, 3, jitter * 0.45)
		nodes.append_array(_fx_polyline(bpts, radius * 0.5, core_mat))
		nodes.append_array(_fx_polyline(bpts, radius * 1.5, glow_mat))
	var glow_a: float = glow_color.a
	var core_a: float = core_color.a
	var tw := create_tween()
	tw.tween_interval(hold)
	tw.tween_property(core_mat, "albedo_color:a", core_a * 0.3, 0.05)
	tw.parallel().tween_property(glow_mat, "albedo_color:a", glow_a * 0.25, 0.05)
	tw.tween_property(core_mat, "albedo_color:a", core_a, 0.05)
	tw.parallel().tween_property(glow_mat, "albedo_color:a", glow_a, 0.05)
	tw.tween_property(core_mat, "albedo_color:a", 0.0, fade)
	tw.parallel().tween_property(glow_mat, "albedo_color:a", 0.0, fade)
	tw.tween_callback(func() -> void:
		for n in nodes:
			if is_instance_valid(n):
				n.queue_free()
	)


func _play_card_fx(id: String, sq: Vector2i, events: Array, sq2: Vector2i = Vector2i(-1, -1)) -> void:
	if _fx_root == null:
		return
	match id:
		"lightning":
			_fx_lightning(sq, events)
		"fire_pillar":
			_fx_fire_pillar(sq, events)
		"poison_arrow":
			_fx_poison_arrow(sq)
		"catapult":
			_fx_catapult(sq)
		"self_destruct":
			_fx_self_destruct(sq)
		"shield":
			_fx_shield_bubble(sq)
		"emergency_castling":
			_fx_castling(sq, sq2, events)
		"thorns":
			_fx_thorns(sq)
		"push":
			_fx_push(sq, events)
		"smoke_bomb":
			_fx_smoke_burst(sq)


## Молния: один жирный разряд с неба точно в фигуру, по которой прилетел урон.
## Если задето 2×2 несколько фигур — бьёт в главную, остальные только искрят.
func _fx_lightning(target: Vector2i, events: Array) -> void:
	var victims: Array = []
	for ev in events:
		if str(ev.get("type", "")) == "damage" and ev.has("sq"):
			var vsq: Vector2i = ev["sq"]
			if not victims.has(vsq):
				victims.append(vsq)
	if victims.is_empty():
		victims.append(target)
	var primary: Vector2i = target if victims.has(target) else victims[0]
	var ground := _sq_fx_pos(primary, PIECE_Y + 0.038)
	var top := ground + Vector3(_rng.randf_range(-0.01, 0.01), 0.24, _rng.randf_range(-0.006, 0.014))
	_fx_bolt(top, ground, 0.0026, Color(0.35, 0.62, 1.0, 0.75), Color(0.95, 0.98, 1.0, 1.0), 7, 0.018, 0.09, 0.22, 3)
	var flash_mat := _fx_mat(Color(0.75, 0.9, 1.0, 0.6))
	var flash := _fx_sphere(ground, 0.009, flash_mat, 12)
	_fx_fade_scale(flash, flash_mat, Vector3(2.2, 2.2, 2.2), 0.22)
	var core_mat := _fx_mat(Color(1.0, 1.0, 1.0, 0.9))
	var core := _fx_sphere(ground, 0.0045, core_mat, 10)
	_fx_fade_scale(core, core_mat, Vector3(1.8, 1.8, 1.8), 0.15)
	var ring_mat := _fx_mat(Color(0.55, 0.8, 1.0, 0.75))
	var ring := _fx_ring(_sq_fx_pos(primary, PIECE_Y + 0.006), 0.014, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(2.8, 1.0, 2.8), 0.32)
	_fx_sparks(ground, 8, Color(0.78, 0.92, 1.0, 0.9), 0.085, 0.34, 0.35, 0.013)
	for v in victims:
		if v == primary:
			continue
		var sg := _sq_fx_pos(v, PIECE_Y + 0.035)
		var sflash_mat := _fx_mat(Color(0.75, 0.9, 1.0, 0.45))
		var sflash := _fx_sphere(sg, 0.006, sflash_mat, 10)
		_fx_fade_scale(sflash, sflash_mat, Vector3(1.8, 1.8, 1.8), 0.18)
		_fx_sparks(sg, 5, Color(0.78, 0.92, 1.0, 0.85), 0.06, 0.28, 0.3, 0.010)
	_fx_light(ground + Vector3(0, 0.04, 0), Color(0.6, 0.82, 1.0), 0.8, 0.12, 0.3)


## Столб огня: огненные столбы на каждой задетой клетке.
func _fx_fire_pillar(target: Vector2i, events: Array) -> void:
	var cells: Array = []
	for ev in events:
		if str(ev.get("type", "")) == "damage" and ev.has("sq"):
			var esq: Vector2i = ev["sq"]
			if not cells.has(esq):
				cells.append(esq)
	if cells.is_empty():
		cells.append(target)
	for c in cells:
		_fx_fire_column(c)
	_fx_light(_sq_fx_pos(target, PIECE_Y + 0.08), Color(1.0, 0.55, 0.2), 0.55, 0.12, 0.55)


func _fx_fire_column(sq: Vector2i) -> void:
	var base := _sq_fx_pos(sq, PIECE_Y + 0.004)
	var root := Node3D.new()
	root.position = base
	_fx_root.add_child(root)
	var layers := [
		{"r": 0.014, "h": 0.11, "y": 0.055, "c": Color(1.0, 0.28, 0.05, 0.7)},
		{"r": 0.009, "h": 0.085, "y": 0.0425, "c": Color(1.0, 0.55, 0.12, 0.75)},
		{"r": 0.0045, "h": 0.058, "y": 0.029, "c": Color(1.0, 0.93, 0.55, 0.85)},
	]
	var mats: Array = []
	for l in layers:
		var lmat := _fx_mat(l["c"])
		mats.append(lmat)
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = l["r"]
		cm.height = l["h"]
		cm.radial_segments = 10
		cone.mesh = cm
		cone.material_override = lmat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.position = Vector3(0, l["y"], 0)
		root.add_child(cone)
	var glow_mat := _fx_mat(Color(1.0, 0.45, 0.1, 0.35))
	var glow := _fx_flat_quad(base + Vector3(0, 0.002, 0), Vector2(0.055, 0.055), glow_mat)
	_fx_fade_scale(glow, glow_mat, Vector3(1.4, 1.4, 1.4), 0.55)
	root.scale = Vector3(0.35, 0.15, 0.35)
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(1.0, 1.05, 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(0.3, 1.2, 0.3), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for lmat in mats:
		tw.parallel().tween_property(lmat, "albedo_color:a", 0.0, 0.45).set_delay(0.08)
	tw.tween_callback(root.queue_free)
	for i in 7:
		var emat := _fx_mat(Color(1.0, 0.6, 0.2, 0.95))
		var ep := base + Vector3(_rng.randf_range(-0.012, 0.012), _rng.randf_range(0.01, 0.04), _rng.randf_range(-0.012, 0.012))
		var e := _fx_sphere(ep, 0.0032, emat, 6)
		var tw2 := create_tween()
		tw2.set_parallel(true)
		var up := Vector3(_rng.randf_range(-0.03, 0.03), _rng.randf_range(0.1, 0.17), _rng.randf_range(-0.03, 0.03))
		tw2.tween_property(e, "position", ep + up, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_property(e, "scale", Vector3(0.3, 0.3, 0.3), 0.55)
		tw2.tween_property(emat, "albedo_color:a", 0.0, 0.5).set_delay(0.1)
		tw2.set_parallel(false)
		tw2.tween_callback(e.queue_free)


## Ядовитая стрела: светящийся снаряд летит по дуге от игрока в цель.
func _fx_poison_arrow(sq: Vector2i) -> void:
	var target := _sq_fx_pos(sq, PIECE_Y + 0.034)
	var side := 1.0 if _player_color == Logic.WHITE else -1.0
	var start := Vector3(target.x, PIECE_Y + 0.07, target.z + side * 0.2)
	var arrow := Node3D.new()
	_fx_root.add_child(arrow)
	var head_mat := _fx_mat(Color(0.55, 1.0, 0.4, 1.0))
	var head := _fx_sphere(target, 0.007, head_mat, 12)
	_fx_root.remove_child(head)
	arrow.add_child(head)
	head.position = Vector3.ZERO
	var tail_mat := _fx_mat(Color(0.35, 0.95, 0.35, 0.75))
	var tail := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0045
	tm.bottom_radius = 0.0
	tm.height = 0.048
	tm.radial_segments = 8
	tail.mesh = tm
	tail.material_override = tail_mat
	tail.position = Vector3(0.0, -0.028, 0.0)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.add_child(tail)
	arrow.transform = Transform3D(Basis(), start)
	var trail_acc := 0.0
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(arrow):
			return
		var p := start.lerp(target, t)
		p.y += sin(t * PI) * 0.05
		var nxt := start.lerp(target, minf(t + 0.03, 1.0))
		nxt.y += sin(minf(t + 0.03, 1.0) * PI) * 0.05
		var d := nxt - p
		if d.length() < 0.0001:
			d = target - start
		var dn := d.normalized()
		arrow.transform = Transform3D(_fx_dir_basis(dn), p)
		trail_acc += 1.0 / 0.26 * 0.018
		if trail_acc >= 0.12:
			trail_acc = 0.0
			var tmat := _fx_mat(Color(0.45, 1.0, 0.35, 0.35))
			var dot := _fx_sphere(p, 0.003, tmat, 8)
			var ttw := create_tween()
			ttw.set_parallel(true)
			ttw.tween_property(dot, "scale", Vector3(0.2, 0.2, 0.2), 0.22)
			ttw.tween_property(tmat, "albedo_color:a", 0.0, 0.22)
			ttw.set_parallel(false)
			ttw.tween_callback(dot.queue_free)
	, 0.0, 1.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(arrow):
			arrow.queue_free()
		_fx_poison_burst(sq)
	)


func _fx_poison_burst(sq: Vector2i) -> void:
	var p := _sq_fx_pos(sq, PIECE_Y + 0.034)
	var flash_mat := _fx_mat(Color(0.55, 1.0, 0.4, 0.55))
	var flash := _fx_sphere(p, 0.009, flash_mat, 12)
	_fx_fade_scale(flash, flash_mat, Vector3(2.0, 2.0, 2.0), 0.26)
	var ring_mat := _fx_mat(Color(0.45, 1.0, 0.4, 0.6))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.006), 0.014, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(2.8, 1.0, 2.8), 0.42)
	for i in 7:
		var ang := _rng.randf_range(0.0, TAU)
		var smat := _fx_mat(Color(0.35, 0.9, 0.3, 0.38))
		var off := Vector3(cos(ang) * _rng.randf_range(0.014, 0.04), _rng.randf_range(0.006, 0.032), sin(ang) * _rng.randf_range(0.014, 0.04))
		var puff := _fx_sphere(p, _rng.randf_range(0.005, 0.009), smat, 8)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "position", p + off + Vector3(0, 0.018, 0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(1.6, 1.6, 1.6), 0.55)
		tw.tween_property(smat, "albedo_color:a", 0.0, 0.5).set_delay(0.2)
		tw.set_parallel(false)
		tw.tween_callback(puff.queue_free)
	_fx_sparks(p, 6, Color(0.6, 1.0, 0.45, 0.9), 0.07, 0.32, 0.2, 0.010)
	_fx_light(p + Vector3(0, 0.05, 0), Color(0.45, 1.0, 0.4), 0.45, 0.1, 0.4)


## Катапульта: камень летит по дуге со стороны игрока и разбивается о центр 3×3.
func _fx_catapult(sq: Vector2i) -> void:
	var target := _sq_fx_pos(sq, PIECE_Y + 0.02)
	var side := 1.0 if _player_color == Logic.WHITE else -1.0
	var start := Vector3(target.x, PIECE_Y + 0.1, target.z + side * 0.34)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.35, 0.33, 0.32)
	rock_mat.roughness = 0.95
	var rock := _fx_sphere(start, 0.011, rock_mat, 7)
	rock.scale = Vector3(1.0, 0.85, 1.1)
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(rock):
			var p := start.lerp(target, t)
			p.y += sin(t * PI) * 0.19
			rock.position = p
			rock.rotation += Vector3(0.3, 0.22, 0.0)
	, 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(rock):
			rock.queue_free()
		_fx_catapult_impact(sq)
	)


func _fx_catapult_impact(sq: Vector2i) -> void:
	var center := _sq_fx_pos(sq, PIECE_Y + 0.008)
	var flash_mat := _fx_mat(Color(1.0, 0.72, 0.35, 0.9))
	var flash := _fx_sphere(center + Vector3(0, 0.015, 0), 0.014, flash_mat, 12)
	_fx_fade_scale(flash, flash_mat, Vector3(2.8, 2.8, 2.8), 0.3)
	var ring_mat := _fx_mat(Color(1.0, 0.65, 0.28, 0.85))
	var ring := _fx_ring(center, 0.018, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(3.6, 1.0, 3.6), 0.38)
	var ring2_mat := _fx_mat(Color(1.0, 0.85, 0.55, 0.6))
	var ring2 := _fx_ring(center, 0.01, ring2_mat)
	_fx_fade_scale(ring2, ring2_mat, Vector3(2.2, 1.0, 2.2), 0.24)
	for i in 9:
		var ang := _rng.randf_range(0.0, TAU)
		var dist := _rng.randf_range(0.022, 0.06)
		var off := Vector3(cos(ang) * dist, _rng.randf_range(0.012, 0.04), sin(ang) * dist)
		var dmat := _fx_mat(Color(0.72, 0.64, 0.52, 0.6), false)
		var puff := _fx_sphere(center + Vector3(0, 0.006, 0), _rng.randf_range(0.007, 0.011), dmat, 8)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "position", center + off, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(2.3, 1.9, 2.3), 0.45)
		tw.tween_property(dmat, "albedo_color:a", 0.0, 0.42).set_delay(0.12)
		tw.set_parallel(false)
		tw.tween_callback(puff.queue_free)
	for i in 7:
		var ang := _rng.randf_range(0.0, TAU)
		var dmat2 := _fx_mat(Color(0.55, 0.48, 0.4, 0.95), false)
		var deb := _fx_box(center + Vector3(0, 0.01, 0), Vector3(0.005, 0.004, 0.006), dmat2)
		var dir := Vector3(cos(ang), _rng.randf_range(0.5, 1.1), sin(ang)) * _rng.randf_range(0.05, 0.095)
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(deb, "position", center + dir, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_property(deb, "rotation", Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6), _rng.randf_range(-6, 6)), 0.42)
		tw2.tween_property(dmat2, "albedo_color:a", 0.0, 0.35).set_delay(0.1)
		tw2.set_parallel(false)
		tw2.tween_callback(deb.queue_free)
	_fx_light(center + Vector3(0, 0.07, 0), Color(1.0, 0.62, 0.3), 0.55, 0.12, 0.35)


## Самоподрыв: яркая вспышка на своей фигуре, кольца, дым и обломки.
func _fx_self_destruct(sq: Vector2i) -> void:
	var center := _sq_fx_pos(sq, PIECE_Y + 0.032)
	var outer_mat := _fx_mat(Color(1.0, 0.45, 0.1, 0.85))
	var outer := _fx_sphere(center, 0.022, outer_mat, 14)
	_fx_fade_scale(outer, outer_mat, Vector3(2.6, 2.6, 2.6), 0.42)
	var flash_mat := _fx_mat(Color(1.0, 0.9, 0.55, 0.85))
	var flash := _fx_sphere(center, 0.01, flash_mat, 12)
	_fx_fade_scale(flash, flash_mat, Vector3(2.2, 2.2, 2.2), 0.24)
	var core_mat := _fx_mat(Color(1.0, 1.0, 0.95, 0.95))
	var core := _fx_sphere(center, 0.006, core_mat, 10)
	_fx_fade_scale(core, core_mat, Vector3(1.8, 1.8, 1.8), 0.16)
	var ring_mat := _fx_mat(Color(1.0, 0.68, 0.28, 0.85))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.006), 0.018, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(3.8, 1.0, 3.8), 0.36)
	var ring2_mat := _fx_mat(Color(1.0, 0.9, 0.6, 0.6))
	var ring2 := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.007), 0.01, ring2_mat)
	_fx_fade_scale(ring2, ring2_mat, Vector3(2.4, 1.0, 2.4), 0.22)
	for i in 5:
		var smat := _fx_mat(Color(0.52, 0.49, 0.47, 0.3), false)
		var sp := center + Vector3(_rng.randf_range(-0.02, 0.02), _rng.randf_range(0.0, 0.02), _rng.randf_range(-0.02, 0.02))
		var puff := _fx_sphere(sp, _rng.randf_range(0.006, 0.009), smat, 8)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "position", sp + Vector3(_rng.randf_range(-0.035, 0.035), _rng.randf_range(0.05, 0.1), _rng.randf_range(-0.035, 0.035)), 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(1.5, 1.5, 1.5), 0.65)
		tw.tween_property(smat, "albedo_color:a", 0.0, 0.5).set_delay(0.2)
		tw.set_parallel(false)
		tw.tween_callback(puff.queue_free)
	for i in 8:
		var ang := _rng.randf_range(0.0, TAU)
		var deb_mat := _fx_mat(Color(0.9, 0.5, 0.18, 0.95), false)
		var deb := _fx_box(center, Vector3(_rng.randf_range(0.004, 0.007), _rng.randf_range(0.003, 0.005), _rng.randf_range(0.004, 0.007)), deb_mat)
		var dir := Vector3(cos(ang), _rng.randf_range(0.5, 1.2), sin(ang)) * _rng.randf_range(0.05, 0.1)
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(deb, "position", center + dir, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_property(deb, "rotation", Vector3(_rng.randf_range(-7, 7), _rng.randf_range(-7, 7), _rng.randf_range(-7, 7)), 0.44)
		tw2.tween_property(deb_mat, "albedo_color:a", 0.0, 0.36).set_delay(0.1)
		tw2.set_parallel(false)
		tw2.tween_callback(deb.queue_free)
	_fx_light(center + Vector3(0, 0.05, 0), Color(1.0, 0.6, 0.25), 0.75, 0.13, 0.4)


## Щит: голубой пузырь вокруг фигуры, кольцо и поднимающиеся искры.
func _fx_shield_bubble(sq: Vector2i) -> void:
	var center := _sq_fx_pos(sq, PIECE_Y + 0.028)
	var bubble_mat := _fx_mat(Color(0.45, 0.75, 1.0, 0.28), false)
	var bubble := _fx_sphere(center, 0.03, bubble_mat, 18)
	bubble.scale = Vector3(0.35, 0.35, 0.35)
	var ring_mat := _fx_mat(Color(0.45, 0.8, 1.0, 0.85))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.005), 0.016, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(2.8, 1.0, 2.8), 0.45)
	var halo_mat := _fx_mat(Color(0.5, 0.85, 1.0, 0.5))
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.026
	tm.outer_radius = 0.0285
	tm.rings = 24
	tm.ring_segments = 6
	halo.mesh = tm
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = center + Vector3(0, 0.01, 0)
	_fx_root.add_child(halo)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(bubble, "scale", Vector3(1.05, 1.05, 1.05), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(halo, "position", center + Vector3(0, 0.06, 0), 0.6).set_delay(0.1)
	tw.tween_property(halo, "scale", Vector3(1.25, 1.25, 1.25), 0.6).set_delay(0.1)
	tw.tween_property(halo_mat, "albedo_color:a", 0.0, 0.5).set_delay(0.2)
	tw.tween_property(bubble_mat, "albedo_color:a", 0.0, 0.4).set_delay(0.35)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		bubble.queue_free()
		halo.queue_free()
	)
	for i in 5:
		var smat := _fx_mat(Color(0.65, 0.9, 1.0, 0.9))
		var sp := _fx_sphere(_sq_fx_pos(sq, PIECE_Y + 0.012) + Vector3(_rng.randf_range(-0.022, 0.022), 0, _rng.randf_range(-0.022, 0.022)), 0.0035, smat, 6)
		var stw := create_tween()
		stw.set_parallel(true)
		stw.tween_property(sp, "position", sp.position + Vector3(0, _rng.randf_range(0.05, 0.085), 0), 0.6).set_delay(_rng.randf_range(0.0, 0.15)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.5).set_delay(0.15)
		stw.set_parallel(false)
		stw.tween_callback(sp.queue_free)
	_fx_light(center + Vector3(0, 0.06, 0), Color(0.45, 0.78, 1.0), 0.4, 0.09, 0.45)


## Экстренная рокировка: столбы света, луч с бегущим импульсом и щиты.
func _fx_castling(sq: Vector2i, sq2: Vector2i, events: Array) -> void:
	var a: Vector2i = sq
	var b: Vector2i = sq2
	for ev in events:
		if str(ev.get("type", "")) == "swap":
			a = ev["a"]
			b = ev["b"]
			break
	var pa := _sq_fx_pos(a, PIECE_Y + 0.034)
	var pb := _sq_fx_pos(b, PIECE_Y + 0.034)
	var beam_glow_mat := _fx_mat(Color(0.35, 0.7, 1.0, 0.4))
	var beam_core_mat := _fx_mat(Color(0.85, 0.95, 1.0, 0.9))
	var beam_glow := _fx_segment(pa, pb, 0.004, beam_glow_mat)
	var beam_core := _fx_segment(pa, pb, 0.0016, beam_core_mat)
	var pulse_mat := _fx_mat(Color(0.9, 0.98, 1.0, 1.0))
	var pulse := _fx_sphere(pa, 0.009, pulse_mat, 10)
	var ptw := create_tween()
	ptw.tween_method(func(t: float) -> void:
		if is_instance_valid(pulse):
			pulse.position = pa.lerp(pb, t)
	, 0.0, 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	ptw.tween_callback(func() -> void:
		if is_instance_valid(pulse):
			var ftw := create_tween()
			ftw.set_parallel(true)
			ftw.tween_property(pulse, "scale", Vector3(0.1, 0.1, 0.1), 0.2)
			ftw.tween_property(pulse_mat, "albedo_color:a", 0.0, 0.2)
			ftw.set_parallel(false)
			ftw.tween_callback(pulse.queue_free)
	)
	var btw := create_tween()
	btw.set_parallel(true)
	btw.tween_property(beam_glow_mat, "albedo_color:a", 0.0, 0.32).set_delay(0.26)
	btw.tween_property(beam_core_mat, "albedo_color:a", 0.0, 0.32).set_delay(0.26)
	btw.set_parallel(false)
	btw.tween_callback(func() -> void:
		beam_glow.queue_free()
		beam_core.queue_free()
	)
	for cell in [a, b]:
		if not _logic.in_bounds(cell):
			continue
		var cmat := _fx_mat(Color(0.45, 0.8, 1.0, 0.24), false)
		var bubble := _fx_sphere(_sq_fx_pos(cell, PIECE_Y + 0.028), 0.03, cmat, 16)
		bubble.scale = Vector3(0.3, 0.3, 0.3)
		_fx_fade_scale(bubble, cmat, Vector3(1.1, 1.1, 1.1), 0.5)
		var rmat := _fx_mat(Color(0.45, 0.85, 1.0, 0.85))
		var ring := _fx_ring(_sq_fx_pos(cell, PIECE_Y + 0.005), 0.016, rmat)
		_fx_fade_scale(ring, rmat, Vector3(2.6, 1.0, 2.6), 0.42)
		var col_mat := _fx_mat(Color(0.55, 0.85, 1.0, 0.22))
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.01
		cm.bottom_radius = 0.016
		cm.height = 0.1
		cm.radial_segments = 12
		col.mesh = cm
		col.material_override = col_mat
		col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col.position = _sq_fx_pos(cell, PIECE_Y + 0.052)
		col.scale = Vector3(1.0, 0.05, 1.0)
		_fx_root.add_child(col)
		var ctw := create_tween()
		ctw.set_parallel(true)
		ctw.tween_property(col, "scale", Vector3(1.0, 1.0, 1.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ctw.tween_property(col_mat, "albedo_color:a", 0.0, 0.4).set_delay(0.12)
		ctw.set_parallel(false)
		ctw.tween_callback(col.queue_free)
		_fx_sparks(_sq_fx_pos(cell, PIECE_Y + 0.03), 5, Color(0.65, 0.9, 1.0, 0.9), 0.07, 0.34, 0.4, 0.010)
	_fx_light(pa.lerp(pb, 0.5) + Vector3(0, 0.05, 0), Color(0.45, 0.85, 1.0), 0.5, 0.11, 0.45)


## Шипы: венец шипов вырастает вокруг фигуры, зелёно-красное свечение.
func _fx_thorns(sq: Vector2i) -> void:
	var root := Node3D.new()
	root.position = _sq_fx_pos(sq, PIECE_Y + 0.004)
	_fx_root.add_child(root)
	var mat := _fx_mat(Color(0.45, 0.95, 0.35, 0.95), false)
	var tip_mat := _fx_mat(Color(0.95, 0.3, 0.22, 0.95), false)
	for i in 12:
		var ang := float(i) / 12.0 * TAU
		var spike := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.0048
		cm.height = 0.044
		cm.radial_segments = 6
		spike.mesh = cm
		spike.material_override = mat if i % 2 == 0 else tip_mat
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spike.position = Vector3(cos(ang) * 0.022, 0.014, sin(ang) * 0.022)
		spike.rotation = Vector3(sin(ang) * 0.55, 0.0, -cos(ang) * 0.55)
		spike.scale = Vector3(0.1, 0.1, 0.1)
		root.add_child(spike)
		var stw := create_tween()
		stw.tween_property(spike, "scale", Vector3(1.0, 1.0, 1.0), 0.24).set_delay(float(i) * 0.015).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var rmat := _fx_mat(Color(0.45, 1.0, 0.4, 0.5))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.005), 0.02, rmat)
	_fx_fade_scale(ring, rmat, Vector3(2.2, 1.0, 2.2), 0.42)
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.parallel().tween_property(tip_mat, "albedo_color:a", 0.0, 0.4)
	tw.tween_callback(root.queue_free)
	_fx_light(root.position + Vector3(0, 0.05, 0), Color(0.4, 1.0, 0.4), 0.3, 0.08, 0.4)


## Толчок: поток воздуха от толчка к цели и пыль в месте остановки.
func _fx_push(sq: Vector2i, events: Array) -> void:
	var to := sq
	for ev in events:
		if str(ev.get("type", "")) == "knock":
			to = ev["to"]
			break
	var from := _sq_fx_pos(sq, PIECE_Y + 0.03)
	var dest := _sq_fx_pos(to, PIECE_Y + 0.03)
	var dir := dest - from
	if dir.length() < 0.0001:
		dir = Vector3(0, 0, 0.05)
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	for i in 5:
		var lat := side * _rng.randf_range(-0.018, 0.018) + Vector3(0, _rng.randf_range(-0.008, 0.02), 0)
		var start := from - dir * 0.03 + lat
		var end := dest + dir * _rng.randf_range(0.015, 0.035) + lat
		var wmat := _fx_mat(Color(0.8, 0.92, 1.0, 0.4))
		var w := _fx_segment(start, end, 0.0010, wmat)
		var wtw := create_tween()
		wtw.set_parallel(true)
		wtw.tween_property(w, "position", w.position + dir * 0.025, 0.3).set_delay(float(i) * 0.03)
		wtw.tween_property(wmat, "albedo_color:a", 0.0, 0.3).set_delay(0.1 + float(i) * 0.03)
		wtw.set_parallel(false)
		wtw.tween_callback(w.queue_free)
	var rmat := _fx_mat(Color(0.85, 0.95, 1.0, 0.75))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.006), 0.014, rmat)
	_fx_fade_scale(ring, rmat, Vector3(2.0, 1.0, 2.0), 0.3)
	for i in 4:
		var ang := float(i) / 4.0 * TAU + _rng.randf_range(-0.4, 0.4)
		var dmat := _fx_mat(Color(0.82, 0.78, 0.7, 0.28), false)
		var p := _sq_fx_pos(to, PIECE_Y + 0.01) + Vector3(cos(ang) * 0.012, 0.0, sin(ang) * 0.012)
		var puff := _fx_sphere(p, 0.0055, dmat, 8)
		var off := Vector3(cos(ang) * 0.035, _rng.randf_range(0.008, 0.022), sin(ang) * 0.035)
		var ptw := create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(puff, "position", p + off, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ptw.tween_property(puff, "scale", Vector3(1.7, 1.6, 1.7), 0.36)
		ptw.tween_property(dmat, "albedo_color:a", 0.0, 0.34).set_delay(0.12)
		ptw.set_parallel(false)
		ptw.tween_callback(puff.queue_free)
	_fx_light(from + Vector3(0, 0.03, 0), Color(0.8, 0.92, 1.0), 0.25, 0.08, 0.28)


## Дымовая бомба: клубы серого дыма расходятся по области 4×4.
func _fx_smoke_burst(sq: Vector2i) -> void:
	var center := Vector3((float(sq.x) + 1.5 - 3.5) * CELL, PIECE_Y + 0.02, (float(sq.y) + 1.5 - 3.5) * CELL)
	var ring_mat := _fx_mat(Color(0.5, 0.52, 0.56, 0.5), false)
	var ring := _fx_ring(Vector3(center.x, PIECE_Y + 0.004, center.z), 0.05, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(1.6, 1.0, 1.6), 0.5)
	for i in 16:
		var ang := _rng.randf_range(0.0, TAU)
		var dist := _rng.randf_range(0.02, 0.15)
		var off := Vector3(cos(ang) * dist, _rng.randf_range(0.0, 0.05), sin(ang) * dist)
		var mat := _fx_mat(Color(0.38, 0.4, 0.44, _rng.randf_range(0.6, 0.85)), false)
		var cloud := _fx_sphere(center + off * 0.15, _rng.randf_range(0.014, 0.026), mat, 10)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(cloud, "position", center + off, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(cloud, "scale", Vector3(2.0, 1.6, 2.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.45).set_delay(0.25)
		tw.set_parallel(false)
		tw.tween_callback(cloud.queue_free)


## ---------------------------------------------------------------- результат

func _winner_color() -> int:
	var wk: bool = _cards.king_alive(Logic.WHITE)
	var bk: bool = _cards.king_alive(Logic.BLACK)
	if wk and not bk:
		return Logic.WHITE
	if bk and not wk:
		return Logic.BLACK
	return -1


func _build_cards_result() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_result_layer = layer
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "Король пал!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)
	var sub := Label.new()
	var winner := _winner_color()
	if winner == _player_color:
		sub.text = "Вы победили!"
	elif winner >= 0:
		sub.text = "Победил бот"
	else:
		sub.text = "Ничья"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	vbox.add_child(sub)
	vbox.add_child(_pause_button("Начать заново", _restart))
	vbox.add_child(_pause_button("В лобби", _to_menu))
