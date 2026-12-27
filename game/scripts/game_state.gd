extends Node

## Режим игры, выбранный в меню режимов: "local", "bot" или "online".
## Автолоад, чтобы выбор переживал смену сцены и рестарт.
var mode := "local"

## Вариант шахмат, выбранный в меню вариантов: "classic", "3d" или "dlc".
## Автолоад, чтобы выбор переживал смену сцены и рестарт.
var variant := "3d"

## Цвет в онлайн-режиме: "white" (создатель комнаты) или "black" (подключившийся).
## Автолоад, чтобы цвет переживал смену сцены.
var my_color := "white"

## Сложность бота в режиме «Игра с ботом»: "easy", "medium" или "hard".
## Автолоад, чтобы выбор переживал смену сцены и рестарт.
var bot_difficulty := "hard"

## Наклейки, надетые пользователем на своего короля (id из stickers.json).
## Хранятся в профиле аккаунта, чтобы не пропадать между запусками.
signal stickers_changed
## Рисунок кистью по королю изменился (загрузка/очистка/конец штриха).
signal paint_changed
## Список аккаунтов или выбранный аккаунт изменились.
signal accounts_changed

const PROFILE_PATH := "user://profile.json"
const ACCOUNTS_PATH := "user://accounts.json"
const MAX_ACCOUNTS := 3
const PROFILE_VERSION := 1
const PAINT_PATH := "user://paint.png"
const PAINT_SIZE := 512

## Путь к файлу профиля; вынесен в переменную, чтобы тесты могли подменить.
var profile_path := PROFILE_PATH
## Путь к файлу аккаунтов и сами аккаунты (до трёх):
## [{"id": String, "nickname": String, "color": "white"|"black"}].
## У каждого аккаунта свой профиль user://profile_<id>.json.
var accounts_path := ACCOUNTS_PATH
var accounts: Array = []
var current_account_id := ""
## Куплена ли у торговца базовая колода фигур. Пока false, в партиях
## 2D/3D у игрока на доске только его король, а у противника — все фигуры.
var base_deck_bought := false
## Открыты ли особые 2D-режимы (модификаторы и случайные события).
## Открываются после победы над ботом средней сложности.
var special_modes_unlocked := false
## Навык адаптивного 2D-бота для этого аккаунта: 0 — лёгкий, 50 — средний,
## 100 — сложный. Меняется после партий с адаптивным ботом.
var bot_skill := 50.0
var equipped_stickers: Array[String] = []
## Место каждой наклейки: id -> {"y": float, "yaw_deg": float, "rot_deg": float}.
## Нет записи — используется место по умолчанию из stickers.json.
var sticker_placements: Dictionary = {}

## Рисунок кистью: PNG с прозрачным фоном, цилиндрическая развёртка короля
## (u — вокруг, v — по высоте). У каждого аккаунта свой файл
## user://paint_<id>.png; user://paint.png — только запасной путь без аккаунта.
var paint_path := PAINT_PATH
var paint_image: Image
var paint_texture: ImageTexture
var paint_empty := true


func _ready() -> void:
	load_accounts()
	if current_account_id != "":
		profile_path = account_profile_path(current_account_id)
		paint_path = account_paint_path(current_account_id)
	load_profile()
	load_paint()


## Сцена партии для выбранного варианта: 3D-шахматы или обычные.
func main_scene_path() -> String:
	return "res://scenes/main_3d.tscn" if variant == "3d" else "res://scenes/main.tscn"


# -------------------------------------------------------------------- аккаунты

func account_profile_path(id: String) -> String:
	return "user://profile_%s.json" % id


func account_paint_path(id: String) -> String:
	return "user://paint_%s.png" % id


func get_account(id: String) -> Dictionary:
	for acc in accounts:
		if acc is Dictionary and str(acc.get("id", "")) == id:
			return acc
	return {}


func has_account(id: String) -> bool:
	return not get_account(id).is_empty()


func current_account() -> Dictionary:
	if current_account_id == "":
		return {}
	return get_account(current_account_id)


## Цвет фигур выбранного аккаунта: "white" или "black" (без аккаунта — белые).
func player_color() -> String:
	var acc := current_account()
	return "black" if str(acc.get("color", "white")) == "black" else "white"


func _generate_account_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	for attempt in 32:
		var id := ""
		for i in 8:
			id += alphabet[rng.randi_range(0, alphabet.length() - 1)]
		if not has_account(id):
			return id
	return "ACC%d" % Time.get_ticks_usec()


