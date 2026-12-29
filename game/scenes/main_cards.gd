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

var _card_layer: CanvasLayer
var _hand_box: HBoxContainer
var _energy_label: Label
var _card_hint: Label
var _end_turn_btn: Button
var _card_title: Label
var _fx_root: Node3D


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
	_build_card_ui()
	_refresh_hp_widgets()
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
	_piece_moved = false
	_clear_children(_markers)
	var events: Array = _cards.apply_turn_start(side)
	_apply_turn_events(events)
	_refresh_hp_widgets()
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
		var res: Dictionary = CardLib.play(_logic, _bot_color, id, sq)
		if not bool(res["ok"]):
			break
		_bot_energy -= CardLib.cost(id)
		_bot_hand.erase(id)
		_play_card_fx(id, sq, res["events"])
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
			var score := 100.0 - float(p.get("hp", 100.0)) * 0.1
			if p["type"] == "king":
				score += 1000.0
			if score > best_score:
				best_score = score
				best = {"sq": sq, "score": score}
		return best
	if kind == "own_piece":
		for entry in _logic.get_all_pieces():
			var p: Dictionary = entry["piece"]
			if p["color"] != _bot_color or p["type"] == "king":
				continue
			var sq: Vector2i = entry["sq"]
			if not CardLib.valid_target(_logic, _bot_color, id, sq):
				continue
			# Самоподрыв полезен рядом с врагами.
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
				var p = _logic.get_piece_at(sq + Vector2i(dx, dy))
				if p == null or p["color"] == _bot_color:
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
				var p = _logic.get_piece_at(sq + Vector2i(dx, dy))
				if p == null or p["color"] == _bot_color:
					continue
				score += CardLib.LIGHTNING_DMG
				if float(p.get("hp", 100.0)) <= CardLib.LIGHTNING_DMG:
					score += 30.0
				if p["type"] == "king":
					score += 500.0
		return score
	# fire_pillar: цель — первая вражеская фигура по линии/клетка с врагом.
	var p = _logic.get_piece_at(sq)
	if p != null and p["color"] != _bot_color:
		score += CardLib.FIRE_PILLAR_DMG
		if p["type"] == "king":
			score += 500.0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cur: Vector2i = sq + d
		var steps := 1
		while _logic.in_bounds(cur) and steps <= CardLib.FIRE_PILLAR_RANGE:
			var q = _logic.get_piece_at(cur)
			if q != null:
				if q["color"] != _bot_color:
					score += CardLib.FIRE_PILLAR_DMG
					if q["type"] == "king":
						score += 500.0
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
	_clear_children(_markers)
	_deselect()
	_show_target_markers(id)
	var info: Dictionary = CardLib.card(id)
	_set_hint("«%s»: %s" % [str(info["name"]), TARGET_HINTS.get(info["target"], "Выберите цель")])
	_update_card_ui()


func _cancel_targeting() -> void:
	_targeting_idx = -1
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
		if not CardLib.valid_target(_logic, _player_color, id, sq):
			continue
		if kind == "own_piece":
			_add_square_marker(_markers, sq, _mat_selected, 0.036)
		else:
			_add_square_marker(_markers, sq, _mat_capture, 0.036)


func _try_target_card(sq: Vector2i) -> void:
	var idx := _targeting_idx
	var id: String = _hand[idx]
	if not CardLib.valid_target(_logic, _player_color, id, sq):
		_set_hint("Сюда нельзя применить «%s»" % str(CardLib.card(id)["name"]))
		return
	if CardLib.cost(id) > _energy:
		_set_hint("Не хватает энергии")
		_cancel_targeting()
		return
	var res: Dictionary = CardLib.play(_logic, _player_color, id, sq)
	if not bool(res["ok"]):
		_set_hint("Не удалось применить карту")
		return
	_energy -= CardLib.cost(id)
	_hand.remove_at(idx)
	_targeting_idx = -1
	_clear_children(_markers)
	_play_card_fx(id, sq, res["events"])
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


