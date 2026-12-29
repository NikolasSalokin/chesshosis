extends Node3D
## Трёхмерные шахматы 8x8x8 (Raumschach-стиль): полупрозрачные слои,
## орбитальная камера, выбор клетки лучом.

const Logic := preload("res://scripts/chess_logic_3d.gd")
const Bot := preload("res://scripts/chess_bot_3d.gd")
const HistoryPanel := preload("res://scripts/history_panel.gd")
const GameAnalysis := preload("res://scripts/game_analysis_3d.gd")
const StyleMeter := preload("res://scripts/style_meter.gd")
const CastleRoom := preload("res://scripts/castle_room.gd")

const WHITE_DIR := "res://assets/models/white/"
const BLACK_DIR := "res://assets/models/black/"
const COORD_FONT := "res://assets/fonts/NotoSans-Bold.ttf"
const CELL := 0.04
const LAYER_SHADER := "res://shaders/layer_board.gdshader"
const MOVE_TIME := 0.25
const BOT_MOVE_TIME := 0.7  # ход бота анимируем медленнее, чтобы был сопоставим с ходом игрока
const PROMOTION_NAMES := {"queen": "Ферзь", "rook": "Ладья", "bishop": "Слон", "knight": "Конь"}

const STYLE_POPUP_HOLD := 3.0    # сколько секунд висит комментарий хода
const STYLE_POPUP_FADE := 0.45
const POPUP_DIR := "res://assets/popups/"
const STYLE_POPUP_IMAGE_SIZE := Vector2(440.0, 110.0)

const LAYER_H := 0.05       # расстояние между слоями = высоте фигуры (50 мм)
const PLATE_T := 0.004      # высота плоскости нижнего слоя
const BOARD_HALF := CELL * 4.0
const PIECE_HEIGHT := 0.052
const MARKER_LIFT := 0.0004
const CANDLE_X := 0.26

# Орбитальная камера.
const CAM_TARGET := Vector3(0.0, 0.18, 0.0)
const CAM_MIN_DIST := 0.45
const CAM_MAX_DIST := 2.2
const CAM_MIN_PITCH := 0.05
const CAM_MAX_PITCH := 1.45
const CAM_DEFAULT_DIST := 0.82
const CAM_DEFAULT_PITCH := 1.1    # повыше, чтобы слои не сливались в одну полосу

var _logic: Logic
var _pause_layer: CanvasLayer

var _bot: RefCounted
var _bot_color := -1
var _my_color := -1                 # цвет игрока в онлайн-режиме
var _player_color := -1             # сторона игрока в партии (аккаунт/онлайн)

var _piece_nodes: Dictionary = {}      # Vector3i(x, y, z) -> Node3D
var _selected := Vector3i(-1, -1, -1)
var _legal_moves: Array = []
var _busy := false
var _game_over := false

var _markers: Node3D
var _last_markers: Node3D
var _status_markers: Node3D
var _mat_move: StandardMaterial3D
var _mat_capture: StandardMaterial3D
var _mat_selected: StandardMaterial3D
var _mat_check: StandardMaterial3D
var _mat_last: StandardMaterial3D
var _mat_hover: StandardMaterial3D
var _turn_label: Label
var _history_panel: HistoryPanel
var _result_layer: CanvasLayer
var _promotion_layer: CanvasLayer

var _style: StyleMeter
var _style_snapshots: Array = []
var _style_layer: CanvasLayer
var _style_popup: VBoxContainer
var _style_popup_tween: Tween
var _style_popup_textures: Dictionary = {}   # event id -> Texture2D (кэш/подмена)
var _style_label: Label
var _last_analysis: Dictionary = {}

var _yaw := 0.0
var _pitch := CAM_DEFAULT_PITCH
var _cam_dist := CAM_DEFAULT_DIST
var _orbiting := false
var _cam_tween: Tween

# Свечи по бокам доски (как в 2D-сцене).
var _candle_lights: Array[OmniLight3D] = []
var _candle_flames: Array[Node3D] = []
var _torch_lights: Array[OmniLight3D] = []
var _torch_flames: Array[Node3D] = []
var _flicker_t := 0.0

# Управление: подсветка клетки под курсором и выбранный рабочий слой.
var _hover_sq := Vector3i(-1, -1, -1)
var _hover_target_sq := Vector3i(-1, -1, -1)
var _hover_marker: MeshInstance3D
var _hover_label: Label
var _active_layer := -1             # -1 = все слои (выбор фигур с любого слоя)
var _focus_layer := 0               # слой, чья сетка сейчас показана ярко
var _layer_mats: Array[ShaderMaterial] = []
var _hint_label: Label
var _mat_hover_target: StandardMaterial3D
var _mat_beam: StandardMaterial3D
var _mat_layer_move: StandardMaterial3D


func _ready() -> void:
	_logic = Logic.new()
	_style = StyleMeter.new()
	_init_player_color()
	_apply_starter_deck()
	_place_layers()
	_place_armies()
	_place_candles()
	_build_room()
	_init_markers()
	_build_hud()
	_build_style_layer()
	_update_camera()
	$MenuLayer/MenuButton.pressed.connect(_on_menu_pressed)
	if GameState.mode == "bot":
		_bot = Bot.new(GameState.bot_difficulty)
		_bot_color = Logic.WHITE if _player_color == Logic.BLACK else Logic.BLACK
		_yaw = 0.0 if _player_color == Logic.WHITE else PI
		_update_camera()
	elif GameState.mode == "online":
		_my_color = _player_color
		_yaw = 0.0 if _my_color == Logic.WHITE else PI
		_update_camera()
		Net.move_received.connect(_on_move_received)
		Net.peer_left.connect(_on_peer_left)
		Net.relay_disconnected.connect(_on_peer_left)
		Net.sync_request_received.connect(_on_sync_request)
		Net.sync_received.connect(_on_sync_received)
		Net.peer_disconnected.connect(_on_peer_disconnected)
		Net.peer_rejoined.connect(_on_peer_rejoined)
		Net.reconnecting.connect(_on_reconnecting)
		Net.rejoined.connect(_on_rejoined)
	_update_status()
	_maybe_bot_turn()


func _on_menu_pressed() -> void:
	_toggle_pause()


func _toggle_pause() -> void:
	if _pause_layer == null:
		_build_pause()
		_pause_layer.visible = true
	else:
		_pause_layer.visible = not _pause_layer.visible


func _build_pause() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 10
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_click)
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "Пауза"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)
	vbox.add_child(_pause_button("Начать заново", _restart))
	vbox.add_child(_pause_button("Настройки", _settings))
	vbox.add_child(_pause_button("В лобби", _to_menu))


func _pause_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(0.94, 0.94, 0.96))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.145, 0.150, 0.285)
	normal.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.913, 0.271, 0.376)
	hover.set_corner_radius_all(10)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0.70, 0.19, 0.28)
	pressed.set_corner_radius_all(10)
	b.add_theme_stylebox_override("pressed", pressed)
	b.pressed.connect(cb)
	return b


