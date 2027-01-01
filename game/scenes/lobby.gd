extends Node3D
## Лобби: огромная доска 48×48 с невидимыми границами.
## Игрок — король, прыгающий чётко на одну клетку (WASD / стрелки).
## Камера закреплена за плечом короля (вид от третьего лица); мышь вращает
## вокруг него (курсор скрыт), колесо — масштаб.

const CELL := 1.0
const COLS := 48
const ROWS := 48
const CELL_H := 0.12            # толщина клетки
const KING_HEIGHT := 0.65       # высота короля-игрока в лобби (вполовину от прежней 1.3)
const HOP_TIME := 0.32          # длительность прыжка на клетку, сек (вдвое медленнее)
const HOP_HEIGHT := 0.35        # высота прыжка
const CAM_DIST := 3.0           # камера за плечом пешки, третье лицо
const CAM_MIN_DIST := 1.6
const CAM_MAX_DIST := 5.5
const CAM_TILT := deg_to_rad(72.0)  # наклон от вертикали: чуть сверху, не вид с высоты
const CAM_MIN_TILT := deg_to_rad(45.0)
const CAM_MAX_TILT := deg_to_rad(86.0)
const CAM_ORBIT_SENS := 0.008
const CAM_SHOULDER := 0.42      # сдвиг камеры вправо, к плечу пешки
const CAM_LOOK_AHEAD := 2.2     # смотрим вперёд мимо пешки
const CAM_LOOK_UP := 0.45       # точка взгляда на уровне головы пешки
## Кружки-площадки: их верх — уровень, на котором стоит пешка (не утопает).
const PAD_THICKNESS := 0.03
const PORTAL_PAD_Y := 0.05
const BUILDING_PAD_Y := 0.14

const LIGHT_SQ := Color(0.84, 0.72, 0.54)
const DARK_SQ := Color(0.33, 0.20, 0.11)
const FRAME_COL := Color(0.16, 0.11, 0.08)
const BASE_COL := Color(0.10, 0.07, 0.05)

const KING_PATH_WHITE := "res://assets/models/white/king_white.glb"
const KING_PATH_BLACK := "res://assets/models/black/king_black.glb"

## Лавка-магазин 3×2 клетки: занимает клетки (26..27, 25..27), центр (3.0, 2.5).
## В Sculta перед (+Y) экспортируется в Godot -Z, поэтому при rot_y = +PI/2
## дверь смотрит на запад (-X) — к спавну и центру доски. Крыша — отдельная
## модель: снаружи непрозрачная, когда пешка встала на кружок внутри — прозрачная.
const SHOP_BODY_PATH := "res://assets/models/lobby/shop_body.glb"
const SHOP_ROOF_PATH := "res://assets/models/lobby/shop_roof.glb"
const MERCHANT_PATH := "res://assets/models/red/pawn_red.glb"
const SHOP_CENTER := Vector3(3.0, 0.0, 2.5)
const SHOP_ROT_Y := PI / 2.0
## Верх прилавка 886 мм; торговец сидит на прилавке по центру (локальный z=+0.08).
const SHOP_MERCHANT_POS := Vector3(0.0, 0.886, 0.08)
const SHOP_MERCHANT_HEIGHT := 0.65
## Кружок-площадка посреди дверного проёма (клетка (26,26)) — как у порталов.
const SHOP_PAD_CELL := Vector2i(26, 26)
const SHOP_INSIDE_CELLS := [Vector2i(26, 26)]
## Клетка снаружи прямо перед дверью: вход и выход только через неё.
const SHOP_DOOR_OUTSIDE := Vector2i(25, 26)
## Занятые лавкой клетки с коллизией (стены, полки, прилавок): зайти туда
## нельзя, и в саму лавку можно попасть только через дверь.
const SHOP_BLOCKED_CELLS := [
	Vector2i(26, 25), Vector2i(27, 25), Vector2i(27, 26),
	Vector2i(26, 27), Vector2i(27, 27),
]
const SHOP_ROOF_OPAQUE := 1.0
const SHOP_ROOF_CLEAR := 0.08
const SHOP_ROOF_FADE := 0.3
const MERCHANT_COLOR := Color(0.72, 0.16, 0.12)
## Хранитель 2D-портала: фиолетовая пешка в шляпе волшебника стоит рядом
## с порталом (21,23) и спрашивает, куда отправить игрока.
const GUIDE_PATH := "res://assets/models/red/pawn_red.glb"
const GUIDE_CELL := Vector2i(20, 23)
const GUIDE_COLOR := Color(0.56, 0.22, 0.86)
const GUIDE_HEIGHT := 0.85
const GUIDE_HAT_COLOR := Color(0.24, 0.10, 0.46)
const GUIDE_HAT_BAND := Color(0.95, 0.78, 0.28)
## Гардероб 3×2 клетки: занимает клетки (16..17 × 25..27), центр (-7.0, 2.5).
## Сдвинут вбок (на запад) от 2D-портала (21,23), чтобы не стоять под ним.
## В Sculta фасад (+Y) экспортируется в Godot -Z, поэтому при rot_y = -PI/2
## дверь смотрит на восток (+X) — к спавну и кружку. Крыша — отдельная
## модель: снаружи непрозрачная, когда пешка встала на кружок — прозрачная.
const WARDROBE_BODY_PATH := "res://assets/models/lobby/wardrobe.glb"
const WARDROBE_ROOF_PATH := "res://assets/models/lobby/wardrobe_roof.glb"
const WARDROBE_CENTER := Vector3(-7.0, 0.0, 2.5)
const WARDROBE_ROT_Y := -PI / 2.0
## Кружок-площадка в дверном проёме (клетка (17,26)) — как у лавки.
const WARDROBE_CELL := Vector2i(17, 26)
const WARDROBE_INSIDE_CELLS := [Vector2i(17, 26)]
## Клетка снаружи прямо перед дверью: вход и выход только через неё.
const WARDROBE_DOOR_OUTSIDE := Vector2i(18, 26)
## Занятые гардеробом клетки с коллизией (стены и мебель): внутрь — только
## через дверь, на кружок в проёме.
const WARDROBE_BLOCKED_CELLS := [
	Vector2i(16, 25), Vector2i(16, 26), Vector2i(16, 27),
	Vector2i(17, 25), Vector2i(17, 27),
]
const WARDROBE_ROOF_OPAQUE := 1.0
const WARDROBE_ROOF_CLEAR := 0.08
const WARDROBE_ROOF_FADE := 0.3
const WARDROBE_COLOR := Color(0.62, 0.40, 1.0)
## Город вокруг площади: улицы, дома и NPC-фигуры (примитивная версия).
const CITY_STREET_Z := [-8.0, 10.0]      # центры горизонтальных улиц (2 клетки)
const CITY_STREET_X := [-12.0, 12.0]     # центры вертикальных улиц (2 клетки)
const CITY_STREET_Y := 0.005             # верх улицы чуть выше клеток доски
const CITY_BODY_COLORS := [
	Color(0.78, 0.62, 0.45), Color(0.72, 0.50, 0.38), Color(0.64, 0.60, 0.64),
	Color(0.80, 0.72, 0.55), Color(0.62, 0.46, 0.36), Color(0.70, 0.66, 0.58),
]
const CITY_ROOF_COLORS := [
	Color(0.44, 0.20, 0.15), Color(0.32, 0.24, 0.22), Color(0.24, 0.30, 0.36),
	Color(0.40, 0.26, 0.18),
]
## Дома: [cx, cy, w, d, h] — левый верхний угол в клетках, размер и высота.
const CITY_BUILDINGS := [
	[2, 2, 4, 4, 3.2], [7, 1, 3, 3, 2.6], [2, 9, 4, 3, 2.9], [7, 7, 3, 4, 3.6],
	[14, 2, 5, 4, 3.4], [21, 1, 4, 3, 2.8], [27, 2, 5, 4, 4.0],
	[38, 2, 4, 4, 3.3], [43, 1, 3, 3, 2.5], [38, 9, 4, 3, 3.0], [43, 8, 3, 4, 3.7],
	[14, 18, 4, 3, 2.6], [29, 18, 4, 3, 2.8],
	[2, 18, 4, 4, 3.0], [7, 18, 3, 3, 2.4], [2, 25, 4, 4, 3.4], [7, 25, 3, 4, 2.9],
	[38, 18, 4, 4, 3.1], [43, 18, 3, 3, 2.6], [38, 25, 4, 4, 3.5], [43, 25, 3, 4, 2.8],
	[2, 37, 4, 4, 3.0], [8, 37, 3, 4, 3.4], [14, 38, 5, 4, 3.8], [21, 37, 4, 3, 2.9],
	[27, 38, 5, 4, 3.5], [38, 37, 4, 4, 3.2], [43, 38, 3, 3, 2.7],
]
## Замок в городе (модель Sculta): стоит на месте трёх домов в северной
## части площади, ворота смотрят на площадь (+Z). Клетки 16..30 × 6..14.
const CASTLE_PATH := "res://assets/models/lobby/castle.glb"
const CASTLE_CENTER := Vector3(-0.5, 0.0, -13.5)
const CASTLE_ROT_Y := PI
const CASTLE_SCALE := Vector3(0.7071, 0.8, 0.7071)
const CASTLE_GROUND_Y := 0.02
## Внутренние клетки комнат замка (в них ходят/сидят персонажи).
const CASTLE_ROOM_CELLS := [
	# Тронный зал.
	Vector2i(21, 8), Vector2i(22, 8), Vector2i(23, 8), Vector2i(24, 8), Vector2i(25, 8),
	Vector2i(21, 9), Vector2i(22, 9), Vector2i(23, 9), Vector2i(24, 9), Vector2i(25, 9),
	# Прихожая и проход к воротам.
	Vector2i(21, 10), Vector2i(22, 10), Vector2i(23, 10), Vector2i(24, 10), Vector2i(25, 10),
	Vector2i(21, 11), Vector2i(22, 11), Vector2i(23, 11), Vector2i(24, 11), Vector2i(25, 11),
	Vector2i(21, 12), Vector2i(22, 12), Vector2i(23, 12), Vector2i(24, 12), Vector2i(25, 12),
	Vector2i(23, 13),
	# Комната принцессы.
	Vector2i(17, 11), Vector2i(18, 11), Vector2i(19, 11),
	Vector2i(17, 12), Vector2i(18, 12), Vector2i(19, 12),
	# Комната прислуги.
	Vector2i(17, 8), Vector2i(18, 8), Vector2i(19, 8),
	Vector2i(17, 9), Vector2i(18, 9), Vector2i(19, 9),
	# Комната стражи.
	Vector2i(27, 11), Vector2i(28, 11), Vector2i(29, 11),
	Vector2i(27, 12), Vector2i(28, 12), Vector2i(29, 12),
	# Кладовая.
	Vector2i(27, 8), Vector2i(28, 8), Vector2i(29, 8),
	Vector2i(27, 9), Vector2i(28, 9), Vector2i(29, 9),
]
## Стены, башни и выступы замка — клетки с коллизией (игрок и уличные NPC
## не проходят сквозь замок; внутренние персонажи ходят отдельно).
const CASTLE_BLOCKED_CELLS := [
	Vector2i(16, 6), Vector2i(17, 6), Vector2i(29, 6), Vector2i(30, 6), Vector2i(16, 7),
	Vector2i(17, 7), Vector2i(18, 7), Vector2i(19, 7), Vector2i(20, 7), Vector2i(21, 7),
	Vector2i(22, 7), Vector2i(23, 7), Vector2i(24, 7), Vector2i(25, 7), Vector2i(26, 7),
	Vector2i(27, 7), Vector2i(28, 7), Vector2i(29, 7), Vector2i(30, 7), Vector2i(16, 8),
	Vector2i(20, 8), Vector2i(26, 8), Vector2i(30, 8), Vector2i(16, 9), Vector2i(20, 9),
	Vector2i(26, 9), Vector2i(30, 9), Vector2i(16, 10), Vector2i(17, 10),
	Vector2i(18, 10), Vector2i(19, 10), Vector2i(20, 10), Vector2i(26, 10),
	Vector2i(27, 10), Vector2i(28, 10), Vector2i(29, 10), Vector2i(30, 10),
	Vector2i(16, 11), Vector2i(20, 11), Vector2i(26, 11), Vector2i(30, 11),
	Vector2i(16, 12), Vector2i(20, 12), Vector2i(26, 12), Vector2i(30, 12),
	Vector2i(16, 13), Vector2i(17, 13), Vector2i(18, 13), Vector2i(19, 13),
	Vector2i(20, 13), Vector2i(21, 13), Vector2i(22, 13), Vector2i(24, 13),
	Vector2i(25, 13), Vector2i(26, 13), Vector2i(27, 13), Vector2i(28, 13),
	Vector2i(29, 13), Vector2i(30, 13), Vector2i(16, 14), Vector2i(17, 14),
	Vector2i(21, 14), Vector2i(22, 14), Vector2i(24, 14), Vector2i(25, 14),
	Vector2i(29, 14), Vector2i(30, 14),
]
## Время одного прыжка NPC на соседнюю клетку — одинаковое для всех.
const CITY_NPC_HOP_TIME := 0.5
## NPC-фигуры на улицах: тип, цвет, пауза на клетке (мин/макс, с), высота прыжка, рост.
## Разница в «скорости» — только в том, сколько фигура отдыхает на клетке.
const CITY_NPC_SPECS := [
	{"type": "knight", "color": "white", "pause_min": 0.0, "pause_max": 0.1, "hop": 0.34, "height": 0.62},
	{"type": "knight", "color": "black", "pause_min": 0.1, "pause_max": 0.3, "hop": 0.30, "height": 0.62},
	{"type": "pawn", "color": "white", "pause_min": 0.25, "pause_max": 0.6, "hop": 0.16, "height": 0.5},
	{"type": "pawn", "color": "black", "pause_min": 0.6, "pause_max": 1.5, "hop": 0.14, "height": 0.5},
	{"type": "bishop", "color": "white", "pause_min": 0.35, "pause_max": 0.9, "hop": 0.22, "height": 0.58},
	{"type": "rook", "color": "black", "pause_min": 0.5, "pause_max": 1.2, "hop": 0.12, "height": 0.56},
]
## Клетки улиц (по 2 в ширину): по ним NPC выбирают старт.
const CITY_STREET_ROWS := [15, 16, 33, 34]
const CITY_STREET_COLS := [11, 12, 35, 36]
## Смена дня и ночи: полный цикл в секундах и стартовая фаза (0 — полдень).
const DAY_NIGHT_CYCLE := 120.0
const DAY_NIGHT_START := 0.12
## Плитка наклейки в меню: квадратный блок с картинкой.
const STICKER_TILE_SIZE := 80.0
const STICKER_ROTATE_STEP := 15.0
const PREVIEW_DRAG_SENS := 0.012
## Палитра и толщина кисти для рисования прямо по пешке.
## Первые 8 цветов — базовые, дальше — расширенная палитра оттенков.
const BRUSH_COLORS := [
	Color(0.92, 0.16, 0.22),
	Color(0.98, 0.62, 0.10),
	Color(0.98, 0.90, 0.20),
	Color(0.22, 0.78, 0.30),
	Color(0.16, 0.62, 0.96),
	Color(0.62, 0.36, 0.96),
	Color(0.98, 0.42, 0.72),
	Color(0.10, 0.10, 0.14),
	Color(0.97, 0.97, 0.97),
	Color(0.68, 0.70, 0.75),
	Color(0.34, 0.36, 0.42),
	Color(0.48, 0.29, 0.16),
	Color(0.86, 0.72, 0.52),
	Color(0.95, 0.72, 0.18),
	Color(0.62, 0.86, 0.20),
	Color(0.35, 0.92, 0.68),
	Color(0.08, 0.62, 0.62),
	Color(0.18, 0.85, 0.92),
	Color(0.48, 0.74, 1.00),
	Color(0.16, 0.23, 0.58),
	Color(0.42, 0.18, 0.72),
	Color(0.80, 0.15, 0.62),
	Color(0.45, 0.08, 0.12),
	Color(0.44, 0.48, 0.18),
]
const BRUSH_PALETTE_COLUMNS := 8
const BRUSH_RADIUS_MIN := 3.0
const BRUSH_RADIUS_MAX := 48.0
const BRUSH_RADIUS_STEP := 1.0

