extends RefCounted
## Общий декор зала замка для 2D- и 3D-сцен: деревянная столешница,
## каменные пол и стены, окна с ночным небом, факелы, знамёна и виньетка.

const SHADER_WOOD := "res://shaders/table_wood.gdshader"
const SHADER_STONE := "res://shaders/stone_wall.gdshader"
const SHADER_WINDOW := "res://shaders/window_night.gdshader"
const SHADER_VIGNETTE := "res://shaders/vignette.gdshader"

const FLOOR_Y_2D := -1.5
const DROP_2D := 1.6
const FLOOR_Y_3D := -0.78
const HALF_3D := 3.2


## 2D-сцена: доска близко, видна узкая полоса стены над столом.
static func build_2d(root: Node3D, table: MeshInstance3D) -> Dictionary:
	var res := {"torch_lights": [], "torch_flames": []}
	apply_wood(table, 0.06, 0.9)
	_add_floor(root, FLOOR_Y_2D, 14.0, 0.62, 0.47, 0.024)
	_build_wall(root, res, FLOOR_Y_2D, 4.6, 3.0,
		Vector3(0.0, FLOOR_Y_2D, -DROP_2D), 0.0, "2d", true)
	_build_wall(root, res, FLOOR_Y_2D, 4.6, 3.0,
		Vector3(0.0, FLOOR_Y_2D, DROP_2D), PI, "2d", true)
	_add_vignette(root, 0.55)
	return res


## 3D-сцена: орбитальная камера видит зал со всех сторон.
static func build_3d(root: Node3D, table: MeshInstance3D) -> Dictionary:
	var res := {"torch_lights": [], "torch_flames": []}
	apply_wood(table, 0.11, 0.8)
	_add_floor(root, FLOOR_Y_3D, 9.0, 0.55, 0.42, 0.022)
	var h := HALF_3D
	_build_wall(root, res, FLOOR_Y_3D, h * 2.0, 3.6,
		Vector3(0.0, FLOOR_Y_3D, -h), 0.0, "3d", true)
	_build_wall(root, res, FLOOR_Y_3D, h * 2.0, 3.6,
		Vector3(0.0, FLOOR_Y_3D, h), PI, "3d", true)
	_build_wall(root, res, FLOOR_Y_3D, h * 2.0, 3.6,
		Vector3(-h, FLOOR_Y_3D, 0.0), PI / 2.0, "3d", false)
	_build_wall(root, res, FLOOR_Y_3D, h * 2.0, 3.6,
		Vector3(h, FLOOR_Y_3D, 0.0), -PI / 2.0, "3d", false)
	_add_vignette(root, 0.5)
	add_table_legs(root, 0.34, -0.054, FLOOR_Y_3D)
	return res


## Ножки и царга под столешницей 3D-сцены (видны при орбите сбоку).
static func add_table_legs(root: Node3D, half: float, top_y: float, floor_y: float) -> void:
	var dark := _std(Color(0.17, 0.09, 0.05), 0.78)
	var leg_h: float = top_y - floor_y
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(root, Vector3(0.065, leg_h, 0.065),
				Vector3(sx * half, floor_y + leg_h * 0.5, sz * half), dark)
	for sz in [-1.0, 1.0]:
		_add_box(root, Vector3(half * 2.0, 0.08, 0.03),
			Vector3(0.0, top_y - 0.04, sz * half), dark)
	for sx in [-1.0, 1.0]:
		_add_box(root, Vector3(0.03, 0.08, half * 2.0),
			Vector3(sx * half, top_y - 0.04, 0.0), dark)


static func apply_wood(table: MeshInstance3D, plank_w: float, grain: float) -> void:
	if table == null:
		return
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_WOOD)
	m.set_shader_parameter("plank_width", plank_w)
	m.set_shader_parameter("grain_scale", grain)
	table.material_override = m


static func _add_floor(root: Node3D, y: float, size: float,
		block_w: float, block_h: float, mortar: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Floor"
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_STONE)
	m.set_shader_parameter("plane_mode", 1)
	m.set_shader_parameter("block_w", block_w)
	m.set_shader_parameter("block_h", block_h)
	m.set_shader_parameter("mortar_w", mortar)
	mi.material_override = m
	mi.position = Vector3(0.0, y, 0.0)
	root.add_child(mi)