func _apply_turn_events(events: Array) -> void:
	for ev in events:
		if bool(ev.get("killed", false)):
			_remove_piece_node(ev["sq"])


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
		var effects: Dictionary = p.get("effects", {})
		bar.visible = true
		var lbl0 = bar.get_node_or_null("HPLabel") as Label3D
		if lbl0 != null:
			lbl0.visible = hp < 99.99 or not effects.is_empty()
		var frac: float = clampf(hp / float(LogicCards.MAX_HP), 0.02, 1.0)
		var fill = bar.get_node_or_null("Fill") as MeshInstance3D
		if fill != null:
			fill.scale = Vector3(frac, 1.0, 1.0)
			fill.visible = frac > 0.0
			var fm = fill.material_override as StandardMaterial3D
			if fm != null:
				if frac > 0.5:
					fm.albedo_color = Color(0.35, 0.9, 0.45)
				elif frac > 0.25:
					fm.albedo_color = Color(1.0, 0.8, 0.25)
				else:
					fm.albedo_color = Color(0.95, 0.3, 0.25)
		var lbl = bar.get_node_or_null("HPLabel") as Label3D
		if lbl != null:
			var text := str(int(ceil(hp)))
			var parts: Array = []
			if effects.has("burn"):
				parts.append("гор%d" % int(effects["burn"]["turns"]))
			if effects.has("poison"):
				parts.append("яд%d" % int(effects["poison"]["turns"]))
			if effects.has("shock"):
				parts.append("шок")
			if not parts.is_empty():
				text += " " + " ".join(parts)
			lbl.text = text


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
	mi.scale = Vector3(1.0, length, 1.0)
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())).scaled(Vector3(1.0, length, 1.0)), (a + b) * 0.5)
	_fx_root.add_child(mi)
	return mi