func _on_dim_click(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pause_layer.visible = false


func _restart() -> void:
	Transitions.reload_scene()


func _settings() -> void:
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(cc)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.110, 0.215, 0.98)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(20.0)
	panel.add_theme_stylebox_override("panel", sb)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var lbl := Label.new()
	lbl.text = "Настройки в разработке"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	vbox.add_child(lbl)
	var close := _pause_button("Закрыть", func() -> void: cc.queue_free())
	vbox.add_child(close)
	cc.add_child(panel)


func _to_menu() -> void:
	Net.close()
	GameState.mode = "local"
	Transitions.goto_scene("res://scenes/lobby.tscn")


# ---------------------------------------------------------------- слои и фигуры

func _place_layers() -> void:
	_build_coordinates()
	# Сетка показывается только у активного слоя; остальные слои — тонкие рамки.
	# Тёмное основание под нижним слоем (верх на высоте PLATE_T).
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(BOARD_HALF * 2.0 + 0.02, 0.008, BOARD_HALF * 2.0 + 0.02)
	base.mesh = bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.09, 0.07, 0.06)
	base_mat.roughness = 0.85
	base.material_override = base_mat
	# Немного утоплено: верх на 0.0034, а не на 0.004 — иначе верх основания
	# совпадает с плоскостью слоя 0 (y=PLATE_T) и они сливаются (z-fighting).
	base.position = Vector3(0.0, -0.0006, 0.0)
	add_child(base)
	var shader := load(LAYER_SHADER)
	for z in 8:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(BOARD_HALF * 2.0, BOARD_HALF * 2.0)
		mi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("parity_offset", float(z % 2))
		_layer_mats.append(mat)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, _layer_top_y(z), 0.0)
		add_child(mi)
	_apply_layer_visibility()


func _layer_top_y(z: int) -> float:
	return float(z) * LAYER_H + PLATE_T


## Координатная сетка a–h / 1–8 у нижнего слоя и номера слоёв 1–8 у переднего
## левого ребра. Буквы и цифры лежат плашмя над плоскостью слоя 0.
func _build_coordinates() -> void:
	var parent := Node3D.new()
	parent.name = "Coordinates"
	add_child(parent)
	var y0 := PLATE_T + 0.0005
	var margin := BOARD_HALF + 0.005
	for file in 8:
		_add_coord_label(parent, String.chr(97 + file), Vector3((file - 3.5) * CELL, y0, margin))
	for rank in 8:
		_add_coord_label(parent, str(8 - rank), Vector3(-margin, y0, (rank - 3.5) * CELL))
	for z in 8:
		_add_coord_label(parent, str(z + 1), Vector3(margin, _layer_top_y(z) + 0.0005, margin))


func _add_coord_label(parent: Node3D, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = load(COORD_FONT)
	# font_size — разрешение растеризации глифов (крупнее = резче),
	# pixel_size — реальный размер на доске (эм ≈ 0.0083 м).
	label.font_size = 64
	label.pixel_size = 0.00013
	label.modulate = Color(0.98, 0.90, 0.72)
	label.outline_size = 6
	label.outline_modulate = Color(0.09, 0.05, 0.02, 0.9)
	label.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	label.position = pos
	label.no_depth_test = true
	label.render_priority = 5
	parent.add_child(label)


## Свечи по бокам доски — та же модель, что в обычной 2D-сцене:
## тёплый антуражный свет с мерцанием.
func _place_candles() -> void:
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.93, 0.88, 0.78)
	wax.roughness = 0.55
	var holder_mat := StandardMaterial3D.new()
	holder_mat.albedo_color = Color(0.55, 0.40, 0.20)
	holder_mat.metallic = 0.85
	holder_mat.roughness = 0.35
	var wick_mat := StandardMaterial3D.new()
	wick_mat.albedo_color = Color(0.08, 0.05, 0.03)
	wick_mat.roughness = 0.9
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(1.0, 0.55, 0.15)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.55, 0.15)
	flame_mat.emission_energy_multiplier = 2.0
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.75)
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.85, 0.45)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.85, 0.45)
	core_mat.emission_energy_multiplier = 4.0
	for x in [-CANDLE_X, CANDLE_X]:
		var root := Node3D.new()
		root.position = Vector3(x, 0.0, 0.0)
		add_child(root)
		var base := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.030
		bm.bottom_radius = 0.034
		bm.height = 0.010
		base.mesh = bm
		base.material_override = holder_mat
		base.position = Vector3(0, 0.005, 0)
		root.add_child(base)
		var stem := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.006
		stm.bottom_radius = 0.006
		stm.height = 0.045
		stem.mesh = stm
		stem.material_override = holder_mat
		stem.position = Vector3(0, 0.0325, 0)
		root.add_child(stem)
		var tray := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.020
		tm.bottom_radius = 0.010
		tm.height = 0.008
		tray.mesh = tm
		tray.material_override = holder_mat
		tray.position = Vector3(0, 0.059, 0)
		root.add_child(tray)
		var stick := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.015
		sm.bottom_radius = 0.019
		sm.height = 0.095
		stick.mesh = sm
		stick.material_override = wax
		stick.position = Vector3(0, 0.1105, 0)
		root.add_child(stick)
		var melt := MeshInstance3D.new()
		var mm := SphereMesh.new()
		mm.radius = 0.0155
		mm.height = 0.011
		melt.mesh = mm
		melt.material_override = wax
		melt.position = Vector3(0, 0.157, 0)
		root.add_child(melt)
		for i in 3:
			var drip := MeshInstance3D.new()
			var dm := SphereMesh.new()
			dm.radius = 0.0035
			dm.height = 0.006
			drip.mesh = dm
			drip.material_override = wax
			var ang: float = float(i) * 2.1 + x
			drip.position = Vector3(cos(ang) * 0.017, 0.10 + float(i) * 0.018, sin(ang) * 0.017)
			drip.scale = Vector3(1.0, 1.8, 1.0)
			root.add_child(drip)
		var wick := MeshInstance3D.new()
		var wm := CylinderMesh.new()
		wm.top_radius = 0.0012
		wm.bottom_radius = 0.0012
		wm.height = 0.010
		wick.mesh = wm
		wick.material_override = wick_mat
		wick.position = Vector3(0, 0.163, 0)
		root.add_child(wick)
		var flame := Node3D.new()
		flame.position = Vector3(0, 0.166, 0)
		root.add_child(flame)
		var glow := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.006
		gm.height = 0.016
		glow.mesh = gm
		glow.material_override = flame_mat
		flame.add_child(glow)
		var core := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = 0.0032
		cm.height = 0.009
		core.mesh = cm
		core.material_override = core_mat
		core.position = Vector3(0, -0.001, 0)
		flame.add_child(core)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 0.172, 0)
		light.light_color = Color(1.0, 0.72, 0.42)
		light.light_energy = 0.62
		light.omni_range = 1.15
		root.add_child(light)
		_candle_lights.append(light)
		_candle_flames.append(flame)