var _player: Node3D
var _camera: Camera3D
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_yaw := 0.0                 # орбита вокруг пешки (0 — камера с +Z)
var _cam_tilt := CAM_TILT           # наклон от вертикали
var _cam_dist := CAM_DIST
var _mouse_captured := false        # курсор скрыт, мышь вращает камеру сама

## Стартовая клетка: на 3 клетки по Y от портала «3D бот» (23,23) → (23,26).
var _cell := Vector2i(COLS / 2 - 1, ROWS / 2 - 1 + 3)
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _hop_t := 1.0

## Телепорты: три светящихся маркера рядом с клеткой спавна (23,23).
## При посадке пешки на клетку маркера — переход в выбранный режим.
var _teleport_markers := []
var _teleporting := false

## Крыша лавки: материалы дублируются, чтобы плавно менять альфу.
var _shop_roof: Node3D
var _shop_roof_mats: Array[StandardMaterial3D] = []
var _shop_roof_meshes: Array[MeshInstance3D] = []
var _shop_roof_alpha := SHOP_ROOF_OPAQUE
var _shop_label: Label3D
var _shop_merchant_label: Label3D
var _shop_at_pad := false

## Крыша гардероба: тоже отдельная модель с плавной альфой.
var _wardrobe_roof: Node3D
var _wardrobe_roof_mats: Array[StandardMaterial3D] = []
var _wardrobe_roof_meshes: Array[MeshInstance3D] = []
var _wardrobe_roof_alpha := WARDROBE_ROOF_OPAQUE
var _wardrobe_label: Label3D

## Подсказка «Пробел — ...» на интерактивных точках и диалог торговца.
var _interact_prompt: Label
var _merchant_dialog: PanelContainer
var _merchant_title: Label
var _merchant_body: Label
var _merchant_btn_trade: Button
var _merchant_btn_talk: Button
var _merchant_btn_close: Button
var _merchant_btn_back: Button
var _merchant_btn_buy: Button
var _merchant_open := false
## Диалог хранителя 2D-портала: выбор обычного 2D или особых режимов.
var _guide_dialog: PanelContainer
var _guide_title: Label
var _guide_body: Label
var _guide_btn_classic: Button
var _guide_btn_modifiers: Button
var _guide_btn_events: Button
var _guide_btn_close: Button
var _guide_open := false
## Хранитель стоит на этой клетке: диалог открывается при входе пешки на клетку.
var _guide_at := false
## Индекс маркера-портала под пешкой (-1 — не на портале) и флаг гардероба.
var _portal_at := -1
var _wardrobe_open := false
## Меню по Escape: настройки, возврат в главное меню, выход.
var _pause_open := false
var _pause_layer: CanvasLayer
var _pause_panel: PanelContainer
var _pause_settings_overlay: Control

## Пешка игрока (GLB), гардероб и его меню со 3D-превью наклеек.
var _player_pawn: Node3D
var _sticker_panel: PanelContainer
var _sticker_backdrop: ColorRect
var _sticker_buttons: Dictionary = {}
var _sticker_grid: GridContainer
var _sticker_placement_box: VBoxContainer
var _sticker_placement_hint: Label
var _remove_sticker_button: Button
var _sticker_mode := "sticker"
var _sticker_mode_buttons: Dictionary = {}
var _brush_box: VBoxContainer
var _brush_color := BRUSH_COLORS[0]
var _brush_radius := 17.0
var _brush_color_buttons: Dictionary = {}
var _brush_size_slider: HSlider
var _brush_size_label: Label
var _selected_sticker := ""
var _wardrobe_at_pad := false
var _sticker_preview_container: SubViewportContainer
var _sticker_viewport: SubViewport
var _preview_pivot: Node3D
var _preview_pawn: Node3D
var _preview_dragging := false

## Город: NPC-фигуры и клетки, занятые домами.
var _npcs: Array = []
var _city_blocked: Array[Vector2i] = []
## Замок: модель, персонажи внутри и ночные огни.
var _castle_root: Node3D
var _castle_npcs: Array = []
var _castle_king: Node3D
var _castle_lights: Array[OmniLight3D] = []
var _castle_glass_mat: StandardMaterial3D
## Клетки-препятствия для маршрутов NPC (дома + лавка/гардероб/порталы).
var _city_solid: Dictionary = {}
var _city_rng := RandomNumberGenerator.new()
## День и ночь: светила, небо и фонари.
var _day_night_t := DAY_NIGHT_START
var _sun: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _world_env: Environment
var _sky_mat: ProceduralSkyMaterial
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_head_mat: StandardMaterial3D

var _hover_following := false
var _hover_origin: Dictionary = {}
var _placement_dirty := false
## Наклейка закреплена кликом: стоит на месте и не следует за мышью,
## пока пользователь снова не выберет её плитку.
var _sticker_pinned := false
var _painting := false
var _paint_last_u := -1.0
var _paint_last_v := 0.0


func _ready() -> void:
	GameState.stickers_changed.connect(_on_stickers_changed)
	GameState.paint_changed.connect(_on_paint_changed)
	_build_board()
	_build_player()
	_build_camera()
	_build_lights()
	_build_city()
	_build_hud()
	_create_teleport_markers()
	_build_portal_guide()
	_build_shop()
	_build_wardrobe()
	_player.global_position = _cell_stand_pos(_cell)
	_player.rotation.y = PI  # пешка смотрит вперёд, спиной к камере
	_cam_pos = _player.global_position + _cam_offset()
	_cam_look = _cam_look_target()
	_camera.global_position = _cam_pos
	_camera.look_at(_cam_look, Vector3.UP)
	_update_mouse_capture()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Курсор скрыт и вращает камеру, пока открыт не диалог/гардероб/меню и не
## уходим в другую сцену. В меню гардероба, диалоге торговца и по Escape курсор виден.
func _update_mouse_capture() -> void:
	_set_mouse_captured(not _merchant_open and not _guide_open \
		and not _wardrobe_open and not _teleporting and not _pause_open)


func _set_mouse_captured(capture: bool) -> void:
	_mouse_captured = capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _cell_center(c: Vector2i) -> Vector3:
	return Vector3(
		(c.x - (COLS - 1) * 0.5) * CELL,
		0.0,
		(c.y - (ROWS - 1) * 0.5) * CELL)


## Верх кружка-площадки в клетке (0 — обычная клетка доски).
func _cell_pad_top(cell: Vector2i) -> float:
	if cell == SHOP_PAD_CELL or cell == WARDROBE_CELL:
		return BUILDING_PAD_Y + PAD_THICKNESS * 0.5
	for m in _teleport_markers:
		if m["cell"] == cell:
			return PORTAL_PAD_Y + PAD_THICKNESS * 0.5
	return 0.0


## Точка, где пешка стоит в клетке: на кружке — на его верхней грани.
func _cell_stand_pos(cell: Vector2i) -> Vector3:
	var pos := _cell_center(cell)
	pos.y = _cell_pad_top(cell)
	return pos


func _process(delta: float) -> void:
	if _pause_open:
		return
	_step_player(delta)
	_follow_camera(delta)
	_update_shop_roof(delta)
	_update_wardrobe_roof(delta)
	_update_city_npcs(delta)
	_update_castle_npcs(delta)
	_update_day_night(delta)


# ------------------------------------------------------------------ движение

func _step_player(delta: float) -> void:
	if _teleporting:
		return

	if _hop_t < 1.0:
		_hop_t = min(_hop_t + delta / HOP_TIME, 1.0)
		var pos := _hop_from.lerp(_hop_to, _hop_t)
		pos.y += sin(PI * _hop_t) * HOP_HEIGHT
		_player.global_position = pos
		if _hop_t >= 1.0:
			_cell = Vector2i(
				roundi(_hop_to.x / CELL + (COLS - 1) * 0.5),
				roundi(_hop_to.z / CELL + (ROWS - 1) * 0.5))
			_check_teleport()
			_check_shop()
			_check_wardrobe()
			_check_guide()
		return

	# Экранное направление: W — вверх (от камеры), D — вправо по экрану.
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if dir.length() < 0.01:
		return
	var step := _screen_dir_to_step(dir)
	if step == Vector2i.ZERO:
		return

	var target := _cell + step
	# Невидимая стена: за пределы доски не выходим.
	target.x = clampi(target.x, 0, COLS - 1)
	target.y = clampi(target.y, 0, ROWS - 1)
	if target == _cell:
		return
	# Стены и мебель лавки: коллизия по клеткам, внутрь — только через дверь.
	if not _can_step_to(target):
		return

	_hop_from = _cell_stand_pos(_cell)
	_hop_to = _cell_stand_pos(target)
	_hop_t = 0.0
	_player.rotation.y = atan2(float(step.x), float(step.y))


## Экранное направление (x вправо, y вниз) → шаг по клеткам с учётом
## поворота камеры вокруг пешки.
func _screen_dir_to_step(dir: Vector2) -> Vector2i:
	var v := dir.normalized().rotated(-_cam_yaw)
	return Vector2i(roundi(v.x), roundi(v.y))


# ------------------------------------------------------------------- камера

func _cam_offset() -> Vector3:
	var horiz := sin(_cam_tilt) * _cam_dist
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	return Vector3(
		sin(_cam_yaw) * horiz,
		cos(_cam_tilt) * _cam_dist,
		cos(_cam_yaw) * horiz) + right * CAM_SHOULDER


## Позиция, за которой следует камера: высота — уровень пола под пешкой,
## без дуги прыжка, чтобы камера не подпрыгивала вместе с пешкой.
func _cam_focus_pos() -> Vector3:
	var pos := _player.global_position
	if _hop_t < 1.0:
		pos.y = lerpf(_hop_from.y, _hop_to.y, _hop_t)
	return pos


func _cam_look_target() -> Vector3:
	var forward := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	return _cam_focus_pos() \
		+ forward * CAM_LOOK_AHEAD \
		+ Vector3.UP * CAM_LOOK_UP \
		+ right * CAM_SHOULDER


func _follow_camera(delta: float) -> void:
	var desired := _cam_focus_pos() + _cam_offset()
	var look := _cam_look_target()
	var t := 1.0 - exp(-6.0 * delta)
	_cam_pos = _cam_pos.lerp(desired, t)
	_cam_look = _cam_look.lerp(look, t)
	_camera.global_position = _cam_pos
	_camera.look_at(_cam_look, Vector3.UP)


# --------------------------------------------------------------------- доска

func _build_board() -> void:
	var board := Node3D.new()
	board.name = "Board"
	add_child(board)

	# Клетки 48×48: два MultiMesh (светлые и тёмные) — 2 вызова отрисовки.
	# ВАЖНО: instance_count выставляется один раз ПОСЛЕ сбора трансформов,
	# иначе буфер трансформов обнуляется и доска не рисуется.
	for dark in [false, true]:
		var transforms: Array[Transform3D] = []
		for i in COLS:
			for j in ROWS:
				if ((i + j) % 2 == 0) != dark:
					continue
				transforms.append(Transform3D(Basis(), Vector3(
					(i - (COLS - 1) * 0.5) * CELL,
					-CELL_H * 0.5,
					(j - (ROWS - 1) * 0.5) * CELL)))

		var bm := BoxMesh.new()
		bm.size = Vector3(CELL * 0.97, CELL_H, CELL * 0.97)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = DARK_SQ if dark else LIGHT_SQ
		mat.roughness = 0.55
		bm.material = mat

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bm
		mm.instance_count = transforms.size()
		for k in transforms.size():
			mm.set_instance_transform(k, transforms[k])

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		board.add_child(mmi)

	# Рамка вокруг доски.
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = FRAME_COL
	frame_mat.roughness = 0.7
	var fw := COLS * CELL + 0.5
	var fh := ROWS * CELL + 0.5
	for spec in [
		[Vector3(0, -CELL_H * 0.5, -fh * 0.5 + 0.1), Vector3(fw, CELL_H, 0.4)],
		[Vector3(0, -CELL_H * 0.5, fh * 0.5 - 0.1), Vector3(fw, CELL_H, 0.4)],
		[Vector3(-fw * 0.5 + 0.1, -CELL_H * 0.5, 0), Vector3(0.4, CELL_H, fh)],
		[Vector3(fw * 0.5 - 0.1, -CELL_H * 0.5, 0), Vector3(0.4, CELL_H, fh)],
	]:
		var bar := MeshInstance3D.new()
		var bar_bm := BoxMesh.new()
		bar_bm.size = spec[1]
		bar.mesh = bar_bm
		bar.material_override = frame_mat
		bar.position = spec[0]
		board.add_child(bar)

	# Тёмное основание под доской.
	var base := MeshInstance3D.new()
	var base_bm := BoxMesh.new()
	base_bm.size = Vector3(fw + 0.4, 0.3, fh + 0.4)
	base.mesh = base_bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = BASE_COL
	base_mat.roughness = 0.9
	base.material_override = base_mat
	base.position = Vector3(0, -CELL_H - 0.15, 0)
	board.add_child(base)


# -------------------------------------------------------------------- король

## Модель короля по цвету фигур выбранного аккаунта.
func _king_model_path() -> String:
	return KING_PATH_BLACK if GameState.player_color() == "black" else KING_PATH_WHITE


func _build_player() -> void:
	_player = Node3D.new()
	_player.name = "Player"
	add_child(_player)

	var pawn: Node3D = load(_king_model_path()).instantiate()
	_player.add_child(pawn)
	# Габариты считаем уже в дереве — иначе global_transform недоступен.
	var aabb := _content_aabb(pawn)
	if aabb.size.y > 0.0001:
		var s := KING_HEIGHT / aabb.size.y
		pawn.scale = Vector3(s, s, s)
		# Центр короля по X/Z ставим в центр клетки, основание — на уровень доски.
		pawn.position = Vector3(
			-aabb.get_center().x * s,
			-aabb.position.y * s,
			-aabb.get_center().z * s)
	_player.position = Vector3(0.0, 0.0, 0.0)
	_player_pawn = pawn
	_apply_pawn_layers(_player_pawn)


