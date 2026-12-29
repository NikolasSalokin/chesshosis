extends Node3D

const Logic := preload("res://scripts/chess_logic.gd")
const Bot := preload("res://scripts/chess_bot.gd")
const HistoryPanel := preload("res://scripts/history_panel.gd")
const GameAnalysis := preload("res://scripts/game_analysis.gd")
const StyleMeter := preload("res://scripts/style_meter.gd")
const CastleRoom := preload("res://scripts/castle_room.gd")

const BOARD_PATH := "res://assets/models/board/board.glb"
const COORD_FONT := "res://assets/fonts/NotoSans-Bold.ttf"
const WHITE_DIR := "res://assets/models/white/"
const BLACK_DIR := "res://assets/models/black/"
const CELL := 0.04
const PIECE_Y := 0.0132
const COORD_Y := 0.0145   # чуть выше рамки доски (0.014), чтобы подписи не тонули в ней
const MOVE_TIME := 0.25
const BOT_MOVE_TIME := 0.7  # ход бота анимируем медленнее, чтобы был сопоставим с ходом игрока
const MARKER_Y := 0.0136
const PROMOTION_NAMES := {"queen": "Ферзь", "rook": "Ладья", "bishop": "Слон", "knight": "Конь"}

const STYLE_POPUP_HOLD := 3.0    # сколько секунд висит комментарий хода
const STYLE_POPUP_FADE := 0.45
const POPUP_DIR := "res://assets/popups/"
const STYLE_POPUP_IMAGE_SIZE := Vector2(440.0, 110.0)

var _board: Node3D
var _pause_layer: CanvasLayer

var _bot: RefCounted
var _bot_color := -1

const CANDLE_X := 0.26
var _candle_lights: Array[OmniLight3D] = []
var _candle_flames: Array[Node3D] = []
var _flicker_t := 0.0

var _logic: Logic
var _piece_nodes: Dictionary = {}      # Vector2i(col, row) -> Node3D
var _selected := Vector2i(-1, -1)
var _legal_moves: Array = []
var _busy := false
var _game_over := false

var _my_color := -1                 # цвет игрока в онлайн-режиме
var _player_color := -1             # сторона игрока в партии (аккаунт/онлайн)
var _applying_remote := false       # идёт применение чужого хода (не отправлять обратно)

var _markers: Node3D                   # подсветка выбранной фигуры и её ходов
var _last_markers: Node3D              # подсветка последнего хода
var _status_markers: Node3D            # красная клетка короля под шахом
var _mat_move: StandardMaterial3D
var _mat_capture: StandardMaterial3D
var _mat_selected: StandardMaterial3D
var _mat_check: StandardMaterial3D
var _mat_last: StandardMaterial3D
var _turn_label: Label
var _history_panel: HistoryPanel
var _result_layer: CanvasLayer
var _promotion_layer: CanvasLayer
var _cam_tween: Tween

var _style: StyleMeter
var _style_snapshots: Array = []
var _style_layer: CanvasLayer
var _style_popup: VBoxContainer
var _style_popup_tween: Tween
var _style_popup_textures: Dictionary = {}   # event id -> Texture2D (кэш/подмена)
var _style_label: Label
var _last_analysis: Dictionary = {}

const CAM_DIST := 0.55
const CAM_TILT := PI / 6.0  # наклон 30° от вертикали

var _torch_lights: Array[OmniLight3D] = []
var _torch_flames: Array[Node3D] = []


func _make_logic() -> RefCounted:
	return Logic.new()


func _ready() -> void:
	_logic = _make_logic()
	_style = StyleMeter.new()
	_init_player_color()
	_apply_starter_deck()
	_place_board()
	_place_armies()
	_place_candles()
	_build_room()
	_darken_board()
	_init_markers()
	_build_hud()
	_build_style_layer()
	_apply_camera(_logic.side_to_move, false)
	$MenuLayer/MenuButton.pressed.connect(_on_menu_pressed)
	if GameState.mode == "bot":
		if GameState.bot_difficulty == "adaptive":
			_bot = Bot.new(Bot.Difficulty.MEDIUM)
			_bot.set_skill(GameState.bot_skill)
		else:
			_bot = Bot.new(GameState.bot_difficulty)
		_bot_color = Logic.WHITE if _player_color == Logic.BLACK else Logic.BLACK
		_apply_camera(_player_color, false)
	elif GameState.mode == "online":
		_my_color = _player_color
		_apply_camera(_my_color, false)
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


func _place_board() -> void:
	_board = load(BOARD_PATH).instantiate()
	# В GLB-доске клетки перекрашены наоборот (a1 светлая). Поворачиваем
	# именно доску на 90°: чётность шахматной раскраски меняется на
	# противоположную, и a1 становится тёмной, как положено.
	_board.rotation.y = PI / 2.0
	add_child(_board)
	_build_coordinates()