static func _build_wall(root: Node3D, res: Dictionary, floor_y: float,
		width: float, height: float, pos: Vector3, yaw: float,
		style: String, with_window: bool) -> void:
	var wall := Node3D.new()
	wall.name = "Wall"
	wall.position = pos
	wall.rotation.y = yaw
	root.add_child(wall)

	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, height)
	plane.mesh = pm
	var stone := ShaderMaterial.new()
	stone.shader = load(SHADER_STONE)
	stone.set_shader_parameter("plane_mode", 0)
	if style == "3d":
		stone.set_shader_parameter("block_w", 0.46)
		stone.set_shader_parameter("block_h", 0.23)
		stone.set_shader_parameter("mortar_w", 0.02)
		stone.set_shader_parameter("stone_dark", Color(0.09, 0.095, 0.12))
		stone.set_shader_parameter("stone_mid", Color(0.21, 0.21, 0.23))
		stone.set_shader_parameter("stone_light", Color(0.36, 0.34, 0.35))
	else:
		stone.set_shader_parameter("block_w", 0.36)
		stone.set_shader_parameter("block_h", 0.16)
		stone.set_shader_parameter("mortar_w", 0.016)
	plane.material_override = stone
	plane.rotation.x = PI / 2.0
	plane.position = Vector3(0.0, height * 0.5, 0.0)
	wall.add_child(plane)

	var trim := _std(Color(0.22, 0.21, 0.23), 0.9)
	var iron := _std(Color(0.09, 0.085, 0.095), 0.55, 0.6)
	var cloth := _std(Color(0.34, 0.05, 0.07), 0.92)
	var cloth_blue := _std(Color(0.08, 0.10, 0.26), 0.92)
	var gold := _std(Color(0.72, 0.52, 0.18), 0.45, 0.7)
	var wood := _std(Color(0.19, 0.11, 0.06), 0.85)

	if style == "3d":
		if with_window:
			_build_window(wall, Vector2(1.0, 1.7), 1.30, trim, iron,
				Vector4(0.62, 0.68, 0.10, 0.0), 1.0)
			for sx in [-1.0, 1.0]:
				_build_torch(wall, res, sx * 1.9, 1.42, 1.35, iron, wood)
				_build_banner(wall, sx * 2.62, 0.42, 1.25, 2.20, cloth, gold, trim)
		else:
			for sx in [-1.0, 1.0]:
				_build_torch(wall, res, sx * 0.9, 1.42, 1.35, iron, wood)
				_build_banner(wall, sx * 2.0, 0.42, 1.25, 2.20, cloth_blue, gold, trim)
		var moon := OmniLight3D.new()
		moon.name = "HallLight"
		moon.light_color = Color(1.0, 0.72, 0.45)
		moon.light_energy = 0.35 if with_window else 0.25
		moon.omni_range = 3.5
		moon.position = Vector3(0.0, 2.1, 0.5)
		wall.add_child(moon)
	else:
		if with_window:
			_build_window(wall, Vector2(0.44, 0.95), 0.22, trim, iron,
				Vector4(0.32, 0.14, 0.06, 0.0), 0.72)
		for sx in [-1.0, 1.0]:
			_build_torch(wall, res, sx * 0.62, 0.18, 0.9, iron, wood)
			_build_banner(wall, sx * 1.02, 0.22, 0.52, 0.32, cloth, gold, trim)