func _fx_fade_scale(node: Node3D, mat: StandardMaterial3D, to_scale: Vector3, dur: float, delay: float = 0.0) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_property(node, "scale", to_scale, dur).set_delay(delay)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_delay(delay)
	else:
		tw.tween_property(node, "scale", to_scale, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	tw.tween_callback(node.queue_free)


func _play_card_fx(id: String, sq: Vector2i, events: Array) -> void:
	if _fx_root == null:
		return
	match id:
		"lightning":
			_fx_lightning(sq)
		"fire_pillar":
			_fx_fire_pillar(sq, events)
		"poison_arrow":
			_fx_poison_arrow(sq)
		"catapult":
			_fx_catapult(sq)
		"self_destruct":
			_fx_self_destruct(sq)


## Молния: ломаные разряды с неба по области 2×2, вспышка и синий свет.
func _fx_lightning(target: Vector2i) -> void:
	var bolt_mat := _fx_mat(Color(0.75, 0.92, 1.0, 1.0))
	var glow_mat := _fx_mat(Color(0.35, 0.65, 1.0, 0.75))
	for dy in [0, 1]:
		for dx in [0, 1]:
			var c: Vector2i = target + Vector2i(dx, dy)
			if not _logic.in_bounds(c):
				continue
			var ground := _sq_fx_pos(c, PIECE_Y + 0.004)
			var top := ground + Vector3(_rng.randf_range(-0.025, 0.025), 0.28, _rng.randf_range(-0.04, 0.03))
			var prev := top
			var segs := 6
			var mat := bolt_mat.duplicate() as StandardMaterial3D
			for i in segs:
				var t := float(i + 1) / float(segs)
				var p := top.lerp(ground, t)
				if i < segs - 1:
					p += Vector3(_rng.randf_range(-0.014, 0.014), 0.0, _rng.randf_range(-0.014, 0.014))
				var seg := _fx_segment(prev, p, 0.0018 if i == segs - 1 else 0.0012, mat)
				seg.scale.x = 1.0
				seg.scale.z = 1.0
				prev = p
			var tw := create_tween()
			tw.tween_interval(0.16)
			tw.tween_property(mat, "albedo_color:a", 0.0, 0.16)
			# Пятно света на клетке.
			var flash := _fx_flat_quad(_sq_fx_pos(c, PIECE_Y + 0.002), Vector2(0.046, 0.046), glow_mat.duplicate())
			_fx_fade_scale(flash, flash.material_override, Vector3(1.3, 1.3, 1.3), 0.28)
	var center := _sq_fx_pos(target, PIECE_Y + 0.02) + Vector3(0.02, 0.0, 0.02)
	_fx_light(center + Vector3(0, 0.08, 0), Color(0.55, 0.8, 1.0), 5.0, 0.45, 0.32)
	var center_quad := _fx_flat_quad(_sq_fx_pos(target, PIECE_Y + 0.0015) + Vector3(0.02, 0, 0.02), Vector2(0.082, 0.082), _fx_mat(Color(0.4, 0.7, 1.0, 0.55)))
	_fx_fade_scale(center_quad, center_quad.material_override, Vector3(1.15, 1.15, 1.15), 0.3)


## Столб огня: огненные столбы на задетых клетках, искры и тёплый свет.
func _fx_fire_pillar(target: Vector2i, events: Array) -> void:
	var cells: Array = []
	var seen := {}
	for ev in events:
		if ev.has("sq"):
			var esq: Vector2i = ev["sq"]
			if not seen.has(esq):
				seen[esq] = true
				cells.append(esq)
	if cells.is_empty():
		cells.append(target)
	for c in cells:
		_fx_fire_column(c)
	_fx_light(_sq_fx_pos(target, PIECE_Y + 0.05), Color(1.0, 0.55, 0.2), 3.5, 0.35, 0.6)


func _fx_fire_column(sq: Vector2i) -> void:
	var base := _sq_fx_pos(sq, PIECE_Y + 0.008)
	var outer_mat := _fx_mat(Color(1.0, 0.42, 0.08, 0.9))
	var core_mat := _fx_mat(Color(1.0, 0.9, 0.35, 0.95))
	var column := Node3D.new()
	column.position = base
	_fx_root.add_child(column)
	var outer := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.004
	cm.bottom_radius = 0.018
	cm.height = 0.11
	cm.radial_segments = 10
	outer.mesh = cm
	outer.material_override = outer_mat
	outer.position = Vector3(0, 0.055, 0)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	column.add_child(outer)
	var core := MeshInstance3D.new()
	var cm2 := CylinderMesh.new()
	cm2.top_radius = 0.002
	cm2.bottom_radius = 0.009
	cm2.height = 0.08
	cm2.radial_segments = 8
	core.mesh = cm2
	core.material_override = core_mat
	core.position = Vector3(0, 0.04, 0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	column.add_child(core)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(column, "scale", Vector3(1.35, 1.55, 1.35), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(outer_mat, "albedo_color:a", 0.0, 0.55).set_delay(0.08)
	tw.tween_property(core_mat, "albedo_color:a", 0.0, 0.55).set_delay(0.08)
	tw.set_parallel(false)
	tw.tween_callback(column.queue_free)
	# Искры, взлетающие вверх.
	for i in 5:
		var ember_mat := _fx_mat(Color(1.0, 0.65, 0.2, 0.95))
		var e := _fx_sphere(base + Vector3(_rng.randf_range(-0.012, 0.012), 0.02, _rng.randf_range(-0.012, 0.012)), 0.0035, ember_mat, 6)
		var etw := create_tween()
		etw.set_parallel(true)
		var up := Vector3(_rng.randf_range(-0.03, 0.03), _rng.randf_range(0.09, 0.16), _rng.randf_range(-0.03, 0.03))
		etw.tween_property(e, "position", e.position + up, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		etw.tween_property(ember_mat, "albedo_color:a", 0.0, 0.5).set_delay(0.1)
		etw.set_parallel(false)
		etw.tween_callback(e.queue_free)


## Ядовитая стрела: зелёный снаряд летит от игрока к цели и рассыпается облаком.
func _fx_poison_arrow(sq: Vector2i) -> void:
	var target := _sq_fx_pos(sq, PIECE_Y + 0.02)
	var side := 1.0 if _player_color == Logic.WHITE else -1.0
	var start := Vector3(target.x, PIECE_Y + 0.075, target.z + side * 0.28)
	var mat := _fx_mat(Color(0.45, 1.0, 0.35, 1.0))
	var bolt := _fx_segment(start, target, 0.0028, mat)
	bolt.scale = Vector3(1.0, 0.07, 1.0)
	var dir := target - start
	bolt.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())).scaled(Vector3(1.0, 1.0, 1.0)), start)
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(bolt):
			bolt.position = start.lerp(target, t)
	, 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(bolt):
			bolt.queue_free()
		_fx_poison_burst(sq)
	)


func _fx_poison_burst(sq: Vector2i) -> void:
	var p := _sq_fx_pos(sq, PIECE_Y + 0.022)
	var cloud := _fx_sphere(p, 0.014, _fx_mat(Color(0.35, 0.95, 0.35, 0.75)), 10)
	_fx_fade_scale(cloud, cloud.material_override, Vector3(3.2, 2.2, 3.2), 0.5)
	for i in 4:
		var off := Vector3(_rng.randf_range(-0.016, 0.016), _rng.randf_range(0.0, 0.02), _rng.randf_range(-0.016, 0.016))
		var puff := _fx_sphere(p + off, 0.007, _fx_mat(Color(0.3, 0.8, 0.25, 0.6)), 8)
		_fx_fade_scale(puff, puff.material_override, Vector3(2.2, 2.2, 2.2), 0.45, 0.05)
	_fx_light(p + Vector3(0, 0.04, 0), Color(0.4, 1.0, 0.4), 1.8, 0.22, 0.4)


