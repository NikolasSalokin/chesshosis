extends SceneTree
## Аккаунты: до трёх, уникальный ID, свой профиль и рисунок у каждого,
## удаление аккаунта и меню выбора/создания/удаления.
## Запуск: godot --headless --path game -s res://tests/test_accounts.gd

var _fail := 0
var _checks := 0
var _gs: Node


func _init() -> void:
	await process_frame
	_gs = root.get_node_or_null("GameState")
	_check(_gs != null, "автолоад GameState доступен")
	if _gs == null:
		_finish()
		return
	var accounts_path := "user://test_accounts_accounts.json"
	var accounts_abs := ProjectSettings.globalize_path(accounts_path)
	if FileAccess.file_exists(accounts_path):
		DirAccess.remove_absolute(accounts_abs)
	# Запоминаем реальное состояние и работаем только с временным файлом.
	var orig_accounts_path: String = _gs.accounts_path
	var orig_accounts: Array = (_gs.accounts as Array).duplicate(true)
	var orig_current: String = _gs.current_account_id
	var orig_profile_path: String = _gs.profile_path
	var orig_paint_path: String = _gs.paint_path
	_gs.accounts_path = accounts_path
	_gs.accounts = []
	_gs.current_account_id = ""
	_gs.base_deck_bought = false
	_gs.equipped_stickers.clear()
	_gs.sticker_placements.clear()

	# --- создание аккаунтов ---
	var a: Dictionary = _gs.create_account("  Аня  ", "white")
	_check(not a.is_empty(), "первый аккаунт создан")
	var a_id := str(a.get("id", ""))
	_check(a_id.length() >= 6, "у аккаунта есть уникальный ID (%s)" % a_id)
	_check(str(a.get("nickname", "")) == "Аня", "ник обрезан по краям")
	_check(str(a.get("color", "")) == "white", "цвет первого аккаунта — белый")
	_check(_gs.paint_empty == true, "у нового аккаунта чистый холст")
	_check(_gs.base_deck_bought == false, "у нового аккаунта нет колоды")
	_check(not FileAccess.file_exists(_gs.paint_path), "файл рисунка нового аккаунта не создан")

	# Рисуем красным и покупаем колоду у первого аккаунта.
	_gs.paint_dab(0.5, 0.5, 6.0, Color(1.0, 0.0, 0.0, 1.0))
	_gs.save_paint()
	var a_paint_path: String = _gs.paint_path
	var a_profile_path: String = _gs.profile_path
	_check(a_paint_path != "user://paint.png", "рисунок хранится в файле аккаунта (%s)" % a_paint_path)
	_check(FileAccess.file_exists(a_paint_path), "рисунок первого аккаунта сохранён")
	_gs.buy_base_deck()
	_check(_gs.base_deck_bought == true, "колода куплена у первого аккаунта")

	# --- второй аккаунт не наследует рисунок и колоду первого ---
	var b: Dictionary = _gs.create_account("Боря", "black")
	var b_id := str(b.get("id", ""))
	_check(not b.is_empty() and b_id != a_id, "второй аккаунт с другим ID")
	_check(_gs.paint_path != a_paint_path, "у второго аккаунта отдельный файл рисунка")
	_check(_gs.paint_empty == true, "у второго аккаунта холст чистый (краска не перенеслась)")
	_check(_gs.base_deck_bought == false, "у второго аккаунта своя (некупленная) колода")
	_check(_gs.player_color() == "black", "цвет второго аккаунта — чёрный")
	_check(FileAccess.file_exists(a_paint_path), "рисунок первого аккаунта не затёрт")
	_gs.paint_dab(0.25, 0.25, 6.0, Color(0.0, 0.0, 1.0, 1.0))
	_gs.save_paint()
	var b_paint_path: String = _gs.paint_path
	_check(FileAccess.file_exists(b_paint_path), "рисунок второго аккаунта сохранён")

	# --- переключение возвращает профиль и рисунок каждого ---
	_check(_gs.select_account(a_id), "переключение на первый аккаунт")
	_check(_gs.base_deck_bought == true, "у первого аккаунта колода сохранилась")
	_check(_gs.paint_empty == false, "у первого аккаунта рисунок загрузился")
	var pa: Color = _gs.paint_image.get_pixel(256, 256)
	_check(pa.r > 0.8 and pa.b < 0.2, "на холсте первого аккаунта красная краска")
	_check(_gs.select_account(b_id), "переключение на второй аккаунт")
	_check(_gs.base_deck_bought == false, "у второго аккаунта колоды нет")
	_check(_gs.paint_empty == false, "у второго аккаунта рисунок загрузился")
	var pb: Color = _gs.paint_image.get_pixel(128, 128)
	_check(pb.b > 0.8 and pb.r < 0.2, "на холсте второго аккаунта синяя краска")

	# --- лимит трёх аккаунтов ---
	var c: Dictionary = _gs.create_account("", "white")
	_check(not c.is_empty(), "третий аккаунт создан")
	_check(str(c.get("nickname", "")) != "", "пустой ник заменён на стандартный")
	_check(_gs.accounts.size() == 3, "всего три аккаунта")
	var d: Dictionary = _gs.create_account("Лишний", "white")
	_check(d.is_empty(), "четвёртый аккаунт не создаётся")
	_check(_gs.accounts.size() == 3, "лимит трёх соблюдён")

	# --- удаление ---
	_check(_gs.delete_account(a_id), "первый аккаунт удалён")
	_check(not _gs.has_account(a_id), "удалённого аккаунта нет в списке")
	_check(not FileAccess.file_exists("user://profile_%s.json" % a_id), "профиль удалён с диска")
	_check(not FileAccess.file_exists(a_paint_path), "рисунок удалённого аккаунта стёрт")
	_check(_gs.has_account(b_id) and _gs.has_account(str(c["id"])), "остальные аккаунты на месте")
	# Удаляем текущий (третий) аккаунт: выбор сбрасывается.
	_check(_gs.select_account(b_id), "выбран второй аккаунт")
	_check(_gs.delete_account(b_id), "текущий второй аккаунт удалён")
	_check(_gs.current_account_id == "", "после удаления текущего выбор сброшен")
	_check(not FileAccess.file_exists(b_paint_path), "рисунок текущего удалённого аккаунта стёрт")
	_check(_gs.accounts.size() == 1, "остался один аккаунт")
	_gs.delete_account(str(c["id"]))
	_check(_gs.accounts.is_empty(), "все аккаунты удалены")

	# --- меню аккаунтов: слоты, создание, удаление ---
	var tr := root.get_node_or_null("Transitions")
	_check(tr != null, "автолоад Transitions доступен")
	var tr_busy: bool = tr.get("_busy") if tr != null else false
	if tr != null:
		tr.set("_busy", true)
	var menu: Control = load("res://scenes/accounts.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	_check(menu.get_node_or_null("Center/Panel") != null or menu.get("_slots_box") != null,
		"меню аккаунтов загрузилось")
	var slots: VBoxContainer = menu.get("_slots_box")
	_check(slots != null and slots.get_child_count() == 3, "в меню три слота аккаунтов")
	_check((menu.get("_create_buttons") as Array).size() == 3, "в пустых слотах есть кнопка создания")
	menu.call("_open_create_form")
	_check((menu.get("_form_box") as Control).visible == true, "форма создания открыта")
	(menu.get("_nick_edit") as LineEdit).text = "Новый"
	(menu.get("_color_option") as OptionButton).selected = 1
	menu.call("_on_create_pressed")
	_check(_gs.accounts.size() == 1, "аккаунт создан из формы меню")
	var new_acc: Dictionary = _gs.accounts[0]
	_check(str(new_acc.get("nickname", "")) == "Новый", "ник из формы сохранён")
	_check(str(new_acc.get("color", "")) == "black", "цвет из формы сохранён")
	menu.call("_on_form_cancel_pressed")
	var new_id := str(new_acc.get("id", ""))
	var card: Node = slots.get_node_or_null("Account_%s" % new_id)
	_check(card != null, "карточка нового аккаунта появилась в списке")
	_check(card != null and card.find_child("DeleteButton", true, false) != null,
		"у карточки аккаунта есть кнопка «Удалить»")
	menu.call("_open_delete_confirm", new_id)
	_check((menu.get("_delete_box") as Control).visible == true, "открыто подтверждение удаления")
	_check((menu.get("_delete_target") as String) == new_id, "подтверждение относится к нужному аккаунту")
	menu.call("_on_delete_confirm_pressed")
	_check(_gs.accounts.is_empty(), "аккаунт удалён через меню")
	_check(slots.get_child_count() == 3 and slots.get_node_or_null("Account_%s" % new_id) == null,
		"карточка удалённого аккаунта исчезла из списка")
	menu.queue_free()
	if tr != null:
		tr.set("_busy", tr_busy)

	# --- вернуть реальное состояние и убрать временный файл ---
	if FileAccess.file_exists(accounts_path):
		DirAccess.remove_absolute(accounts_abs)
	_gs.accounts_path = orig_accounts_path
	_gs.accounts = orig_accounts
	_gs.current_account_id = orig_current
	_gs.profile_path = orig_profile_path
	_gs.paint_path = orig_paint_path
	_gs.load_profile()
	_gs.load_paint()
	_finish()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fail += 1
		print("  FAIL: " + msg)


func _finish() -> void:
	if _fail == 0:
		print("OK: все %d проверок аккаунтов прошли" % _checks)
		quit(0)
	else:
		print("ПРОВАЛ: %d из %d проверок аккаунтов" % [_fail, _checks])
		quit(1)