func _content_aabb(root: Node3D) -> AABB:
	var pts: PackedVector3Array = []
	_gather_points(root, root, pts)
	if pts.is_empty():
		return AABB()
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)


func _gather_points(node: Node3D, root: Node3D, pts: PackedVector3Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var rel := root.global_transform.affine_inverse() * mi.global_transform
			var a := mi.mesh.get_aabb()
			for i in 8:
				var corner := a.position + Vector3(
					1.0 if i & 1 else 0.0,
					1.0 if i & 2 else 0.0,
					1.0 if i & 4 else 0.0) * a.size
				pts.append(rel * corner)
	for child in node.get_children():
		if child is Node3D:
			_gather_points(child, root, pts)


# ------------------------------------------------------- камера и свет

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 45.0
	_camera.current = true
	add_child(_camera)
	# Стартовая позиция: за плечом пешки, чуть сверху.
	_camera.global_position = _player.global_position + _cam_offset()
	_camera.look_at(_cam_look_target(), Vector3.UP)


func _build_lights() -> void:
	# Тёплый «закатный» свет сверху-сбоку — как в основной 3D-сцене.
	var sun := DirectionalLight3D.new()
	sun.name = "OverheadLight"
	sun.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
	sun.position = Vector3(0, 4.0, 0)
	sun.light_color = Color(1.0, 0.80, 0.58)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 1.2
	add_child(sun)
	_sun = sun

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation_degrees = Vector3(-35.0, -140.0, 0.0)
	fill.position = Vector3(-2.0, 2.0, -2.0)
	fill.light_color = Color(0.48, 0.62, 1.0)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)
	_fill_light = fill

	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.07, 0.10, 0.24)
	sky_mat.sky_horizon_color = Color(0.78, 0.46, 0.30)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.035, 0.03, 0.05)
	sky_mat.ground_horizon_color = Color(0.55, 0.34, 0.26)
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.08
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.ambient_light_sky_contribution = 0.8
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = 2
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.05
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.ssao_radius = 0.8
	env.ssao_detail = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.38, 0.34)
	env.fog_density = 0.012
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_world_env = env
	_sky_mat = sky_mat
	_apply_day_night(_day_night_t)


# ---------------------------------------------------------------------- HUD

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	var hint := Label.new()
	hint.text = "WASD / стрелки — прыгать по клеткам · мышь — вращать камеру · колесо — масштаб · Esc — меню"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0, 0.95))
	hint.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.9))
	hint.add_theme_constant_override("outline_size", 5)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 16
	hint.offset_right = 1100
	hint.offset_top = -44
	hint.offset_bottom = -12
	layer.add_child(hint)

	_build_sticker_panel(layer)
	_build_merchant_ui(layer)
	_build_guide_ui(layer)


## Меню по Escape: «Настройки», «Вернуться в главное меню», «Выход».
## Строится при первом открытии, как пауза в 3D-партии.
func _set_pause_open(open: bool) -> void:
	if open == _pause_open:
		return
	if open and (_merchant_open or _guide_open or _wardrobe_open or _teleporting):
		return
	_pause_open = open
	if open:
		if _pause_layer == null:
			_build_pause_menu()
		_pause_layer.visible = true
	else:
		_close_pause_settings()
		if _pause_layer != null:
			_pause_layer.visible = false
	_update_mouse_capture()


func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenu"
	_pause_layer.layer = 20
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_pause_dim_click)
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.110, 0.215, 0.98)
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.913, 0.271, 0.376)
	sb.shadow_size = 10.0
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.set_content_margin_all(24.0)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	_pause_panel = panel
	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := Label.new()
	title.name = "Title"
	title.text = "Меню"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)
	var settings_btn := _pause_button("Настройки", _open_pause_settings)
	settings_btn.name = "SettingsButton"
	vbox.add_child(settings_btn)
	var menu_btn := _pause_button("Вернуться в главное меню", _on_pause_main_menu_pressed)
	menu_btn.name = "MainMenuButton"
	vbox.add_child(menu_btn)
	var exit_btn := _pause_button("Выход", _on_pause_exit_pressed)
	exit_btn.name = "ExitButton"
	vbox.add_child(exit_btn)


func _pause_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 44)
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


func _on_pause_dim_click(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if _pause_settings_overlay != null:
			_close_pause_settings()
		else:
			_set_pause_open(false)


func _open_pause_settings() -> void:
	if _pause_settings_overlay != null:
		return
	if _pause_panel != null:
		_pause_panel.visible = false
	var cc := CenterContainer.new()
	cc.name = "PauseSettingsOverlay"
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
	lbl.name = "SettingsLabel"
	lbl.text = "Настройки в разработке"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	vbox.add_child(lbl)
	var close := _pause_button("Закрыть", _close_pause_settings)
	close.name = "SettingsCloseButton"
	vbox.add_child(close)
	cc.add_child(panel)
	_pause_settings_overlay = cc


func _close_pause_settings() -> void:
	if _pause_settings_overlay != null:
		_pause_settings_overlay.queue_free()
		_pause_settings_overlay = null
	if _pause_panel != null:
		_pause_panel.visible = true


func _on_pause_main_menu_pressed() -> void:
	_set_pause_open(false)
	_on_back_pressed()


func _on_pause_exit_pressed() -> void:
	_set_mouse_captured(false)
	get_tree().quit()


## Подсказка «Пробел — поговорить с торговцем» и модалка выбора «Торговля/Диалог».
func _build_merchant_ui(layer: CanvasLayer) -> void:
	var prompt := Label.new()
	prompt.name = "MerchantPrompt"
	prompt.text = "Пробел — поговорить с торговцем"
	prompt.add_theme_font_size_override("font_size", 18)
	prompt.add_theme_color_override("font_color", Color(1.0, 0.93, 0.75, 0.95))
	prompt.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.9))
	prompt.add_theme_constant_override("outline_size", 6)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -240.0
	prompt.offset_right = 240.0
	prompt.offset_top = -96.0
	prompt.offset_bottom = -64.0
	prompt.visible = false
	layer.add_child(prompt)
	_interact_prompt = prompt

	var dialog := PanelContainer.new()
	dialog.name = "MerchantDialog"
	dialog.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.07, 0.05, 0.92)
	style.set_corner_radius_all(16)
	style.set_border_width_all(2)
	style.border_color = Color(0.85, 0.60, 0.22, 0.85)
	style.set_content_margin_all(20)
	dialog.add_theme_stylebox_override("panel", style)
	dialog.set_anchors_preset(Control.PRESET_CENTER)
	dialog.custom_minimum_size = Vector2(420, 0)
	dialog.offset_left = -210.0
	dialog.offset_right = 210.0
	dialog.offset_top = -140.0
	dialog.offset_bottom = 140.0
	layer.add_child(dialog)
	_merchant_dialog = dialog

	var vb := VBoxContainer.new()
	vb.name = "Body"
	vb.add_theme_constant_override("separation", 12)
	dialog.add_child(vb)

	_merchant_title = Label.new()
	_merchant_title.name = "Title"
	_merchant_title.text = "Торговец"
	_merchant_title.add_theme_font_size_override("font_size", 22)
	_merchant_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_merchant_title)

	_merchant_body = Label.new()
	_merchant_body.name = "Text"
	_merchant_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_merchant_body.add_theme_font_size_override("font_size", 14)
	_merchant_body.modulate = Color(0.9, 0.88, 0.8, 0.95)
	_merchant_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_merchant_body)

	_merchant_btn_buy = Button.new()
	_merchant_btn_buy.name = "BuyDeckButton"
	_merchant_btn_buy.text = "Купить базовую колоду"
	_merchant_btn_buy.custom_minimum_size = Vector2(0, 40)
	_merchant_btn_buy.add_theme_font_size_override("font_size", 16)
	_merchant_btn_buy.pressed.connect(_on_merchant_buy_pressed)
	vb.add_child(_merchant_btn_buy)

	var hb := HBoxContainer.new()
	hb.name = "Buttons"
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)

	_merchant_btn_trade = _merchant_button("Торговля", hb)
	_merchant_btn_talk = _merchant_button("Диалог", hb)
	_merchant_btn_close = _merchant_button("Закрыть", hb)
	_merchant_btn_back = _merchant_button("Назад", hb)
	_merchant_btn_trade.pressed.connect(_on_merchant_trade_pressed)
	_merchant_btn_talk.pressed.connect(_on_merchant_talk_pressed)
	_merchant_btn_close.pressed.connect(_close_merchant)
	_merchant_btn_back.pressed.connect(_on_merchant_back_pressed)

	_merchant_set_view("main")


## Диалог хранителя 2D-портала: фиолетовая пешка у портала (21,23)
## предлагает обычную 2D-партию или особые режимы.
func _build_guide_ui(layer: CanvasLayer) -> void:
	var dialog := PanelContainer.new()
	dialog.name = "GuideDialog"
	dialog.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.05, 0.14, 0.92)
	style.set_corner_radius_all(16)
	style.set_border_width_all(2)
	style.border_color = Color(0.56, 0.22, 0.86, 0.85)
	style.set_content_margin_all(20)
	dialog.add_theme_stylebox_override("panel", style)
	dialog.set_anchors_preset(Control.PRESET_CENTER)
	dialog.custom_minimum_size = Vector2(420, 0)
	dialog.offset_left = -210.0
	dialog.offset_right = 210.0
	dialog.offset_top = -150.0
	dialog.offset_bottom = 150.0
	layer.add_child(dialog)
	_guide_dialog = dialog

	var vb := VBoxContainer.new()
	vb.name = "Body"
	vb.add_theme_constant_override("separation", 12)
	dialog.add_child(vb)

	_guide_title = Label.new()
	_guide_title.name = "Title"
	_guide_title.text = "Хранитель 2D-портала"
	_guide_title.add_theme_font_size_override("font_size", 22)
	_guide_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_guide_title)

	_guide_body = Label.new()
	_guide_body.name = "Text"
	_guide_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide_body.add_theme_font_size_override("font_size", 14)
	_guide_body.modulate = Color(0.9, 0.88, 0.95, 0.95)
	_guide_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_guide_body)

	var hb := HBoxContainer.new()
	hb.name = "Buttons"
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)

	_guide_btn_classic = _merchant_button("Обычный 2D", hb)
	_guide_btn_modifiers = _merchant_button("Модификаторы", hb)
	_guide_btn_events = _merchant_button("Случайные события", hb)
	_guide_btn_close = _merchant_button("Закрыть", hb)
	_guide_btn_classic.pressed.connect(_on_guide_classic_pressed)
	_guide_btn_modifiers.pressed.connect(_on_guide_modifiers_pressed)
	_guide_btn_events.pressed.connect(_on_guide_events_pressed)
	_guide_btn_close.pressed.connect(_close_guide)


func _guide_set_view() -> void:
	var unlocked := GameState.has_special_modes_unlocked()
	_guide_btn_modifiers.disabled = not unlocked
	_guide_btn_events.disabled = not unlocked
	if unlocked:
		_guide_body.text = "Куда отправить? Обычный 2D, модификаторы\nили случайные события."
	else:
		_guide_body.text = "Куда отправить? Обычный 2D доступен сразу.\nОсобые режимы откроются после победы над ботом."


func _open_guide() -> void:
	if _guide_open:
		return
	_guide_open = true
	_guide_dialog.visible = true
	_interact_prompt.visible = false
	_guide_set_view()
	_update_mouse_capture()


func _close_guide() -> void:
	if not _guide_open:
		return
	_guide_open = false
	_guide_dialog.visible = false
	_update_interact_prompt()
	_update_mouse_capture()


func _on_guide_classic_pressed() -> void:
	_close_guide()
	GameState.mode = "bot"
	GameState.variant = "classic"
	GameState.bot_difficulty = "adaptive"
	Transitions.goto_scene("res://scenes/main.tscn")


func _on_guide_modifiers_pressed() -> void:
	if not GameState.has_special_modes_unlocked():
		return
	_close_guide()
	GameState.mode = "bot"
	GameState.variant = "classic"
	GameState.bot_difficulty = "medium"
	Transitions.goto_scene("res://scenes/main_cards.tscn")


func _on_guide_events_pressed() -> void:
	if not GameState.has_special_modes_unlocked():
		return
	_guide_body.text = "Режим «Случайные события» в разработке."


func _check_guide() -> void:
	# На 2D-портале диалог сам не открывается: сначала пробел («поговорить
	# с хранителем»), и уже в диалоге выбирается режим.
	_guide_at = _cell == GUIDE_CELL or _portal_at == 0
	if not _guide_at and _guide_open:
		_close_guide()
	_update_interact_prompt()


func _merchant_button(text: String, parent: HBoxContainer) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(120, 38)
	parent.add_child(b)
	return b


## Экраны модалки: main — выбор действия, trade — покупка колоды, talk — диалог.
func _merchant_set_view(view: String) -> void:
	_merchant_btn_trade.visible = view == "main"
	_merchant_btn_talk.visible = view == "main"
	_merchant_btn_close.visible = view == "main"
	_merchant_btn_back.visible = view != "main"
	_merchant_btn_buy.visible = view == "trade"
	match view:
		"main":
			_merchant_title.text = "Торговец"
			_merchant_body.text = "Красная пешка в зелёной шляпе поправляет прилавок и ждёт покупателя.\nЧто вы хотите сделать?"
		"trade":
			_merchant_title.text = "Торговля"
			if GameState.has_base_deck():
				_merchant_body.text = "Базовая колода фигур уже куплена.\nВ партиях 2D и 3D доступны все фигуры."
				_merchant_btn_buy.text = "Куплено"
				_merchant_btn_buy.disabled = true
			else:
				_merchant_body.text = "Базовая колода фигур — полный набор фигур для партий 2D и 3D.\nБез неё на доске только Т1 Король."
				_merchant_btn_buy.text = "Купить базовую колоду"
				_merchant_btn_buy.disabled = false
		"talk":
			_merchant_title.text = "Диалог"
			_merchant_body.text = "\"Добро пожаловать, гость! Рад вижу короля живого.\nУ меня есть товар, но не для всех — сначала доверие.\""


## Открытие/закрытие диалога торговца и обработка пробела.
func _open_merchant_dialog() -> void:
	if _merchant_open:
		return
	_merchant_open = true
	_merchant_dialog.visible = true
	_interact_prompt.visible = false
	_merchant_set_view("main")
	_update_mouse_capture()


func _close_merchant() -> void:
	if not _merchant_open:
		return
	_merchant_open = false
	_merchant_dialog.visible = false
	_update_interact_prompt()
	_update_mouse_capture()


func _on_merchant_trade_pressed() -> void:
	_merchant_set_view("trade")


func _on_merchant_talk_pressed() -> void:
	_merchant_set_view("talk")


func _on_merchant_buy_pressed() -> void:
	GameState.buy_base_deck()
	_merchant_set_view("trade")