## Окружение 3D-сцены: деревянная столешница, каменный зал и стены замка.
func _build_room() -> void:
	var res: Dictionary = CastleRoom.build_3d(self, $Table as MeshInstance3D)
	_torch_lights.assign(res["torch_lights"])
	_torch_flames.assign(res["torch_flames"])


func _process(delta: float) -> void:
	_flicker_t += delta
	for i in _candle_lights.size():
		var w := sin(_flicker_t * 8.0 + i * 2.7) * 0.6 + sin(_flicker_t * 19.0 + i * 1.1) * 0.4
		_candle_lights[i].light_energy = 0.62 + 0.14 * w
		_candle_flames[i].scale = Vector3.ONE * (1.0 + 0.18 * w)
	for i in _torch_lights.size():
		var t := sin(_flicker_t * 6.3 + i * 2.1) * 0.55 + sin(_flicker_t * 15.7 + i * 1.7) * 0.45
		_torch_lights[i].light_energy = (0.9 if _torch_lights[i].omni_range > 3.0 else 0.55) + 0.18 * t
		_torch_flames[i].scale = Vector3.ONE * (1.0 + 0.14 * t)
	_update_hover()


## Сторона игрока: в онлайне — назначенный цвет, иначе — цвет из аккаунта.
func _init_player_color() -> void:
	if GameState.mode == "online":
		_player_color = Logic.WHITE if GameState.my_color == "white" else Logic.BLACK
	else:
		_player_color = Logic.WHITE if GameState.player_color() == "white" else Logic.BLACK
	_my_color = _player_color


## Без купленной базовой колоды у игрока на доске только его король (Т1 Король),
## а у противника — все фигуры.
func _apply_starter_deck() -> void:
	if GameState.has_base_deck():
		return
	for z in 8:
		for y in 8:
			for x in 8:
				var p = _logic.board[z][y][x]
				if p != null and p["color"] == _player_color and p["type"] != "king":
					_logic.board[z][y][x] = null


func _place_armies() -> void:
	for entry in _logic.get_all_pieces():
		_spawn_piece(entry["piece"]["type"], entry["piece"]["color"], entry["sq"])


## Пересобирает фигуры по текущему состоянию логики (ресинхронизация в онлайне).
func _rebuild_pieces() -> void:
	for sq in _piece_nodes.keys():
		var n: Node3D = _piece_nodes[sq]
		if is_instance_valid(n):
			n.queue_free()
	_piece_nodes.clear()
	_deselect()
	_clear_children(_last_markers)
	_place_armies()


func _spawn_piece(piece_type: String, color: int, sq: Vector3i) -> Node3D:
	var dir := WHITE_DIR if color == Logic.WHITE else BLACK_DIR
	var suffix := "_white.glb" if color == Logic.WHITE else "_black.glb"
	var piece: Node3D = load(dir + piece_type + suffix).instantiate()
	piece.position = _square_to_world(sq)
	_mattify(piece)
	add_child(piece)
	_add_pick_collision(piece, sq.z)
	# Наклейки и рисунок пользователя — на короля его стороны (после коллизии,
	# чтобы они не попали в trimesh-выбор).
	if piece_type == "king" and color == _player_color:
		Stickers.apply(piece, GameState.equipped_stickers, GameState.sticker_placements)
		if not GameState.paint_empty:
			Stickers.apply_paint(piece, GameState.paint_texture)
	_piece_nodes[sq] = piece
	return piece


## Точный выбор фигуры лучом: trimesh-коллизия по настоящим мешам
## (AABB-колонки цепляли соседние фигуры). Слой коллизии = номер слоя доски.
func _add_pick_collision(piece: Node3D, z: int) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(piece, meshes)
	var body := StaticBody3D.new()
	body.name = "PickBody"
	body.collision_layer = 1 << z
	body.collision_mask = 0
	body.set_meta("piece", piece)
	piece.add_child(body)
	var inv := piece.global_transform.affine_inverse()
	for mi in meshes:
		if mi.mesh == null:
			continue
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = inv * mi.global_transform
		body.add_child(cs)


func _square_to_world(sq: Vector3i) -> Vector3:
	return Vector3(
		(float(sq.x) - 3.5) * CELL,
		_layer_top_y(sq.z),
		(float(sq.y) - 3.5) * CELL
	)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)


func _mattify(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mesh := mi.mesh
			if mesh:
				for i in mesh.get_surface_count():
					var mat: Material = mesh.surface_get_material(i)
					if mat is StandardMaterial3D:
						var sm := (mat as StandardMaterial3D).duplicate()
						sm.roughness = 0.8
						sm.metallic = 0.0
						mi.set_surface_override_material(i, sm)
		_mattify(child)


# ---------------------------------------------------------------- интерфейс

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.110, 0.215, 0.98)
	sb.set_corner_radius_all(12)
	sb.border_width_left = 2.0
	sb.border_width_top = 2.0
	sb.border_width_right = 2.0
	sb.border_width_bottom = 2.0
	sb.border_color = Color(0.913, 0.271, 0.376)
	sb.shadow_size = 10.0
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
	return sb


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 20)
	_turn_label.add_theme_color_override("font_color", Color(0.94, 0.94, 0.98))
	_turn_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_turn_label.add_theme_constant_override("outline_size", 6)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	layer.add_child(_turn_label)
	_turn_label.anchor_left = 1.0
	_turn_label.anchor_right = 1.0
	_turn_label.offset_left = -360.0
	_turn_label.offset_right = -16.0
	_turn_label.offset_top = 16.0
	_turn_label.offset_bottom = 52.0
	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.9))
	_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_hint_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_hint_label)
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = 16.0
	_hint_label.offset_right = 900.0
	_hint_label.offset_top = -38.0
	_hint_label.offset_bottom = -12.0
	_hover_label = Label.new()
	_hover_label.add_theme_font_size_override("font_size", 15)
	_hover_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	_hover_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_hover_label.add_theme_constant_override("outline_size", 5)
	_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_label.visible = false
	layer.add_child(_hover_label)
	_style_label = Label.new()
	_style_label.add_theme_font_size_override("font_size", 18)
	_style_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	_style_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_style_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_style_label)
	_style_label.offset_left = 128.0
	_style_label.offset_right = 560.0
	_style_label.offset_top = 14.0
	_style_label.offset_bottom = 46.0
	# Панель истории ходов отключена: пока не доработана.
	# Отмена хода доступна в меню паузы («Отменить ход»).
	# if GameState.mode != "online":
	# 	_history_panel = HistoryPanel.new()
	# 	_history_panel.bind(_logic)
	# 	_history_panel.history_changed.connect(_on_history_changed)
	# 	_history_panel.undo_requested.connect(_on_undo_requested)
	# 	layer.add_child(_history_panel)
	# 	_history_panel.anchor_left = 0.5
	# 	_history_panel.anchor_right = 0.5
	# 	_history_panel.offset_left = -200.0
	# 	_history_panel.offset_right = 200.0
	# 	_history_panel.offset_top = -130.0
	# 	_history_panel.offset_bottom = -12.0
	_update_hint()
	_update_style_hud()


