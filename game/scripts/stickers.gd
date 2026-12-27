class_name Stickers
extends RefCounted
## Наклейки на фигуры (пешки).
##
## Каталог берётся из res://assets/stickers/stickers.json, картинки — PNG с
## прозрачностью из res://assets/stickers/. Наклейка крепится к узлу модели
## (GLB) как дочерний MeshInstance3D: полоса, обёрнутая вокруг фигуры по её
## реальному профилю (по вершинам меша), поэтому она прилегает к корпусу
## и наследует масштаб пешки (в лобби 26×, в 3D-партии 1×).
##
## Координаты — в единицах модели пешки: высота белой пешки 0.05,
## основание на y=0, «лицо» смотрит в +Z.

const DIR := "res://assets/stickers/"
const MANIFEST := "res://assets/stickers/stickers.json"
const LAYER_META := "sticker_layer"
const PAINT_META := "paint_layer"
const STICKER_SHADER := "res://shaders/sticker.gdshader"

const DEFAULT_Y := 0.006
const DEFAULT_WIDTH := 0.014
const DEFAULT_HEIGHT := 0.007
const DEFAULT_YAW_DEG := 0.0
const DEFAULT_ROT_DEG := 0.0

const WRAP_SEGMENTS := 10
const WRAP_ROWS := 5
const SURFACE_OFFSET := 0.0006
## Слой рисунка кистью чуть ниже наклеек, чтобы те ложились поверх.
const PAINT_OFFSET := 0.00035
const PAINT_SEGMENTS := 48

static var _cache: Array[Dictionary] = []
static var _loaded := false
static var _profile_cache: Dictionary = {}


## Список наклеек из манифеста (с подставленными значениями по умолчанию).
static func catalog() -> Array[Dictionary]:
	if _loaded:
		return _cache
	_loaded = true
	_cache = []
	if not FileAccess.file_exists(MANIFEST):
		push_warning("Stickers: нет манифеста %s" % MANIFEST)
		return _cache
	var data = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not (data is Dictionary):
		push_warning("Stickers: не удалось разобрать %s" % MANIFEST)
		return _cache
	var items = data.get("stickers", [])
	if not (items is Array):
		return _cache
	for entry in items:
		if not (entry is Dictionary):
			continue
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		var file := str(entry.get("file", id + ".png"))
		if not ResourceLoader.exists(DIR + file):
			push_warning("Stickers: у наклейки %s нет файла %s" % [id, DIR + file])
			continue
		_cache.append({
			"id": id,
			"name": str(entry.get("name", id)),
			"file": file,
			"y": float(entry.get("y", DEFAULT_Y)),
			"width": float(entry.get("width", DEFAULT_WIDTH)),
			"height": float(entry.get("height", DEFAULT_HEIGHT)),
			"yaw_deg": float(entry.get("yaw_deg", DEFAULT_YAW_DEG)),
			"rot_deg": float(entry.get("rot_deg", DEFAULT_ROT_DEG)),
		})
	return _cache


## Сбросить кэш каталога (например, после правки stickers.json).
static func reload() -> void:
	_loaded = false
	_cache = []
	_profile_cache.clear()


static func get_sticker(id: String) -> Dictionary:
	for s in catalog():
		if s["id"] == id:
			return s
	return {}


## Перерисовать наклейки на модели: старые убрать, надеть перечисленные id.
## placements — необязательный словарь id -> {"y": ..., "yaw_deg": ...};
## если для наклейки есть место, оно перекрывает значения из каталога.
static func apply(piece: Node3D, ids: Array, placements: Dictionary = {}) -> void:
	if piece == null:
		return
	clear(piece)
	if ids.is_empty():
		return
	var mesh_node := _find_model_mesh(piece)
	if mesh_node == null:
		push_warning("Stickers: у модели %s не найден меш для наклейки" % piece.name)
		return
	var profile := _radius_profile(mesh_node.mesh)
	if profile.is_empty():
		return
	for raw_id in ids:
		var id := str(raw_id)
		var base := get_sticker(id)
		if base.is_empty():
			continue
		var s := base.duplicate()
		if placements.has(id) and placements[id] is Dictionary:
			var pl: Dictionary = placements[id]
			if pl.has("y"):
				s["y"] = float(pl["y"])
			if pl.has("yaw_deg"):
				s["yaw_deg"] = float(pl["yaw_deg"])
			if pl.has("rot_deg"):
				s["rot_deg"] = float(pl["rot_deg"])
		var arr_mesh := _build_wrap_mesh(profile, s)
		if arr_mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Sticker_" + id
		mi.mesh = arr_mesh
		var mat := ShaderMaterial.new()
		mat.shader = load(STICKER_SHADER) as Shader
		mat.set_shader_parameter("tex", load(DIR + str(s["file"])) as Texture2D)
		mat.set_shader_parameter("rot", deg_to_rad(float(s.get("rot_deg", 0.0))))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta(LAYER_META, true)
		piece.add_child(mi)


## Убрать все наклейки с модели (рисунок кистью остаётся).
static func clear(piece: Node3D) -> void:
	if piece == null:
		return
	for ch in piece.get_children():
		if ch.has_meta(LAYER_META):
			piece.remove_child(ch)
			ch.queue_free()


## Публичный профиль модели пешки (для попадания лучом из превью).
static func model_profile(piece: Node3D) -> Array:
	var mesh_node := _find_model_mesh(piece)
	if mesh_node == null or mesh_node.mesh == null:
		return []
	return _radius_profile(mesh_node.mesh)