func _on_merchant_back_pressed() -> void:
	_merchant_set_view("main")


## Подсказка «Пробел — ...» под пешкой у интерактивной точки.
## Видна, когда точка под пешкой и соответствующий диалог/панель закрыты.
func _update_interact_prompt() -> void:
	if _interact_prompt == null:
		return
	var text := ""
	if _merchant_open:
		text = ""
	elif _shop_at_pad:
		text = "Пробел — поговорить с торговцем"
	elif _wardrobe_at_pad:
		text = "Пробел — открыть гардероб" if not _wardrobe_open else "Пробел — закрыть гардероб"
	elif _portal_at == 0:
		text = "" if _guide_open else "Пробел — поговорить с хранителем"
	elif _portal_at >= 0:
		text = "Пробел — перейти: %s" % str(_teleport_markers[_portal_at].get("label", "?"))
	elif _guide_at:
		text = "" if _guide_open else "Пробел — поговорить с хранителем"
	_interact_prompt.visible = text != ""
	if text != "":
		_interact_prompt.text = text


## Меню гардероба: полупрозрачная панель с крупным 3D-превью пешки.
## Видна, пока пешка стоит на кружке гардероба.
func _build_sticker_panel(layer: CanvasLayer) -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "WardrobeBackdrop"
	backdrop.color = Color(0.02, 0.02, 0.05, 0.45)
	backdrop.visible = false
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(backdrop)
	_sticker_backdrop = backdrop

	var panel := PanelContainer.new()
	panel.name = "StickerPanel"
	panel.visible = false
	layer.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.13, 0.86)
	style.set_corner_radius_all(16)
	style.set_border_width_all(2)
	style.border_color = Color(0.62, 0.40, 1.0, 0.75)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	var vs := get_viewport().get_visible_rect().size
	var w := clampf(vs.x - 32.0, 320.0, 1040.0)
	var h := clampf(vs.y - 32.0, 300.0, 608.0)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -w * 0.5
	panel.offset_right = w * 0.5
	panel.offset_top = -h * 0.5
	panel.offset_bottom = h * 0.5
	_sticker_panel = panel

	var cols := HBoxContainer.new()
	cols.name = "Columns"
	cols.add_theme_constant_override("separation", 16)
	panel.add_child(cols)

	_build_sticker_preview(cols)

	var side := VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size = Vector2(380, 0)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	cols.add_child(side)

	var title := Label.new()
	title.text = "Гардероб"
	title.add_theme_font_size_override("font_size", 22)
	side.add_child(title)

	var hint := Label.new()
	hint.text = "Выбери наклейку плиткой и наведи на короля — она идёт за курсором. ЛКМ по королю — закрепить на месте, ПКМ — повернуть короля, колесо — поворот картинки. Переставить: нажми плитку снова."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(0.8, 0.82, 0.95)
	side.add_child(hint)

	# --- инструмент: наклейка или кисть ---
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 4)
	side.add_child(modes)
	var mgroup := ButtonGroup.new()
	for spec in [["sticker", "Наклейка"], ["brush", "Кисть"]]:
		var mb := Button.new()
		mb.name = "Mode_" + str(spec[0])
		mb.text = str(spec[1])
		mb.toggle_mode = true
		mb.button_group = mgroup
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 30)
		mb.set_pressed_no_signal(_sticker_mode == str(spec[0]))
		mb.pressed.connect(_on_mode_pressed.bind(str(spec[0])))
		modes.add_child(mb)
		_sticker_mode_buttons[str(spec[0])] = mb

	# --- наклейки: квадратные плитки с картинками ---
	var list_scroll := ScrollContainer.new()
	list_scroll.name = "StickerList"
	list_scroll.custom_minimum_size = Vector2(0, 180)
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(list_scroll)

	var grid := GridContainer.new()
	grid.name = "StickerGrid"
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	list_scroll.add_child(grid)
	_sticker_grid = grid

	var list := Stickers.catalog()
	if list.is_empty():
		var empty := Label.new()
		empty.text = "Наклеек пока нет.\nДобавь PNG и записи в assets/stickers/stickers.json"
		empty.add_theme_font_size_override("font_size", 13)
		grid.add_child(empty)
	var lgroup := ButtonGroup.new()
	for s in list:
		var id: String = s["id"]
		var b := Button.new()
		b.name = "StickerButton_" + id
		b.toggle_mode = true
		b.button_group = lgroup
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(STICKER_TILE_SIZE, STICKER_TILE_SIZE)
		b.tooltip_text = str(s["name"])
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.13, 0.13, 0.21, 0.95)
		normal.set_corner_radius_all(10)
		normal.set_border_width_all(2)
		normal.border_color = Color(0.34, 0.34, 0.50, 0.9)
		normal.set_content_margin_all(8)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.17, 0.17, 0.28, 0.98)
		hover.border_color = Color(0.58, 0.52, 0.86, 1.0)
		var pressed_sb := normal.duplicate() as StyleBoxFlat
		pressed_sb.bg_color = Color(0.22, 0.17, 0.36, 0.98)
		pressed_sb.set_border_width_all(3)
		pressed_sb.border_color = Color(0.78, 0.58, 1.0, 1.0)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", pressed_sb)
		b.add_theme_stylebox_override("hover_pressed", pressed_sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var tex := load(Stickers.DIR + str(s["file"])) as Texture2D
		if tex != null:
			b.icon = tex
		var mark := Label.new()
		mark.name = "EquippedMark"
		mark.text = "✓"
		mark.add_theme_font_size_override("font_size", 14)
		mark.modulate = Color(0.55, 1.0, 0.65)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2(5, 2)
		b.add_child(mark)
		b.set_meta("equipped_mark", mark)
		b.toggled.connect(_on_sticker_toggled.bind(id))
		b.pressed.connect(_on_sticker_tile_pressed.bind(id))
		grid.add_child(b)
		_sticker_buttons[id] = b

	var remove_btn := Button.new()
	remove_btn.name = "RemoveSticker"
	remove_btn.text = "Убрать выбранную наклейку"
	remove_btn.custom_minimum_size = Vector2(0, 28)
	remove_btn.add_theme_font_size_override("font_size", 13)
	remove_btn.pressed.connect(_on_remove_sticker_pressed)
	side.add_child(remove_btn)
	_remove_sticker_button = remove_btn

	# --- блок наклейки: подсказка о текущем месте ---
	var place := VBoxContainer.new()
	place.name = "Placement"
	place.add_theme_constant_override("separation", 4)
	side.add_child(place)
	_sticker_placement_box = place

	_sticker_placement_hint = Label.new()
	_sticker_placement_hint.add_theme_font_size_override("font_size", 13)
	_sticker_placement_hint.modulate = Color(0.85, 0.85, 1.0)
	_sticker_placement_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place.add_child(_sticker_placement_hint)

	# --- блок кисти ---
	var brush := VBoxContainer.new()
	brush.name = "Brush"
	brush.add_theme_constant_override("separation", 4)
	brush.visible = _sticker_mode == "brush"
	side.add_child(brush)
	_brush_box = brush

	var bl := Label.new()
	bl.text = "Рисуй по королю мышкой (правой кнопкой — поворот)"
	bl.add_theme_font_size_override("font_size", 13)
	bl.modulate = Color(0.85, 0.85, 1.0)
	brush.add_child(bl)

	var palette := GridContainer.new()
	palette.name = "BrushPalette"
	palette.columns = BRUSH_PALETTE_COLUMNS
	palette.add_theme_constant_override("h_separation", 4)
	palette.add_theme_constant_override("v_separation", 4)
	brush.add_child(palette)
	var cgroup := ButtonGroup.new()
	for i in BRUSH_COLORS.size():
		var c: Color = BRUSH_COLORS[i]
		var cb := _make_color_swatch(c, cgroup)
		cb.name = "BrushColor_%d" % i
		if i == 0:
			cb.set_pressed_no_signal(true)
		cb.pressed.connect(_on_brush_color_pressed.bind(c))
		palette.add_child(cb)
		_brush_color_buttons[i] = cb

	var size_row := HBoxContainer.new()
	size_row.name = "BrushSizeRow"
	size_row.add_theme_constant_override("separation", 8)
	brush.add_child(size_row)
	var size_label := Label.new()
	size_label.name = "BrushSizeLabel"
	size_label.custom_minimum_size = Vector2(96, 0)
	size_label.add_theme_font_size_override("font_size", 13)
	size_label.modulate = Color(0.85, 0.85, 1.0)
	size_row.add_child(size_label)
	_brush_size_label = size_label
	var slider := HSlider.new()
	slider.name = "BrushSizeSlider"
	slider.min_value = BRUSH_RADIUS_MIN
	slider.max_value = BRUSH_RADIUS_MAX
	slider.step = BRUSH_RADIUS_STEP
	slider.value = _brush_radius
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(0, 24)
	slider.value_changed.connect(_on_brush_size_changed)
	size_row.add_child(slider)
	_brush_size_slider = slider
	_on_brush_size_changed(slider.value)

	var clear_btn := Button.new()
	clear_btn.name = "ClearPaint"
	clear_btn.text = "Очистить рисунок"
	clear_btn.custom_minimum_size = Vector2(0, 28)
	clear_btn.add_theme_font_size_override("font_size", 13)
	clear_btn.pressed.connect(_on_clear_paint_pressed)
	brush.add_child(clear_btn)

	var foot := Label.new()
	foot.text = "Крути короля правой кнопкой мыши. Отойди с кружка, чтобы закрыть."
	foot.add_theme_font_size_override("font_size", 11)
	foot.modulate = Color(0.7, 0.72, 0.85)
	side.add_child(foot)

	_sync_sticker_buttons()
	_sync_placement_controls()
	_update_tool_visibility()


func _make_color_swatch(c: Color, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = Vector2(0, 26)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var normal := StyleBoxFlat.new()
	normal.bg_color = c
	normal.set_corner_radius_all(6)
	normal.set_border_width_all(1)
	normal.border_color = Color(0.0, 0.0, 0.0, 0.55)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.set_border_width_all(3)
	pressed.border_color = Color(1.0, 1.0, 1.0, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## 3D-превью пешки в отдельном SubViewport: крупно, на прозрачном фоне,
## вращается перетаскиванием мышкой.
func _build_sticker_preview(parent: Control) -> void:
	var container := SubViewportContainer.new()
	container.name = "Preview"
	container.stretch = true
	container.custom_minimum_size = Vector2(380, 0)
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.gui_input.connect(_on_preview_gui_input)
	container.mouse_exited.connect(_on_preview_mouse_exited)
	parent.add_child(container)
	_sticker_preview_container = container

	var vp := SubViewport.new()
	vp.name = "Viewport"
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(420, 480)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(vp)
	_sticker_viewport = vp

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.0, 0.0, 0.0, 0.0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.80, 0.82, 0.95)
	e.ambient_light_energy = 0.65
	env.environment = e
	vp.add_child(env)

	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	key.light_energy = 1.2
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation_degrees = Vector3(-12.0, 150.0, 0.0)
	fill.light_energy = 0.55
	vp.add_child(fill)

	var pivot := Node3D.new()
	pivot.name = "PreviewPivot"
	vp.add_child(pivot)
	_preview_pivot = pivot

	var pawn: Node3D = (load(_king_model_path()) as PackedScene).instantiate()
	pivot.add_child(pawn)
	var aabb := _content_aabb(pawn)
	if aabb.size.y > 0.0001:
		var s := 1.0 / aabb.size.y
		pawn.scale = Vector3(s, s, s)
		pawn.position = Vector3(
			-aabb.get_center().x * s,
			-aabb.position.y * s,
			-aabb.get_center().z * s)
	_preview_pawn = pawn

	var cam := Camera3D.new()
	cam.name = "PreviewCamera"
	cam.fov = 32.0
	cam.near = 0.05
	cam.far = 20.0
	vp.add_child(cam)
	# Король высотой 1.0 занимает ~90% высоты кадра (2*1.9*tan(16°)=1.09).
	cam.look_at_from_position(Vector3(0.0, 0.60, 1.90), Vector3(0.0, 0.50, 0.0), Vector3.UP)

	_refresh_preview_stickers()


## Наложить на модель наклейки и рисунок кистью.
func _apply_pawn_layers(piece: Node3D) -> void:
	if piece == null:
		return
	Stickers.apply(piece, GameState.equipped_stickers, GameState.sticker_placements)
	var tex: Texture2D = null if GameState.paint_empty else GameState.paint_texture
	Stickers.apply_paint(piece, tex)


func _refresh_preview_stickers() -> void:
	if _preview_pawn != null:
		_apply_pawn_layers(_preview_pawn)


func _on_preview_gui_input(event: InputEvent) -> void:
	if not _wardrobe_at_pad:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _sticker_mode == "brush":
					_paint_last_u = -1.0
					_painting = _paint_at(mb.position)
				elif _can_follow_sticker() and _hover_sticker(mb.position):
					# Нажатие ЛКМ по пешке сразу закрепляет наклейку в точке
					# под курсором: она остаётся там и больше не следует за мышью.
					_commit_placement()
					_sticker_pinned = true
					_sync_placement_controls()
			elif _sticker_mode == "brush":
				if _painting:
					_painting = false
					_paint_last_u = -1.0
					GameState.save_paint()
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			# Пешку вращаем только правой кнопкой (перетаскивание).
			if mb.pressed:
				_revert_hover()
			_preview_dragging = mb.pressed
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if _sticker_mode == "sticker":
				_rotate_selected(STICKER_ROTATE_STEP)
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _sticker_mode == "sticker":
				_rotate_selected(-STICKER_ROTATE_STEP)
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _painting:
			_paint_at(mm.position)
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
		elif _preview_dragging:
			if _preview_pivot != null:
				_preview_pivot.rotate_y(mm.relative.x * PREVIEW_DRAG_SENS)
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()
		elif _sticker_mode == "sticker":
			if not _sticker_pinned:
				_hover_sticker(mm.position)
			if _sticker_preview_container != null:
				_sticker_preview_container.accept_event()


func _can_follow_sticker() -> bool:
	return _selected_sticker != "" and GameState.has_sticker(_selected_sticker)


## Выбранная наклейка следует за курсором по поверхности пешки: место
## меняется в памяти на каждом движении, клик его закрепляет.
## Ушёл с пешки без клика — наклейка возвращается, где была.
func _hover_sticker(screen_pos: Vector2) -> bool:
	if _sticker_pinned or not _can_follow_sticker() or _preview_pawn == null:
		return false
	var hit := _preview_hit(screen_pos)
	if hit.is_empty():
		if _hover_following:
			_revert_hover()
		return false
	var top := Stickers.model_height(_preview_pawn)
	if top <= 0.0001:
		return false
	if not _hover_following:
		_hover_origin = GameState.get_placement(_selected_sticker)
		_hover_following = true
	var y := clampf(float(hit["y"]), 0.004, maxf(top - 0.004, 0.004))
	var yaw := rad_to_deg(float(hit["theta"]))
	if GameState.preview_placement(_selected_sticker, y, yaw):
		_placement_dirty = true
	return true


## Вернуть наклейку туда, где она была до наведения (клика не было).
func _revert_hover() -> void:
	if not _hover_following:
		_placement_dirty = false
		return
	_hover_following = false
	_placement_dirty = false
	if _can_follow_sticker() and not _hover_origin.is_empty():
		GameState.preview_placement(_selected_sticker,
			float(_hover_origin.get("y", 0.0)),
			float(_hover_origin.get("yaw_deg", 0.0)),
			float(_hover_origin.get("rot_deg", 0.0)))
	_hover_origin = {}


## Закрепить наклейку на текущем месте и записать в профиль.
func _commit_placement() -> void:
	_hover_following = false
	_hover_origin = {}
	if not _placement_dirty:
		return
	_placement_dirty = false
	if _can_follow_sticker():
		GameState.commit_placement(_selected_sticker)
		_sync_placement_controls()


func _on_preview_mouse_exited() -> void:
	if _painting:
		return
	# Мышь ушла с превью без клика — наклейка возвращается на место.
	_revert_hover()


## Точка на поверхности пешки под курсором (в единицах модели):
## {"y": высота, "theta": угол вокруг оси (0 — «лицо», +X — вправо)}.
func _preview_hit(screen_pos: Vector2) -> Dictionary:
	if _sticker_viewport == null or _preview_pawn == null:
		return {}
	var cam := _sticker_viewport.get_camera_3d()
	if cam == null:
		return {}
	var profile := Stickers.model_profile(_preview_pawn)
	if profile.is_empty():
		return {}
	var top: float = (profile[-1] as Vector2).x
	if top <= 0.0001:
		return {}
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var inv := _preview_pawn.global_transform.affine_inverse()
	var lo := inv * origin
	var ld := (inv.basis * dir).normalized()
	# Луч в локальных координатах модели: пересечение поверхности вращения
	# (профиль радиусов пешки) ищем в пределах описанной сферы.
	var c := Vector3(0.0, top * 0.5, 0.0)
	var rad := maxf(top * 0.62, 0.02)
	var oc := lo - c
	var b := oc.dot(ld)
	var cc := oc.dot(oc) - rad * rad
	var disc := b * b - cc
	if disc < 0.0:
		return {}
	var sq := sqrt(disc)
	var t := maxf(-b - sq, 0.0)
	var t_end := -b + sq
	var step := 0.0004
	var prev_t := t
	while t <= t_end:
		var p := lo + ld * t
		if _point_on_pawn(p, profile, top):
			var a := prev_t
			var bb := t
			for _k in 6:
				var mid := (a + bb) * 0.5
				if _point_on_pawn(lo + ld * mid, profile, top):
					bb = mid
				else:
					a = mid
			var hp := lo + ld * bb
			return {"y": hp.y, "theta": atan2(hp.x, hp.z)}
		prev_t = t
		t += step
	return {}


func _point_on_pawn(p: Vector3, profile: Array, top: float) -> bool:
	if p.y < 0.0 or p.y > top:
		return false
	var rr := Stickers.radius_at(profile, p.y) + 0.0004
	return p.x * p.x + p.z * p.z <= rr * rr


## Закрепить выбранную наклейку в точке на пешке (клик по пешке).
func _place_selected_at(screen_pos: Vector2) -> void:
	if _hover_sticker(screen_pos):
		_commit_placement()
		_sticker_pinned = true
		_sync_placement_controls()


## Нарисовать мазок кистью в точке клика по пешке.
func _paint_at(screen_pos: Vector2) -> bool:
	if _preview_pawn == null:
		return false
	var hit := _preview_hit(screen_pos)
	if hit.is_empty():
		return false
	var top := Stickers.model_height(_preview_pawn)
	if top <= 0.0001:
		return false
	var u := (PI + float(hit["theta"])) / (2.0 * PI)
	var v := 1.0 - clampf(float(hit["y"]) / top, 0.0, 1.0)
	GameState.paint_stroke(u, v, _brush_radius, _brush_color, _paint_last_u, _paint_last_v)
	_paint_last_u = u
	_paint_last_v = v
	return true


func _on_mode_pressed(mode: String) -> void:
	if _sticker_mode == "sticker" and mode != "sticker":
		_revert_hover()
	if _sticker_mode == "brush" and _painting:
		_painting = false
		_paint_last_u = -1.0
		GameState.save_paint()
	_sticker_mode = mode
	_preview_dragging = false
	_sticker_pinned = false
	_update_tool_visibility()


func _update_tool_visibility() -> void:
	if _sticker_placement_box != null:
		_sticker_placement_box.visible = _sticker_mode == "sticker"
	if _brush_box != null:
		_brush_box.visible = _sticker_mode == "brush"


func _on_sticker_toggled(pressed: bool, id: String) -> void:
	if not pressed:
		return
	if _selected_sticker != id:
		_revert_hover()
	_selected_sticker = id
	_sticker_pinned = false
	_hover_following = false
	_hover_origin = {}
	_placement_dirty = false
	if not GameState.has_sticker(id):
		GameState.set_sticker(id, true)
	else:
		_sync_sticker_buttons()
		_sync_placement_controls()


## Клик по плитке наклейки снова включает следование за мышью:
## после закрепления наклейка стоит на месте, пока её не выберут заново.
func _on_sticker_tile_pressed(id: String) -> void:
	if id != _selected_sticker:
		return
	_revert_hover()
	_sticker_pinned = false
	_hover_following = false
	_hover_origin = {}
	_placement_dirty = false
	_sync_placement_controls()


func _on_remove_sticker_pressed() -> void:
	if not _can_follow_sticker():
		return
	var id := _selected_sticker
	_revert_hover()
	_selected_sticker = ""
	_sticker_pinned = false
	_hover_following = false
	_hover_origin = {}
	_placement_dirty = false
	GameState.set_sticker(id, false)


## Колесо мыши над превью: поворот картинки выбранной наклейки.
## Во время ведения за мышкой поворот применяется вместе с кликом.
func _rotate_selected(delta_deg: float) -> void:
	if not _can_follow_sticker():
		return
	var pl := GameState.get_placement(_selected_sticker)
	var rot := wrapf(float(pl.get("rot_deg", 0.0)) + delta_deg, -180.0, 180.0)
	if _hover_following:
		if GameState.preview_placement(_selected_sticker,
				float(pl.get("y", 0.0)), float(pl.get("yaw_deg", 0.0)), rot):
			_placement_dirty = true
	else:
		GameState.set_placement(_selected_sticker,
			float(pl.get("y", 0.0)), float(pl.get("yaw_deg", 0.0)), rot)
	_sync_placement_controls()


func _on_brush_color_pressed(c: Color) -> void:
	_brush_color = c


func _on_brush_size_changed(r: float) -> void:
	_brush_radius = r
	if _brush_size_label != null:
		_brush_size_label.text = "Размер: %d" % roundi(r)


func _on_clear_paint_pressed() -> void:
	GameState.clear_paint()


func _sync_sticker_buttons() -> void:
	for id in _sticker_buttons:
		var b: Button = _sticker_buttons[id]
		var equipped := GameState.has_sticker(id)
		var mark := b.get_meta("equipped_mark", null) as Label
		if mark != null:
			mark.visible = equipped
		b.modulate = Color(1.0, 1.0, 1.0, 1.0) if equipped else Color(0.72, 0.72, 0.80, 0.9)
		b.set_pressed_no_signal(equipped and _selected_sticker == id)


## Подсветить выбранную наклейку и подсказку под её текущее место.
func _sync_placement_controls() -> void:
	if _selected_sticker != "" and not GameState.has_sticker(_selected_sticker):
		_selected_sticker = ""
		_placement_dirty = false
	var has := _selected_sticker != "" and GameState.has_sticker(_selected_sticker)
	var pl := GameState.get_placement(_selected_sticker) if has else {}
	if _remove_sticker_button != null:
		_remove_sticker_button.disabled = not has
	if _sticker_placement_hint != null:
		if not has:
			_sticker_placement_hint.text = "Нажми на плитку наклейки, затем веди мышкой по королю — она пойдёт за курсором. ЛКМ закрепит её на месте."
		elif _sticker_pinned:
			var pnm := str(Stickers.get_sticker(_selected_sticker).get("name", _selected_sticker))
			_sticker_placement_hint.text = "%s закреплена. Нажми плитку наклейки, чтобы переставить." % pnm
		else:
			var y := float(pl.get("y", 0.0))
			var yaw := fposmod(float(pl.get("yaw_deg", 0.0)), 360.0)
			var rd := float(pl.get("rot_deg", 0.0))
			var nm := str(Stickers.get_sticker(_selected_sticker).get("name", _selected_sticker))
			_sticker_placement_hint.text = "%s: высота %.3f, %d°, поворот %d°. ЛКМ по королю закрепляет, колесо — поворот." % [
				nm, y, int(roundf(yaw)), int(roundf(rd))]


func _on_stickers_changed() -> void:
	_apply_pawn_layers(_player_pawn)
	_refresh_preview_stickers()
	_sync_sticker_buttons()
	_sync_placement_controls()


func _on_paint_changed() -> void:
	var tex: Texture2D = null if GameState.paint_empty else GameState.paint_texture
	if _player_pawn != null:
		Stickers.apply_paint(_player_pawn, tex)
	if _preview_pawn != null:
		Stickers.apply_paint(_preview_pawn, tex)


func _check_wardrobe() -> void:
	if _wardrobe_at_pad and _cell != WARDROBE_CELL:
		_revert_hover()
	_wardrobe_at_pad = _cell == WARDROBE_CELL
	if not _wardrobe_at_pad:
		_wardrobe_open = false
	_update_sticker_panel()
	_update_interact_prompt()


func _update_sticker_panel() -> void:
	var open := _wardrobe_open and _wardrobe_at_pad
	if not open:
		_revert_hover()
	_update_mouse_capture()
	if _sticker_panel != null:
		_sticker_panel.visible = open
	if _sticker_backdrop != null:
		_sticker_backdrop.visible = open
	if _sticker_viewport != null:
		_sticker_viewport.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED
	if open:
		_preview_dragging = false
		_sticker_pinned = false
		_painting = false
		_paint_last_u = -1.0
		_hover_following = false
		_hover_origin = {}
		_placement_dirty = false
		if _preview_pivot != null:
			_preview_pivot.rotation = Vector3.ZERO
		_sync_sticker_buttons()
		_sync_placement_controls()
		_refresh_preview_stickers()


# ----------------------------------------------------------------- телепорты

func _create_teleport_markers() -> void:
	var holder := Node3D.new()
	holder.name = "TeleportMarkers"
	add_child(holder)

	var specs := [
		{
			"cell": Vector2i(21, 23),
			"label": "2D бот",
			"color": Color(0.30, 0.85, 0.42),
			"scene": "res://scenes/main.tscn",
			"mode": "bot",
			"variant": "classic",
			"difficulty": "adaptive",
			"model": "res://assets/models/lobby/portal_classic.glb",
			"rot_y": 0.0,
			"label_y": 2.45,
		},
		{
			"cell": Vector2i(23, 23),
			"label": "3D бот",
			"color": Color(0.95, 0.68, 0.22),
			"scene": "res://scenes/main_3d.tscn",
			"mode": "bot",
			"variant": "3d",
			"difficulty": "medium",
			"model": "res://assets/models/lobby/portal_cube.glb",
			"rot_y": PI,
			"label_y": 2.35,
		},
		{
			"cell": Vector2i(25, 23),
			"label": "Онлайн",
			"color": Color(0.30, 0.65, 1.0),
			"scene": "res://scenes/game_mode.tscn",
			"mode": "online",
			"variant": "3d",
			"difficulty": "",
			"model": "res://assets/models/lobby/portal_online.glb",
			"rot_y": PI / 2.0,
			"label_y": 2.0,
		},
	]

	for spec in specs:
		var cell: Vector2i = spec["cell"]
		var color: Color = spec["color"]

		var marker := Node3D.new()
		marker.name = "Marker_%d_%d" % [cell.x, cell.y]
		marker.position = _cell_center(cell)
		holder.add_child(marker)

		# 3D-модель портала-здания (GLB; можно заменить на свою модель).
		var portal: Node3D = (load(spec["model"]) as PackedScene).instantiate()
		portal.name = "Portal"
		portal.rotation.y = spec["rot_y"]
		marker.add_child(portal)

		# Светящаяся площадка на клетке (внутри кольца модели).
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.24
		cyl.bottom_radius = 0.26
		cyl.height = PAD_THICKNESS
		cyl.radial_segments = 32
		pad.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.3
		mat.metallic = 0.2
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.85
		pad.material_override = mat
		pad.position = Vector3(0.0, PORTAL_PAD_Y, 0.0)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(pad)

		# Подпись над порталом.
		var lbl := Label3D.new()
		lbl.text = spec["label"]
		lbl.font_size = 64
		lbl.pixel_size = 0.0045
		lbl.outline_size = 16
		lbl.modulate = Color(1.0, 1.0, 1.0)
		lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, float(spec["label_y"]), 0.0)
		marker.add_child(lbl)

		_teleport_markers.append({
			"cell": cell,
			"label": spec["label"],
			"scene": spec["scene"],
			"mode": spec["mode"],
			"variant": spec["variant"],
			"difficulty": spec["difficulty"],
		})


# --------------------------------------------------------------------- лавка

func _build_shop() -> void:
	var holder := Node3D.new()
	holder.name = "Shop"
	holder.position = SHOP_CENTER
	holder.rotation.y = SHOP_ROT_Y
	add_child(holder)

	# Корпус лавки (без крыши): пол, стены, прилавок, полки, товары.
	var body: Node3D = (load(SHOP_BODY_PATH) as PackedScene).instantiate()
	body.name = "Body"
	holder.add_child(body)

	# Крыша — отдельный узел, её материалы готовим к плавному исчезновению.
	_shop_roof = (load(SHOP_ROOF_PATH) as PackedScene).instantiate()
	_shop_roof.name = "Roof"
	holder.add_child(_shop_roof)
	_prepare_roof_materials(_shop_roof, _shop_roof_meshes, _shop_roof_mats)
	_apply_shop_roof_alpha()

	# Площадка-кружок у прилавка (как у порталов): сюда встаёт пешка,
	# чтобы начать покупать. Стоит посреди дверного проёма — клетка (26,26).
	var pad := MeshInstance3D.new()
	pad.name = "ShopPad"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.26
	cyl.height = PAD_THICKNESS
	cyl.radial_segments = 32
	pad.mesh = cyl
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(1.0, 0.72, 0.28)
	pad_mat.roughness = 0.3
	pad_mat.metallic = 0.2
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(1.0, 0.62, 0.18)
	pad_mat.emission_energy_multiplier = 0.85
	pad.material_override = pad_mat
	# Локальный -Z — сторона двери (после rot_y = +PI/2 это запад, world -X),
	# поэтому кружок стоит на локальном z=-0.5 → центр клетки (26,26).
	pad.position = Vector3(0.0, BUILDING_PAD_Y, -0.5)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(pad)

	# Красная пешка-торговец — вдвое меньше обычной пешки, сидит на прилавке.
	# В GLB материал без цвета (только имя red_wood), красим в красное дерево.
	var merchant: Node3D = (load(MERCHANT_PATH) as PackedScene).instantiate()
	merchant.name = "Merchant"
	holder.add_child(merchant)
	_tint_merchant(merchant)
	var aabb := _content_aabb(merchant)
	if aabb.size.y > 0.0001:
		var s := SHOP_MERCHANT_HEIGHT / aabb.size.y
		merchant.scale = Vector3(s, s, s)
		merchant.position = SHOP_MERCHANT_POS + Vector3(
			-aabb.get_center().x * s,
			-aabb.position.y * s,
			-aabb.get_center().z * s)
	_build_merchant_hat(holder)

	# Подпись торговца (видна, когда крыша прозрачная).
	var merchant_lbl := Label3D.new()
	merchant_lbl.name = "MerchantLabel"
	merchant_lbl.text = "Торговец"
	merchant_lbl.font_size = 44
	merchant_lbl.pixel_size = 0.0035
	merchant_lbl.outline_size = 12
	merchant_lbl.modulate = Color(1.0, 0.92, 0.80)
	merchant_lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	merchant_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	merchant_lbl.position = SHOP_MERCHANT_POS + Vector3(0.0, 0.95, 0.0)
	merchant_lbl.visible = false
	holder.add_child(merchant_lbl)
	_shop_merchant_label = merchant_lbl

	# Тёплый свет внутри лавки — чтобы интерьер читался при прозрачной крыше.
	var light := OmniLight3D.new()
	light.name = "ShopLight"
	light.position = Vector3(0.0, 1.5, -0.1)
	light.light_color = Color(1.0, 0.74, 0.44)
	light.light_energy = 1.1
	light.omni_range = 3.2
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	holder.add_child(light)

	# Вывеска-подпись над лавкой (как у порталов).
	var lbl := Label3D.new()
	lbl.name = "ShopLabel"
	lbl.text = "Лавка"
	lbl.font_size = 64
	lbl.pixel_size = 0.0045
	lbl.outline_size = 16
	lbl.modulate = Color(1.0, 0.92, 0.78)
	lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 3.0, 0.0)
	holder.add_child(lbl)
	_shop_label = lbl