func _on_history_changed() -> void:
	_deselect()
	_update_status()
	_refresh_last_move_marker()


func _on_undo_requested() -> void:
	if _busy:
		return
	# В режиме бота откатываем до хода игрока (два хода: бот + игрок).
	var steps := 1
	if GameState.mode == "bot" and _logic.history.size() >= 2:
		steps = 2
	for i in steps:
		if _logic.history.is_empty():
			break
		_logic.undo_last_move()
	if _result_layer != null:
		_result_layer.queue_free()
		_result_layer = null
		_game_over = false
	_last_analysis = {}
	_style_sync_history()
	_rebuild_pieces()
	_refresh_last_move_marker()
	_update_status()
	if _history_panel != null:
		_history_panel.refresh()


func _refresh_last_move_marker() -> void:
	_clear_children(_last_markers)
	if _logic.history.is_empty():
		return
	var rec: Dictionary = _logic.history.back()
	var mv: Dictionary = rec["move"]
	_show_last_move(mv["from"], mv["to"])


func _update_hint() -> void:
	var layer_text := "все слои" if _active_layer < 0 else "слой %d" % (_active_layer + 1)
	_hint_label.text = "ЛКМ — выбор · ПКМ — вращение · колесо — масштаб · стрелки — поворот · 1–8 — слой, 0 — все (сейчас: %s)" % layer_text


func _init_markers() -> void:
	_last_markers = Node3D.new()
	add_child(_last_markers)
	_status_markers = Node3D.new()
	add_child(_status_markers)
	_markers = Node3D.new()
	add_child(_markers)
	_mat_move = _marker_material(Color(0.25, 0.95, 0.50, 0.55))
	_mat_capture = _marker_material(Color(0.95, 0.30, 0.25, 0.95))
	_mat_selected = _marker_material(Color(1.0, 0.85, 0.25, 0.55))
	_mat_check = _marker_material(Color(1.0, 0.15, 0.15, 0.65))
	_mat_last = _marker_material(Color(0.95, 0.80, 0.30, 0.28))
	_mat_hover = _marker_material(Color(0.90, 0.95, 1.0, 0.24))
	_mat_hover_target = _marker_material(Color(0.55, 1.0, 0.65, 0.55))
	_mat_beam = _marker_material(Color(0.30, 0.72, 1.0, 0.65))
	_mat_layer_move = _marker_material(Color(0.30, 0.72, 1.0, 0.58))
	_hover_marker = MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(CELL * 0.92, 0.0005, CELL * 0.92)
	_hover_marker.mesh = hmesh
	_hover_marker.material_override = _mat_hover
	_hover_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hover_marker.visible = false
	add_child(_hover_marker)


func _marker_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Маркеры рисуем поверх слоёв и фигур, чтобы цели ходов не терялись.
	m.no_depth_test = true
	m.render_priority = 5
	return m


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _marker_pos(sq: Vector3i) -> Vector3:
	return Vector3(
		(float(sq.x) - 3.5) * CELL,
		_layer_top_y(sq.z) + MARKER_LIFT,
		(float(sq.y) - 3.5) * CELL
	)


func _add_square_marker(parent: Node3D, sq: Vector3i, mat: Material, size: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, 0.0006, size)
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq)
	parent.add_child(mi)


func _add_dot_marker(parent: Node3D, sq: Vector3i, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0065
	mesh.bottom_radius = 0.0065
	mesh.height = 0.0008
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq) + Vector3(0.0, 0.0008, 0.0)
	parent.add_child(mi)


func _add_ring_marker(parent: Node3D, sq: Vector3i, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.0135
	mesh.outer_radius = 0.0185
	mesh.rings = 24
	mesh.ring_segments = 8
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq) + Vector3(0.0, 0.0018, 0.0)
	parent.add_child(mi)


## Вертикальный луч между слоями для хода, меняющего высоту.
func _add_layer_beam(parent: Node3D, from_sq: Vector3i, to_sq: Vector3i, mat: Material) -> void:
	var y0 := _layer_top_y(from_sq.z)
	var y1 := _layer_top_y(to_sq.z)
	if absf(y1 - y0) < 0.0001:
		return
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0032
	mesh.bottom_radius = 0.0032
	mesh.height = absf(y1 - y0)
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(
		(float(to_sq.x) - 3.5) * CELL,
		(y0 + y1) * 0.5,
		(float(to_sq.y) - 3.5) * CELL)
	parent.add_child(mi)


# ---------------------------------------------------------------- камера и ввод

func _update_camera() -> void:
	var cam := $Camera3D as Camera3D
	var offset := Vector3(
		sin(_yaw) * cos(_pitch),
		sin(_pitch),
		cos(_yaw) * cos(_pitch)
	) * _cam_dist
	cam.position = CAM_TARGET + offset
	cam.look_at(CAM_TARGET, Vector3.UP)


