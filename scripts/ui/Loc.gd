extends RefCounted
class_name Loc

# =============================================================================
# Kami no Kuni: Sengoku Legends — Central Bilingual Localization (RU <-> EN)
# Auto-detects OS language via GameSettings, supports instant live switching!
# =============================================================================

const EXACT_RU_TO_EN := {
	# Main Menu & Navigation
	"Новая битва": "New Battle",
	"Сказание эпохи Сэнгоку": "Chronicle of the Sengoku Era",
	"Обучение": "Tutorial",
	"Сетевая игра": "Multiplayer",
	"Тренировка": "Training",
	"Настройки": "Settings",
	"Выход": "Exit",
	"Назад": "Back",
	"Закрыть": "Close",
	"В бой!": "To Battle!",
	"Начать тренировку": "Start Training",
	"Начать битву": "Start Battle",
	"Главное меню": "Main Menu",
	"Продолжить игру": "Resume Game",
	"Продолжить": "Continue",
	"Вернуться в меню": "Return to Menu",
	"Начать заново": "Restart",
	"Сдаться": "Surrender",

	# Setup Pages (Skirmish / Training)
	"Настройка битвы": "Battle Setup",
	"Выбор клана": "Choose Your Clan",
	"Сложность ИИ": "AI Difficulty",
	"Число игроков": "Players",
	"Открыть карту": "Reveal Map",
	"Открытая карта": "Reveal Map",
	"Лёгкий": "Easy",
	"Обычный": "Normal",
	"Сложный": "Hard",
	"2 игрока": "2 Players",
	"3 игрока": "3 Players",
	"4 игрока": "4 Players",
	"5 игроков": "5 Players",
	"Тренировка и песочница": "Training & Sandbox",
	"Свободный режим без давления ИИ — тестируйте любые юниты, героев, демонов и здания.": "Sandbox mode without AI pressure — test any units, heroes, demons, and buildings freely.",
	"Выберите великий клан Сэнгоку и параметры сражения": "Choose a great Sengoku clan and battle settings",

	# Settings Modal
	"Графика": "Graphics",
	"Качество графики": "Graphics Quality",
	"Обводка кистью укиё-э": "Ukiyo-e Ink Outline",
	"Лучи солнца и отражения": "Sunbeams & Reflections",
	"Масштабирование FSR 2.2": "FSR 2.2 Upscaling",
	"Экспериментальный GI": "Experimental GI",
	"Показатели FPS": "Show FPS Overlay",
	"Звук и интерфейс": "Audio & Interface",
	"Общая громкость": "Master Volume",
	"Музыка": "Music",
	"Звуки боя": "Combat SFX",
	"Без звука": "Mute All",
	"Высота нижней панели": "Bottom HUD Height",
	"Язык / Language": "Language",
	"Язык": "Language",
	"Пауза": "Pause",
	"Пуск": "Play",
	"Меню": "Menu",
	"Диагностика": "Diagnostics",
	"Галерея моделей 4K": "4K Model Gallery",
	"Стресс-тест 400 юнитов": "400-Unit Stress Test",
	"Низкие": "Low",
	"Средние": "Medium",
	"Высокие": "High",
	"Ультра": "Ultra",
	"Ультра 4K": "Ultra 4K",
	"Применить": "Apply",
	"← Назад": "← Back",
	"Диагностика:": "Diagnostics:",
	"Галерея моделей": "Model Gallery",
	"Стресс-тест": "Stress Test",
	"Заново": "Restart",
	"В главное меню": "Main Menu",
	"Число кланов": "Clans",
	"Лёгкая": "Easy",
	"Обычная": "Normal",
	"Сложная": "Hard",
	"1 клан": "1 Clan",
	"2 клана": "2 Clans",
	"3 клана": "3 Clans",
	"4 клана": "4 Clans",
	"5 кланов": "5 Clans",
	"Начать поход": "Start Battle",
	"Свободная долина для испытаний": "Open Valley Sandbox",
	"Призывайте любых воинов, героев и демонов, испытывайте Небесную Кисть Аматэрасу и пути Кармы в удобном темпе. Панель песочницы всегда под рукой в правом верхнем углу.": "Summon any warriors, heroes, and demons, test Amaterasu's Celestial Brush and Karma paths at your own pace. The Sandbox panel is always ready in the top-right corner.",
	"Ода": "Oda",
	"Такэда": "Takeda",
	"Токугава": "Tokugawa",
	"Ига": "Iga",
	"Уэсуги": "Uesugi",
	"Пауза и настройки [Esc]": "Pause & Settings [Esc]",
	"Пауза / Продолжить": "Pause / Resume",
	"Скорость игры": "Game Speed",
	"Сменить время суток [T]": "Cycle Time of Day [T]",
	"Паузой управляет Хост комнаты": "Only the Room Host can pause",
	"Скоростью управляет Хост комнаты": "Only the Room Host can change speed",

	# Top Bar Resources & Time
	"Дерево": "Wood",
	"Рис": "Rice",
	"Золото": "Gold",
	"Камень": "Stone",
	"Люди": "Pop",
	"Дух": "Spirit",
	"День": "Day",
	"Рассвет": "Dawn",
	"Закат": "Dusk",
	"Ночь": "Night",
	"Тории": "Torii",
	"Камера": "Camera",

	# Bottom HUD & Panels
	"Управление кланом": "Clan Command",
	"Крестьяне": "Villagers",
	"Все заняты": "All Busy",
	"Вся армия": "Full Army",
	"Усадьба": "Town Center",
	"Центр клана": "Clan Center",
	"Герой клана": "Clan Hero",
	"Поиск / Алтарь": "Locate / Altar",
	"Кисть Аматэрасу": "Celestial Brush",
	"Цветение": "Bloom",
	"Гроза": "Thunder",
	"Вихрь": "Gale",
	"Суньмо": "Sunmo",
	"Подорвать": "Detonate",
	"Осадная Мастерская": "Siege Workshop",
	"Баранья повозка": "Trojan Ram Cart",
	"Тандзен": "Tanzen",
	"Юкихимэ": "Yukihime",
	"Закрыт": "Locked",
	"Баланс": "Balance",
	"Свиток · K": "Scroll · K",
	"Свиток": "Scroll",
	"Свиток заданий": "Quest Scroll",
	"Воины": "Warriors",
	"Кланы": "Clans",
	"Герои": "Heroes",
	"Демоны": "Demons",
	"Здания": "Buildings",
	"Союзник": "Ally",
	"Враг": "Enemy",
	"★ Командир": "★ Commander",
	"Эпоха IV": "Age IV",
	"Дух MAX": "Spirit MAX",
	"+5000 Рес": "+5000 Res",
	"+100 Кицунэ": "+100 Kitsune",
	"+100 Они": "+100 Oni",
	"Сброс кармы": "Reset Karma",
	"Сброс КД": "Reset CDs",
	"Удалить выбранных": "Delete Selected",
	"ИИ: Выкл": "AI: Off",
	"ИИ: Вкл": "AI: On",
	"Песочница ▸": "Sandbox ▸",
	"Песочница ▾": "Sandbox ▾",
	"Свободны": "Idle",
	"Строить": "Build",
	"Найм": "Train",
	"Технологии": "Technologies",
	"Рынок": "Market",
	"Атака": "Attack",
	"Стоп": "Stop",
	"Патруль": "Patrol",
	"Гарнизон": "Garrison",
	"Выйти": "Ungarrison",
	"Набат": "Town Bell",
	"Снести": "Demolish",
	"Охрана": "Town Guards",
	"Стойка": "Stance",
	"Строй": "Formation",
	"Агрессивная": "Aggressive",
	"Оборона": "Defensive",
	"Держать позицию": "Stand Ground",
	"Победа!": "Victory!",
	"Поражение": "Defeat",

	# Multiplayer Lobby
	"Сетевая игра (Облако)": "Online Multiplayer (Cloud)",
	"Создать комнату": "Create Room",
	"Войти по коду": "Join by Code",
	"Обновить список": "Refresh Rooms",
	"Подключиться": "Connect",
	"Готов": "Ready",
	"Не готов": "Not Ready",
	"Запустить матч": "Launch Match",
	"Покинуть комнату": "Leave Room",
	"Открытые комнаты": "Open Rooms",
	"Игроки в комнате": "Players in Room",
	"Чат комнаты": "Room Chat",
	"Отправить": "Send",
	"Добавить ИИ": "Add AI",
	"Скопировать код": "Copy Code",
	"戦  ·  Онлайн-комнаты • Сервер Render": "戦  ·  Online Rooms • Render Cloud",
	"Имя командира:": "Commander Name:",
	"Число кланов:": "Clans:",
	"Эпоха старта:": "Starting Age:",
	"Код комнаты:": "Room Code:",
	"Стартовый клан": "Starting Clan",
	"Клан можно сменить и внутри комнаты": "You can also switch clan inside the room",
	"Войти по коду комнаты": "Join by Room Code",
	"Код комнаты, напр. GD-ODA42": "Room code, e.g. GD-ODA42",
	"Авто, напр. GD-ODA42": "Auto, e.g. GD-ODA42",
	"Создайте онлайн-комнату или введите код комнаты друга.": "Create an online room or enter a friend's room code.",
	"Пока нет открытых комнат на сервере Render. Создайте свою комнату слева или введите код комнаты друга выше.": "No open rooms on Render right now. Create your room on the left or enter a friend's code above.",
	"Выбор вашего клана": "Choose Your Clan",
	"Наведите для обзора · клик для выбора": "Hover to inspect · click to select",
	"ЧАТ КОМНАТЫ": "ROOM CHAT",
	"Сообщение игрокам в комнате...": "Message players in room...",
	"Кланы:": "Clans:",
	"Эпоха:": "Age:",
	"ИИ:": "AI:",
	"Ожидание старта от хоста…": "Waiting for host to launch…",
	"Ваш клан": "Your Clan",
	"Предпросмотр": "Preview",
	"Выбранный клан": "Selected Clan",
	"ИИ Клан 2": "AI Clan 2",
	"ИИ Клан 3": "AI Clan 3",
	"ИИ Клан 4": "AI Clan 4",
	"ИИ Клан 5": "AI Clan 5",
}