## Гардероб 3×2 клетки: корпус с открытой дверью, крыша отдельной моделью
## (как у лавки) и кружок-площадка в дверном проёме.
func _build_wardrobe() -> void:
	var holder := Node3D.new()
	holder.name = "Wardrobe"
	holder.position = WARDROBE_CENTER
	holder.rotation.y = WARDROBE_ROT_Y
	add_child(holder)

	var body: Node3D = (load(WARDROBE_BODY_PATH) as PackedScene).instantiate()
	body.name = "Body"
	holder.add_child(body)

	_wardrobe_roof = (load(WARDROBE_ROOF_PATH) as PackedScene).instantiate()
	_wardrobe_roof.name = "Roof"
	holder.add_child(_wardrobe_roof)
	_prepare_roof_materials(_wardrobe_roof, _wardrobe_roof_meshes, _wardrobe_roof_mats)
	_apply_wardrobe_roof_alpha()

	# Кружок в дверном проёме: локальный -Z — сторона двери (после
	# rot_y = -PI/2 это восток, world +X), поэтому z=-0.5 → клетка (17,26).
	var pad := MeshInstance3D.new()
	pad.name = "Pad"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.26
	cyl.height = PAD_THICKNESS
	cyl.radial_segments = 32
	pad.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WARDROBE_COLOR
	mat.roughness = 0.3
	mat.metallic = 0.2
	mat.emission_enabled = true
	mat.emission = WARDROBE_COLOR
	mat.emission_energy_multiplier = 0.85
	pad.material_override = mat
	pad.position = Vector3(0.0, BUILDING_PAD_Y, -0.5)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(pad)

	# Подпись над коньком (как у лавки и порталов).
	var lbl := Label3D.new()
	lbl.name = "Label"
	lbl.text = "Гардероб"
	lbl.font_size = 64
	lbl.pixel_size = 0.0045
	lbl.outline_size = 16
	lbl.modulate = Color(1.0, 1.0, 1.0)
	lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 3.15, 0.0)
	holder.add_child(lbl)
	_wardrobe_label = lbl

	# Мягкий фиолетово-тёплый свет внутри — интерьер читается при прозрачной крыше.
	var light := OmniLight3D.new()
	light.name = "WardrobeLight"
	light.position = Vector3(0.0, 1.5, 0.0)
	light.light_color = Color(0.84, 0.66, 1.0)
	light.light_energy = 1.0
	light.omni_range = 3.2
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	holder.add_child(light)