## Локальная партия (hotseat): после каждого хода камера плавно поворачивается
## к доске стороной того, кто сейчас ходит (после хода белых — стороной чёрных).
## В игре с ботом и онлайн камера не поворачивается — игрок всегда своей стороной.
func _auto_rotate_camera() -> void:
	if GameState.mode == "online" or GameState.mode == "bot":
		return
	var target := PI if _logic.side_to_move == Logic.BLACK else 0.0
	var diff := wrapf(target - _yaw, -PI, PI)
	if absf(diff) < 0.001:
		return
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.tween_method(_apply_camera_yaw, _yaw, _yaw + diff, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _apply_camera_yaw(y: float) -> void:
	_yaw = y
	_update_camera()


func _stop_camera_tween() -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()


## Рабочий слой: выбираются фигуры только на нём, плита подсвечивается.
## -1 — все слои (по умолчанию).
func _set_active_layer(z: int) -> void:
	_active_layer = z
	if z >= 0:
		_focus_layer = z
	elif _selected != Vector3i(-1, -1, -1):
		_focus_layer = _selected.z
	else:
		_focus_layer = 0
	_apply_layer_visibility()
	_update_hint()
	_update_hover()


## Активный слой — с заливкой, сеткой и яркой рамкой; остальные слои —
## только едва заметные рамки (никакого «тумана» из восьми сеток).
func _apply_layer_visibility() -> void:
	for i in _layer_mats.size():
		var focused := i == _focus_layer
		_layer_mats[i].set_shader_parameter("fill_alpha", 0.11 if focused else 0.0)
		_layer_mats[i].set_shader_parameter("grid_alpha", 0.72 if focused else 0.0)
		_layer_mats[i].set_shader_parameter("border_alpha", 0.95 if focused else 0.22)


## Клетка под курсором: подсветка до клика, чтобы было видно, что выберется.
func _update_hover() -> void:
	if _hover_marker == null:
		return
	if _orbiting or _busy or _game_over or _promotion_layer != null \
			or (_pause_layer != null and _pause_layer.visible) \
			or get_viewport().gui_get_hovered_control() != null:
		_hover_marker.visible = false
		_hover_sq = Vector3i(-1, -1, -1)
		_hover_target_sq = Vector3i(-1, -1, -1)
		if _hover_label != null:
			_hover_label.visible = false
		return
	var mouse_pos := get_viewport().get_mouse_position()
	var sq := _pick_square(mouse_pos)
	_hover_sq = sq
	_hover_target_sq = Vector3i(-1, -1, -1)
	if sq == Vector3i(-1, -1, -1):
		_hover_marker.visible = false
		if _hover_label != null:
			_hover_label.visible = false
		return
	if _selected != Vector3i(-1, -1, -1):
		for m in _legal_moves:
			if m["to"] == sq:
				_hover_target_sq = sq
				break
	_hover_marker.position = Vector3(
		(float(sq.x) - 3.5) * CELL,
		_layer_top_y(sq.z) + 0.0002,
		(float(sq.y) - 3.5) * CELL
	)
	_hover_marker.material_override = _mat_hover_target if _hover_target_sq != Vector3i(-1, -1, -1) else _mat_hover
	_hover_marker.visible = true
	_update_hover_label(mouse_pos)


func _sq_name(sq: Vector3i) -> String:
	return "%s%d · слой %d" % [String.chr(97 + sq.x), 8 - sq.y, sq.z + 1]


func _update_hover_label(mouse_pos: Vector2) -> void:
	if _hover_label == null:
		return
	if _hover_sq == Vector3i(-1, -1, -1):
		_hover_label.visible = false
		return
	if _hover_target_sq != Vector3i(-1, -1, -1):
		var capture := false
		for m in _legal_moves:
			if m["to"] == _hover_sq and not m["captures"].is_empty():
				capture = true
				break
		_hover_label.text = "%s → %s%s" % [
			_sq_name(_selected), _sq_name(_hover_target_sq),
			" · взятие" if capture else ""]
		_hover_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.75))
	else:
		_hover_label.text = _sq_name(_hover_sq)
		_hover_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	var vp_size := get_viewport().get_visible_rect().size
	_hover_label.position = Vector2(
		clampf(mouse_pos.x + 18.0, 8.0, vp_size.x - 240.0),
		clampf(mouse_pos.y - 30.0, 8.0, vp_size.y - 40.0))
	_hover_label.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_stop_camera_tween()
			_cam_dist = clampf(_cam_dist * 0.9, CAM_MIN_DIST, CAM_MAX_DIST)
			_update_camera()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_stop_camera_tween()
			_cam_dist = clampf(_cam_dist * 1.1, CAM_MIN_DIST, CAM_MAX_DIST)
			_update_camera()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _busy or _game_over or _promotion_layer != null:
				return
			if _pause_layer != null and _pause_layer.visible:
				return
			var sq := _pick_square(mb.position)
			if sq == Vector3i(-1, -1, -1):
				if _selected != Vector3i(-1, -1, -1):
					_deselect()
				return
			_on_square_clicked(sq)
	elif event is InputEventMouseMotion:
		if _orbiting:
			var mm := event as InputEventMouseMotion
			_stop_camera_tween()
			_yaw -= mm.relative.x * 0.008
			_pitch = clampf(_pitch + mm.relative.y * 0.008, CAM_MIN_PITCH, CAM_MAX_PITCH)
			_update_camera()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed:
			return
		match key.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				var z: int = key.keycode - KEY_1
				_set_active_layer(-1 if z == _active_layer else z)
			KEY_0:
				_set_active_layer(-1)
			KEY_LEFT:
				_stop_camera_tween()
				_yaw += 0.1
				_update_camera()
			KEY_RIGHT:
				_stop_camera_tween()
				_yaw -= 0.1
				_update_camera()
			KEY_UP:
				_stop_camera_tween()
				_pitch = clampf(_pitch + 0.06, CAM_MIN_PITCH, CAM_MAX_PITCH)
				_update_camera()
			KEY_DOWN:
				_stop_camera_tween()
				_pitch = clampf(_pitch - 0.06, CAM_MIN_PITCH, CAM_MAX_PITCH)
				_update_camera()


## Выбор клетки: сначала цели легальных ходов (по экранной близости — так
## легко попасть в подсвеченную клетку на любом слое), затем фигура под
## курсором (точный луч + запас по пикселям), затем клетка на активном
## (или фокусном) слое. В режиме «все слои» клик по пустому месту больше не
## проваливается в верхний слой 7.
func _pick_square(mouse_pos: Vector2) -> Vector3i:
	if _selected != Vector3i(-1, -1, -1):
		var target := _pick_legal_target(mouse_pos)
		if target != Vector3i(-1, -1, -1):
			return target
	var piece_sq := _pick_piece(mouse_pos)
	if piece_sq != Vector3i(-1, -1, -1):
		return piece_sq
	var cam := $Camera3D as Camera3D
	var origin := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	if absf(dir.y) < 0.0001:
		return Vector3i(-1, -1, -1)
	var z := _active_layer if _active_layer >= 0 else _focus_layer
	var plane_y := _layer_top_y(z)
	var t := (plane_y - origin.y) / dir.y
	if t < 0.0:
		return Vector3i(-1, -1, -1)
	var hit := origin + dir * t
	if absf(hit.x) > BOARD_HALF or absf(hit.z) > BOARD_HALF:
		return Vector3i(-1, -1, -1)
	var col := int(round(hit.x / CELL + 3.5))
	var row := int(round(hit.z / CELL + 3.5))
	if col < 0 or col > 7 or row < 0 or row > 7:
		return Vector3i(-1, -1, -1)
	return Vector3i(col, row, z)


## Цель легального хода под курсором: проецируем центр клетки на экран и
## сравниваем с курсором. Радиус — половина клетки на экране + запас.
func _pick_legal_target(mouse_pos: Vector2) -> Vector3i:
	var cam := $Camera3D as Camera3D
	var best_sq := Vector3i(-1, -1, -1)
	var best_d := INF
	var seen := {}
	for m in _legal_moves:
		var to: Vector3i = m["to"]
		if seen.has(to):
			continue
		seen[to] = true
		var center := _marker_pos(to)
		if cam.is_position_behind(center):
			continue
		var screen := cam.unproject_position(center)
		var edge_x := cam.unproject_position(center + Vector3(CELL * 0.5, 0.0, 0.0))
		var edge_z := cam.unproject_position(center + Vector3(0.0, 0.0, CELL * 0.5))
		var rx := screen.distance_to(edge_x)
		var rz := screen.distance_to(edge_z)
		var radius := maxf(maxf(rx, rz) * 0.75, 16.0)
		var d := mouse_pos.distance_to(screen)
		if d <= radius and d < best_d:
			best_d = d
			best_sq = to
	return best_sq