const PHRASE_REPLACEMENTS := [
	# Ordered longest/most specific first!
	["Эпоха I · 弥生 Яёй", "Age I · 弥生 Yayoi"],
	["Эпоха II · 平安 Хэйан", "Age II · 平安 Heian"],
	["Эпоха III · 鎌倉 Камакура", "Age III · 鎌倉 Kamakura"],
	["Эпоха IV · 戦国 Сэнгоку", "Age IV · 戦国 Sengoku"],
	["I · 弥生 Яёй", "I · 弥生 Yayoi"],
	["II · 平安 Хэйан", "II · 平安 Heian"],
	["III · 鎌倉 Камакура", "III · 鎌倉 Kamakura"],
	["IV · 戦国 Сэнгоку", "IV · 戦国 Sengoku"],
	["Эпоха I · Яёй", "Age I · Yayoi"],
	["Эпоха II · Хэйан", "Age II · Heian"],
	["Эпоха III · Камакура", "Age III · Kamakura"],
	["Эпоха IV · Сэнгоку", "Age IV · Sengoku"],
	["WASD — камера · QE — поворот", "WASD — Camera · QE — Orbit"],
	["Священные Тории", "Sacred Torii"],
	["Захвачено", "Captured"],
	["Свиток заданий · 任務", "Quest Scroll · 任務"],
	["В БОЙ! · КЛАН ОДА", "TO BATTLE! · CLAN ODA"],
	["В БОЙ! · КЛАН ТАКЭДА", "TO BATTLE! · CLAN TAKEDA"],
	["В БОЙ! · КЛАН ТОКУГАВА", "TO BATTLE! · CLAN TOKUGAWA"],
	["В БОЙ! · КЛАН ИГА", "TO BATTLE! · CLAN IGA"],
	["В БОЙ! · КЛАН УЭСУГИ", "TO BATTLE! · CLAN UESUGI"],
	["Клан Ода", "Clan Oda"],
	["Клан Такэда", "Clan Takeda"],
	["Клан Токугава", "Clan Tokugawa"],
	["Клан Ига", "Clan Iga"],
	["Клан Уэсуги", "Clan Uesugi"],
	["Уникальный воин:", "Unique Unit:"],
	["В строю:", "Active:"],
	["Свободны:", "Idle:"],
	["Строительство:", "Building:"],
	["Песочница (Союзник)", "Sandbox (Ally)"],
	["Песочница (Враг)", "Sandbox (Enemy)"],
	["ЛКМ — поставить", "LMB — Place"],
	["ЛКМ — применить", "LMB — Cast"],
	["ЛКМ по цели", "LMB on Target"],
	["[Shift] — серия", "[Shift] — Chain"],
	["[Space] — поворот", "[Space] — Rotate"],
	["ПКМ / [Esc] — отмена", "RMB / [Esc] — Cancel"],
	["Атака в движении", "Attack-Move"],
	["Способность героя", "Hero Skill"],
	["ПКМ — Атаковать", "RMB — Attack"],
	["ПКМ — Чинить", "RMB — Repair"],
	["ПКМ — Добывать", "RMB — Gather"],
	["ЛКМ — Подробная информация", "LMB — Details"],
	["Мгновенно", "Instant"],
	["Духа", "Spirit"],
	["Золота", "Gold"],
	["Дерева", "Wood"],
	["Риса", "Rice"],
	["Камня", "Stone"],
	["Зо/с", "G/s"],
	["Дух/с", "Sp/s"],
	["Ур.", "Lv."],
	["Тории ", "Torii "],
	["База", "Base"],
	["Квест", "Quest"],
	["Герой", "Hero"],
	["Враг", "Enemy"],
	["Свободны", "Idle"],
	["Воины", "Army"],
	["Усадьба", "Town Center"],
	["Ратуша", "Town Center"],
	["Минка (Дом)", "Minka House"],
	["Рисовое поле", "Rice Farm"],
	["Рисовый амбар", "Rice Granary"],
	["Лесопилка", "Lumber Camp"],
	["Лагерь рудокопов", "Mining Camp"],
	["Рынок Итиба", "Ichiba Market"],
	["Кузница Кадзия", "Kajiya Forge"],
	["Додзё", "Samurai Dojo"],
	["Стрельбище Кюдзё", "Archery Range"],
	["Конюшня Умая", "Cavalry Stable"],
	["Святилище Дзиндзя", "Shinto Shrine"],
	["Сторожевая башня", "Watch Tower"],
	["Каменная стена", "Stone Wall"],
	["Ворота Мон", "Castle Gate"],
	["Замок Тэнсю", "Tenshu Castle"],
	["Алтарь Героев", "Hero Altar"],
	["Казармы Демонов", "Demon Barracks"],
	["Крестьянин", "Villager"],
	["Асигару", "Ashigaru"],
	["Самурай", "Samurai"],
	["Лучник Юми", "Yumi Archer"],
	["Конный самурай", "Cavalry Samurai"],
	["Синоби", "Shinobi"],
	["Монах Сохэй", "Sohei Monk"],
	["Стрелок Тэппо", "Teppo Gunner"],
	["Даймё", "Daimyo"],
	["Пушка Оцуцу", "Dragon Cannon"],
	["Стрелки Ода Танэгасима", "Oda Tanegashima"],
	["Акадзонаэ Такэда", "Takeda Akazonae"],
	["Хатамото Токугава", "Tokugawa Hatamoto"],
	["Дзёнин Ига", "Iga Jonin"],
	["Ямабуси Уэсуги", "Uesugi Yamabushi"],
	["Демон Онидзюцу", "Hero Onijutsu"],
	["Дзумамото · Посланник Солнца", "Dzumamoto · Solar Sage"],
	["Дзумамото", "Dzumamoto"],
	["Широ · Всадник Дракона", "Shiro · Dragon Rider"],
	["Широ", "Shiro"],
	["Дракон Кансай", "Dragon Kansai"],
	["Терракотовый воин", "Terracotta Warrior"],
	["Злой Дух Акрё", "Akuryo Spirit"],
	["Дзёрогумо", "Jorogumo"],
	["Ондэко · Танцор", "Ondeko Dancer"],
	["Сууиба · Демон Крови", "Suuiba Predator"],
	["Рассвет (Сакура)", "Dawn (Sakura)"],
	["День (Синсю)", "Day (Shinshu)"],
	["Закат (Багряный Эдо)", "Dusk (Crimson Edo)"],
	["Ночь (Фонари Кагура)", "Night (Kagura Lanterns)"],
]


