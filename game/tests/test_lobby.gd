extends SceneTree
## Быстрая проверка: лобби загружается, пешка и камера на месте, доска 48×48, нет ошибок.

var _fail := 0


func _init() -> void:
	await process_frame
	var lobby: Node = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	await process_frame
	await process_frame
	_check(lobby.get_node_or_null("Player") != null, "узел Player существует")
	_check(lobby.get_node_or_null("Camera3D") != null, "камера существует")
	_check(absf(float(lobby.get("HOP_TIME")) - 0.32) < 0.001,
		"прыжок на клетку вдвое медленнее (0.32 с вместо 0.16)")
	# Пешка игрока в лобби уменьшена вдвое и без обводки.
	var player_pawn: Node3D = lobby.get("_player_pawn")
	_check(player_pawn != null, "пешка игрока в лобби существует")
	if player_pawn != null:
		var pawn_h: float = float(lobby.call("_content_aabb", player_pawn).size.y) * player_pawn.scale.y
		_check(absf(pawn_h - 0.65) < 0.03,
			"пешка в лобби высотой ~0.65, вполовину (%.3f)" % pawn_h)
		_check(not _has_outline_mesh(player_pawn), "у пешки в лобби нет обводки")
	# Камера: скрытый курсор вращает её движением мыши без нажатия кнопок,
	# колесо меняет дистанцию, а WASD остаётся относительно экрана при любом повороте.
	var cam: Camera3D = lobby.get_node_or_null("Camera3D") as Camera3D
	if cam != null:
		_check(lobby.get("_mouse_captured") == true, "в игре курсор захвачен (скрыт)")
		var yaw0: float = lobby.get("_cam_yaw")
		var tilt0: float = lobby.get("_cam_tilt")
		var dist0: float = lobby.get("_cam_dist")
		var move := InputEventMouseMotion.new()
		move.position = Vector2(760, 260)
		move.relative = Vector2(120.0, -40.0)
		lobby.call("_unhandled_input", move)
		var yaw1: float = lobby.get("_cam_yaw")
		var tilt1: float = lobby.get("_cam_tilt")
		_check(absf(yaw1 - yaw0) > 0.5,
			"движение мыши без нажатия кнопок вращает камеру по горизонтали (%.3f → %.3f)" % [yaw0, yaw1])
		_check(tilt1 > tilt0,
			"движение мыши вверх наклоняет камеру к горизонту (%.3f → %.3f)" % [tilt0, tilt1])
		lobby.call("_follow_camera", 10.0)
		var player: Node3D = lobby.get_node("Player")
		var rel := cam.global_position - player.global_position
		var want: Vector3 = lobby.call("_cam_offset")
		_check(rel.distance_to(want) < 0.05,
			"камера встала на орбиту вокруг пешки (rel=%s, ждали %s)" % [str(rel), str(want)])
		var wheel_up := InputEventMouseButton.new()
		wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel_up.pressed = true
		wheel_up.position = Vector2(640, 300)
		lobby.call("_unhandled_input", wheel_up)
		var d_up: float = lobby.get("_cam_dist")
		_check(d_up < dist0, "колесо вверх приближает камеру (%.2f → %.2f)" % [dist0, d_up])
		var wheel_down := InputEventMouseButton.new()
		wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel_down.pressed = true
		wheel_down.position = Vector2(640, 300)
		lobby.call("_unhandled_input", wheel_down)
		var d_down: float = lobby.get("_cam_dist")
		_check(d_down > d_up, "колесо вниз отдаляет камеру (%.2f → %.2f)" % [d_up, d_down])
		lobby.set("_cam_yaw", 0.0)
		var step_w: Vector2i = lobby.call("_screen_dir_to_step", Vector2(0.0, -1.0))
		var step_d: Vector2i = lobby.call("_screen_dir_to_step", Vector2(1.0, 0.0))
		_check(step_w == Vector2i(0, -1), "при исходной камере W ведёт вглубь")
		_check(step_d == Vector2i(1, 0), "при исходной камере D ведёт вправо по доске")
		lobby.set("_cam_yaw", PI / 2.0)
		step_w = lobby.call("_screen_dir_to_step", Vector2(0.0, -1.0))
		step_d = lobby.call("_screen_dir_to_step", Vector2(1.0, 0.0))
		_check(step_w == Vector2i(-1, 0), "после поворота камеры W идёт от камеры")
		_check(step_d == Vector2i(0, -1), "после поворота камеры D идёт вправо по экрану")
		lobby.set("_cam_yaw", yaw0)
		lobby.set("_cam_tilt", tilt0)
		lobby.set("_cam_dist", dist0)
		lobby.call("_follow_camera", 10.0)
		# Вид от третьего лица: камера близко за плечом и смотрит вперёд.
		var tp_off: Vector3 = lobby.call("_cam_offset")
		_check(tp_off.y > 0.6 and tp_off.y < 1.4 and Vector2(tp_off.x, tp_off.z).length() > 2.0,
			"камера за плечом пешки, а не сверху (offset=%s)" % str(tp_off))
		_check(absf(tp_off.x) > 0.25,
			"камера сдвинута вбок к плечу (x=%.2f)" % tp_off.x)
		var tp_look: Vector3 = lobby.call("_cam_look_target")
		_check(tp_look.z < player.global_position.z - 1.0 and tp_look.y > 0.2,
			"камера смотрит вперёд мимо пешки (%s)" % str(tp_look))
		var tp_rel := cam.global_position - player.global_position
		_check(tp_rel.distance_to(tp_off) < 0.05 and tp_rel.length() < 4.5,
			"камера закреплена рядом с пешкой (rel=%s)" % str(tp_rel))
		# Во время прыжка пешки камера не подпрыгивает за ней.
		var hop_saved_cell: Vector2i = lobby.get("_cell")
		var hop_saved_pos: Vector3 = player.global_position
		lobby.set("_teleporting", false)
		lobby.set("_hop_from", lobby.call("_cell_stand_pos", hop_saved_cell))
		lobby.set("_hop_to", lobby.call("_cell_stand_pos", hop_saved_cell + Vector2i(0, 1)))
		lobby.set("_hop_t", 0.0)
		lobby.call("_step_player", float(lobby.get("HOP_TIME")) * 0.5)
		var player_rise: float = player.global_position.y - hop_saved_pos.y
		_check(player_rise > 0.2,
			"в середине прыжка пешка поднята над полом (%.2f)" % player_rise)
		var cam_y_mid: float = cam.global_position.y
		var cam_look_y_mid: float = (lobby.get("_cam_look") as Vector3).y
		var focus_y_mid: float = float((lobby.call("_cam_focus_pos") as Vector3).y)
		lobby.call("_follow_camera", 0.05)
		lobby.call("_follow_camera", 0.05)
		_check(absf(cam.global_position.y - cam_y_mid) < 0.01,
			"камера не подпрыгивает по высоте вместе с пешкой (%.3f → %.3f)"
			% [cam_y_mid, cam.global_position.y])
		_check(absf(float((lobby.get("_cam_look") as Vector3).y) - cam_look_y_mid) < 0.01,
			"точка взгляда камеры не подпрыгивает вместе с пешкой")
		_check(absf(focus_y_mid - hop_saved_pos.y) < 0.01,
			"якорь камеры остаётся на уровне пола (%.3f)" % focus_y_mid)
		lobby.call("_step_player", float(lobby.get("HOP_TIME")) + 0.05)
		lobby.set("_hop_t", 1.0)
		lobby.set("_cell", hop_saved_cell)
		player.global_position = hop_saved_pos
		lobby.call("_follow_camera", 10.0)
	var board: Node = lobby.get_node_or_null("Board")
	_check(board != null, "доска существует")
	if board != null:
		var cells := 0
		for child in board.get_children():
			if child is MultiMeshInstance3D:
				cells += (child.multimesh as MultiMesh).instance_count
		_check(cells == 48 * 48, "на доске 2304 клетки (есть %d)" % cells)
	# Город: NPC ходят по клеткам случайными маршрутами в обход домов.
	var city: Node = lobby.get_node_or_null("City")
	_check(city != null, "город существует")
	if city != null:
		var npcs: Array = lobby.get("_npcs")
		_check(npcs.size() == 6, "в городе 6 NPC-фигур (есть %d)" % npcs.size())
		var bfs: Array = lobby.call("_city_find_path", Vector2i(23, 26), Vector2i(1, 1))
		_check(bfs.size() > 2 and bfs[0] == Vector2i(23, 26)
			and bfs[bfs.size() - 1] == Vector2i(1, 1),
			"BFS находит путь по клеткам через карту")
		var bfs_ok := true
		for c in bfs:
			if not bool(lobby.call("_city_walkable", c)):
				bfs_ok = false
		_check(bfs_ok, "маршрут BFS обходит дома и препятствия")
		# Общий прогон: все NPC идут одновременно; проверяем шаги, смену
		# маршрутов, одинаковое время прыжка, свои паузы и отсутствие проходов
		# сквозь друг друга.
		var steps_ok := true
		var routes_ok := true
		var uniform_hop := true
		var pause_ok := true
		var no_overlap := true
		var jumps_ok := true
		var grounded_ok := true
		var hop_time: float = float(lobby.get("CITY_NPC_HOP_TIME"))
		var route_sets: Array = []
		var pause_ranges := {}
		var jump_peak: Array = []
		var pause_values: Array = []
		for i in npcs.size():
			route_sets.append({})
			jump_peak.append(0.0)
			pause_values.append([])
			pause_ranges["%s..%s" % [str(npcs[i]["pause_min"]), str(npcs[i]["pause_max"])]] = true
		for i in npcs.size():
			route_sets[i][str(npcs[i]["path"])] = true
		for _tick in 2400:
			var before_cell: Array = []
			var before_step: Array = []
			var before_hopping: Array = []
			for n in npcs:
				before_cell.append(n["cell"])
				before_step.append(float(n["step_t"]))
				before_hopping.append(bool(n["hopping"]))
			lobby.call("_update_city_npcs", 0.05)
			var seen := {}
			for i in npcs.size():
				var n: Dictionary = npcs[i]
				route_sets[i][str(n["path"])] = true
				if n["cell"] != before_cell[i]:
					var a: Vector2i = before_cell[i]
					var b: Vector2i = n["cell"]
					if absi(a.x - b.x) + absi(a.y - b.y) != 1:
						steps_ok = false
					if not bool(lobby.call("_city_walkable", b)):
						steps_ok = false
				if bool(before_hopping[i]) and bool(n["hopping"]):
					var inc: float = float(n["step_t"]) - float(before_step[i])
					if absf(inc - 0.05 / hop_time) > 0.0001:
						uniform_hop = false
				if bool(before_hopping[i]) and not bool(n["hopping"]):
					var w: float = float(n["wait"])
					if w < float(n["pause_min"]) - 0.0001 or w > float(n["pause_max"]) + 0.0001:
						pause_ok = false
					pause_values[i].append(w)
				var node: Node3D = n["node"]
				if bool(n["hopping"]):
					jump_peak[i] = maxf(jump_peak[i], node.position.y)
				elif node.position.y > 0.011:
					grounded_ok = false
				for oc in lobby.call("_city_npc_occupies", n):
					if seen.has(oc):
						no_overlap = false
					seen[oc] = i
		for i in npcs.size():
			if route_sets[i].size() < 2:
				routes_ok = false
			if jump_peak[i] < 0.08:
				jumps_ok = false
			if pause_values[i].size() < 5:
				pause_ok = false
		_check(steps_ok, "NPC шагают только по одной клетке за шаг и не заходят в дома")
		_check(routes_ok, "у каждого NPC маршрут со временем меняется")
		_check(grounded_ok, "на паузе NPC стоят на доске, а не левитируют")
		_check(jumps_ok, "все уличные NPC прыгают на шаг (а не скользят)")
		_check(uniform_hop, "все NPC прыгают за одинаковое время (%.2f с)" % hop_time)
		_check(pause_ok and pause_ranges.size() >= 4,
			"у каждого NPC своя пауза на клетке (вариантов: %d)" % pause_ranges.size())
		_check(no_overlap, "маршруты NPC не пересекаются: фигуры не проходят сквозь друг друга")
		var lamps: Array = lobby.get("_lamp_lights")
		_check(lamps.size() >= 16, "вдоль улиц расставлены фонари (есть %d)" % lamps.size())
		var saved_dn: float = lobby.get("_day_night_t")
		lobby.call("_apply_day_night", 0.0)
		var sun_noon: float = (lobby.get("_sun") as DirectionalLight3D).light_energy
		lobby.call("_apply_day_night", 0.5)
		var sun_night: float = (lobby.get("_sun") as DirectionalLight3D).light_energy
		var lit := 0
		for l in lamps:
			if (l as OmniLight3D).light_energy > 0.5:
				lit += 1
		_check(sun_night < sun_noon, "ночью солнце тусклее, чем днём (%.2f < %.2f)" % [sun_night, sun_noon])
		_check(lit == lamps.size(), "ночью горят все фонари (%d из %d)" % [lit, lamps.size()])
		# Замок: король на троне, стража у входа, вход открыт игроку.
		var castle_root: Node = city.get_node_or_null("Castle")
		_check(castle_root != null, "замок построен в городе")
		_check(lobby.get("_castle_king") != null, "король сидит на троне в замке")
		_check(city.get_node_or_null("CastleGuard1") != null \
			and city.get_node_or_null("CastleGuard2") != null,
			"у входа в замок стоит стража")
		var cn: Array = lobby.get("_castle_npcs")
		_check(cn.size() == 4, "в комнатах замка ходят 4 персонажа (есть %d)" % cn.size())
		var blocked: Array = lobby.get("_city_blocked")
		var walls_ok: bool = Vector2i(20, 11) in blocked and Vector2i(26, 11) in blocked
		var path_ok := true
		for c in [Vector2i(23, 15), Vector2i(23, 14), Vector2i(23, 13),
				Vector2i(23, 12), Vector2i(23, 11), Vector2i(23, 10),
				Vector2i(23, 9)]:
			if not bool(lobby.call("_can_step_to", c)):
				path_ok = false
		var inside_wall_blocked: bool = not bool(lobby.call("_can_step_to", Vector2i(20, 11))) \
			and not bool(lobby.call("_can_step_to", Vector2i(26, 11)))
		_check(walls_ok and path_ok and inside_wall_blocked,
			"в замок можно войти через ворота к трону, стены непроходимы")
		var solid: Dictionary = lobby.get("_city_solid")
		_check(solid.has(Vector2i(23, 11)), "уличные NPC не заходят внутрь замка")
		var castle_ok := true
		var castle_overlap := false
		var castle_hopped: Array = []
		for n in cn:
			castle_hopped.append(false)
		for _tick in 600:
			lobby.call("_update_castle_npcs", 0.05)
			var seen_c := {}
			for i in cn.size():
				var n: Dictionary = cn[i]
				var cells: Array = n["cells"]
				if not (n["from"] in cells) or not (n["to"] in cells):
					castle_ok = false
				if (n["node"] as Node3D).position.y > 0.05:
					castle_hopped[i] = true
				var occ: Array = [n["to"]] if bool(n["hopping"]) else [n["from"]]
				if bool(n["hopping"]):
					occ = [n["from"], n["to"]]
				for c in occ:
					if seen_c.has(c):
						castle_overlap = true
					seen_c[c] = i
		for h in castle_hopped:
			if not bool(h):
				castle_ok = false
		_check(castle_ok and not castle_overlap,
			"персонажи замка ходят и прыгают только по клеткам своих комнат и не проходят сквозь друг друга")
		var clights: Array = lobby.get("_castle_lights")
		lobby.call("_apply_day_night", 0.5)
		var castle_lit := 0
		for l in clights:
			if (l as OmniLight3D).light_energy > 0.5:
				castle_lit += 1
		_check(clights.size() >= 6 and castle_lit == clights.size(),
			"ночью в замке горят огни (%d из %d)" % [castle_lit, clights.size()])
		lobby.call("_apply_day_night", saved_dn)
		lobby.set("_day_night_t", saved_dn)
	var markers: Node = lobby.get_node_or_null("TeleportMarkers")
	_check(markers != null, "контейнер телепортов существует")
	if markers != null:
		_check(markers.get_child_count() == 3, "три маркера-телепорта (есть %d)" % markers.get_child_count())
		for marker in markers.get_children():
			var has_pad := false
			var has_label := false
			for child in marker.get_children():
				if child is MeshInstance3D:
					has_pad = true
				if child is Label3D:
					has_label = true
			_check(has_pad, "у маркера %s есть площадка" % marker.name)
			_check(has_label, "у маркера %s есть подпись" % marker.name)
	var shop: Node = lobby.get_node_or_null("Shop")
	_check(shop != null, "лавка существует")
	if shop != null:
		_check(shop.get_node_or_null("Body") != null, "корпус лавки есть")
		var roof: Node = shop.get_node_or_null("Roof")
		_check(roof != null, "крыша лавки есть")
		_check(shop.get_node_or_null("Merchant") is Node3D, "торговец-пешка есть")
		var alpha_out0: float = lobby.get("_shop_roof_alpha")
		_check(alpha_out0 > 0.99, "снаружи крыша непрозрачная (alpha=%s)" % alpha_out0)
		_check(shop.get_node_or_null("ShopPad") is MeshInstance3D, "кружок-площадка у прилавка есть")
		var merchant_node: Node3D = shop.get_node_or_null("Merchant")
		_check(merchant_node != null and merchant_node.position.y > 0.8,
			"торговец сидит на прилавке (y=%s)" % (merchant_node.position.y if merchant_node else -1.0))
		_check(lobby.get("SHOP_MERCHANT_HEIGHT") < 0.7, "торговец вдвое меньше обычной пешки")
		_check(shop.get_node_or_null("MerchantHat") != null, "у торговца есть шляпа")
		# Коллизия стен: занятые клетки закрыты, внутрь — только через дверь.
		var blocked: Array = lobby.get("SHOP_BLOCKED_CELLS")
		_check(blocked.size() == 5, "пять клеток лавки закрыты коллизией (есть %d)" % blocked.size())
		for bc in [Vector2i(26, 25), Vector2i(27, 25), Vector2i(27, 26),
				Vector2i(26, 27), Vector2i(27, 27)]:
			_check(bc in blocked, "клетка %s внутри лавки заблокирована" % str(bc))
		var pad_cell: Vector2i = lobby.get("SHOP_PAD_CELL")
		var door_out: Vector2i = lobby.get("SHOP_DOOR_OUTSIDE")
		_check(not (pad_cell in blocked), "клетка-кружок %s проходима" % str(pad_cell))
		_check(pad_cell != door_out, "кружок внутри лавки, а не снаружи")
		# Вход/выход только через дверь (клетка 25,26), стены и мебель — нет.
		lobby.set("_cell", door_out)
		_check(lobby.call("_can_step_to", pad_cell) == true, "из клетки перед дверью вход разрешён")
		_check(lobby.call("_can_step_to", Vector2i(26, 25)) == false, "в клетку за стеной не войти")
		lobby.set("_cell", Vector2i(25, 27))
		_check(lobby.call("_can_step_to", Vector2i(26, 27)) == false, "сбоку в широкую клетку лавки не войти")
		lobby.set("_cell", Vector2i(26, 28))
		_check(lobby.call("_can_step_to", Vector2i(26, 27)) == false, "снизу в клетку лавки не войти")
		lobby.set("_cell", Vector2i(26, 27))
		_check(lobby.call("_can_step_to", pad_cell) == false, "в лавку нельзя зайти сбоку мимо двери")
		lobby.set("_cell", pad_cell)
		_check(lobby.call("_can_step_to", door_out) == true, "выход из лавки через дверь разрешён")
		_check(lobby.call("_can_step_to", Vector2i(26, 27)) == false, "из лавки нельзя выйти сквозь стену")
		_check(lobby.call("_can_step_to", Vector2i(27, 26)) == false, "прилавок/полки не проходимы")
		var pad_node: Node3D = shop.get_node_or_null("ShopPad")
		_check(pad_node != null, "узел ShopPad есть")
		if pad_node != null:
			var pad_world: Vector3 = pad_node.global_position
			var pad_center: Vector3 = lobby.call("_cell_center", pad_cell)
			_check(Vector2(pad_world.x, pad_world.z).distance_to(Vector2(pad_center.x, pad_center.z)) < 0.05,
				"кружок стоит посреди клетки %s (world=%s)" % [str(pad_cell), str(pad_world)])
		# Дверь должна смотреть на запад (-X, к центру доски), а не на восток:
		# дверные стойки и прилавок/торговец проверяем в мировых координатах.
		var door: Node3D = null
		for ch in shop.get_node("Body").get_children():
			if ch is MeshInstance3D and String(ch.name).contains("door_posts"):
				door = ch
				break
		_check(door != null, "найдены дверные стойки в корпусе лавки")
		if door != null:
			var dm := door as MeshInstance3D
			var door_c: Vector3 = dm.global_transform * dm.get_aabb().get_center()
			_check(door_c.x < shop.global_position.x - 0.5,
				"дверь лавки с западной (левой) стороны (x=%.2f, центр=%.2f)" % [door_c.x, shop.global_position.x])
		var counter: Node3D = null
		for ch in shop.get_node("Body").get_children():
			if ch is MeshInstance3D and String(ch.name).contains("counter_top"):
				counter = ch
				break
		if counter != null and merchant_node != null:
			var cm := counter as MeshInstance3D
			var counter_c: Vector3 = cm.global_transform * cm.get_aabb().get_center()
			_check(abs(counter_c.x - merchant_node.global_position.x) < 0.05,
				"торговец стоит на прилавке по x (торговец=%.2f, прилавок=%.2f)"
					% [merchant_node.global_position.x, counter_c.x])
		lobby.set("_cell", pad_cell)
		lobby.call("_check_shop")
		_check(lobby.get("_shop_at_pad") == true, "на кружке срабатывает вход в покупку")
		await create_timer(0.6).timeout
		var alpha_in: float = lobby.get("_shop_roof_alpha")
		_check(alpha_in < 0.2, "в лавке крыша прозрачная (alpha=%s)" % alpha_in)
		var mats: Array = lobby.get("_shop_roof_mats")
		_check(mats.size() > 0, "материалы крыши подготовлены")
		if mats.size() > 0:
			var mat0 := mats[0] as StandardMaterial3D
			_check(mat0.albedo_color.a < 0.2,
				"альфа материала крыши снижена (a=%s)" % mat0.albedo_color.a)
		lobby.set("_cell", door_out)
		lobby.call("_check_shop")
		_check(lobby.get("_shop_at_pad") == false, "вне кружка покупка не активна")
		# Взаимодействие с торговцем: подсказка на кружке и диалог выбора.
		lobby.set("_cell", pad_cell)
		lobby.call("_check_shop")
		var prompt: Label = lobby.get("_interact_prompt")
		_check(prompt != null, "подсказка торговца существует")
		if prompt != null:
			_check(prompt.visible == true, "на кружке подсказка видна")
		var dialog: Control = lobby.get("_merchant_dialog")
		_check(dialog != null, "диалог торговца существует")
		lobby.call("_open_merchant_dialog")
		_check(lobby.get("_merchant_open") == true, "диалог торговца открыт")
		_check(lobby.get("_mouse_captured") == false, "в диалоге торговца курсор виден")
		var ui_move := InputEventMouseMotion.new()
		ui_move.position = Vector2(700, 320)
		ui_move.relative = Vector2(120.0, 0.0)
		var ui_yaw: float = lobby.get("_cam_yaw")
		lobby.call("_unhandled_input", ui_move)
		_check(is_equal_approx(float(lobby.get("_cam_yaw")), ui_yaw),
			"при открытом диалоге мышь не вращает камеру")
		if prompt != null:
			_check(prompt.visible == false, "при открытом диалоге подсказка скрыта")
		lobby.call("_close_merchant")
		_check(lobby.get("_merchant_open") == false, "диалог торговца закрыт")
		_check(lobby.get("_mouse_captured") == true, "после закрытия диалога курсор снова скрыт")
		if prompt != null:
			_check(prompt.visible == true, "после закрытия диалога подсказка снова видна")
		lobby.set("_cell", door_out)
		lobby.call("_check_shop")
		await create_timer(0.6).timeout
		var alpha_out: float = lobby.get("_shop_roof_alpha")
		_check(alpha_out > 0.95, "снаружи крыша снова непрозрачная (alpha=%s)" % alpha_out)
		# Геометрия: лавка 3×2 клетки (клетки 26..27 × 25..27), центр на сетке.
		var shop_center: Vector3 = lobby.get("SHOP_CENTER")
		_check(is_equal_approx(shop_center.x, 3.0) and is_equal_approx(shop_center.z, 2.5),
			"лавка стоит ровно на клетках 3×2 (центр=%s)" % str(shop_center))
		var floor_mi: MeshInstance3D = null
		for ch in shop.get_node("Body").get_children():
			if ch is MeshInstance3D and String(ch.name) == "shop_floor":
				floor_mi = ch
				break
		_check(floor_mi != null, "пол лавки найден в корпусе")
		if floor_mi != null:
			var fa: AABB = floor_mi.get_aabb()
			_check(absf(fa.size.x - 3.0) < 0.03 and absf(fa.size.z - 2.0) < 0.03,
				"пол лавки 3×2 клетки (%.2f×%.2f)" % [fa.size.x, fa.size.z])
		var roof_mi: MeshInstance3D = null
		for ch in roof.get_children():
			if ch is MeshInstance3D and String(ch.name) == "shop_roof_front":
				roof_mi = ch
				break
		_check(roof_mi != null, "скат крыши найден")
		if roof_mi != null:
			var ra: AABB = roof_mi.get_aabb()
			_check(absf(ra.size.x - 3.36) < 0.04,
				"крыша лавки 3 клетки в ширину (%.2f)" % ra.size.x)
	# Гардероб 3×2 клетки (клетки 20..21 × 25..27), дверь на восток к спавну.
	var wardrobe: Node3D = lobby.get_node_or_null("Wardrobe")
	_check(wardrobe != null, "гардероб существует")
	if wardrobe != null:
		_check(wardrobe.get_node_or_null("Body") != null, "корпус гардероба есть")
		var wroof: Node = wardrobe.get_node_or_null("Roof")
		_check(wroof != null, "крыша гардероба есть")
		_check(wardrobe.get_node_or_null("Pad") is MeshInstance3D, "у гардероба есть кружок-площадка")
		_check(wardrobe.get_node_or_null("Label") is Label3D, "у гардероба есть подпись")
		var walpha_out0: float = lobby.get("_wardrobe_roof_alpha")
		_check(walpha_out0 > 0.99, "снаружи крыша гардероба непрозрачная (alpha=%s)" % walpha_out0)
		# Коллизия стен: занятые клетки закрыты, внутрь и наружу — только через дверь.
		var wblocked: Array = lobby.get("WARDROBE_BLOCKED_CELLS")
		_check(wblocked.size() == 5, "пять клеток гардероба закрыты коллизией (есть %d)" % wblocked.size())
		for bc in [Vector2i(16, 25), Vector2i(16, 26), Vector2i(16, 27),
				Vector2i(17, 25), Vector2i(17, 27)]:
			_check(bc in wblocked, "клетка %s внутри гардероба заблокирована" % str(bc))
		var wpad_cell: Vector2i = lobby.get("WARDROBE_CELL")
		var wdoor_out: Vector2i = lobby.get("WARDROBE_DOOR_OUTSIDE")
		_check(wpad_cell == Vector2i(17, 26), "кружок гардероба на клетке (17,26)")
		_check(not (wpad_cell in wblocked), "клетка-кружок %s проходима" % str(wpad_cell))
		_check(wpad_cell != wdoor_out, "кружок гардероба внутри, а не снаружи")
		lobby.set("_cell", wdoor_out)
		_check(lobby.call("_can_step_to", wpad_cell) == true,
			"из клетки перед дверью гардероба вход разрешён")
		_check(lobby.call("_can_step_to", Vector2i(16, 26)) == false, "в глубину гардероба не войти")
		_check(lobby.call("_can_step_to", Vector2i(17, 25)) == false, "в клетку за стеной гардероба не войти")
		lobby.set("_cell", Vector2i(18, 25))
		_check(lobby.call("_can_step_to", Vector2i(17, 25)) == false, "сверху в клетку гардероба не войти")
		lobby.set("_cell", Vector2i(18, 27))
		_check(lobby.call("_can_step_to", Vector2i(17, 27)) == false, "снизу в клетку гардероба не войти")
		lobby.set("_cell", Vector2i(17, 27))
		_check(lobby.call("_can_step_to", wpad_cell) == false, "в гардероб нельзя зайти сбоку мимо двери")
		lobby.set("_cell", Vector2i(16, 26))
		_check(lobby.call("_can_step_to", wpad_cell) == false, "из глубины в кружок не пройти")
		lobby.set("_cell", wpad_cell)
		_check(lobby.call("_can_step_to", wdoor_out) == true, "выход из гардероба через дверь разрешён")
		_check(lobby.call("_can_step_to", Vector2i(17, 25)) == false, "из гардероба нельзя выйти сквозь стену")
		_check(lobby.call("_can_step_to", Vector2i(16, 26)) == false, "в глубину гардероба нельзя пройти")
		var wpad_node: MeshInstance3D = wardrobe.get_node_or_null("Pad") as MeshInstance3D
		if wpad_node != null:
			var wpad_world: Vector3 = wpad_node.global_position
			var wpad_center: Vector3 = lobby.call("_cell_center", wpad_cell)
			_check(Vector2(wpad_world.x, wpad_world.z).distance_to(Vector2(wpad_center.x, wpad_center.z)) < 0.05,
				"кружок гардероба стоит посреди клетки %s (world=%s)" % [str(wpad_cell), str(wpad_world)])
		# Дверь смотрит на восток (+X, к спавну), корпус ровно на клетках 3×2.
		var wcenter: Vector3 = lobby.get("WARDROBE_CENTER")
		_check(is_equal_approx(wcenter.x, -7.0) and is_equal_approx(wcenter.z, 2.5),
			"гардероб стоит ровно на клетках 3×2 и сдвинут вбок (центр=%s)" % str(wcenter))
		_check(wcenter.x < float(lobby.call("_cell_center", Vector2i(21, 23)).x) - 2.0,
			"гардероб заметно западнее 2D-портала (x=%.2f)" % wcenter.x)
		_check(wardrobe.global_position.distance_to(wcenter) < 0.01,
			"корпус гардероба в центре своих клеток (pos=%s)" % str(wardrobe.global_position))
		var wdoor: MeshInstance3D = null
		var wfloor: MeshInstance3D = null
		for ch in wardrobe.get_node("Body").get_children():
			if ch is MeshInstance3D:
				if String(ch.name).contains("door_posts"):
					wdoor = ch
				elif String(ch.name) == "wd_floor":
					wfloor = ch
		_check(wdoor != null, "найдены дверные стойки в корпусе гардероба")
		if wdoor != null:
			var wdc: Vector3 = wdoor.global_transform * wdoor.get_aabb().get_center()
			_check(wdc.x > wardrobe.global_position.x + 0.5,
				"дверь гардероба с восточной стороны (x=%.2f, центр=%.2f)"
					% [wdc.x, wardrobe.global_position.x])
		_check(wfloor != null, "пол гардероба найден в корпусе")
		if wfloor != null:
			var wfa: AABB = wfloor.get_aabb()
			_check(absf(wfa.size.x - 3.0) < 0.03 and absf(wfa.size.z - 2.0) < 0.03,
				"пол гардероба 3×2 клетки (%.2f×%.2f)" % [wfa.size.x, wfa.size.z])
		if wroof != null:
			var wroof_mi: MeshInstance3D = null
			for ch in wroof.get_children():
				if ch is MeshInstance3D and String(ch.name) == "wd_roof_front":
					wroof_mi = ch
					break
			_check(wroof_mi != null, "скат крыши гардероба найден")
			if wroof_mi != null:
				var wra: AABB = wroof_mi.get_aabb()
				_check(absf(wra.size.x - 3.36) < 0.04,
					"крыша гардероба 3 клетки в ширину (%.2f)" % wra.size.x)
		# На кружке открывается меню, крыша становится прозрачной; снаружи — снова плотная.
		lobby.set("_cell", wpad_cell)
		lobby.call("_check_wardrobe")
		_check(lobby.get("_wardrobe_at_pad") == true, "на кружке гардероба срабатывает вход")
		await create_timer(0.6).timeout
		var walpha_in: float = lobby.get("_wardrobe_roof_alpha")
		_check(walpha_in < 0.2, "в гардеробе крыша прозрачная (alpha=%s)" % walpha_in)
		var wmats: Array = lobby.get("_wardrobe_roof_mats")
		_check(wmats.size() > 0, "материалы крыши гардероба подготовлены")
		if wmats.size() > 0:
			var wmat0 := wmats[0] as StandardMaterial3D
			_check(wmat0.albedo_color.a < 0.2,
				"альфа материала крыши гардероба снижена (a=%s)" % wmat0.albedo_color.a)
		if wardrobe.get_node_or_null("Label") is Label3D:
			_check(not (wardrobe.get_node("Label") as Label3D).visible, "подпись гардероба скрыта внутри")
		lobby.set("_cell", wdoor_out)
		lobby.call("_check_wardrobe")
		_check(lobby.get("_wardrobe_at_pad") == false, "вне кружка гардероб не активен")
		await create_timer(0.6).timeout
		var walpha_out: float = lobby.get("_wardrobe_roof_alpha")
		_check(walpha_out > 0.95, "снаружи крыша гардероба снова непрозрачная (alpha=%s)" % walpha_out)
	var tp = lobby.get("_teleport_markers")
	_check(tp != null and tp.size() == 3, "в данных три телепорта")
	# Проверка портала «2D» и диалога хранителя: режим, разблокировка, WIP-режимы.
	var gs: Node = root.get_node_or_null("GameState")
	_check(gs != null, "автолоад GameState доступен")
	var tr := root.get_node_or_null("Transitions")
	var tr_busy: bool = tr.get("_busy") if tr != null else false
	if tr != null:
		tr.set("_busy", true)
	if gs != null:
		var orig_mode: String = gs.get("mode")
		var orig_variant: String = gs.get("variant")
		var orig_diff: String = gs.get("bot_difficulty")
		var orig_unlocked: bool = gs.get("special_modes_unlocked")
		var orig_skill: float = gs.get("bot_skill")
		var orig_cell: Vector2i = lobby.get("_cell")
		var guide_cell: Vector2i = lobby.get("GUIDE_CELL")
		_check(lobby.call("_can_step_to", guide_cell) == false,
			"клетка хранителя %s занята (нельзя наступить)" % str(guide_cell))
		lobby.set("_cell", Vector2i(21, 23))
		lobby.call("_check_teleport")
		_check(lobby.get("_portal_at") == 0, "портал под пешкой найден")
		lobby.call("_check_guide")
		_check(lobby.get("_guide_open") == false, "на 2D-портале диалог сам не открывается")
		var prompt: Label = lobby.get("_interact_prompt")
		_check(prompt != null and prompt.visible and prompt.text.contains("хранителем"),
			"подсказка: пробел — поговорить с хранителем")
		var gdialog: Control = lobby.get("_guide_dialog")
		_check(gdialog != null and not gdialog.visible, "диалог хранителя скрыт до пробела")
		lobby.call("_open_guide")
		_check(lobby.get("_guide_open") == true and gdialog.visible,
			"диалог хранителя открывается по пробелу")
		var gbody: Label = lobby.get("_guide_body")
		var btn_classic: Button = lobby.get("_guide_btn_classic")
		var btn_mods: Button = lobby.get("_guide_btn_modifiers")
		var btn_events: Button = lobby.get("_guide_btn_events")
		_check(btn_classic != null and btn_classic.text == "Обычный 2D",
			"кнопка обычного режима подписана «Обычный 2D»")
		_check(btn_mods != null and btn_mods.text == "Модификаторы",
			"кнопка модификаторов есть")
		_check(btn_events != null and btn_events.text == "Случайные события",
			"кнопка случайных событий есть")
		# До победы над ботом особые режимы заблокированы.
		gs.set("special_modes_unlocked", false)
		lobby.call("_guide_set_view")
		_check(btn_mods.disabled and btn_events.disabled,
			"до разблокировки кнопки особых режимов неактивны")
		var locked_text: String = gbody.text
		lobby.call("_on_guide_modifiers_pressed")
		_check(lobby.get("_guide_open") == true and gbody.text == locked_text,
			"заблокированная кнопка не запускает режим")
		# После разблокировки кнопки активны; модификаторы запускают карты,
		# случайные события пока в разработке.
		gs.set("special_modes_unlocked", true)
		lobby.call("_guide_set_view")
		_check(not btn_mods.disabled and not btn_events.disabled,
			"после разблокировки кнопки особых режимов активны")
		gs.set("mode", "")
		gs.set("variant", "")
		gs.set("bot_difficulty", "")
		lobby.call("_on_guide_modifiers_pressed")
		_check(lobby.get("_guide_open") == false, "после запуска модификаторов диалог закрыт")
		_check(gs.get("mode") == "bot" and gs.get("variant") == "classic",
			"модификаторы запускают режим бота classic")
		_check(gs.get("bot_difficulty") == "medium",
			"модификаторы выставляют сложность medium")
		lobby.call("_open_guide")
		lobby.call("_guide_set_view")
		lobby.call("_on_guide_events_pressed")
		_check(lobby.get("_guide_open") == true and gbody.text.contains("разработке"),
			"случайные события сообщают, что режим в разработке")
		gs.set("special_modes_unlocked", orig_unlocked)
		lobby.call("_guide_set_view")
		# Пробел на портале открывает диалог, а не уносит сразу.
		lobby.call("_close_guide")
		var accept := InputEventAction.new()
		accept.action = "ui_accept"
		accept.pressed = true
		lobby.call("_unhandled_input", accept)
		_check(lobby.get("_guide_open") == true, "Пробел на 2D-портале открывает диалог")
		lobby.call("_close_guide")
		# Телепорт через данные портала включает адаптивного бота.
		lobby.call("_do_teleport")
		lobby.set("_teleporting", false)
		_check(gs.get("mode") == "bot", "телепорт задаёт режим bot")
		_check(gs.get("variant") == "classic", "телепорт задаёт вариант classic")
		_check(gs.get("bot_difficulty") == "adaptive", "телепорт задаёт адаптивного бота")
		# Кнопка обычного 2D тоже запускает адаптивного бота.
		gs.set("bot_difficulty", "")
		lobby.call("_open_guide")
		lobby.call("_on_guide_classic_pressed")
		_check(gs.get("bot_difficulty") == "adaptive",
			"кнопка «Обычный 2D» включает адаптивного бота")
		_check(lobby.get("_guide_open") == false, "после запуска диалог закрыт")
		gs.set("mode", orig_mode)
		gs.set("variant", orig_variant)
		gs.set("bot_difficulty", orig_diff)
		gs.set("special_modes_unlocked", orig_unlocked)
		gs.set("bot_skill", orig_skill)
		lobby.set("_cell", orig_cell)
		lobby.call("_check_teleport")
		lobby.call("_check_guide")
		lobby.call("_close_guide")
	if tr != null:
		tr.set("_busy", tr_busy)
	# --- наклейки: каталог, надеть на пешку, сохранить в профиль ---
	_check(not Stickers.catalog().is_empty(),
		"каталог наклеек не пуст (есть %d)" % Stickers.catalog().size())
	_check(not Stickers.get_sticker("star").is_empty(), "демо-наклейка star в каталоге")
	if gs != null and not Stickers.catalog().is_empty():
		var orig_path: String = gs.get("profile_path")
		var orig_ids: Array[String] = gs.get("equipped_stickers")
		orig_ids = orig_ids.duplicate()
		var orig_placements: Dictionary = (gs.get("sticker_placements") as Dictionary).duplicate(true)
		var orig_paint_path: String = gs.get("paint_path")
		var test_paint_path := "user://test_lobby_paint.png"
		var test_paint_abs := ProjectSettings.globalize_path(test_paint_path)
		if FileAccess.file_exists(test_paint_path):
			DirAccess.remove_absolute(test_paint_abs)
		gs.set("paint_path", test_paint_path)
		gs.call("load_paint")
		var test_path := "user://test_lobby_profile.json"
		var test_abs := ProjectSettings.globalize_path(test_path)
		if FileAccess.file_exists(test_path):
			DirAccess.remove_absolute(test_abs)
		gs.set("profile_path", test_path)
		var empty_ids: Array[String] = []
		gs.set("equipped_stickers", empty_ids)
		gs.set("sticker_placements", {})
		gs.emit_signal("stickers_changed")
		gs.call("set_sticker", "star", true)
		await process_frame
		var pawn_node: Node3D = lobby.get("_player_pawn")
		_check(pawn_node != null, "пешка игрока доступна для наклеек")
		if pawn_node != null:
			_check(pawn_node.get_node_or_null("Sticker_star") is MeshInstance3D,
				"наклейка star появилась на пешке игрока")
		_check(FileAccess.file_exists(test_path), "профиль сохранён в файл")
		if FileAccess.file_exists(test_path):
			var saved = JSON.parse_string(FileAccess.get_file_as_string(test_path))
			_check(saved is Dictionary and "star" in saved.get("stickers", []),
				"в файле профиля записана наклейка star")
		# Сбрасываем память и читаем профиль заново — наклейка не пропадает.
		var empty2: Array[String] = []
		gs.set("equipped_stickers", empty2)
		gs.call("load_profile")
		await process_frame
		var reloaded: Array = gs.get("equipped_stickers")
		_check("star" in reloaded, "после перезагрузки профиля наклейка на месте")
		if pawn_node != null:
			_check(pawn_node.get_node_or_null("Sticker_star") is MeshInstance3D,
				"после перезагрузки профиля наклейка снова на пешке")
		gs.call("set_sticker", "star", false)
		await process_frame
		if pawn_node != null:
			_check(pawn_node.get_node_or_null("Sticker_star") == null,
				"снятая наклейка исчезает с пешки")
		# Панель гардероба видна только на его кружке и после нажатия пробела.
		lobby.set("_cell", lobby.get("WARDROBE_CELL"))
		lobby.call("_check_wardrobe")
		lobby.set("_wardrobe_open", true)
		lobby.call("_update_sticker_panel")
		await process_frame
		var panel: Control = lobby.get("_sticker_panel")
		_check(panel != null and panel.visible, "панель наклеек видна на кружке гардероба")
		_check(lobby.get("_mouse_captured") == false, "в гардеробе курсор виден для UI")
		_check((lobby.get("_sticker_buttons") as Dictionary).has("star"),
			"в панели есть кнопка наклейки star")
		var vs: Vector2 = lobby.get_viewport().get_visible_rect().size
		if panel != null:
			var sb := panel.get_theme_stylebox("panel") as StyleBoxFlat
			_check(sb != null and sb.bg_color.a < 0.99,
				"меню гардероба полупрозрачное (alpha=%s)" % (sb.bg_color.a if sb != null else -1.0))
			_check(panel.size.y >= vs.y * 0.5,
				"меню гардероба занимает не меньше половины экрана по высоте (%.0f из %.0f)"
					% [panel.size.y, vs.y])
		# 3D-превью пешки: крупно, в отдельном вьюпорте, с камерой и светом.
		var pvp: SubViewport = lobby.get("_sticker_viewport")
		_check(pvp != null and pvp.own_world_3d, "у превью свой 3D-мир")
		var preview_pawn: Node3D = lobby.get("_preview_pawn")
		var preview_pivot: Node3D = lobby.get("_preview_pivot")
		var preview_cont: SubViewportContainer = lobby.get("_sticker_preview_container")
		_check(preview_pawn != null and preview_pivot != null, "в превью стоит пешка")
		_check(preview_cont != null and preview_cont.size.y >= vs.y * 0.5,
			"превью занимает не меньше половины экрана (%.0f из %.0f)"
				% [preview_cont.size.y if preview_cont != null else 0.0, vs.y])
		if pvp != null and preview_pawn != null:
			var pvb: AABB = lobby.call("_content_aabb", preview_pawn)
			var pvis_h := pvb.size.y * preview_pawn.scale.y
			_check(absf(pvis_h - 1.0) < 0.02,
				"пешка в превью приведена к высоте 1 (%.3f)" % pvis_h)
			var pcam: Camera3D = pvp.get_node_or_null("PreviewCamera") as Camera3D
			_check(pcam != null, "у превью есть камера")
			if pcam != null:
				var dist := (pcam.position - Vector3(0.0, 0.5, 0.0)).length()
				var frame_h := 2.0 * dist * tan(deg_to_rad(pcam.fov) * 0.5)
				_check(pvis_h / frame_h >= 0.5,
					"пешка занимает не меньше половины кадра превью (%.0f%%)"
						% [100.0 * pvis_h / frame_h])
			_check(pvp.get_node_or_null("KeyLight") is DirectionalLight3D,
				"превью освещено")
		if pvp != null and preview_cont != null and preview_pivot != null:
			_check(pvp.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
				"превью рендерится, пока меню открыто")
			# Пешку вращает только правая кнопка мыши (ЛКМ занята наклейкой/кистью).
			preview_pivot.rotation = Vector3.ZERO
			var lpress0 := InputEventMouseButton.new()
			lpress0.button_index = MOUSE_BUTTON_LEFT
			lpress0.pressed = true
			lpress0.position = Vector2(4.0, 4.0)
			preview_cont.gui_input.emit(lpress0)
			var ldrag := InputEventMouseMotion.new()
			ldrag.position = Vector2(104.0, 4.0)
			ldrag.relative = Vector2(100.0, 0.0)
			preview_cont.gui_input.emit(ldrag)
			var lrelease0 := InputEventMouseButton.new()
			lrelease0.button_index = MOUSE_BUTTON_LEFT
			lrelease0.pressed = false
			lrelease0.position = Vector2(104.0, 4.0)
			preview_cont.gui_input.emit(lrelease0)
			_check(is_zero_approx(preview_pivot.rotation.y),
				"перетаскивание ЛКМ не вращает пешку (%.2f рад)" % preview_pivot.rotation.y)
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_RIGHT
			press.pressed = true
			preview_cont.gui_input.emit(press)
			var drag := InputEventMouseMotion.new()
			drag.relative = Vector2(100.0, 0.0)
			preview_cont.gui_input.emit(drag)
			_check(absf(preview_pivot.rotation.y - 100.0 * float(lobby.get("PREVIEW_DRAG_SENS"))) < 0.001,
				"перетаскивание правой кнопкой вращает пешку в превью (%.2f рад)" % preview_pivot.rotation.y)
			var release := InputEventMouseButton.new()
			release.button_index = MOUSE_BUTTON_RIGHT
			release.pressed = false
			preview_cont.gui_input.emit(release)
			var rot_before: float = preview_pivot.rotation.y
			var drag2 := InputEventMouseMotion.new()
			drag2.relative = Vector2(100.0, 0.0)
			preview_cont.gui_input.emit(drag2)
			_check(is_equal_approx(preview_pivot.rotation.y, rot_before),
				"после отпускания ПКМ пешка не крутится")
			preview_pivot.rotation = Vector3.ZERO
		# Надеть наклейку кнопкой в меню и выбрать ей место.
		gs.set("sticker_placements", {})
		var star_btn: Button = (lobby.get("_sticker_buttons") as Dictionary).get("star")
		_check(star_btn != null, "кнопка наклейки star доступна")
		if star_btn != null:
			star_btn.button_pressed = true
			await process_frame
			_check(gs.call("has_sticker", "star"), "кнопка в меню надевает наклейку star")
			_check(lobby.get("_selected_sticker") == "star",
				"надетaя наклейка выбрана для размещения")
			_check(preview_pawn != null and preview_pawn.get_node_or_null("Sticker_star") is MeshInstance3D,
				"наклейка видна на пешке в превью")
			_check(pawn_node != null and pawn_node.get_node_or_null("Sticker_star") is MeshInstance3D,
				"наклейка видна на пешке в лобби")
			# Наклейки — квадратные плитки с видимой картинкой, без пресетов места.
			var grid: GridContainer = lobby.get("_sticker_grid")
			_check(grid != null and grid.columns >= 2, "наклейки выводятся сеткой плиток")
			_check(star_btn.icon != null and star_btn.expand_icon, "у плитки наклейки видна картинка")
			_check(absf(star_btn.size.x - star_btn.size.y) < 1.5 and star_btn.size.x >= 48.0,
				"плитка наклейки квадратная и не мелкая (%.0fx%.0f)" % [star_btn.size.x, star_btn.size.y])
			var place_box: Node = lobby.get("_sticker_placement_box")
			_check(place_box != null and place_box.find_child("Height_body", true, false) == null
				and place_box.find_child("Side_left", true, false) == null,
				"пресетов высоты/стороны нет — место задаётся мышкой")
			# Поворот картинки наклейки кнопками ↺/↻.
			# Кнопок поворота нет: картинку крутит колесо мыши над превью.
			_check(place_box.find_child("RotateCW", true, false) == null
				and place_box.find_child("RotateCCW", true, false) == null,
				"кнопок поворота картинки нет — поворот колесом мыши")
			var wheel_pos := Vector2(6.0, 6.0)
			for _wi in 2:
				var wu := InputEventMouseButton.new()
				wu.button_index = MOUSE_BUTTON_WHEEL_UP
				wu.pressed = true
				wu.position = wheel_pos
				preview_cont.gui_input.emit(wu)
			await process_frame
			var plr: Dictionary = gs.call("get_placement", "star")
			_check(is_equal_approx(float(plr.get("rot_deg", 0.0)), 30.0),
				"колесо мыши повернуло наклейку до 30° (%s)" % plr.get("rot_deg"))
			if preview_pawn != null:
				var smr: MeshInstance3D = preview_pawn.get_node_or_null("Sticker_star") as MeshInstance3D
				_check(smr != null and smr.material_override is ShaderMaterial,
					"у наклейки шейдер с поворотом")
				if smr != null and smr.material_override is ShaderMaterial:
					var rot_param: float = (smr.material_override as ShaderMaterial).get_shader_parameter("rot")
					_check(absf(rot_param - deg_to_rad(30.0)) < 0.001,
						"шейдер наклейки повёрнут на 30° (%.3f рад)" % rot_param)
			var wd := InputEventMouseButton.new()
			wd.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wd.pressed = true
			wd.position = wheel_pos
			preview_cont.gui_input.emit(wd)
			await process_frame
			_check(is_equal_approx(float(gs.call("get_placement", "star").get("rot_deg", 0.0)), 15.0),
				"колесо мыши повернуло наклейку обратно до 15°")
			_check((lobby.get("_sticker_placement_hint") as Label).text.contains("поворот 15°"),
				"подсказка показывает поворот 15° (%s)"
					% (lobby.get("_sticker_placement_hint") as Label).text)
			# Свободное размещение: клик по модели ставит наклейку в точку клика.
			var pcenter: Vector2 = preview_cont.size * 0.5
			var low_pt := pcenter + Vector2(0.0, preview_cont.size.y * 0.26)
			var mid_pt := pcenter + Vector2(preview_cont.size.x * 0.05, preview_cont.size.y * 0.02)
			var high_pt := pcenter + Vector2(preview_cont.size.x * 0.01, -preview_cont.size.y * 0.16)
			var hit_low: Dictionary = lobby.call("_preview_hit", low_pt)
			var hit_mid: Dictionary = lobby.call("_preview_hit", mid_pt)
			var hit_high: Dictionary = lobby.call("_preview_hit", high_pt)
			_check(not hit_low.is_empty() and float(hit_low.get("y", 1.0)) < 0.03,
				"луч попадает в низ пешки под курсором (%s)" % str(hit_low))
			_check(not hit_mid.is_empty() and not hit_high.is_empty()
				and float(hit_high["y"]) > float(hit_mid["y"]),
				"на пешке есть точка ниже и точка выше (%s / %s)" % [str(hit_mid), str(hit_high)])
			if not hit_low.is_empty():
				var lpress := InputEventMouseButton.new()
				lpress.button_index = MOUSE_BUTTON_LEFT
				lpress.pressed = true
				lpress.position = low_pt
				preview_cont.gui_input.emit(lpress)
				var lrelease := InputEventMouseButton.new()
				lrelease.button_index = MOUSE_BUTTON_LEFT
				lrelease.pressed = false
				lrelease.position = low_pt
				preview_cont.gui_input.emit(lrelease)
				await process_frame
				var pll: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pll.get("y", 0.0)) - float(hit_low["y"])) < 0.004,
					"клик по низу пешки перенёс наклейку вниз (y=%.4f, ждали %.4f)"
						% [float(pll.get("y", 0.0)), float(hit_low["y"])])
				_check(absf(float(pll.get("yaw_deg", 0.0))) < 30.0,
					"клик по низу по центру оставил наклейку спереди (yaw=%.1f)"
						% float(pll.get("yaw_deg", 0.0)))
				_check(is_equal_approx(float(pll.get("rot_deg", 0.0)), 15.0),
					"клик по пешке сохраняет поворот наклейки")
				var saved_click = JSON.parse_string(FileAccess.get_file_as_string(test_path))
				_check(saved_click is Dictionary
					and absf(float(saved_click.get("placements", {}).get("star", {}).get("y", -1.0)) - float(hit_low["y"])) < 0.004,
					"клик сохранил место наклейки в профиль")
				_check(lobby.get("_sticker_pinned") == true,
					"после нажатия ЛКМ наклейка закреплена")
				# Движение мыши после клика не уводит закреплённую наклейку.
				var pin_move := InputEventMouseMotion.new()
				pin_move.position = high_pt
				pin_move.relative = Vector2(0.0, -10.0)
				preview_cont.gui_input.emit(pin_move)
				await process_frame
				var pll_pin: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pll_pin.get("y", 0.0)) - float(hit_low["y"])) < 0.004,
					"после клика наклейка остаётся на месте при движении мыши (y=%.4f)"
						% float(pll_pin.get("y", 0.0)))
				# ПКМ и её отпускание не снимают закрепление (вращает только пешку).
				var rp := InputEventMouseButton.new()
				rp.button_index = MOUSE_BUTTON_RIGHT
				rp.pressed = true
				preview_cont.gui_input.emit(rp)
				var rrel := InputEventMouseButton.new()
				rrel.button_index = MOUSE_BUTTON_RIGHT
				rrel.pressed = false
				preview_cont.gui_input.emit(rrel)
				var pin_move2 := InputEventMouseMotion.new()
				pin_move2.position = high_pt
				pin_move2.relative = Vector2(0.0, -10.0)
				preview_cont.gui_input.emit(pin_move2)
				await process_frame
				var pll_pin2: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pll_pin2.get("y", 0.0)) - float(hit_low["y"])) < 0.004
					and lobby.get("_sticker_pinned") == true,
					"после отпускания ПКМ закреплённая наклейка не следует за мышью")
				# Повторный клик по плитке наклейки снова включает наведение.
				star_btn.emit_signal("pressed")
				await process_frame
				_check(lobby.get("_sticker_pinned") == false
					and (lobby.get("_sticker_placement_hint") as Label).text.contains("высота"),
					"клик по плитке снова включает наведение наклейки")
			# Ведение мышкой без клика: наклейка сама идёт за курсором по пешке.
			var low_y_now: float = float(hit_low.get("y", 0.008))
			if not hit_mid.is_empty() and not hit_high.is_empty():
				var hm1 := InputEventMouseMotion.new()
				hm1.position = mid_pt
				hm1.relative = Vector2(5.0, -10.0)
				preview_cont.gui_input.emit(hm1)
				await process_frame
				var pm1: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pm1.get("y", 0.0)) - float(hit_mid["y"])) < 0.0025,
					"наведение мышкой ведёт наклейку в точку под курсором (y=%.4f, ждали %.4f)"
						% [float(pm1.get("y", 0.0)), float(hit_mid["y"])])
				var hm2 := InputEventMouseMotion.new()
				hm2.position = high_pt
				hm2.relative = Vector2(-4.0, -12.0)
				preview_cont.gui_input.emit(hm2)
				await process_frame
				var pm2: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pm2.get("y", 0.0)) - float(hit_high["y"])) < 0.0025
					and float(pm2.get("y", 0.0)) > float(pm1.get("y", 0.0)),
					"движение мышки вверх ведёт наклейку вверх (%.4f → %.4f)"
						% [float(pm1.get("y", 0.0)), float(pm2.get("y", 0.0))])
				_check(absf(wrapf(float(pm2.get("yaw_deg", 0.0))
					- rad_to_deg(float(hit_high["theta"])), -180.0, 180.0)) < 1.0,
					"наклейка идёт за курсором и по стороне (yaw=%.1f)" % float(pm2.get("yaw_deg", 0.0)))
				# Уход с пешки без клика возвращает наклейку на прежнее место.
				var away_pt := Vector2(preview_cont.size.x - 6.0, 6.0)
				_check(lobby.call("_preview_hit", away_pt).is_empty(), "угол превью мимо пешки")
				var hm_away := InputEventMouseMotion.new()
				hm_away.position = away_pt
				hm_away.relative = Vector2(6.0, -8.0)
				preview_cont.gui_input.emit(hm_away)
				await process_frame
				var pm_back: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pm_back.get("y", 0.0)) - low_y_now) < 0.004,
					"уход с пешки без клика вернул наклейку на прежнее место (y=%.4f, было %.4f)"
						% [float(pm_back.get("y", 0.0)), low_y_now])
				_check(lobby.get("_hover_following") == false, "после возврата наведение сброшено")
				# Снова наводим на верхнюю точку — наклейка опять идёт за курсором.
				var hm3 := InputEventMouseMotion.new()
				hm3.position = high_pt
				hm3.relative = Vector2(-30.0, -40.0)
				preview_cont.gui_input.emit(hm3)
				await process_frame
				var pm3: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pm3.get("y", 0.0)) - float(hit_high["y"])) < 0.0025,
					"повторное наведение снова ведёт наклейку к курсору (y=%.4f)"
						% float(pm3.get("y", 0.0)))
				# До клика живое место в профиль на диске не записывается.
				var saved_before = JSON.parse_string(FileAccess.get_file_as_string(test_path))
				var y_saved_before: float = float(saved_before.get("placements", {}).get("star", {}).get("y", -1.0))
				_check(absf(y_saved_before - low_y_now) < 0.004,
					"до клика живое место наклейки в профиль не записано (y=%.4f)" % y_saved_before)
				# Клик закрепляет место, где сейчас мышка.
				var cpress := InputEventMouseButton.new()
				cpress.button_index = MOUSE_BUTTON_LEFT
				cpress.pressed = true
				cpress.position = high_pt
				preview_cont.gui_input.emit(cpress)
				var crelease := InputEventMouseButton.new()
				crelease.button_index = MOUSE_BUTTON_LEFT
				crelease.pressed = false
				crelease.position = high_pt
				preview_cont.gui_input.emit(crelease)
				await process_frame
				var saved_after = JSON.parse_string(FileAccess.get_file_as_string(test_path))
				var y_saved_after: float = float(saved_after.get("placements", {}).get("star", {}).get("y", -1.0))
				_check(absf(y_saved_after - float(hit_high["y"])) < 0.004,
					"клик закрепил наклейку в профиле (y=%.4f)" % y_saved_after)
				_check(lobby.get("_sticker_pinned") == true,
					"клик по пешке закрепляет наклейку")
				var after_click_move := InputEventMouseMotion.new()
				after_click_move.position = mid_pt
				after_click_move.relative = Vector2(2.0, 5.0)
				preview_cont.gui_input.emit(after_click_move)
				await process_frame
				var pl_after_move: Dictionary = gs.call("get_placement", "star")
				_check(absf(float(pl_after_move.get("y", 0.0)) - float(hit_high["y"])) < 0.004,
					"после клика наклейка не уходит за мышью (y=%.4f)"
						% float(pl_after_move.get("y", 0.0)))
				# Перезагрузка профиля возвращает и наклейку, и её место.
				var saved_pl2 = JSON.parse_string(FileAccess.get_file_as_string(test_path))
				var saved_yaw: float = float(saved_pl2.get("placements", {}).get("star", {}).get("yaw_deg", 999.0))
				var saved_rot: float = float(saved_pl2.get("placements", {}).get("star", {}).get("rot_deg", 999.0))
				var empty3: Array[String] = []
				gs.set("equipped_stickers", empty3)
				gs.set("sticker_placements", {})
				gs.call("load_profile")
				await process_frame
				var repl: Dictionary = gs.call("get_placement", "star")
				_check("star" in (gs.get("equipped_stickers") as Array)
					and absf(float(repl.get("yaw_deg", 0.0)) - saved_yaw) < 0.001
					and is_equal_approx(float(repl.get("rot_deg", 0.0)), saved_rot),
					"после перезагрузки профиля наклейка и её место сохранились")
				if preview_pawn != null:
					_check(preview_pawn.get_node_or_null("Sticker_star") is MeshInstance3D,
						"после перезагрузки профиля наклейка снова в превью")
			# Убрать наклейку кнопкой «Убрать выбранную наклейку».
			var remove_btn: Button = lobby.get("_remove_sticker_button")
			_check(remove_btn != null and not remove_btn.disabled, "кнопка «убрать» доступна")
			if remove_btn != null:
				remove_btn.emit_signal("pressed")
				await process_frame
			_check(not gs.call("has_sticker", "star"), "кнопка «убрать» снимает наклейку")
			_check(preview_pawn != null and preview_pawn.get_node_or_null("Sticker_star") == null,
				"снятая наклейка исчезает из превью")
		# --- рисование кистью прямо по пешке ---
		var brush_mode: Button = (lobby.get("_sticker_mode_buttons") as Dictionary).get("brush")
		_check(brush_mode != null, "в меню есть режим кисти")
		if brush_mode != null:
			brush_mode.button_pressed = true
			brush_mode.emit_signal("pressed")
			await process_frame
			_check(lobby.get("_sticker_mode") == "brush", "включён режим кисти")
			_check((lobby.get("_brush_box") as Control).visible, "блок кисти виден")
			_check(not (lobby.get("_sticker_placement_box") as Control).visible,
				"блок наклеек скрыт в режиме кисти")
			var palette_buttons: Dictionary = lobby.get("_brush_color_buttons")
			_check(palette_buttons.size() >= 20, "в палитре большая палитра цветов (%d)" % palette_buttons.size())
			var blue_idx := 4
			var blue_btn: Button = palette_buttons.get(blue_idx)
			_check(blue_btn != null, "в палитре есть синий цвет")
			if blue_btn != null:
				blue_btn.emit_signal("pressed")
			var size_slider: HSlider = lobby.get("_brush_size_slider")
			_check(size_slider != null, "есть ползунок размера кисти")
			if size_slider != null:
				_check(size_slider.min_value <= 3.0 and size_slider.max_value >= 48.0
					and size_slider.step <= 1.0,
					"ползунок позволяет плавно менять размер в широком диапазоне")
				size_slider.value = 28.0
			await process_frame
			_check((lobby.get("_brush_color") as Color).is_equal_approx(Color(0.16, 0.62, 0.96)),
				"выбран синий цвет кисти")
			_check(is_equal_approx(float(lobby.get("_brush_radius")), 28.0),
				"ползунком выбрана широкая кисть (r=28)")
			var size_label: Label = lobby.get("_brush_size_label")
			_check(size_label != null and size_label.text == "Размер: 28",
				"подпись показывает текущий размер кисти (%s)" % (size_label.text if size_label != null else "нет"))
			var bcenter: Vector2 = preview_cont.size * 0.5
			var bhit: Dictionary = lobby.call("_preview_hit", bcenter)
			_check(not bhit.is_empty(), "центр превью попадает в пешку для рисования (%s)" % str(bhit))
			if not bhit.is_empty():
				var bpress := InputEventMouseButton.new()
				bpress.button_index = MOUSE_BUTTON_LEFT
				bpress.pressed = true
				bpress.position = bcenter
				preview_cont.gui_input.emit(bpress)
				var bmotion := InputEventMouseMotion.new()
				bmotion.position = bcenter + Vector2(20.0, 14.0)
				bmotion.relative = Vector2(20.0, 14.0)
				preview_cont.gui_input.emit(bmotion)
				var brelease := InputEventMouseButton.new()
				brelease.button_index = MOUSE_BUTTON_LEFT
				brelease.pressed = false
				brelease.position = bcenter + Vector2(20.0, 14.0)
				preview_cont.gui_input.emit(brelease)
				await process_frame
				_check(gs.get("paint_empty") == false, "штрих кистью появился на пешке")
				var img: Image = gs.get("paint_image")
				var painted_px := 0
				var has_blue := false
				if img != null:
					for y in range(0, img.get_height(), 2):
						for x in range(0, img.get_width(), 2):
							var c := img.get_pixel(x, y)
							if c.a > 0.3:
								painted_px += 1
								if c.b > c.r + 0.2:
									has_blue = true
				_check(painted_px > 20, "в текстуре рисунка закрашено достаточно пикселей (%d)" % painted_px)
				_check(has_blue, "рисунок нарисован выбранным синим цветом")
				_check(preview_pawn != null and preview_pawn.get_node_or_null("PaintLayer") is MeshInstance3D,
					"слой рисунка появился на пешке в превью")
				_check(pawn_node != null and pawn_node.get_node_or_null("PaintLayer") is MeshInstance3D,
					"слой рисунка появился на пешке в лобби")
				if preview_pawn != null and preview_pawn.get_node_or_null("PaintLayer") is MeshInstance3D:
					var plm: MeshInstance3D = preview_pawn.get_node("PaintLayer") as MeshInstance3D
					var pm := plm.material_override as StandardMaterial3D
					_check(pm != null and pm.albedo_texture == gs.get("paint_texture"),
						"слой рисунка использует общую текстуру рисунка")
					_check(pm != null and pm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED,
						"слой рисунка не зависит от освещения (одинаковый цвет при повороте)")
				_check(FileAccess.file_exists(test_paint_path), "рисунок сохранён в user:// файл")
				# Быстрый штрих (одно движение мышки на 80 px) не даёт разрывов.
				if size_slider != null:
					size_slider.value = 9.0
				var purple_btn: Button = (lobby.get("_brush_color_buttons") as Dictionary).get(5)
				if purple_btn != null:
					purple_btn.emit_signal("pressed")
				await process_frame
				var sta := bcenter + Vector2(0.0, 20.0)
				var stb := bcenter + Vector2(0.0, 100.0)
				var hsta: Dictionary = lobby.call("_preview_hit", sta)
				var hstb: Dictionary = lobby.call("_preview_hit", stb)
				_check(not hsta.is_empty() and not hstb.is_empty(), "точки быстрого штриха на пешке")
				if not hsta.is_empty() and not hstb.is_empty():
					var fpress := InputEventMouseButton.new()
					fpress.button_index = MOUSE_BUTTON_LEFT
					fpress.pressed = true
					fpress.position = sta
					preview_cont.gui_input.emit(fpress)
					var fmotion := InputEventMouseMotion.new()
					fmotion.position = stb
					fmotion.relative = Vector2(0.0, 80.0)
					preview_cont.gui_input.emit(fmotion)
					var frelease := InputEventMouseButton.new()
					frelease.button_index = MOUSE_BUTTON_LEFT
					frelease.pressed = false
					frelease.position = stb
					preview_cont.gui_input.emit(frelease)
					await process_frame
					var ptop := Stickers.model_height(preview_pawn)
					var u_mid := (PI + float(hsta["theta"])) / (2.0 * PI)
					var v_mid := 1.0 - (float(hsta["y"]) + float(hstb["y"])) * 0.5 / ptop
					var img2: Image = gs.get("paint_image")
					if img2 != null:
						var iw := img2.get_width()
						var ih := img2.get_height()
						var ixp := posmod(int(u_mid * iw), iw)
						var iyp := clampi(int(v_mid * ih), 0, ih - 1)
						var cm := img2.get_pixel(ixp, iyp)
						_check(cm.a > 0.3 and cm.b > cm.r + 0.15,
							"быстрый штрих без разрывов: середина отрезка закрашена (%s)" % str(cm))
				# Рисунок переживает перезагрузку с диска.
				gs.set("paint_image", null)
				gs.set("paint_texture", null)
				gs.call("load_paint")
				await process_frame
				_check(gs.get("paint_empty") == false, "после перезагрузки рисунок на месте")
				_check(preview_pawn != null and preview_pawn.get_node_or_null("PaintLayer") is MeshInstance3D,
					"после перезагрузки рисунок снова на пешке")
				# «Очистить рисунок».
				var clear_btn: Button = (lobby.get("_brush_box") as Node).find_child("ClearPaint", true, false) as Button
				_check(clear_btn != null, "есть кнопка очистки рисунка")
				if clear_btn != null:
					clear_btn.emit_signal("pressed")
					await process_frame
				_check(gs.get("paint_empty") == true, "кнопка очистки убирает рисунок")
				_check(preview_pawn != null and preview_pawn.get_node_or_null("PaintLayer") == null,
					"после очистки слой рисунка исчез с пешки")
				_check(pawn_node != null and pawn_node.get_node_or_null("PaintLayer") == null,
					"после очистки слой рисунка исчез и с пешки в лобби")
			var sticker_mode: Button = (lobby.get("_sticker_mode_buttons") as Dictionary).get("sticker")
			if sticker_mode != null:
				sticker_mode.button_pressed = true
				sticker_mode.emit_signal("pressed")
				await process_frame
				_check(lobby.get("_sticker_mode") == "sticker", "режим наклейки включается обратно")
				_check(not (lobby.get("_brush_box") as Control).visible, "блок кисти скрывается")
		lobby.set("_cell", Vector2i(23, 26))
		lobby.call("_check_wardrobe")
		_check(panel != null and not panel.visible, "панель наклеек скрыта вне кружка")
		_check(lobby.get("_mouse_captured") == true, "вне гардероба курсор снова скрыт")
		_check(pvp != null and pvp.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"превью не рендерится, когда меню закрыто")
		# Вернуть профиль пользователя и удалить тестовый файл.
		DirAccess.remove_absolute(test_abs)
		if FileAccess.file_exists(test_paint_path):
			DirAccess.remove_absolute(test_paint_abs)
		gs.set("paint_path", orig_paint_path)
		gs.call("load_paint")
		gs.set("profile_path", orig_path)
		gs.set("equipped_stickers", orig_ids)
		gs.set("sticker_placements", orig_placements)
		gs.emit_signal("stickers_changed")
	# Кружки-площадки (порталы, лавка, гардероб): пешка стоит на верхней
	# грани площадки, а не утопает в ней.
	var pad_player: Node3D = lobby.get("_player")
	var pad_start_cell: Vector2i = lobby.get("_cell")
	var pad_start_pos: Vector3 = pad_player.global_position
	var pad_pawn: Node3D = lobby.get("_player_pawn")
	var pad_cases := [
		[Vector2i(21, 23), Vector2i(22, 23)],
		[Vector2i(23, 23), Vector2i(24, 23)],
		[Vector2i(25, 23), Vector2i(24, 23)],
		[lobby.get("SHOP_PAD_CELL"), lobby.get("SHOP_DOOR_OUTSIDE")],
		[lobby.get("WARDROBE_CELL"), lobby.get("WARDROBE_DOOR_OUTSIDE")],
	]
	for pc in pad_cases:
		var pad_cell: Vector2i = pc[0]
		var from_cell: Vector2i = pc[1]
		var pad_top: float = float(lobby.call("_cell_pad_top", pad_cell))
		_check(pad_top > 0.05, "у клетки %s есть кружок-площадка (верх=%.3f)"
			% [str(pad_cell), pad_top])
		lobby.set("_cell", from_cell)
		lobby.set("_hop_from", lobby.call("_cell_stand_pos", from_cell))
		lobby.set("_hop_to", lobby.call("_cell_stand_pos", pad_cell))
		lobby.set("_hop_t", 0.0)
		lobby.set("_teleporting", false)
		lobby.call("_step_player", float(lobby.get("HOP_TIME")) + 0.05)
		_check(lobby.get("_cell") == pad_cell, "пешка запрыгнула на кружок %s" % str(pad_cell))
		_check(absf(pad_player.global_position.y - pad_top) < 0.002,
			"на кружке %s пешка стоит на уровне площадки (y=%.3f, ждали %.3f)"
				% [str(pad_cell), pad_player.global_position.y, pad_top])
		var base_y: float = _world_min_y(pad_pawn if pad_pawn != null else pad_player)
		_check(base_y >= pad_top - 0.002,
			"основание пешки на кружке %s не утоплено (низ=%.3f, верх площадки=%.3f)"
				% [str(pad_cell), base_y, pad_top])
	lobby.set("_cell", pad_start_cell)
	pad_player.global_position = pad_start_pos
	lobby.call("_check_teleport")
	lobby.call("_check_shop")
	lobby.call("_check_wardrobe")
	# --- меню по Escape вместо кнопки «← Меню» ---
	var hud_menu_btn: Button = null
	for node in lobby.find_children("*", "Button", true, false):
		var b := node as Button
		if b != null and (b.text.begins_with("←") or b.text == "Меню"):
			hud_menu_btn = b
	_check(hud_menu_btn == null, "кнопки «← Меню» в лобби нет")
	_check(lobby.get("_pause_layer") == null, "меню по Escape создаётся по требованию")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	lobby.call("_unhandled_input", esc)
	await process_frame
	_check(lobby.get("_pause_open") == true, "Escape открывает меню")
	_check(lobby.get("_mouse_captured") == false, "в меню по Escape курсор виден")
	var pause_layer: CanvasLayer = lobby.get("_pause_layer")
	_check(pause_layer != null and pause_layer.visible, "слой меню виден")
	if pause_layer != null:
		var settings_btn := pause_layer.find_child("SettingsButton", true, false) as Button
		var menu_btn := pause_layer.find_child("MainMenuButton", true, false) as Button
		var exit_btn := pause_layer.find_child("ExitButton", true, false) as Button
		_check(settings_btn != null and settings_btn.text == "Настройки",
			"в меню есть кнопка Настройки")
		_check(menu_btn != null and menu_btn.text == "Вернуться в главное меню",
			"в меню есть кнопка Вернуться в главное меню")
		_check(exit_btn != null and exit_btn.text == "Выход",
			"в меню есть кнопка Выход")
		_check(menu_btn != null
			and menu_btn.is_connected("pressed", Callable(lobby, "_on_pause_main_menu_pressed")),
			"кнопка возврата в главное меню подключена")
		_check(exit_btn != null
			and exit_btn.is_connected("pressed", Callable(lobby, "_on_pause_exit_pressed")),
			"кнопка выхода подключена")
		var yaw_pause: float = lobby.get("_cam_yaw")
		var cam_move := InputEventMouseMotion.new()
		cam_move.position = Vector2(700, 320)
		cam_move.relative = Vector2(150.0, -30.0)
		lobby.call("_unhandled_input", cam_move)
		_check(is_equal_approx(float(lobby.get("_cam_yaw")), yaw_pause),
			"в открытом меню мышь не вращает камеру")
		if settings_btn != null:
			settings_btn.emit_signal("pressed")
			await process_frame
			var overlay: Control = lobby.get("_pause_settings_overlay")
			var s_label: Label = null
			if overlay != null:
				s_label = overlay.find_child("SettingsLabel", true, false) as Label
			_check(s_label != null and s_label.text == "Настройки в разработке",
				"кнопка Настройки открывает окно настроек")
			lobby.call("_unhandled_input", esc)
			await process_frame
			_check(lobby.get("_pause_settings_overlay") == null
				and lobby.get("_pause_open") == true,
				"Escape закрывает настройки, оставляя меню открытым")
		lobby.call("_unhandled_input", esc)
		await process_frame
		_check(lobby.get("_pause_open") == false and not pause_layer.visible,
			"Escape закрывает меню")
		_check(lobby.get("_mouse_captured") == true,
			"после закрытия меню курсор снова скрыт")
	if _fail == 0:
		print("OK: лобби загружается без ошибок")
		quit(0)
	else:
		print("ПРОВАЛ: %d проблем" % _fail)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _has_outline_mesh(node: Node) -> bool:
	for child in node.get_children():
		if child is MeshInstance3D:
			var m: Material = (child as MeshInstance3D).material_override
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null \
					and (m as ShaderMaterial).shader.resource_path.contains("piece_outline"):
				return true
		if _has_outline_mesh(child):
			return true
	return false


func _world_min_y(node: Node) -> float:
	var low := INF
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var a := mi.mesh.get_aabb()
				for i in 8:
					var corner := a.position + Vector3(
						1.0 if i & 1 else 0.0,
						1.0 if i & 2 else 0.0,
						1.0 if i & 4 else 0.0) * a.size
					low = minf(low, (mi.global_transform * corner).y)
		low = minf(low, _world_min_y(child))
	return low