## Фигура под курсором: точный луч по trimesh-коллизии, а если луч прошёл
## мимо (тонкая фигура, край подставки) — ближайшая фигура в пикселях.
func _pick_piece(mouse_pos: Vector2) -> Vector3i:
	var cam := $Camera3D as Camera3D
	var origin := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	var space_state := get_world_3d().direct_space_state
	if space_state != null:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 10.0)
		query.collision_mask = (1 << _active_layer) if _active_layer >= 0 else 0xFF
		query.collide_with_areas = false
		var hit := space_state.intersect_ray(query)
		if not hit.is_empty():
			var body: Object = hit["collider"]
			if body != null and body.has_meta("piece"):
				var pnode: Node3D = body.get_meta("piece")
				for sq in _piece_nodes.keys():
					if _piece_nodes[sq] == pnode:
						return sq
	var best := Vector3i(-1, -1, -1)
	var best_d := INF
	for sq in _piece_nodes.keys():
		if _active_layer >= 0 and sq.z != _active_layer:
			continue
		var n: Node3D = _piece_nodes[sq]
		if n == null or not is_instance_valid(n):
			continue
		var base := _square_to_world(sq)
		if cam.is_position_behind(base):
			continue
		var top := base + Vector3(0.0, PIECE_HEIGHT, 0.0)
		var p0 := cam.unproject_position(base)
		var p1 := cam.unproject_position(top)
		var closest := Geometry2D.get_closest_point_to_segment(mouse_pos, p0, p1)
		var radius := clampf(p0.distance_to(p1) * 0.35 + 8.0, 14.0, 34.0)
		var d := mouse_pos.distance_to(closest)
		if d <= radius and d < best_d:
			best_d = d
			best = sq
	return best


func _on_square_clicked(sq: Vector3i) -> void:
	if _selected != Vector3i(-1, -1, -1):
		if sq == _selected:
			_deselect()
			return
		var matches: Array = []
		for m in _legal_moves:
			if m["to"] == sq:
				matches.append(m)
		if not matches.is_empty():
			if matches.size() > 1 and matches[0]["promotion"] != "":
				_open_promotion(matches)
			else:
				_do_move(matches[0])
			return
	var piece = _logic.get_piece_at(sq)
	if piece != null and piece["color"] == _logic.side_to_move and _can_control(piece["color"]):
		_select(sq)
	else:
		_deselect()


func _can_control(color: int) -> bool:
	if GameState.mode != "online":
		return true
	return color == _my_color


func _select(sq: Vector3i) -> void:
	_selected = sq
	_legal_moves = _logic.get_legal_moves(sq)
	if _active_layer < 0:
		_focus_layer = sq.z
		_apply_layer_visibility()
	_clear_children(_markers)
	_add_square_marker(_markers, sq, _mat_selected, 0.038)
	var seen := {}
	for m in _legal_moves:
		var to: Vector3i = m["to"]
		if seen.has(to):
			continue
		seen[to] = true
		var is_capture: bool = not m["captures"].is_empty()
		var other_layer := to.z != sq.z
		var mat := _mat_capture if is_capture else (_mat_layer_move if other_layer else _mat_move)
		# Крупная заливка всей клетки-цели + точка/кольцо, чтобы ход было видно.
		# Ходы на другой слой — синие, с лучом между слоями.
		_add_square_marker(_markers, to, mat, 0.032)
		if is_capture:
			_add_ring_marker(_markers, to, _mat_capture)
		else:
			_add_dot_marker(_markers, to, _mat_layer_move if other_layer else _mat_move)
		if other_layer:
			_add_layer_beam(_markers, sq, to, _mat_capture if is_capture else _mat_beam)
	_update_hover()


func _deselect() -> void:
	_selected = Vector3i(-1, -1, -1)
	_legal_moves = []
	_clear_children(_markers)
	if _active_layer < 0 and _focus_layer != 0:
		_focus_layer = 0
		_apply_layer_visibility()
	_update_hover()


# ---------------------------------------------------------------- ход и анимация

func _do_move(move: Dictionary, dur: float = MOVE_TIME, send: bool = true) -> void:
	if _busy:
		return
	_busy = true
	_deselect()
	_clear_children(_last_markers)
	var from: Vector3i = move["from"]
	var to: Vector3i = move["to"]
	var color: int = move["color"]
	var promote_to: String = move["promotion"]
	if not _logic.make_move(move):
		_busy = false
		return
	_logic.reset_redo()
	var style_events: Array = []
	if _style_collects(color):
		var rec: Dictionary = _logic.history.back()
		var is_mate: bool = _logic.last_result == Logic.RESULT_CHECKMATE
		style_events = StyleMeter.events_for_move(rec, _logic, color, is_mate)
	if send and GameState.mode == "online":
		Net.send_move(move["from"], move["to"], move["promotion"])

	for csq in move["captures"]:
		var cnode: Node3D = _piece_nodes.get(csq)
		if cnode == null:
			continue
		_piece_nodes.erase(csq)
		var ct := create_tween()
		ct.tween_interval(dur * 0.45)
		ct.tween_property(cnode, "scale", Vector3(0.01, 0.01, 0.01), dur * 0.35)
		ct.tween_callback(cnode.queue_free)

	var node: Node3D = _piece_nodes.get(from)
	if node == null:
		push_error("Chesshosis 3D: нет узла фигуры на клетке " + str(from))
		_busy = false
		return
	_piece_nodes.erase(from)
	_piece_nodes[to] = node
	var body := node.get_node_or_null("PickBody") as StaticBody3D
	if body != null:
		body.collision_layer = 1 << to.z
	var tw := create_tween()
	tw.tween_property(node, "position", _square_to_world(to), dur) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_show_last_move(from, to)
	await tw.finished

	if promote_to != "":
		var old: Node3D = _piece_nodes.get(to)
		if old != null:
			_piece_nodes.erase(to)
			old.queue_free()
		var fresh := _spawn_piece(promote_to, color, to)
		fresh.scale = Vector3(0.15, 0.15, 0.15)
		var pt := create_tween()
		pt.tween_property(fresh, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_busy = false
	_style_on_move(color, style_events)
	_check_game_end()
	_update_status()
	_auto_rotate_camera()
	_maybe_bot_turn()
	if _history_panel != null:
		_history_panel.refresh()


func _show_last_move(from: Vector3i, to: Vector3i) -> void:
	_add_square_marker(_last_markers, from, _mat_last, 0.036)
	_add_square_marker(_last_markers, to, _mat_last, 0.036)


func _update_status() -> void:
	var side: int = _logic.side_to_move
	var text: String
	if GameState.mode == "online":
		text = "Ваш ход" if side == _my_color else "Ход соперника"
	else:
		text = "Ход белых" if side == Logic.WHITE else "Ход чёрных"
	_clear_children(_status_markers)
	if _logic.is_in_check(side):
		text += " — шах!"
		var ksq: Vector3i = _logic.get_king_square(side)
		if ksq != Vector3i(-1, -1, -1):
			_add_square_marker(_status_markers, ksq, _mat_check, 0.038)
	if _game_over:
		text = "Партия окончена"
	_turn_label.text = text


# ---------------------------------------------------------------- бот

func _maybe_bot_turn() -> void:
	if _bot == null or _game_over or _busy:
		return
	if _logic.side_to_move != _bot_color:
		return
	_bot_move()


func _bot_move() -> void:
	_busy = true
	_turn_label.text = "Бот думает…"
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var move: Dictionary = _bot.choose_move(_logic)
	_busy = false
	if _game_over:
		return
	if move.is_empty():
		_update_status()
		return
	_do_move(move, BOT_MOVE_TIME)


# ---------------------------------------------------------------- онлайн

func _on_move_received(data: Dictionary) -> void:
	var from_arr: Array = data.get("from", [])
	var to_arr: Array = data.get("to", [])
	if from_arr.size() < 3 or to_arr.size() < 3:
		return
	var from := Vector3i(int(from_arr[0]), int(from_arr[1]), int(from_arr[2]))
	var to := Vector3i(int(to_arr[0]), int(to_arr[1]), int(to_arr[2]))
	var promo: String = str(data.get("promotion", ""))
	var move := _logic.find_legal_move(from, to, promo)
	if move.is_empty():
		# Рассинхрон: просим у соперника полную позицию.
		Net.request_sync()
		return
	_do_move(move, MOVE_TIME, false)


func _on_sync_request() -> void:
	if _logic != null:
		Net.send_sync(_logic.get_fen())


func _on_sync_received(fen: String) -> void:
	if _logic == null or fen.is_empty():
		return
	_logic.load_fen(fen)
	_game_over = false
	_style_snapshots.clear()
	_style.reset()
	_hide_style_popup()
	_update_style_hud()
	_rebuild_pieces()
	_update_status()


func _on_peer_left() -> void:
	if _game_over:
		return
	_game_over = true
	_deselect()
	_build_disconnect_overlay()


## Соперник оборвался, но может вернуться в течение 60 с (relay держит комнату).
func _on_peer_disconnected() -> void:
	if _game_over or _turn_label == null:
		return
	_turn_label.text = "Соперник переподключется…"


func _on_peer_rejoined() -> void:
	if _game_over:
		return
	_update_status()
	Net.request_sync()


func _on_reconnecting() -> void:
	if _game_over or _turn_label == null:
		return
	_turn_label.text = "Переподключение…"


func _on_rejoined(_color: String) -> void:
	if _game_over:
		return
	_update_status()


func _build_disconnect_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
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
	title.text = "Соперник отключился"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title)
	vbox.add_child(_pause_button("В лобби", _to_menu))