func _build_merchant_hat(holder: Node3D) -> void:
	# Небольшая шляпа торговца поверх головы пешки — для узнаваемости.
	var hat := Node3D.new()
	hat.name = "MerchantHat"
	hat.position = SHOP_MERCHANT_POS + Vector3(0.0, SHOP_MERCHANT_HEIGHT - 0.03, 0.0)
	holder.add_child(hat)

	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.12, 0.30, 0.19)
	hat_mat.roughness = 0.6
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.88, 0.68, 0.26)
	gold_mat.metallic = 0.85
	gold_mat.roughness = 0.28

	var brim := MeshInstance3D.new()
	brim.name = "Brim"
	var brim_cyl := CylinderMesh.new()
	brim_cyl.top_radius = 0.135
	brim_cyl.bottom_radius = 0.145
	brim_cyl.height = 0.022
	brim_cyl.radial_segments = 24
	brim.mesh = brim_cyl
	brim.material_override = hat_mat
	hat.add_child(brim)

	var crown := MeshInstance3D.new()
	crown.name = "Crown"
	var crown_cyl := CylinderMesh.new()
	crown_cyl.top_radius = 0.075
	crown_cyl.bottom_radius = 0.095
	crown_cyl.height = 0.12
	crown_cyl.radial_segments = 24
	crown.mesh = crown_cyl
	crown.material_override = hat_mat
	crown.position = Vector3(0.0, 0.07, 0.0)
	hat.add_child(crown)

	var band := MeshInstance3D.new()
	band.name = "Band"
	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 0.099
	band_cyl.bottom_radius = 0.101
	band_cyl.height = 0.028
	band_cyl.radial_segments = 24
	band.mesh = band_cyl
	band.material_override = gold_mat
	band.position = Vector3(0.0, 0.028, 0.0)
	hat.add_child(band)


func _tint_merchant(root: Node, color: Color = MERCHANT_COLOR) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var mat := src.duplicate() as StandardMaterial3D
				mat.albedo_color = color
				mat.roughness = 0.45
				mat.metallic = 0.0
				mi.set_surface_override_material(i, mat)
	for child in root.get_children():
		_tint_merchant(child, color)


## Хранитель 2D-портала: фиолетовая пешка в шляпе волшебника рядом с порталом.
func _build_portal_guide() -> void:
	var holder := Node3D.new()
	holder.name = "Guide"
	holder.position = _cell_center(GUIDE_CELL)
	add_child(holder)

	var pawn: Node3D = (load(GUIDE_PATH) as PackedScene).instantiate()
	pawn.name = "Pawn"
	holder.add_child(pawn)
	_tint_merchant(pawn, GUIDE_COLOR)
	var aabb := _content_aabb(pawn)
	if aabb.size.y > 0.0001:
		var s := GUIDE_HEIGHT / aabb.size.y
		pawn.scale = Vector3(s, s, s)
		pawn.position = Vector3(
			-aabb.get_center().x * s,
			-aabb.position.y * s,
			-aabb.get_center().z * s)

	# Шляпа волшебника: конус + поля + золотая лента.
	var hat := Node3D.new()
	hat.name = "Hat"
	hat.position = Vector3(0.0, GUIDE_HEIGHT - 0.02, 0.0)
	holder.add_child(hat)

	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = GUIDE_HAT_COLOR
	hat_mat.roughness = 0.55
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = GUIDE_HAT_BAND
	band_mat.metallic = 0.8
	band_mat.roughness = 0.3

	var brim := MeshInstance3D.new()
	brim.name = "Brim"
	var brim_cyl := CylinderMesh.new()
	brim_cyl.top_radius = 0.16
	brim_cyl.bottom_radius = 0.17
	brim_cyl.height = 0.025
	brim_cyl.radial_segments = 24
	brim.mesh = brim_cyl
	brim.material_override = hat_mat
	hat.add_child(brim)

	var cone := MeshInstance3D.new()
	cone.name = "Cone"
	var cone_cyl := CylinderMesh.new()
	cone_cyl.top_radius = 0.0
	cone_cyl.bottom_radius = 0.11
	cone_cyl.height = 0.34
	cone_cyl.radial_segments = 24
	cone.mesh = cone_cyl
	cone.material_override = hat_mat
	cone.position = Vector3(0.0, 0.18, 0.0)
	hat.add_child(cone)

	var band := MeshInstance3D.new()
	band.name = "Band"
	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 0.115
	band_cyl.bottom_radius = 0.115
	band_cyl.height = 0.03
	band_cyl.radial_segments = 24
	band.mesh = band_cyl
	band.material_override = band_mat
	band.position = Vector3(0.0, 0.05, 0.0)
	hat.add_child(band)

	# Подпись хранителя.
	var lbl := Label3D.new()
	lbl.name = "GuideLabel"
	lbl.text = "Хранитель"
	lbl.font_size = 48
	lbl.pixel_size = 0.004
	lbl.outline_size = 14
	lbl.modulate = Color(0.85, 0.75, 1.0)
	lbl.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, GUIDE_HEIGHT + 0.55, 0.0)
	holder.add_child(lbl)



# ---------------------------------------------------------------------- город

func _build_city() -> void:
	_city_rng.randomize()
	var city := Node3D.new()
	city.name = "City"
	add_child(city)
	_build_streets(city)
	_build_buildings(city)
	_build_castle(city)
	_build_street_lamps(city)
	_build_city_walk_grid()
	_build_city_npcs(city)


## Запоминает клетки, по которым NPC ходить нельзя: дома и интерактивные
## объекты площади (лавка, гардероб, порталы, хранитель).
func _build_city_walk_grid() -> void:
	_city_solid.clear()
	for c in _city_blocked:
		_city_solid[c] = true
	for c in SHOP_BLOCKED_CELLS:
		_city_solid[c] = true
	for c in WARDROBE_BLOCKED_CELLS:
		_city_solid[c] = true
	_city_solid[SHOP_PAD_CELL] = true
	_city_solid[WARDROBE_CELL] = true
	_city_solid[GUIDE_CELL] = true
	for m in _teleport_markers:
		_city_solid[m["cell"]] = true
	# Уличные NPC не заходят внутрь замка (игроку вход через ворота открыт).
	for c in CASTLE_ROOM_CELLS:
		_city_solid[c] = true


func _city_walkable(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS and not _city_solid.has(c)


## Поиск пути по клеткам (BFS, 4 направления) в обход препятствий.
## Возвращает массив клеток от from до to включительно; пустой — пути нет.
func _city_find_path(from: Vector2i, to: Vector2i, avoid: Dictionary = {}) -> Array:
	if not _city_walkable(from) or not _city_walkable(to):
		return []
	if from == to:
		return [from]
	var prev := {from: from}
	var queue: Array = [from]
	var head := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not _city_walkable(nxt) or prev.has(nxt):
				continue
			if nxt != to and avoid.has(nxt):
				continue
			prev[nxt] = cur
			if nxt == to:
				var path: Array = [to]
				var walk: Vector2i = to
				while walk != from:
					walk = prev[walk]
					path.push_front(walk)
				return path
			queue.append(nxt)
	return []


## Клетки, которые NPC занимает прямо сейчас: пока он в прыжке — исходную
## и целевую (чтобы никто не входил в них и не проходил навстречу).
func _city_npc_occupies(n: Dictionary) -> Array:
	if bool(n.get("hopping", false)):
		return [n["from"], n["to"]]
	return [n["cell"]]


## Свободна ли клетка для данного NPC: на ней не стоит и в неё не прыгает
## никакая другая фигура.
func _city_cell_free_for(n: Dictionary, target: Vector2i) -> bool:
	for m in _npcs:
		if m == n:
			continue
		if target in _city_npc_occupies(m):
			return false
	return true


## Случайная цель на карте, до которой есть путь; маршрут каждый раз новый.
## avoid_others — не прокладывать путь через клетки, занятые другими NPC.
func _city_assign_route(n: Dictionary, avoid_others: bool = false) -> void:
	var start_cell: Vector2i = n["cell"]
	if bool(n.get("hopping", false)):
		start_cell = n["to"]
	var prev_target: Vector2i = n.get("target", Vector2i(-1, -1))
	var avoid := {}
	if avoid_others:
		for m in _npcs:
			if m == n:
				continue
			for oc in _city_npc_occupies(m):
				avoid[oc] = true
	for _attempt in 80:
		var target := Vector2i(
			_city_rng.randi_range(0, COLS - 1),
			_city_rng.randi_range(0, ROWS - 1))
		if target == start_cell or target == prev_target or not _city_walkable(target):
			continue
		if avoid.has(target):
			continue
		var path: Array = _city_find_path(start_cell, target, avoid)
		if path.size() > 1:
			n["path"] = path
			n["path_idx"] = 1
			n["target"] = target
			return
	# Запасной вариант: шаг в случайную свободную соседнюю клетку.
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	dirs.shuffle()
	for d in dirs:
		var step: Vector2i = start_cell + d
		if _city_walkable(step) and not avoid.has(step):
			n["path"] = [start_cell, step]
			n["path_idx"] = 1
			n["target"] = step
			return


func _street_slab(city: Node3D, top: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(top.x, top.y - size.y * 0.5, top.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(mi)


func _build_streets(city: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.40, 0.37)
	mat.roughness = 0.92
	for z_center in CITY_STREET_Z:
		_street_slab(city, Vector3(0.0, CITY_STREET_Y, z_center),
			Vector3(COLS * CELL, 0.03, 2.0), mat)
	# Вертикальные улицы рвём на три отрезка, чтобы не пересекались с горизонтальными.
	for x_center in CITY_STREET_X:
		for seg in [[-16.5, 15.0], [1.0, 16.0], [17.5, 13.0]]:
			_street_slab(city, Vector3(x_center, CITY_STREET_Y, seg[0]),
				Vector3(2.0, 0.03, seg[1]), mat)


func _build_buildings(city: Node3D) -> void:
	for spec in CITY_BUILDINGS:
		_build_house(city, spec)


func _build_house(city: Node3D, spec: Array) -> void:
	var cx: int = spec[0]
	var cy: int = spec[1]
	var w: int = spec[2]
	var d: int = spec[3]
	var h: float = spec[4]
	var center := Vector3(
		(cx + (w - 1) * 0.5 - (COLS - 1) * 0.5) * CELL,
		0.0,
		(cy + (d - 1) * 0.5 - (ROWS - 1) * 0.5) * CELL)
	for dx in w:
		for dy in d:
			_city_blocked.append(Vector2i(cx + dx, cy + dy))

	var bsize := Vector3(w * CELL - 0.12, h, d * CELL - 0.12)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bsize
	body.mesh = bm
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = CITY_BODY_COLORS[(cx * 7 + cy * 3) % CITY_BODY_COLORS.size()]
	body_mat.roughness = 0.85
	body.material_override = body_mat
	body.position = center + Vector3(0.0, h * 0.5, 0.0)
	city.add_child(body)

	var roof_h: float = clampf(maxf(float(w), float(d)) * 0.32, 0.7, 1.3)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	if w >= d:
		pm.size = Vector3(d * CELL + 0.28, roof_h, w * CELL + 0.28)
		roof.rotation.y = PI / 2.0
	else:
		pm.size = Vector3(w * CELL + 0.28, roof_h, d * CELL + 0.28)
	roof.mesh = pm
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = CITY_ROOF_COLORS[(cx * 5 + cy * 11) % CITY_ROOF_COLORS.size()]
	roof_mat.roughness = 0.8
	roof.material_override = roof_mat
	roof.position = center + Vector3(0.0, h + roof_h * 0.5 - 0.01, 0.0)
	city.add_child(roof)

	# Окна (тёплый свет) и дверь на стене, обращённой к центру города.
	var face: float = 1.0 if center.z < 0.0 else -1.0
	var face_z: float = center.z + face * (bsize.z * 0.5 + 0.015)
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color(1.0, 0.82, 0.48)
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.78, 0.42)
	win_mat.emission_energy_multiplier = 1.5
	win_mat.roughness = 0.4
	var floors := 2 if h > 2.9 else 1
	for fl in floors:
		var wy := 1.15 + float(fl) * 1.05
		if wy + 0.23 > h - 0.1:
			continue
		var offsets: Array = [-0.28, 0.28] if w >= 4 else ([-0.22] if w == 3 else [])
		for ox in offsets:
			var win := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.32, 0.44, 0.07)
			win.mesh = wm
			win.material_override = win_mat
			win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			win.position = Vector3(center.x + ox * w * CELL, wy, face_z)
			city.add_child(win)
	# Дверь внизу по центру.
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.44, 0.74, 0.09)
	door.mesh = dm
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.24, 0.15, 0.09)
	door_mat.roughness = 0.7
	door.material_override = door_mat
	door.position = Vector3(center.x, 0.37, face_z)
	city.add_child(door)