static func _build_window(wall: Node3D, size: Vector2, bottom: float,
		trim: Material, iron: Material, moon: Vector4, scale_f: float) -> void:
	var glass := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	glass.mesh = qm
	var sky := ShaderMaterial.new()
	sky.shader = load(SHADER_WINDOW)
	sky.set_shader_parameter("moon_pos", moon)
	glass.material_override = sky
	var cy := bottom + size.y * 0.5
	glass.position = Vector3(0.0, cy, 0.012)
	wall.add_child(glass)

	var j := 0.05
	_add_box(wall, Vector3(j, size.y, 0.10), Vector3(-size.x * 0.5 - j * 0.5, cy, 0.02), trim)
	_add_box(wall, Vector3(j, size.y, 0.10), Vector3(size.x * 0.5 + j * 0.5, cy, 0.02), trim)
	_add_box(wall, Vector3(size.x + j * 3.0, 0.055, 0.16), Vector3(0.0, bottom - 0.027, 0.03), trim)
	_add_box(wall, Vector3(size.x + j * 3.0, 0.055, 0.10), Vector3(0.0, bottom + size.y + 0.027, 0.02), trim)
	# Переплёт: вертикальная стойка и две поперечины.
	_add_box(wall, Vector3(0.024, size.y, 0.03), Vector3(0.0, cy, 0.035), iron)
	_add_box(wall, Vector3(size.x, 0.024, 0.03),
		Vector3(0.0, bottom + size.y * 0.30, 0.035), iron)
	_add_box(wall, Vector3(size.x, 0.024, 0.03),
		Vector3(0.0, bottom + size.y * 0.72, 0.035), iron)

	var moon_light := OmniLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color(0.52, 0.66, 1.0)
	moon_light.light_energy = 0.3 * scale_f
	moon_light.omni_range = 1.6 + 1.8 * scale_f
	moon_light.position = Vector3(0.0, cy, 0.35 + 0.4 * scale_f)
	wall.add_child(moon_light)


static func _build_torch(wall: Node3D, res: Dictionary, x: float, y: float,
		s: float, iron: Material, wood: Material) -> void:
	_add_box(wall, Vector3(0.10 * s, 0.13 * s, 0.025 * s), Vector3(x, y, 0.014 * s), iron)
	var handle := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.012 * s
	hm.bottom_radius = 0.014 * s
	hm.height = 0.19 * s
	handle.mesh = hm
	handle.material_override = wood
	handle.rotation.x = 0.64
	handle.position = Vector3(x, y + 0.075 * s, 0.058 * s)
	wall.add_child(handle)
	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.046 * s
	bm.bottom_radius = 0.028 * s
	bm.height = 0.062 * s
	bowl.mesh = bm
	bowl.material_override = iron
	bowl.position = Vector3(x, y + 0.175 * s, 0.10 * s)
	wall.add_child(bowl)

	var flame_mat := _emissive(Color(1.0, 0.5, 0.13), 2.2)
	var core_mat := _emissive(Color(1.0, 0.84, 0.45), 4.5)
	var flame := Node3D.new()
	flame.position = Vector3(x, y + 0.235 * s, 0.10 * s)
	wall.add_child(flame)
	var glow := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.024 * s
	gm.height = 0.070 * s
	glow.mesh = gm
	glow.material_override = flame_mat
	flame.add_child(glow)
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.012 * s
	cm.height = 0.036 * s
	core.mesh = cm
	core.material_override = core_mat
	core.position = Vector3(0.0, -0.005 * s, 0.0)
	flame.add_child(core)
	(res["torch_flames"] as Array).append(flame)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.30)
	light.light_energy = 0.55 if s < 1.0 else 0.9
	light.omni_range = 2.2 if s < 1.0 else 4.2
	light.position = Vector3(x, y + 0.28 * s, 0.20 * s)
	wall.add_child(light)
	(res["torch_lights"] as Array).append(light)


static func _build_banner(wall: Node3D, x: float, w: float, h: float,
		cy: float, cloth: Material, gold: Material, trim: Material) -> void:
	_add_box(wall, Vector3(w, h, 0.012), Vector3(x, cy, 0.02), cloth)
	_add_box(wall, Vector3(w, h * 0.06, 0.016), Vector3(x, cy - h * 0.28, 0.022), gold)
	_add_box(wall, Vector3(w, h * 0.035, 0.016), Vector3(x, cy - h * 0.46, 0.022), gold)
	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.014 + w * 0.03
	rm.bottom_radius = 0.014 + w * 0.03
	rm.height = w * 1.35
	rod.mesh = rm
	rod.material_override = trim
	rod.rotation.z = PI / 2.0
	rod.position = Vector3(x, cy + h * 0.5 + 0.03, 0.035)
	wall.add_child(rod)


static func _add_vignette(root: Node3D, strength: float) -> void:
	var layer := CanvasLayer.new()
	layer.name = "VignetteLayer"
	layer.layer = 4
	root.add_child(layer)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_VIGNETTE)
	m.set_shader_parameter("strength", strength)
	rect.material = m
	layer.add_child(rect)


static func _std(color: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