static func _get_gs() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("GameSettings")
	return null


static func lang() -> String:
	var gs := _get_gs()
	if gs != null and gs.get("language") != null:
		return str(gs.get("language"))
	return "ru"


static func is_en() -> bool:
	return lang() == "en"


static func t(ru_text: String, en_text: String = "") -> String:
	if not is_en():
		return ru_text
	if not en_text.is_empty():
		return en_text
	return translate_text(ru_text)


static func meta_name(meta: Dictionary) -> String:
	if is_en():
		var en := str(meta.get("name_en", ""))
		if not en.is_empty():
			return en
	return str(meta.get("name", ""))


static func meta_desc(meta: Dictionary) -> String:
	if is_en():
		var en := str(meta.get("description_en", meta.get("desc_en", "")))
		if not en.is_empty():
			return en
	var ru := str(meta.get("description", meta.get("desc", "")))
	return translate_text(ru) if is_en() else ru


static func translate_text(src: String) -> String:
	if src.is_empty() or not is_en():
		return src
	if EXACT_RU_TO_EN.has(src):
		return str(EXACT_RU_TO_EN[src])
	var trimmed := src.strip_edges()
	if EXACT_RU_TO_EN.has(trimmed):
		return src.replace(trimmed, str(EXACT_RU_TO_EN[trimmed]))
	var out := src
	for pair in PHRASE_REPLACEMENTS:
		var ru_k: String = pair[0]
		if out.contains(ru_k):
			out = out.replace(ru_k, pair[1])
	return out