## Высота модели пешки в её единицах (0.05 у стандартной пешки).
static func model_height(piece: Node3D) -> float:
	var profile := model_profile(piece)
	if profile.is_empty():
		return 0.0
	return (profile[-1] as Vector2).x


static func radius_at(profile: Array, y: float) -> float:
	return _radius_at(profile, y)


## Слой рисунка кистью: полная обёртка вокруг пешки с цилиндрической UV.
## Текстура — общая для всех пешек (GameState.paint_texture), поэтому
## обновление пикселей сразу видно везде без пересборки меша.
## texture == null — убрать слой.
static func apply_paint(piece: Node3D, texture: Texture2D) -> void:
	if piece == null:
		return
	for ch in piece.get_children():
		if ch.has_meta(PAINT_META):
			piece.remove_child(ch)
			ch.queue_free()
	if texture == null:
		return
	var mesh_node := _find_model_mesh(piece)
	if mesh_node == null or mesh_node.mesh == null:
		return
	var profile := _radius_profile(mesh_node.mesh)
	if profile.is_empty():
		return
	var mesh := _build_paint_mesh(profile)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "PaintLayer"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Без освещения: иначе чёрная краска на теневой стороне пешки
	# выглядит серой/белой в зависимости от поворота и света.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 0.55
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(PAINT_META, true)
	piece.add_child(mi)


static func _build_paint_mesh(profile: Array) -> ArrayMesh:
	var top: float = maxf((profile[-1] as Vector2).x, 0.0001)
	var rows: Array = profile.duplicate()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in rows.size():
		var p: Vector2 = rows[j]
		var r := p.y + PAINT_OFFSET
		var v := 1.0 - p.x / top
		for i in PAINT_SEGMENTS + 1:
			var u := float(i) / float(PAINT_SEGMENTS)
			var theta := -PI + 2.0 * PI * u
			verts.append(Vector3(r * sin(theta), p.x, r * cos(theta)))
			uvs.append(Vector2(u, v))
	for j in rows.size() - 1:
		for i in PAINT_SEGMENTS:
			var a := j * (PAINT_SEGMENTS + 1) + i
			var b := a + 1
			var c := a + PAINT_SEGMENTS + 1
			var d := c + 1
			indices.append_array([a, c, b, b, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Исходный меш фигуры (прямой ребёнок GLB-корня, не контур и не наклейка).
static func _find_model_mesh(piece: Node) -> MeshInstance3D:
	for ch in piece.get_children():
		if ch is MeshInstance3D and not ch.has_meta(LAYER_META):
			return ch as MeshInstance3D
	return null


## Профиль фигуры по высоте: отсортированный массив Vector2(y, радиус)
## по вершинам меша (с объединением вершин на одной высоте).
static func _radius_profile(mesh: Mesh) -> Array:
	if mesh == null:
		return []
	var key := mesh.get_rid().get_id()
	if _profile_cache.has(key):
		return _profile_cache[key]
	var raw: Array = []
	for surf in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surf)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in verts:
			raw.append(Vector2(v.y, sqrt(v.x * v.x + v.z * v.z)))
	raw.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var merged: Array = []
	for p in raw:
		if merged.is_empty() or absf(p.x - (merged[-1] as Vector2).x) > 0.0002:
			merged.append(p)
		elif p.y > (merged[-1] as Vector2).y:
			merged[-1] = Vector2((merged[-1] as Vector2).x, p.y)
	_profile_cache[key] = merged
	return merged


static func _radius_at(profile: Array, y: float) -> float:
	if profile.is_empty():
		return 0.0
	if y <= (profile[0] as Vector2).x:
		return (profile[0] as Vector2).y
	if y >= (profile[-1] as Vector2).x:
		return (profile[-1] as Vector2).y
	for i in range(profile.size() - 1):
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		if y >= a.x and y <= b.x:
			var t := (y - a.x) / maxf(b.x - a.x, 0.00001)
			return lerpf(a.y, b.y, t)
	return (profile[-1] as Vector2).y


## Полоса-наклейка, обёрнутая вокруг фигуры по профилю.
## Ширина задаётся как длина дуги (в единицах модели), высота — по вертикали.
static func _build_wrap_mesh(profile: Array, s: Dictionary) -> ArrayMesh:
	var y_c := float(s["y"])
	var h := float(s["height"])
	var w := float(s["width"])
	var yaw := deg_to_rad(float(s["yaw_deg"]))
	if h <= 0.0 or w <= 0.0:
		return null
	var y0 := y_c - h * 0.5
	var y1 := y_c + h * 0.5
	var r_sum := 0.0
	for j in WRAP_ROWS + 1:
		r_sum += _radius_at(profile, lerpf(y0, y1, float(j) / WRAP_ROWS))
	var r_avg := r_sum / float(WRAP_ROWS + 1)
	if r_avg <= 0.0001:
		return null
	var arc := w / r_avg

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in WRAP_ROWS + 1:
		var fy := float(j) / WRAP_ROWS
		var yy := lerpf(y0, y1, fy)
		var r := _radius_at(profile, yy) + SURFACE_OFFSET
		for i in WRAP_SEGMENTS + 1:
			var fu := float(i) / WRAP_SEGMENTS
			var ang := yaw + (fu - 0.5) * arc
			verts.append(Vector3(r * sin(ang), yy, r * cos(ang)))
			uvs.append(Vector2(fu, 1.0 - fy))
	for j in WRAP_ROWS:
		for i in WRAP_SEGMENTS:
			var a := j * (WRAP_SEGMENTS + 1) + i
			var b := a + 1
			var c := a + WRAP_SEGMENTS + 1
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