func load_accounts() -> void:
	accounts.clear()
	current_account_id = ""
	if not FileAccess.file_exists(accounts_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(accounts_path))
	if not (data is Dictionary):
		return
	var list = data.get("accounts", [])
	if list is Array:
		for raw in list:
			if not (raw is Dictionary):
				continue
			var id := str(raw.get("id", ""))
			if id == "" or has_account(id):
				continue
			accounts.append({
				"id": id,
				"nickname": str(raw.get("nickname", "Игрок")),
				"color": "black" if str(raw.get("color", "white")) == "black" else "white",
			})
			if accounts.size() >= MAX_ACCOUNTS:
				break
	var cur := str(data.get("current", ""))
	if cur != "" and has_account(cur):
		current_account_id = cur


func save_accounts() -> void:
	var f := FileAccess.open(accounts_path, FileAccess.WRITE)
	if f == null:
		push_warning("GameState: не удалось записать аккаунты %s" % accounts_path)
		return
	f.store_string(JSON.stringify({
		"version": 1,
		"current": current_account_id,
		"accounts": accounts,
	}, "\t"))
	f.close()


## Создать аккаунт (не больше трёх), выбрать его и начать с чистого профиля
## и чистого холста (краска прошлых аккаунтов не переносится).
## Возвращает запись аккаунта или {} при достижении лимита.
func create_account(nickname: String, color: String) -> Dictionary:
	if accounts.size() >= MAX_ACCOUNTS:
		return {}
	if current_account_id != "":
		save_profile()
		save_paint()
	var nick := nickname.strip_edges()
	if nick == "":
		nick = "Игрок %d" % (accounts.size() + 1)
	var acc := {
		"id": _generate_account_id(),
		"nickname": nick,
		"color": "black" if color == "black" else "white",
	}
	accounts.append(acc)
	current_account_id = str(acc["id"])
	profile_path = account_profile_path(current_account_id)
	paint_path = account_paint_path(current_account_id)
	var paint_abs := ProjectSettings.globalize_path(paint_path)
	if FileAccess.file_exists(paint_path):
		DirAccess.remove_absolute(paint_abs)
	base_deck_bought = false
	special_modes_unlocked = false
	bot_skill = 50.0
	equipped_stickers.clear()
	sticker_placements.clear()
	load_paint()
	save_accounts()
	save_profile()
	stickers_changed.emit()
	accounts_changed.emit()
	return acc


## Выбрать существующий аккаунт: сохранить текущий прогресс и загрузить его
## профиль и рисунок.
func select_account(id: String) -> bool:
	if not has_account(id):
		return false
	if current_account_id == id:
		return true
	if current_account_id != "":
		save_profile()
		save_paint()
	current_account_id = id
	profile_path = account_profile_path(id)
	paint_path = account_paint_path(id)
	load_profile()
	load_paint()
	save_accounts()
	accounts_changed.emit()
	return true


## Удалить аккаунт вместе с его профилем и рисунком. Если удалён текущий —
## выбор сбрасывается, а данные в памяти очищаются.
func delete_account(id: String) -> bool:
	if not has_account(id):
		return false
	var was_current := current_account_id == id
	var profile_abs := ProjectSettings.globalize_path(account_profile_path(id))
	if FileAccess.file_exists(account_profile_path(id)):
		DirAccess.remove_absolute(profile_abs)
	var paint_abs := ProjectSettings.globalize_path(account_paint_path(id))
	if FileAccess.file_exists(account_paint_path(id)):
		DirAccess.remove_absolute(paint_abs)
	for i in range(accounts.size() - 1, -1, -1):
		if str(accounts[i].get("id", "")) == id:
			accounts.remove_at(i)
	if was_current:
		current_account_id = ""
		profile_path = PROFILE_PATH
		paint_path = PAINT_PATH
		base_deck_bought = false
		special_modes_unlocked = false
		bot_skill = 50.0
		equipped_stickers.clear()
		sticker_placements.clear()
		load_paint()
		stickers_changed.emit()
	save_accounts()
	accounts_changed.emit()
	return true


# ------------------------------------------------------------------- профиль

func load_profile() -> void:
	equipped_stickers.clear()
	sticker_placements.clear()
	base_deck_bought = false
	special_modes_unlocked = false
	bot_skill = 50.0
	if FileAccess.file_exists(profile_path):
		var text := FileAccess.get_file_as_string(profile_path)
		var data = JSON.parse_string(text)
		if data is Dictionary:
			base_deck_bought = bool(data.get("base_deck_bought", false))
			special_modes_unlocked = bool(data.get("special_modes_unlocked", false))
			var raw_skill = data.get("bot_skill", 50.0)
			if raw_skill is float or raw_skill is int:
				bot_skill = clampf(float(raw_skill), 0.0, 100.0)
		if data is Dictionary and data.get("stickers", []) is Array:
			for raw in data["stickers"]:
				var id := str(raw)
				if id != "" and not (id in equipped_stickers):
					equipped_stickers.append(id)
		var pls = data.get("placements", {}) if data is Dictionary else {}
		if pls is Dictionary:
			for raw_id in pls:
				var pl = pls[raw_id]
				if pl is Dictionary:
					sticker_placements[str(raw_id)] = {
						"y": float(pl.get("y", 0.0)),
						"yaw_deg": float(pl.get("yaw_deg", 0.0)),
						"rot_deg": float(pl.get("rot_deg", 0.0)),
					}
	stickers_changed.emit()