func _add_street_lamp(city: Node3D, base: Vector3, pole_mat: StandardMaterial3D) -> void:
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.035
	pm.bottom_radius = 0.06
	pm.height = 2.2
	pm.radial_segments = 10
	pole.mesh = pm
	pole.material_override = pole_mat
	pole.position = base + Vector3(0.0, 1.1, 0.0)
	city.add_child(pole)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.5, 0.04, 0.04)
	arm.mesh = am
	arm.material_override = pole_mat
	arm.position = base + Vector3(0.22, 2.2, 0.0)
	city.add_child(arm)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.13
	hm.height = 0.26
	hm.radial_segments = 12
	hm.rings = 6
	head.mesh = hm
	head.material_override = _lamp_head_mat
	head.position = base + Vector3(0.44, 2.12, 0.0)
	city.add_child(head)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.76, 0.42)
	light.light_energy = 0.0
	light.omni_range = 5.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = base + Vector3(0.44, 2.0, 0.0)
	city.add_child(light)
	_lamp_lights.append(light)


## Фонари вдоль всех четырёх улиц: по обе стороны, через каждые 11 клеток.
func _build_street_lamps(city: Node3D) -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.12, 0.12, 0.14)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.4
	_lamp_head_mat = StandardMaterial3D.new()
	_lamp_head_mat.albedo_color = Color(1.0, 0.85, 0.55)
	_lamp_head_mat.emission_enabled = true
	_lamp_head_mat.emission = Color(1.0, 0.78, 0.42)
	_lamp_head_mat.emission_energy_multiplier = 0.3
	for zc in CITY_STREET_Z:
		for i in 5:
			var x := -22.0 + float(i) * 11.0
			var side := 1.0 if i % 2 == 0 else -1.0
			_add_street_lamp(city, Vector3(x, 0.0, float(zc) + 1.05 * side), pole_mat)
	for xc in CITY_STREET_X:
		for i in 5:
			var z := -22.0 + float(i) * 11.0
			var side := 1.0 if i % 2 == 0 else -1.0
			_add_street_lamp(city, Vector3(float(xc) + 1.05 * side, 0.0, z), pole_mat)


## Плавно ведёт сутки: солнце, небо, туман, фонари.
func _update_day_night(delta: float) -> void:
	_day_night_t = fposmod(_day_night_t + delta / DAY_NIGHT_CYCLE, 1.0)
	_apply_day_night(_day_night_t)


func _apply_day_night(t: float) -> void:
	if _sun == null or _sky_mat == null or _world_env == null:
		return
	# 0 — полдень, 0.25 — закат, 0.5 — полночь, 0.75 — рассвет.
	var sun_h: float = cos(t * TAU)
	var day: float = smoothstep(-0.12, 0.32, sun_h)
	var night: float = 1.0 - day
	_sun.rotation_degrees = Vector3(-18.0 - 42.0 * sun_h, 35.0 + t * 360.0, 0.0)
	_sun.light_color = Color(0.98, 0.72, 0.48).lerp(Color(0.98, 0.92, 0.80), day)
	_sun.light_energy = 0.12 + 1.13 * day
	_fill_light.light_color = Color(0.30, 0.42, 0.78).lerp(Color(0.48, 0.62, 1.0), day)
	_fill_light.light_energy = 0.16 + 0.29 * day
	_sky_mat.sky_top_color = Color(0.02, 0.03, 0.09).lerp(Color(0.18, 0.34, 0.62), day)
	_sky_mat.sky_horizon_color = Color(0.10, 0.11, 0.18).lerp(Color(0.86, 0.58, 0.40), day)
	_sky_mat.ground_bottom_color = Color(0.015, 0.015, 0.03).lerp(Color(0.035, 0.03, 0.05), day)
	_sky_mat.ground_horizon_color = Color(0.07, 0.07, 0.11).lerp(Color(0.55, 0.34, 0.26), day)
	_world_env.ambient_light_energy = 0.16 + 0.39 * day
	_world_env.fog_light_color = Color(0.07, 0.08, 0.14).lerp(Color(0.55, 0.38, 0.34), day)
	_world_env.fog_density = 0.02 - 0.008 * day
	for l in _lamp_lights:
		l.light_energy = 1.35 * night
	if _lamp_head_mat != null:
		_lamp_head_mat.emission_energy_multiplier = 0.25 + 3.0 * night
	for l in _castle_lights:
		l.light_energy = 0.25 + 1.55 * night
	if _castle_glass_mat != null:
		_castle_glass_mat.emission_energy_multiplier = 0.55 + 2.2 * night


## Высота земли в клетке: улицы чуть приподняты над клетками доски.
func _city_cell_ground_y(c: Vector2i) -> float:
	if c.y in CITY_STREET_ROWS or c.x in CITY_STREET_COLS:
		return CITY_STREET_Y
	return 0.0


func _npc_model_path(piece_type: String, color_name: String) -> String:
	return "res://assets/models/%s/%s_%s.glb" % [color_name, piece_type, color_name]


func _city_random_street_cell() -> Vector2i:
	for _i in 60:
		var c: Vector2i
		if _city_rng.randi_range(0, 1) == 0:
			c = Vector2i(_city_rng.randi_range(0, COLS - 1),
				CITY_STREET_ROWS[_city_rng.randi_range(0, CITY_STREET_ROWS.size() - 1)])
		else:
			c = Vector2i(CITY_STREET_COLS[_city_rng.randi_range(0, CITY_STREET_COLS.size() - 1)],
				_city_rng.randi_range(0, ROWS - 1))
		if _city_walkable(c):
			return c
	return Vector2i(23, 26)