## Координатная сетка a–h / 1–8 по краям доски: буквы у ближнего края
## (сторона белых), цифры у левого. Фигуры Label3D лежат плашмя над доской.
func _build_coordinates() -> void:
	var parent := Node3D.new()
	parent.name = "Coordinates"
	add_child(parent)
	for file in 8:
		var letter := String.chr(97 + file)
		_add_coord_label(parent, letter, Vector3((file - 3.5) * CELL, COORD_Y, 4.3 * CELL))
	for rank in 8:
		var num := str(8 - rank)
		_add_coord_label(parent, num, Vector3(-4.3 * CELL, COORD_Y, (rank - 3.5) * CELL))


func _add_coord_label(parent: Node3D, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = load(COORD_FONT)
	# font_size — разрешение растеризации глифов (крупнее = резче),
	# pixel_size — реальный размер на доске (эм ≈ 0.0128 м).
	label.font_size = 80
	label.pixel_size = 0.00016
	label.modulate = Color(0.98, 0.90, 0.72)
	label.outline_size = 6
	label.outline_modulate = Color(0.09, 0.05, 0.02, 0.9)
	label.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	label.position = pos
	label.no_depth_test = true
	label.render_priority = 5
	parent.add_child(label)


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
	for row in 8:
		for col in 8:
			var p = _logic.board[row][col]
			if p != null and p["color"] == _player_color and p["type"] != "king":
				_logic.board[row][col] = null


func _place_armies() -> void:
	for entry in _logic.get_all_pieces():
		_spawn_piece(entry["piece"]["type"], entry["piece"]["color"], entry["sq"])


## Свечи по бокам доски: тёплый антуражный свет, симметричный относительно
## разворота камеры — со стороны обоих игроков освещение одинаковое.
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
		# Подсвечник: основание, ножка, чаша.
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
		# Свеча: сужающийся корпус, расплавленный верх, потёки воска.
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
		# Фитиль и пламя: внешнее свечение плюс яркое ядро.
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


## Окружение 2D-сцены: деревянная столешница, каменный зал и стены замка.
func _build_room() -> void:
	var res: Dictionary = CastleRoom.build_2d(self, $Table as MeshInstance3D)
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
		_torch_lights[i].light_energy = 0.55 + 0.16 * t
		_torch_flames[i].scale = Vector3.ONE * (1.0 + 0.14 * t)


## Пересобирает 3D-фигуры по текущему состоянию логики (загрузка позиции, моды).
func _rebuild_pieces() -> void:
	for sq in _piece_nodes.keys():
		var n: Node3D = _piece_nodes[sq]
		if is_instance_valid(n):
			n.queue_free()
	_piece_nodes.clear()
	_deselect()
	_clear_children(_last_markers)
	_place_armies()


func _spawn_piece(piece_type: String, color: int, sq: Vector2i) -> Node3D:
	var dir := WHITE_DIR if color == Logic.WHITE else BLACK_DIR
	var suffix := "_white.glb" if color == Logic.WHITE else "_black.glb"
	var piece: Node3D = load(dir + piece_type + suffix).instantiate()
	piece.position = _square_to_world(sq)
	_mattify(piece)
	add_child(piece)
	# Наклейки и рисунок пользователя — на короля его стороны.
	if piece_type == "king" and color == _player_color:
		Stickers.apply(piece, GameState.equipped_stickers, GameState.sticker_placements)
		if not GameState.paint_empty:
			Stickers.apply_paint(piece, GameState.paint_texture)
	_piece_nodes[sq] = piece
	return piece


func _square_to_world(sq: Vector2i) -> Vector3:
	return Vector3((sq.x - 3.5) * CELL, PIECE_Y, (sq.y - 3.5) * CELL)

# Затемняет светлые клетки доски, чтобы белые фигуры не сливались.
func _darken_board() -> void:
	_darken_node(_board)


func _darken_node(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mesh := mi.mesh
			if mesh:
				for i in mesh.get_surface_count():
					var mat: Material = mesh.surface_get_material(i)
					if mat is StandardMaterial3D:
						var sm := (mat as StandardMaterial3D).duplicate()
						if sm.albedo_color.get_luminance() > 0.45:
							sm.albedo_color = Color(sm.albedo_color.r * 0.5, sm.albedo_color.g * 0.42, sm.albedo_color.b * 0.34, 1)
						mi.set_surface_override_material(i, sm)
		_darken_node(child)

# Убирает «блестящий» вид: делает материалы фигур матовыми.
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


# ---------------------------------------------------------------- интерфейс партии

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
	_update_style_hud()
	# Панель истории ходов отключена: пока не доработана.
	# Отмена хода доступна в меню паузы («Отменить ход»).
	# if GameState.mode != "online":
	# 	_history_panel = HistoryPanel.new()
	# 	_history_panel.bind(_logic)
	# 	_history_panel.history_changed.connect(_on_history_changed)
	# 	_history_panel.undo_requested.connect(_on_undo_requested)
	# 	layer.add_child(_history_panel)
	# 	var panel_bg := StyleBoxFlat.new()
	# 	panel_bg.bg_color = Color(0.06, 0.07, 0.11, 0.55)
	# 	panel_bg.set_corner_radius_all(10)
	# 	panel_bg.content_margin_left = 10.0
	# 	panel_bg.content_margin_right = 10.0
	# 	panel_bg.content_margin_top = 10.0
	# 	panel_bg.content_margin_bottom = 10.0
	# 	_history_panel.add_theme_stylebox_override("panel", panel_bg)
	# 	_history_panel.anchor_left = 1.0
	# 	_history_panel.anchor_right = 1.0
	# 	_history_panel.offset_left = -264.0
	# 	_history_panel.offset_right = -16.0
	# 	_history_panel.offset_top = 64.0
	# 	_history_panel.offset_bottom = -16.0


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


func _init_markers() -> void:
	_last_markers = Node3D.new()
	add_child(_last_markers)
	_status_markers = Node3D.new()
	add_child(_status_markers)
	_markers = Node3D.new()
	add_child(_markers)
	_mat_move = _marker_material(Color(0.25, 0.95, 0.50, 0.9))
	_mat_capture = _marker_material(Color(0.95, 0.30, 0.25, 0.85))
	_mat_selected = _marker_material(Color(1.0, 0.85, 0.25, 0.45))
	_mat_check = _marker_material(Color(1.0, 0.15, 0.15, 0.6))
	_mat_last = _marker_material(Color(0.95, 0.80, 0.30, 0.20))


func _marker_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _marker_pos(sq: Vector2i) -> Vector3:
	return Vector3((sq.x - 3.5) * CELL, MARKER_Y, (sq.y - 3.5) * CELL)


func _add_square_marker(parent: Node3D, sq: Vector2i, mat: Material, size: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, 0.0006, size)
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq)
	parent.add_child(mi)


func _add_dot_marker(parent: Node3D, sq: Vector2i, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.005
	mesh.bottom_radius = 0.005
	mesh.height = 0.0008
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq)
	parent.add_child(mi)


func _add_ring_marker(parent: Node3D, sq: Vector2i, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.0125
	mesh.outer_radius = 0.0165
	mesh.rings = 24
	mesh.ring_segments = 8
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _marker_pos(sq) + Vector3(0.0, 0.0018, 0.0)
	parent.add_child(mi)


# ---------------------------------------------------------------- ввод и выбор

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _busy or _game_over or _promotion_layer != null:
		return
	if _pause_layer != null and _pause_layer.visible:
		return
	var sq := _pick_square(mb.position)
	if sq == Vector2i(-1, -1):
		if _selected != Vector2i(-1, -1):
			_deselect()
		return
	_on_square_clicked(sq)


func _pick_square(mouse_pos: Vector2) -> Vector2i:
	var cam := $Camera3D as Camera3D
	var origin := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := (PIECE_Y - origin.y) / dir.y
	if t < 0.0:
		return Vector2i(-1, -1)
	var hit := origin + dir * t
	var half := CELL * 4.0
	if absf(hit.x) > half or absf(hit.z) > half:
		return Vector2i(-1, -1)
	var col := int(round(hit.x / CELL + 3.5))
	var row := int(round(hit.z / CELL + 3.5))
	if col < 0 or col > 7 or row < 0 or row > 7:
		return Vector2i(-1, -1)
	return Vector2i(col, row)


func _on_square_clicked(sq: Vector2i) -> void:
	if _selected != Vector2i(-1, -1):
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


func _select(sq: Vector2i) -> void:
	_selected = sq
	_legal_moves = _logic.get_legal_moves(sq)
	_clear_children(_markers)
	_add_square_marker(_markers, sq, _mat_selected, 0.037)
	var seen := {}
	for m in _legal_moves:
		var to: Vector2i = m["to"]
		if seen.has(to):
			continue
		seen[to] = true
		if not m["captures"].is_empty():
			_add_ring_marker(_markers, to, _mat_capture)
		else:
			if m["special"] == "castling":
				_add_square_marker(_markers, to, _mat_move, 0.032)
			_add_dot_marker(_markers, to, _mat_move)


func _deselect() -> void:
	_selected = Vector2i(-1, -1)
	_legal_moves = []
	_clear_children(_markers)


# ---------------------------------------------------------------- ход и анимация

func _do_move(move: Dictionary, dur: float = MOVE_TIME, send: bool = true) -> void:
	if _busy:
		return
	_busy = true
	_deselect()
	_clear_children(_last_markers)
	var from: Vector2i = move["from"]
	var to: Vector2i = move["to"]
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

	# Снятые фигуры уменьшаются и исчезают, пока идёт ход.
	for csq in move["captures"]:
		var cnode: Node3D = _piece_nodes.get(csq)
		if cnode == null:
			continue
		_piece_nodes.erase(csq)
		var ct := create_tween()
		ct.tween_interval(dur * 0.45)
		ct.tween_property(cnode, "scale", Vector3(0.01, 0.01, 0.01), dur * 0.35)
		ct.tween_callback(cnode.queue_free)

	# Ходящая фигура плавно едет на новую клетку.
	var node: Node3D = _piece_nodes.get(from)
	if node == null:
		push_error("Chesshosis: нет узла фигуры на клетке " + str(from))
		_busy = false
		return
	_piece_nodes.erase(from)
	_piece_nodes[to] = node
	var tw := create_tween()
	tw.tween_property(node, "position", _square_to_world(to), dur) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Ладья при рокировке.
	var rook_move = move["rook_move"]
	if rook_move != null:
		var rf: Vector2i = rook_move[0]
		var rt: Vector2i = rook_move[1]
		var rook: Node3D = _piece_nodes.get(rf)
		if rook != null:
			_piece_nodes.erase(rf)
			_piece_nodes[rt] = rook
			var rtw := create_tween()
			rtw.tween_property(rook, "position", _square_to_world(rt), dur) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_show_last_move(from, to)
	await tw.finished

	# Превращение: после прихода пешки меняем модель.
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
	_maybe_rotate_camera()
	_maybe_bot_turn()
	if _history_panel != null:
		_history_panel.refresh()


# ---------------------------------------------------------------- онлайн

func _on_move_received(data: Dictionary) -> void:
	var from_arr: Array = data.get("from", [])
	var to_arr: Array = data.get("to", [])
	if from_arr.size() < 2 or to_arr.size() < 2:
		return
	var from := Vector2i(int(from_arr[0]), int(from_arr[1]))
	var to := Vector2i(int(to_arr[0]), int(to_arr[1]))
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
	_maybe_rotate_camera()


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
	var back := Button.new()
	back.text = "В лобби"
	back.custom_minimum_size = Vector2(240, 44)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_to_menu)
	vbox.add_child(back)


func _to_menu() -> void:
	Net.close()
	GameState.mode = "local"
	Transitions.goto_scene("res://scenes/lobby.tscn")


# ---------------------------------------------------------------- камера

func _apply_camera(side: int, animate: bool) -> void:
	var cam := $Camera3D as Camera3D
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	var z := CAM_DIST * sin(CAM_TILT)
	var pos := Vector3(0.0, CAM_DIST * cos(CAM_TILT), z)
	var rot := Vector3(-PI / 2.0 + CAM_TILT, 0.0, 0.0)
	if side == Logic.BLACK:
		pos.z = -z
		rot.y = PI
	if not animate:
		cam.position = pos
		cam.rotation = rot
		return
	_cam_tween = create_tween()
	_cam_tween.tween_property(cam, "position", pos, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.parallel().tween_property(cam, "rotation", rot, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _maybe_rotate_camera() -> void:
	if GameState.mode != "local":
		return
	_apply_camera(_logic.side_to_move, true)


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


func _show_last_move(from: Vector2i, to: Vector2i) -> void:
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
		var ksq: Vector2i = _logic.get_king_square(side)
		if ksq != Vector2i(-1, -1):
			_add_square_marker(_status_markers, ksq, _mat_check, 0.038)
	if _game_over:
		text = "Партия окончена"
	_turn_label.text = text


# ---------------------------------------------------------------- конец партии

func _check_game_end() -> void:
	if _logic.last_result == Logic.RESULT_PLAYING or _game_over:
		return
	_game_over = true
	_record_bot_game_result()
	_last_analysis = GameAnalysis.analyze(_logic, _player_color)
	_build_result(_logic.last_result)


## Адаптивный бот в 2D подстраивает навык по результату партии; победа
## над ботом средней сложности открывает особые 2D-режимы.
func _record_bot_game_result() -> void:
	if _bot == null or GameState.mode != "bot":
		return
	var draw: bool = _logic.last_result != Logic.RESULT_CHECKMATE
	var player_won := false
	if not draw:
		player_won = Logic.opposite(_logic.side_to_move) == _player_color
	var adaptive: bool = GameState.bot_difficulty == "adaptive"
	if adaptive:
		GameState.record_bot_game(player_won, draw)
	if player_won and (adaptive or GameState.bot_difficulty == "medium"):
		GameState.unlock_special_modes()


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