# ---------------------------------------------------------------- конец партии

func _check_game_end() -> void:
	if _logic.last_result == Logic.RESULT_PLAYING:
		return
	_game_over = true
	_last_analysis = GameAnalysis.analyze(_logic, _player_color)
	_build_result(_logic.last_result)


func _build_result(result: int) -> void:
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
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	if result == Logic.RESULT_CHECKMATE:
		title.text = "Мат!"
		sub.text = "Победили белые" if Logic.opposite(_logic.side_to_move) == Logic.WHITE else "Победили чёрные"
	elif result == Logic.RESULT_DRAW:
		title.text = "Ничья"
		sub.text = "Недостаточно материала для мата"
	else:
		title.text = "Пат"
		sub.text = "Ничья"
	vbox.add_child(title)
	vbox.add_child(sub)
	_add_analysis_block(vbox)
	if not _logic.history.is_empty():
		vbox.add_child(_pause_button("Отменить ход", _undo_last_move))
	vbox.add_child(_pause_button("Начать заново", _restart))
	vbox.add_child(_pause_button("В лобби", _to_menu))


## Блок «Хранитель разбирает партию»: точность, лучший/худший ходы, стиль.
func _add_analysis_block(vbox: VBoxContainer) -> void:
	var a: Dictionary = _last_analysis
	if a.is_empty():
		return
	var heading := Label.new()
	heading.text = "Хранитель разбирает партию"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 21)
	heading.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	vbox.add_child(heading)
	var acc_line := _analysis_line("Точность: белые %s%% · чёрные %s%%" % [
		_fmt_accuracy(a["white"]["accuracy"]),
		_fmt_accuracy(a["black"]["accuracy"]),
	])
	vbox.add_child(acc_line)
	var player: Dictionary = a.get("player", {})
	if not player.is_empty():
		var best: Dictionary = player.get("best", {})
		var worst: Dictionary = player.get("worst", {})
		if not best.is_empty():
			vbox.add_child(_analysis_line("Лучший ход: %s — %s" % [
				GameAnalysis.format_move(best), str(best["quality_label"]),
			]))
		if not worst.is_empty():
			vbox.add_child(_analysis_line("Худший ход: %s — %s" % [
				GameAnalysis.format_move(worst), str(worst["quality_label"]),
			]))
		var counts: Dictionary = player.get("counts", {})
		var parts: Array = []
		if int(counts.get("brilliant", 0)) > 0:
			parts.append("блестящих: %d" % int(counts["brilliant"]))
		if int(counts.get("inaccuracy", 0)) > 0:
			parts.append("неточностей: %d" % int(counts["inaccuracy"]))
		if int(counts.get("mistake", 0)) > 0:
			parts.append("ошибок: %d" % int(counts["mistake"]))
		if int(counts.get("blunder", 0)) > 0:
			parts.append("зевков: %d" % int(counts["blunder"]))
		if not parts.is_empty():
			vbox.add_child(_analysis_line("Ваши ходы: " + ", ".join(parts)))
	if _style != null:
		var style_text := "Стиль: ранг %s «%s» · %d очков" % [
			_style.rank_id(), _style.rank_title(), _style.score,
		]
		if _style.best_combo >= 2:
			style_text += " · лучшая серия ×%d" % _style.best_combo
		var style_line := _analysis_line(style_text)
		style_line.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
		vbox.add_child(style_line)
	var verdict := Label.new()
	verdict.text = str(a.get("verdict", ""))
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict.custom_minimum_size = Vector2(520.0, 0.0)
	verdict.add_theme_font_size_override("font_size", 16)
	verdict.add_theme_color_override("font_color", Color(0.82, 0.86, 0.95))
	vbox.add_child(verdict)


func _analysis_line(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(0.94, 0.94, 0.98))
	return l


func _fmt_accuracy(value) -> String:
	return str(int(round(float(value))))


func _undo_last_move() -> void:
	if _busy:
		return
	_on_undo_requested()


# ---------------------------------------------------------------- превращение пешки

func _open_promotion(moves: Array) -> void:
	_promotion_layer = CanvasLayer.new()
	_promotion_layer.layer = 25
	add_child(_promotion_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_promotion_dim)
	_promotion_layer.add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_promotion_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "Превращение пешки"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)
	for m in moves:
		var ptype: String = m["promotion"]
		var b := _pause_button(PROMOTION_NAMES.get(ptype, ptype), _choose_promotion.bind(m))
		b.custom_minimum_size = Vector2(120, 46)
		row.add_child(b)