## Катапульта: камень летит по дуге со стороны игрока и разбивается о центр 3×3.
func _fx_catapult(sq: Vector2i) -> void:
	var target := _sq_fx_pos(sq, PIECE_Y + 0.015)
	var side := 1.0 if _player_color == Logic.WHITE else -1.0
	var start := Vector3(target.x, PIECE_Y + 0.09, target.z + side * 0.32)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.35, 0.33, 0.32)
	rock_mat.roughness = 0.95
	var rock := _fx_sphere(start, 0.012, rock_mat, 10)
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(rock):
			var p := start.lerp(target, t)
			p.y += sin(t * PI) * 0.17
			rock.position = p
			rock.rotation += Vector3(0.25, 0.18, 0.0)
	, 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(rock):
			rock.queue_free()
		_fx_catapult_impact(sq)
	)


func _fx_catapult_impact(sq: Vector2i) -> void:
	var center := _sq_fx_pos(sq, PIECE_Y + 0.006)
	var ring_mat := _fx_mat(Color(1.0, 0.65, 0.28, 0.8))
	var ring := _fx_ring(center + Vector3(0, 0.002, 0), 0.02, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(3.4, 1.0, 3.4), 0.35)
	var dust_mat := _fx_mat(Color(0.7, 0.62, 0.5, 0.55), false)
	for i in 6:
		var ang := float(i) / 6.0 * TAU + _rng.randf_range(-0.3, 0.3)
		var dist := _rng.randf_range(0.02, 0.05)
		var off := Vector3(cos(ang) * dist, _rng.randf_range(0.015, 0.035), sin(ang) * dist)
		var puff := _fx_sphere(center + Vector3(0, 0.008, 0), 0.008, dust_mat.duplicate(), 8)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "position", center + off, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(2.4, 2.0, 2.4), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.1)
		tw.set_parallel(false)
		tw.tween_callback(puff.queue_free)
	_fx_light(center + Vector3(0, 0.06, 0), Color(1.0, 0.6, 0.3), 2.6, 0.35, 0.35)


## Самоподрыв: яркая вспышка на своей фигуре, расширяющееся кольцо и обломки.
func _fx_self_destruct(sq: Vector2i) -> void:
	var center := _sq_fx_pos(sq, PIECE_Y + 0.028)
	var flash_mat := _fx_mat(Color(1.0, 0.55, 0.12, 0.95))
	var flash := _fx_sphere(center, 0.018, flash_mat, 12)
	_fx_fade_scale(flash, flash_mat, Vector3(3.2, 3.2, 3.2), 0.38)
	var core_mat := _fx_mat(Color(1.0, 0.95, 0.65, 1.0))
	var core := _fx_sphere(center, 0.010, core_mat, 10)
	_fx_fade_scale(core, core_mat, Vector3(2.4, 2.4, 2.4), 0.26)
	var ring_mat := _fx_mat(Color(1.0, 0.7, 0.3, 0.85))
	var ring := _fx_ring(_sq_fx_pos(sq, PIECE_Y + 0.007), 0.018, ring_mat)
	_fx_fade_scale(ring, ring_mat, Vector3(3.6, 1.0, 3.6), 0.36)
	for i in 6:
		var ang := float(i) / 6.0 * TAU + _rng.randf_range(-0.4, 0.4)
		var deb_mat := _fx_mat(Color(0.95, 0.55, 0.2, 0.95))
		var deb := _fx_sphere(center, 0.004, deb_mat, 6)
		var dir := Vector3(cos(ang), _rng.randf_range(0.4, 1.1), sin(ang)) * _rng.randf_range(0.045, 0.085)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(deb, "position", center + dir, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(deb_mat, "albedo_color:a", 0.0, 0.4).set_delay(0.12)
		tw.set_parallel(false)
		tw.tween_callback(deb.queue_free)
	_fx_light(center + Vector3(0, 0.03, 0), Color(1.0, 0.6, 0.25), 4.0, 0.4, 0.42)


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