static func apply_to_tree(root_node: Node) -> void:
	if root_node == null or not is_instance_valid(root_node):
		return
	var en := is_en()
	_apply_recursive(root_node, en)


static func _apply_recursive(node: Node, en: bool) -> void:
	if node.has_meta("_loc_skip") or node.has_meta("_loc_dynamic"):
		for ch in node.get_children():
			_apply_recursive(ch, en)
		return
	if node is OptionButton:
		var ob := node as OptionButton
		if not ob.has_meta("_loc_opt_ru"):
			var orig_items: PackedStringArray = []
			for i in range(ob.item_count):
				orig_items.append(ob.get_item_text(i))
			ob.set_meta("_loc_opt_ru", orig_items)
		var base_items: PackedStringArray = ob.get_meta("_loc_opt_ru")
		for i in range(mini(ob.item_count, base_items.size())):
			var orig := base_items[i]
			var tgt_item := translate_text(orig) if en else orig
			if ob.get_item_text(i) != tgt_item:
				ob.set_item_text(i, tgt_item)
	elif node is Button:
		var b := node as Button
		if not b.text.is_empty():
			if not b.has_meta("_loc_ru"):
				b.set_meta("_loc_ru", b.text)
			var orig_b: String = str(b.get_meta("_loc_ru"))
			var custom_en: String = str(b.get_meta("_loc_en")) if b.has_meta("_loc_en") else ""
			var target_b := (custom_en if not custom_en.is_empty() else translate_text(orig_b)) if en else orig_b
			if b.text != target_b:
				b.text = target_b
	elif node is Label:
		var l := node as Label
		if not l.text.is_empty():
			if not l.has_meta("_loc_ru"):
				l.set_meta("_loc_ru", l.text)
			var orig_l: String = str(l.get_meta("_loc_ru"))
			var custom_en_l: String = str(l.get_meta("_loc_en")) if l.has_meta("_loc_en") else ""
			var target_l := (custom_en_l if not custom_en_l.is_empty() else translate_text(orig_l)) if en else orig_l
			if l.text != target_l:
				l.text = target_l
	elif node is RichTextLabel:
		var rtl := node as RichTextLabel
		if not rtl.text.is_empty():
			if not rtl.has_meta("_loc_ru"):
				rtl.set_meta("_loc_ru", rtl.text)
			var orig_r: String = str(rtl.get_meta("_loc_ru"))
			var custom_en_r: String = str(rtl.get_meta("_loc_en")) if rtl.has_meta("_loc_en") else ""
			var target_r := (custom_en_r if not custom_en_r.is_empty() else translate_text(orig_r)) if en else orig_r
			if rtl.text != target_r:
				rtl.text = target_r
	elif node is LineEdit:
		var le := node as LineEdit
		if not le.placeholder_text.is_empty():
			if not le.has_meta("_loc_ph_ru"):
				le.set_meta("_loc_ph_ru", le.placeholder_text)
			var orig_ph: String = str(le.get_meta("_loc_ph_ru"))
			var target_ph := translate_text(orig_ph) if en else orig_ph
			if le.placeholder_text != target_ph:
				le.placeholder_text = target_ph

	if node is Control:
		var ctrl := node as Control
		if not ctrl.tooltip_text.is_empty():
			if not ctrl.has_meta("_loc_tt_ru"):
				ctrl.set_meta("_loc_tt_ru", ctrl.tooltip_text)
			var orig_tt: String = str(ctrl.get_meta("_loc_tt_ru"))
			var target_tt := translate_text(orig_tt) if en else orig_tt
			if ctrl.tooltip_text != target_tt:
				ctrl.tooltip_text = target_tt

	for ch in node.get_children():
		_apply_recursive(ch, en)