func _build_city_npcs(city: Node3D) -> void:
	for spec in CITY_NPC_SPECS:
		var start_cell := _city_random_street_cell()
		var holder := Node3D.new()
		holder.position = _cell_center(start_cell)
		holder.position.y = _city_cell_ground_y(start_cell)
		city.add_child(holder)
		var model: Node3D = (load(_npc_model_path(spec["type"], spec["color"])) as PackedScene).instantiate()
		holder.add_child(model)
		var aabb := _content_aabb(model)
		if aabb.size.y > 0.0001:
			var s: float = float(spec["height"]) / aabb.size.y
			model.scale = Vector3(s, s, s)
			model.position = Vector3(
				-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
		var n := {
			"node": holder, "cell": start_cell, "path": [start_cell], "path_idx": 1,
			"step_t": 0.0, "hopping": false, "from": start_cell, "to": start_cell,
			"hop": float(spec["hop"]), "pause_min": float(spec["pause_min"]),
			"pause_max": float(spec["pause_max"]),
			"wait": _city_rng.randf_range(0.0, 1.2), "blocked_t": 0.0,
			"face_yaw": 0.0,
		}
		_city_assign_route(n)
		_npcs.append(n)


## Анимация положения NPC: в прыжке — дуга между клетками, на паузе — стоит.
func _place_city_npc(n: Dictionary, _delta: float) -> void:
	var node: Node3D = n["node"]
	if bool(n["hopping"]):
		var from_c: Vector2i = n["from"]
		var to_c: Vector2i = n["to"]
		var t: float = clampf(float(n["step_t"]), 0.0, 1.0)
		var from_p := _cell_center(from_c)
		var to_p := _cell_center(to_c)
		var pos := from_p.lerp(to_p, t)
		var ground: float = lerpf(_city_cell_ground_y(from_c), _city_cell_ground_y(to_c), t)
		pos.y = ground + sin(t * PI) * float(n["hop"])
		node.position = pos
		node.rotation.y = float(n["face_yaw"])
		return
	var cell: Vector2i = n["cell"]
	var stand := _cell_center(cell)
	stand.y = _city_cell_ground_y(cell)
	node.position = stand
	node.rotation.y = float(n["face_yaw"])


## NPC идут от клетки к клетке по случайному маршруту (BFS в обход домов).
## Прыжок у всех одинаковый по времени (CITY_NPC_HOP_TIME); разница в скорости —
## только в паузе на клетке (у каждого NPC своя). В клетку, занятую другой
## фигурой или в которую та прыгает, NPC не заходит — сквозь друг друга не ходят.
func _update_city_npcs(delta: float) -> void:
	for n in _npcs:
		if bool(n["hopping"]):
			n["step_t"] = float(n["step_t"]) + delta / CITY_NPC_HOP_TIME
			if float(n["step_t"]) >= 1.0:
				n["cell"] = n["to"]
				n["hopping"] = false
				n["step_t"] = 0.0
				n["path_idx"] = int(n["path_idx"]) + 1
				n["wait"] = _city_rng.randf_range(
					float(n["pause_min"]), float(n["pause_max"]))
				n["blocked_t"] = 0.0
				_place_city_npc(n, delta)
				continue
		if not bool(n["hopping"]):
			if float(n["wait"]) > 0.0:
				n["wait"] = maxf(0.0, float(n["wait"]) - delta)
			else:
				var path: Array = n["path"]
				if int(n["path_idx"]) >= path.size():
					_city_assign_route(n, true)
					path = n["path"]
				if int(n["path_idx"]) < path.size():
					var from_c: Vector2i = n["cell"]
					var next_c: Vector2i = path[int(n["path_idx"])]
					if _city_cell_free_for(n, next_c):
						n["from"] = from_c
						n["to"] = next_c
						n["hopping"] = true
						n["step_t"] = 0.0
						n["blocked_t"] = 0.0
						var fp := _cell_center(from_c)
						var tp := _cell_center(next_c)
						n["face_yaw"] = atan2(tp.x - fp.x, tp.z - fp.z)
					else:
						# Другой NPC занял следующую клетку: ждём и при
						# затяжке перестраиваем маршрут в обход занятых.
						n["blocked_t"] = float(n["blocked_t"]) + delta
						if float(n["blocked_t"]) >= 0.25:
							_city_assign_route(n, true)
							n["blocked_t"] = 0.0
							path = n["path"]
							if int(n["path_idx"]) < path.size():
								var alt: Vector2i = path[int(n["path_idx"])]
								if _city_cell_free_for(n, alt):
									n["from"] = n["cell"]
									n["to"] = alt
									n["hopping"] = true
									n["step_t"] = 0.0
									var fp2 := _cell_center(n["cell"])
									var tp2 := _cell_center(alt)
									n["face_yaw"] = atan2(tp2.x - fp2.x, tp2.z - fp2.z)
		_place_city_npc(n, delta)


# ------------------------------------------------------------------- замок

## Перевод точки из координат модели Sculta (X вправо, Y — вход, Z вверх)
## в мировые координаты лобби с учётом поворота и масштаба замка.
func _castle_world(x_s: float, y_s: float, z_s: float) -> Vector3:
	return CASTLE_CENTER + Vector3(
		-x_s * CASTLE_SCALE.x,
		z_s * CASTLE_SCALE.y,
		y_s * CASTLE_SCALE.z)


## Процедурная текстура «кирпич/плитка»: светлые блоки со швами и лёгким
## разбросом яркости, чтобы замок не выглядел однотонным.
func _make_pattern_texture(light_col: Color, line_col: Color, rows: int, cols: int) -> ImageTexture:
	var n := 64
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	var row_h := float(n) / float(rows)
	var col_w := float(n) / float(cols)
	for y in n:
		var row := int(float(y) / row_h)
		var seam_y := fmod(float(y), row_h) < 1.5
		var shift := float(row % 2) * col_w * 0.5
		for x in n:
			var xx := fmod(float(x) + shift, float(n))
			var seam_x := fmod(xx, col_w) < 1.5
			if seam_y or seam_x:
				img.set_pixel(x, y, line_col)
			else:
				var bid := row * 37 + int(xx / col_w) * 17
				var shade := 0.86 + 0.14 * float((bid * 13) % 9) / 8.0
				img.set_pixel(x, y, Color(
					light_col.r * shade, light_col.g * shade, light_col.b * shade))
	return ImageTexture.create_from_image(img)


func _apply_castle_textures(castle: Node3D) -> void:
	var brick := _make_pattern_texture(Color(1.0, 0.97, 0.92), Color(0.62, 0.58, 0.54), 8, 4)
	var tile := _make_pattern_texture(Color(0.92, 0.90, 0.86), Color(0.58, 0.56, 0.52), 4, 4)
	var roof_tex := _make_pattern_texture(Color(0.86, 0.90, 1.0), Color(0.52, 0.57, 0.72), 8, 6)
	for child in castle.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var part := String(mi.name)
		var tex: ImageTexture = null
		var tile_scale := 0.65
		if part in ["walls", "inner_walls", "towers", "trim", "merlons"]:
			tex = brick
		elif part == "dark":
			tex = brick
			tile_scale = 0.9
		elif part == "floor":
			tex = tile
			tile_scale = 0.85
		elif part == "roofs":
			tex = roof_tex
			tile_scale = 0.8
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as StandardMaterial3D
			if part == "glass":
				_castle_glass_mat = mat
			elif tex != null:
				mat.albedo_texture = tex
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3(tile_scale, tile_scale, tile_scale)
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			mi.set_surface_override_material(i, mat)


func _add_castle_light(city: Node3D, xs: float, ys: float, zs: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.38)
	light.light_energy = 0.0
	light.omni_range = light_range
	light.omni_attenuation = 1.3
	light.position = _castle_world(xs, ys, zs)
	city.add_child(light)
	_castle_lights.append(light)


func _build_castle_lights(city: Node3D) -> void:
	_add_castle_light(city, 0.0, -2.4, 1.6, 3.4)    # тронный зал
	_add_castle_light(city, 0.0, 2.0, 1.6, 3.6)     # прихожая
	_add_castle_light(city, 6.8, 2.0, 1.3, 2.6)     # спальня принцессы
	_add_castle_light(city, 6.8, -2.4, 1.2, 2.4)    # комната прислуги
	_add_castle_light(city, -6.8, 2.0, 1.2, 2.4)    # комната стражи
	_add_castle_light(city, -6.8, -2.4, 1.0, 2.0)   # кладовая
	_add_castle_light(city, 1.35, 4.6, 2.0, 2.2)    # факелы у ворот
	_add_castle_light(city, -1.35, 4.6, 2.0, 2.2)


func _build_castle(city: Node3D) -> void:
	# Игроку доступны прихожая и тронный зал: стены/башни, помост с троном
	# и места стражи у входа закрыты, внутренние комнаты отрезаны стенами.
	for c in CASTLE_BLOCKED_CELLS:
		_city_blocked.append(c)
	for x in range(21, 26):
		_city_blocked.append(Vector2i(x, 8))
	_city_blocked.append(Vector2i(22, 12))
	_city_blocked.append(Vector2i(24, 12))
	var castle: Node3D = (load(CASTLE_PATH) as PackedScene).instantiate()
	castle.name = "Castle"
	castle.position = CASTLE_CENTER
	castle.rotation.y = CASTLE_ROT_Y
	castle.scale = CASTLE_SCALE
	city.add_child(castle)
	_castle_root = castle
	_apply_castle_textures(castle)
	_build_castle_lights(city)
	_build_castle_npcs(city)
	_apply_day_night(_day_night_t)


func _tint_castle_model(root: Node, tint: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var mat := src.duplicate() as StandardMaterial3D
				var c := mat.albedo_color
				mat.albedo_color = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
				mi.set_surface_override_material(i, mat)
	for child in root.get_children():
		_tint_castle_model(child, tint)


func _spawn_castle_model(parent: Node3D, model_path: String, height: float,
		tint: Color, pos: Vector3, yaw: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	var model: Node3D = (load(model_path) as PackedScene).instantiate()
	holder.add_child(model)
	var aabb := _content_aabb(model)
	if aabb.size.y > 0.0001:
		var s: float = height / aabb.size.y
		model.scale = Vector3(s, s, s)
		model.position = Vector3(
			-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
	if tint != Color.WHITE:
		_tint_castle_model(model, tint)
	return holder


func _castle_cell_occupied(n: Dictionary, target: Vector2i) -> bool:
	for m in _castle_npcs:
		if m == n:
			continue
		if bool(m["hopping"]):
			if m["from"] == target or m["to"] == target:
				return true
		elif m["from"] == target:
			return true
	return false


func _castle_pick_next(from: Vector2i, prev: Vector2i, cells: Array,
		self_n: Dictionary = {}) -> Vector2i:
	var options: Array = []
	for pass_i in 2:
		for c in cells:
			if absi(c.x - from.x) + absi(c.y - from.y) != 1:
				continue
			if pass_i == 0 and c == prev:
				continue
			if not self_n.is_empty() and _castle_cell_occupied(self_n, c):
				continue
			options.append(c)
		if not options.is_empty():
			break
	if options.is_empty():
		return from
	return options[_city_rng.randi_range(0, options.size() - 1)]


func _add_castle_walker(parent: Node3D, model_path: String, height: float, tint: Color,
		cells: Array, hop: float, pause_min: float, pause_max: float,
		start_cell: Vector2i) -> void:
	var p := _cell_center(start_cell)
	p.y = CASTLE_GROUND_Y
	var holder := _spawn_castle_model(parent, model_path, height, tint, p, 0.0)
	_castle_npcs.append({
		"node": holder, "cells": cells, "from": start_cell, "to": start_cell,
		"hopping": false, "step_t": 0.0, "hop": hop, "wait": 0.0,
		"pause_min": pause_min, "pause_max": pause_max, "face_yaw": 0.0,
	})


func _build_castle_npcs(city: Node3D) -> void:
	# Король «сидит» на троне: ноги на верхней грани подушки (0.88 в модели
	# × масштаб 0.8), лицом к воротам (+Z).
	var seat_top: float = 0.88 * CASTLE_SCALE.y + 0.005
	var king_pos := _castle_world(0.0, -3.42, 0.0)
	king_pos.y = seat_top
	_castle_king = _spawn_castle_model(city, "res://assets/models/white/king_white.glb",
		0.54, Color.WHITE, king_pos, 0.0)
	_castle_king.name = "CastleKing"
	# Двое стражников у входа в замок (внутри, по бокам от ворот),
	# стоят лицом друг к другу.
	for i in 2:
		var guard_cell := Vector2i(22 + i * 2, 12)
		var gp := _cell_center(guard_cell)
		gp.y = CASTLE_GROUND_Y
		# Модель коня смотрит по локальной +X, поэтому yaw 0 — лицом вправо
		# (на второго стражника), PI — лицом влево.
		var guard_yaw: float = 0.0 if i == 0 else PI
		var guard := _spawn_castle_model(city, "res://assets/models/black/knight_black.glb",
			0.58, Color.WHITE, gp, guard_yaw)
		guard.name = "CastleGuard%d" % (i + 1)
	# Принцесса неспешно ходит по спальне (столбец 17 занят кроватью).
	_add_castle_walker(city, "res://assets/models/white/queen_white.glb", 0.52,
		Color(1.0, 0.62, 0.82),
		[Vector2i(18, 11), Vector2i(19, 11), Vector2i(18, 12), Vector2i(19, 12)],
		0.10, 0.15, 0.6, Vector2i(18, 11))
	# Прислуга — две пешки в комнате прислуги, разной выдержки на клетке.
	var servant_cells := [Vector2i(18, 8), Vector2i(19, 8), Vector2i(18, 9), Vector2i(19, 9)]
	_add_castle_walker(city, "res://assets/models/white/pawn_white.glb", 0.46,
		Color(0.86, 0.78, 0.60), servant_cells, 0.12, 0.25, 0.75, Vector2i(18, 8))
	_add_castle_walker(city, "res://assets/models/white/pawn_white.glb", 0.46,
		Color(0.72, 0.80, 0.92), servant_cells, 0.12, 0.6, 1.4, Vector2i(19, 9))
	# Стражник ходит по комнате стражи.
	_add_castle_walker(city, "res://assets/models/black/knight_black.glb", 0.56,
		Color.WHITE, [Vector2i(28, 11), Vector2i(28, 12)], 0.10, 0.3, 0.9,
		Vector2i(28, 11))


func _update_castle_npcs(delta: float) -> void:
	for n in _castle_npcs:
		var holder: Node3D = n["node"]
		if bool(n["hopping"]):
			n["step_t"] = float(n["step_t"]) + delta / CITY_NPC_HOP_TIME
			if float(n["step_t"]) >= 1.0:
				n["from"] = n["to"]
				n["hopping"] = false
				n["step_t"] = 0.0
				n["wait"] = _city_rng.randf_range(
					float(n["pause_min"]), float(n["pause_max"]))
		if not bool(n["hopping"]):
			if float(n["wait"]) > 0.0:
				n["wait"] = maxf(0.0, float(n["wait"]) - delta)
				var rest := _cell_center(n["from"])
				rest.y = CASTLE_GROUND_Y
				holder.position = rest
				holder.rotation.y = float(n["face_yaw"])
				continue
			var next_cell: Vector2i = _castle_pick_next(
				n["from"], n["from"], n["cells"], n)
			if next_cell == n["from"]:
				var hold := _cell_center(n["from"])
				hold.y = CASTLE_GROUND_Y
				holder.position = hold
				continue
			n["to"] = next_cell
			n["hopping"] = true
			n["step_t"] = 0.0
			var fp := _cell_center(n["from"])
			var tp := _cell_center(next_cell)
			n["face_yaw"] = atan2(tp.x - fp.x, tp.z - fp.z)
		var from_c: Vector2i = n["from"]
		var to_c: Vector2i = n["to"]
		var t: float = clampf(float(n["step_t"]), 0.0, 1.0)
		var from_p := _cell_center(from_c)
		var to_p := _cell_center(to_c)
		var pos := from_p.lerp(to_p, t)
		pos.y = CASTLE_GROUND_Y + sin(t * PI) * float(n["hop"])
		holder.position = pos
		holder.rotation.y = float(n["face_yaw"])


func _prepare_roof_materials(root: Node, meshes: Array, mats: Array) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				meshes.append(mi)
				for i in mi.mesh.get_surface_count():
					var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
					if src == null:
						continue
					var mat := src.duplicate() as StandardMaterial3D
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mi.set_surface_override_material(i, mat)
					mats.append(mat)
		_prepare_roof_materials(child, meshes, mats)


func _update_shop_roof(delta: float) -> void:
	var inside: bool = _cell in SHOP_INSIDE_CELLS
	var target := SHOP_ROOF_CLEAR if inside else SHOP_ROOF_OPAQUE
	if is_equal_approx(_shop_roof_alpha, target):
		return
	_shop_roof_alpha = move_toward(_shop_roof_alpha, target, delta / SHOP_ROOF_FADE)
	_apply_shop_roof_alpha()


func _apply_shop_roof_alpha() -> void:
	for mat in _shop_roof_mats:
		var c := mat.albedo_color
		c.a = _shop_roof_alpha
		mat.albedo_color = c
	var solid := _shop_roof_alpha > 0.9
	for mi in _shop_roof_meshes:
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# Подпись над лавкой скрывается вместе с крышей, чтобы не закрывать интерьер.
	if _shop_label != null:
		_shop_label.visible = _shop_roof_alpha > 0.5
	if _shop_merchant_label != null:
		_shop_merchant_label.visible = _shop_roof_alpha <= 0.5


func _update_wardrobe_roof(delta: float) -> void:
	var inside: bool = _cell in WARDROBE_INSIDE_CELLS
	var target := WARDROBE_ROOF_CLEAR if inside else WARDROBE_ROOF_OPAQUE
	if is_equal_approx(_wardrobe_roof_alpha, target):
		return
	_wardrobe_roof_alpha = move_toward(_wardrobe_roof_alpha, target, delta / WARDROBE_ROOF_FADE)
	_apply_wardrobe_roof_alpha()


func _apply_wardrobe_roof_alpha() -> void:
	for mat in _wardrobe_roof_mats:
		var c := mat.albedo_color
		c.a = _wardrobe_roof_alpha
		mat.albedo_color = c
	var solid := _wardrobe_roof_alpha > 0.9
	for mi in _wardrobe_roof_meshes:
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# Подпись над гардеробом скрывается вместе с крышей, чтобы не закрывать интерьер.
	if _wardrobe_label != null:
		_wardrobe_label.visible = _wardrobe_roof_alpha > 0.5


## Можно ли сделать шаг с текущей клетки в target: стены/мебель лавки и
## гардероба имеют коллизию, войти и выйти можно только через дверь.
func _can_step_to(target: Vector2i) -> bool:
	if target in _city_blocked:
		return false
	if target in SHOP_BLOCKED_CELLS:
		return false
	if target == SHOP_PAD_CELL and _cell != SHOP_DOOR_OUTSIDE:
		return false
	if _cell == SHOP_PAD_CELL and target != SHOP_DOOR_OUTSIDE:
		return false
	if target in WARDROBE_BLOCKED_CELLS:
		return false
	if target == WARDROBE_CELL and _cell != WARDROBE_DOOR_OUTSIDE:
		return false
	if _cell == WARDROBE_CELL and target != WARDROBE_DOOR_OUTSIDE:
		return false
	if target == GUIDE_CELL:
		return false
	return true


func _check_shop() -> void:
	_shop_at_pad = _cell == SHOP_PAD_CELL
	if not _shop_at_pad and _merchant_open:
		_close_merchant()
	_update_interact_prompt()


func _check_teleport() -> void:
	_portal_at = -1
	for i in _teleport_markers.size():
		var m: Dictionary = _teleport_markers[i]
		if m["cell"] == _cell:
			_portal_at = i
			break


func _do_teleport() -> void:
	if _portal_at < 0:
		return
	var m: Dictionary = _teleport_markers[_portal_at]
	_teleporting = true
	_update_mouse_capture()
	var mode_val: String = m["mode"]
	if mode_val != "":
		GameState.mode = mode_val
	var variant_val: String = m["variant"]
	if variant_val != "":
		GameState.variant = variant_val
	var diff_val: String = m["difficulty"]
	if diff_val != "":
		GameState.bot_difficulty = diff_val
	Transitions.goto_scene(m["scene"])


func _on_back_pressed() -> void:
	_set_mouse_captured(false)
	Transitions.goto_scene("res://scenes/menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _pause_open:
		if event.is_action_pressed("ui_cancel"):
			if _pause_settings_overlay != null:
				_close_pause_settings()
			else:
				_set_pause_open(false)
		return
	if _merchant_open:
		if event.is_action_pressed("ui_cancel"):
			_close_merchant()
		return
	if _guide_open:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			_close_guide()
		return
	if _wardrobe_open:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			_wardrobe_open = false
			_update_sticker_panel()
			_update_interact_prompt()
		return
	if event.is_action_pressed("ui_accept"):
		if _portal_at == 0:
			_open_guide()
		elif _portal_at >= 0:
			_do_teleport()
		elif _shop_at_pad:
			_open_merchant_dialog()
		elif _wardrobe_at_pad:
			_wardrobe_open = true
			_update_sticker_panel()
			_update_interact_prompt()
		elif _guide_at:
			_open_guide()
		return
	if event.is_action_pressed("ui_cancel"):
		_set_pause_open(true)
		return
	# Камера: скрытый курсор вращает её при движении мыши, колесо — зум.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if not _mouse_captured and get_viewport().gui_get_hovered_control() != null:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist * 0.9, CAM_MIN_DIST, CAM_MAX_DIST)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist * 1.1, CAM_MIN_DIST, CAM_MAX_DIST)
	elif event is InputEventMouseMotion:
		if _mouse_captured:
			var mm := event as InputEventMouseMotion
			_cam_yaw -= mm.relative.x * CAM_ORBIT_SENS
			_cam_tilt = clampf(_cam_tilt - mm.relative.y * CAM_ORBIT_SENS,
				CAM_MIN_TILT, CAM_MAX_TILT)