func save_profile() -> void:
	var f := FileAccess.open(profile_path, FileAccess.WRITE)
	if f == null:
		push_warning("GameState: не удалось записать профиль %s" % profile_path)
		return
	var payload := {
		"version": PROFILE_VERSION,
		"base_deck_bought": base_deck_bought,
		"special_modes_unlocked": special_modes_unlocked,
		"bot_skill": bot_skill,
		"stickers": equipped_stickers,
		"placements": sticker_placements,
	}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()


func has_base_deck() -> bool:
	return base_deck_bought


## Купить базовую колоду у торговца: открывает все фигуры в партиях 2D/3D.
func buy_base_deck() -> void:
	if base_deck_bought:
		return
	base_deck_bought = true
	save_profile()


func has_special_modes_unlocked() -> bool:
	return special_modes_unlocked


## Открыть особые 2D-режимы и сохранить прогресс аккаунта.
func unlock_special_modes() -> void:
	if special_modes_unlocked:
		return
	special_modes_unlocked = true
	save_profile()


## Записать результат партии против адаптивного бота: победа усиливает бота,
## ничья/поражение — немного ослабляют, чтобы подстроиться под игрока.
func record_bot_game(player_won: bool, draw: bool = false) -> void:
	var prev := bot_skill
	if player_won:
		bot_skill = clampf(bot_skill + 10.0, 0.0, 100.0)
	elif draw:
		bot_skill = clampf(bot_skill - 2.0, 0.0, 100.0)
	else:
		bot_skill = clampf(bot_skill - 6.0, 0.0, 100.0)
	if not is_equal_approx(prev, bot_skill):
		save_profile()


func has_sticker(id: String) -> bool:
	return id in equipped_stickers


## Надеть/снять наклейку, сохранить в профиль и оповестить сцены.
func set_sticker(id: String, on: bool) -> void:
	var has := id in equipped_stickers
	if on and not has:
		equipped_stickers.append(id)
	elif not on and has:
		equipped_stickers.erase(id)
	else:
		return
	save_profile()
	stickers_changed.emit()


func toggle_sticker(id: String) -> void:
	set_sticker(id, not (id in equipped_stickers))


## Место наклейки на модели: сохранённое или каталоговое по умолчанию.
func get_placement(id: String) -> Dictionary:
	if sticker_placements.has(id) and sticker_placements[id] is Dictionary:
		var pl: Dictionary = sticker_placements[id]
		return {
			"y": float(pl.get("y", 0.0)),
			"yaw_deg": float(pl.get("yaw_deg", 0.0)),
			"rot_deg": float(pl.get("rot_deg", 0.0)),
		}
	var cat := Stickers.get_sticker(id)
	if cat.is_empty():
		return {}
	return {
		"y": float(cat["y"]),
		"yaw_deg": float(cat["yaw_deg"]),
		"rot_deg": float(cat.get("rot_deg", 0.0)),
	}


## Задать место наклейки на модели, сохранить в профиль и оповестить сцены.
## rot_deg < -999 — оставить текущий поворот наклейки.
func set_placement(id: String, y: float, yaw_deg: float, rot_deg: float = -1000.0) -> void:
	var cur := get_placement(id)
	var rot := rot_deg if rot_deg > -999.0 else float(cur.get("rot_deg", 0.0))
	if is_equal_approx(float(cur.get("y", -1.0)), y) \
			and is_equal_approx(float(cur.get("yaw_deg", -1.0)), yaw_deg) \
			and is_equal_approx(float(cur.get("rot_deg", -1.0)), rot):
		return
	sticker_placements[id] = {"y": y, "yaw_deg": yaw_deg, "rot_deg": rot}
	save_profile()
	stickers_changed.emit()


## Живое перемещение/поворот наклейки за мышкой: меняет место в памяти и
## оповещает сцены, но НЕ пишет на диск (save — только по клику).
## rot_deg < -999 — оставить текущий поворот картинки.
## Возвращает true, если место или поворот изменились.
func preview_placement(id: String, y: float, yaw_deg: float, rot_deg: float = -1000.0) -> bool:
	var cur := get_placement(id)
	if cur.is_empty():
		return false
	var rot := rot_deg if rot_deg > -999.0 else float(cur.get("rot_deg", 0.0))
	if is_equal_approx(float(cur.get("y", -1.0)), y) \
			and is_equal_approx(float(cur.get("yaw_deg", -1.0)), yaw_deg) \
			and is_equal_approx(float(cur.get("rot_deg", -1.0)), rot):
		return false
	sticker_placements[id] = {
		"y": y,
		"yaw_deg": yaw_deg,
		"rot_deg": rot,
	}
	stickers_changed.emit()
	return true