func _on_promotion_dim(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_cancel_promotion()


func _cancel_promotion() -> void:
	if _promotion_layer != null:
		_promotion_layer.queue_free()
		_promotion_layer = null


func _choose_promotion(move: Dictionary) -> void:
	_cancel_promotion()
	_do_move(move)


# ---------------------------------------------------------------- шкала стиля


func _build_style_layer() -> void:
	_style_layer = CanvasLayer.new()
	_style_layer.layer = 12
	add_child(_style_layer)
	_style_popup = VBoxContainer.new()
	_style_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_popup.alignment = BoxContainer.ALIGNMENT_BEGIN
	_style_popup.add_theme_constant_override("separation", 0)
	_style_popup.anchor_left = 0.5
	_style_popup.anchor_right = 0.5
	_style_popup.offset_left = -390.0
	_style_popup.offset_right = 390.0
	_style_popup.offset_top = 54.0
	_style_popup.offset_bottom = 430.0
	_style_popup.modulate.a = 0.0
	_style_layer.add_child(_style_popup)


func _style_popup_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.045, 0.085, 0.84)
	sb.border_color = Color(1.0, 0.78, 0.30, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10.0
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 16.0
	return sb


func _popup_label(text: String, font_size: int, color: Color, outline: Color, outline_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(540.0, 0.0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_size)
	return l


## Текстура для всплывашки: res://assets/popups/<id>.png, <id>_2.png ... <id>_4.png.
## Если файлов нет — возвращает null, и всплывашка остаётся текстовой.
func _popup_texture(event_id: String) -> Texture2D:
	if _style_popup_textures.has(event_id):
		return _style_popup_textures[event_id] as Texture2D
	var found: Array[String] = []
	var base := POPUP_DIR + event_id + ".png"
	if ResourceLoader.exists(base):
		found.append(base)
	for i in range(2, 5):
		var p: String = POPUP_DIR + "%s_%d.png" % [event_id, i]
		if ResourceLoader.exists(p):
			found.append(p)
	var tex: Texture2D = null
	if not found.is_empty():
		tex = load(found[randi() % found.size()]) as Texture2D
	_style_popup_textures[event_id] = tex
	return tex


## Самая весомая картинка среди событий хода (мат важнее шаха и т.п.).
func _pick_popup_image(events: Array) -> Texture2D:
	var best_points := -1
	var best_tex: Texture2D = null
	for e in events:
		var tex := _popup_texture(str(e.get("id", "")))
		if tex == null:
			continue
		var pts := int(e.get("points", 0))
		if best_tex == null or pts > best_points:
			best_points = pts
			best_tex = tex
	return best_tex


## Учитывать ли ход этого цвета в шкале стиля игрока.
func _style_collects(color: int) -> bool:
	if GameState.mode == "bot":
		return color == _player_color
	if GameState.mode == "online":
		return color == _my_color
	return true


## Зарегистрировать ход на шкале стиля и запомнить снимок для отката.
func _style_on_move(color: int, events: Array) -> void:
	if _style == null:
		return
	if _style_collects(color):
		var res: Dictionary = _style.register(events)
		_style_snapshots.append({"history": _logic.history.size(), "meter": _style.snapshot()})
		_update_style_hud()
		if not events.is_empty():
			_show_style_popup(events, res)
	else:
		_style_snapshots.append({"history": _logic.history.size(), "meter": _style.snapshot()})


## Привести шкалу стиля в соответствие с текущей длиной истории (откат хода).
func _style_sync_history() -> void:
	if _style == null:
		return
	var n: int = _logic.history.size()
	while not _style_snapshots.is_empty() and int(_style_snapshots.back().get("history", 0)) > n:
		_style_snapshots.pop_back()
	if _style_snapshots.is_empty():
		_style.reset()
	else:
		_style.restore(_style_snapshots.back()["meter"])
	_hide_style_popup()
	_update_style_hud()


func _update_style_hud() -> void:
	if _style_label == null or _style == null:
		return
	var text := "Стиль: %s — %s · %d очков" % [_style.rank_id(), _style.rank_title(), _style.score]
	if _style.combo >= 2:
		text += " · серия ×%d" % _style.combo
	_style_label.text = text


func _hide_style_popup() -> void:
	if _style_popup_tween != null and _style_popup_tween.is_valid():
		_style_popup_tween.kill()
	_style_popup_tween = null
	if _style_popup != null:
		_style_popup.modulate.a = 0.0
		_clear_children(_style_popup)


func _show_style_popup(events: Array, res: Dictionary) -> void:
	if _style_popup == null:
		return
	_clear_children(_style_popup)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _style_popup_panel_style())
	_style_popup.add_child(panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)

	var tex := _pick_popup_image(events)
	if tex != null:
		var img := TextureRect.new()
		img.texture = tex
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img.custom_minimum_size = STYLE_POPUP_IMAGE_SIZE
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(img)

	var title_text := "СЛАВА!"
	if int(res.get("combo", 1)) >= 2:
		title_text = "СЛАВА! ×%d" % int(res["combo"])
	box.add_child(_popup_label(title_text, 36, Color(1.0, 0.85, 0.30), Color(0.35, 0.05, 0.05, 0.95), 10))

	var names: Array = []
	var phrases: Array = []
	for e in events:
		var label := str(e.get("label", ""))
		names.append(label)
		var phrase := str(e.get("phrase", ""))
		if phrase != "" and phrase != label:
			phrases.append(phrase)
	box.add_child(_popup_label(" · ".join(names), 23, Color(1.0, 0.95, 0.82), Color(0, 0, 0, 0.85), 6))
	if not phrases.is_empty():
		box.add_child(_popup_label(" ".join(phrases), 18, Color(0.93, 0.86, 1.0), Color(0, 0, 0, 0.85), 5))

	var pts_text := "+%d очков крутизны" % int(res.get("points", 0))
	if int(res.get("combo", 1)) >= 2:
		pts_text += " · серия ×%d" % int(res["combo"])
	box.add_child(_popup_label(pts_text, 20, Color(0.72, 0.95, 1.0), Color(0, 0, 0, 0.85), 5))

	if bool(res.get("rank_up", false)):
		var rank_text := "РАНГ %s — %s!" % [str(res.get("rank", "")), str(res.get("rank_title", ""))]
		box.add_child(_popup_label(rank_text, 21, Color(1.0, 0.55, 0.35), Color(0, 0, 0, 0.85), 6))

	if _style_popup_tween != null and _style_popup_tween.is_valid():
		_style_popup_tween.kill()
	_style_popup.modulate.a = 0.0
	_style_popup.scale = Vector2(0.82, 0.82)
	_style_popup.pivot_offset = Vector2(390.0, 110.0)
	_style_popup_tween = create_tween()
	_style_popup_tween.set_parallel(true)
	_style_popup_tween.tween_property(_style_popup, "modulate:a", 1.0, 0.12)
	_style_popup_tween.tween_property(_style_popup, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_style_popup_tween.set_parallel(false)
	_style_popup_tween.tween_interval(STYLE_POPUP_HOLD)
	_style_popup_tween.tween_property(_style_popup, "modulate:a", 0.0, STYLE_POPUP_FADE)