## Закрепить место наклейки: записать текущее место в профиль на диск.
func commit_placement(id: String) -> void:
	if not sticker_placements.has(id):
		var cur := get_placement(id)
		if cur.is_empty():
			return
		sticker_placements[id] = cur
	save_profile()


# ------------------------------------------------------------------- рисунок

## Загрузить рисунок с диска (или создать пустой холст).
func load_paint() -> void:
	paint_image = null
	paint_texture = null
	paint_empty = true
	if FileAccess.file_exists(paint_path):
		var img := Image.new()
		if img.load(paint_path) == OK:
			img.convert(Image.FORMAT_RGBA8)
			paint_image = img
			paint_empty = _image_empty(img)
	ensure_paint()
	paint_changed.emit()


func ensure_paint() -> void:
	if paint_image == null:
		paint_image = Image.create(PAINT_SIZE, PAINT_SIZE, false, Image.FORMAT_RGBA8)
		paint_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	if paint_texture == null:
		paint_texture = ImageTexture.create_from_image(paint_image)
	paint_texture.update(paint_image)


func _image_empty(img: Image) -> bool:
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > 0.01:
				return false
	return true


## Мазок кисти в координатах развёртки (u — вокруг [0..1], v — сверху вниз).
## Меняет пиксели в памяти и обновляет текстуру; на диск пишет save_paint().
func paint_dab(u: float, v: float, radius: float, color: Color) -> void:
	if paint_image == null or paint_texture == null:
		ensure_paint()
	var img := paint_image
	var w := img.get_width()
	var h := img.get_height()
	var cx := fposmod(u, 1.0) * float(w)
	var cy := clampf(v, 0.0, 1.0) * float(h)
	var r := int(ceil(radius))
	var x0 := int(floor(cx)) - r
	var x1 := int(floor(cx)) + r
	var y0 := clampi(int(floor(cy)) - r, 0, h - 1)
	var y1 := clampi(int(floor(cy)) + r, 0, h - 1)
	var soft := maxf(radius * 0.35, 1.0)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) + 0.5 - cx
			var dy := float(y) + 0.5 - cy
			var d := sqrt(dx * dx + dy * dy)
			if d > radius:
				continue
			var a := clampf((radius - d) / soft, 0.0, 1.0) * color.a
			if a <= 0.0:
				continue
			var px := posmod(x, w)
			var dst := img.get_pixel(px, y)
			var oa := a + dst.a * (1.0 - a)
			var out := Color(0.0, 0.0, 0.0, 0.0)
			if oa > 0.0001:
				var k := dst.a * (1.0 - a)
				out.r = (color.r * a + dst.r * k) / oa
				out.g = (color.g * a + dst.g * k) / oa
				out.b = (color.b * a + dst.b * k) / oa
				out.a = oa
			img.set_pixel(px, y, out)
	paint_empty = false
	paint_texture.update(img)


## Штрих кистью от (from_u, from_v) к (u, v): мазки с перекрытием, чтобы
## быстрые движения мышки не давали разрывов. from_u < 0 — один мазок.
func paint_stroke(u: float, v: float, radius: float, color: Color,
		from_u: float = -1.0, from_v: float = 0.0) -> void:
	if paint_image == null or paint_texture == null:
		ensure_paint()
	if from_u < 0.0:
		paint_dab(u, v, radius, color)
		return
	var w := paint_image.get_width()
	var h := paint_image.get_height()
	var x0 := fposmod(from_u, 1.0) * float(w)
	var x1 := fposmod(u, 1.0) * float(w)
	var dx := x1 - x0
	if dx > w * 0.5:
		dx -= float(w)
	elif dx < -w * 0.5:
		dx += float(w)
	var dy := (v - from_v) * float(h)
	var dist := sqrt(dx * dx + dy * dy)
	var step := maxf(radius * 0.3, 1.5)
	var n := clampi(int(ceil(dist / step)), 1, 64)
	var y0 := from_v * float(h)
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		paint_dab((x0 + dx * t) / float(w), (y0 + dy * t) / float(h), radius, color)


## Сохранить рисунок на диск (конец штриха) и оповестить сцены.
func save_paint() -> void:
	ensure_paint()
	var err := paint_image.save_png(paint_path)
	if err != OK:
		push_warning("GameState: не удалось записать рисунок %s" % paint_path)
	paint_changed.emit()


## Очистить рисунок и сохранить пустой холст.
func clear_paint() -> void:
	ensure_paint()
	paint_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	paint_empty = true
	paint_texture.update(paint_image)
	save_paint()
