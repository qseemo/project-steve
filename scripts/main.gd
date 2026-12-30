extends Control
## Project STEVE: the library, a game's page, the settings.

const ACCENT := Color("e8a33d")
const BG := Color("12141b")
const PANEL := Color("1b1e28")
const CARD := Color("232736")
const TEXT := Color("e7e7ea")
const DIM := Color("9a9caa")

var games: Array[Dictionary] = []
var db: Array = []
var filter := ""          # "" all, a system id, or "_recomp"
var search := ""
var selected: Dictionary = {}
var running: Dictionary = {}   # pid -> {"path", "start"}

var _library: Control
var _settings: ScrollContainer
var _sidebar: VBoxContainer
var _grid: HFlowContainer
var _grid_scroll: ScrollContainer
var _empty: VBoxContainer
var _status: Label
var _cover_rects: Dictionary = {}   # cover key -> [TextureRect]
var _placeholders: Dictionary = {}  # system -> Texture2D

var _d_cover: TextureRect
var _d_title: Label
var _d_meta: Label
var _d_choice: OptionButton
var _d_credits: RichTextLabel
var _d_note: Label
var _d_play: Button
var _d_show: Button
var _d_time: Label
var _detail: PanelContainer
var _d_saves_info: Label
var _d_backup: Button
var _d_restore: Button
var _d_open_saves: Button
var _d_mods_box: VBoxContainer
var _d_mods_note: Label
var _cur_locs: Array = []
var _confirm: ConfirmationDialog
var _confirm_cb: Callable
var _tv := false
var _mobile := false
var _mobile_game := {}   # the game started on Android: {path, start}
var _d_desktop: VBoxContainer
var _downloading := false

var _fd: FileDialog
var _fd_target := ""   # "folder", "emu:<system>", "recomp:<id>"
var _path_edits: Dictionary = {}  # "emu:<system>" / "recomp:<id>" -> LineEdit


func _ready() -> void:
	_tv = "--tv" in OS.get_cmdline_user_args()
	_mobile = Mobile.is_mobile()
	if _mobile:
		# phones: the same layout, scaled to the screen (about 540 points tall, so the text is readable)
		var ss := DisplayServer.screen_get_size()
		get_tree().root.content_scale_factor = clamp(min(ss.x, ss.y) / 540.0, 1.0, 3.0)
		Mobile.ensure_storage()
	elif _tv:
		Cfg.fullscreen = true
		# (bigger on big screens; a 1366x768 laptop stays at 1)
		get_tree().root.content_scale_factor = max(1.0, DisplayServer.screen_get_size().y / 900.0)
	theme = _make_theme()
	_build()
	Covers.cover_ready.connect(_on_cover)
	Net.progress.connect(func(t: String) -> void: _status.text = t)
	db = Library.load_recomps()
	_first_run()
	_apply_fullscreen()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_check_running)
	add_child(t)
	_rescan.call_deferred()
	if OS.get_environment("STEVE_SHOT") != "":
		_shots.call_deferred(OS.get_environment("STEVE_SHOT"))


## (tests) pictures of the library, a game's page and the settings, then quits
func _shots(prefix: String) -> void:
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png(prefix + "-library.png")
	for c in _grid.get_children():
		if c is Button and String(c.tooltip_text).begins_with("Monster Hunter 4"):
			c.pressed.emit()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(prefix + "-game.png")
	var sc: ScrollContainer = _detail.get_child(0)
	sc.scroll_vertical = 10000
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(prefix + "-game2.png")
	sc.scroll_vertical = 0
	_show_settings()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(prefix + "-settings.png")
	get_tree().quit()


## On Batocera the ROM folder is known; the emulators already installed are found by themselves.
func _first_run() -> void:
	if _mobile:
		if Cfg.folders.is_empty():
			Cfg.folders.append(Mobile.default_rom_folder())
			Cfg.save()
		return
	var changed := false
	if Cfg.folders.is_empty() and Paths.is_batocera() and DirAccess.dir_exists_absolute("/userdata/roms"):
		Cfg.folders.append("/userdata/roms")
		changed = true
	if _detect_emulators(false) > 0:
		changed = true
	if changed:
		Cfg.save()


## Finds the installed emulators for the consoles that have none set (or for all, with overwrite); how many it set.
func _detect_emulators(overwrite: bool) -> int:
	var n := 0
	for s in Systems.LIST:
		var sid: String = s["id"]
		if s["emu"] == "":
			continue
		if not overwrite and String(Cfg.emulators.get(sid, "")) != "":
			continue
		var d := Emulators.detect(sid)
		if d.is_empty():
			continue
		Cfg.emulators[sid] = d["program"]
		Cfg.emu_args[sid] = d["args"]
		n += 1
	if n > 0:
		Cfg.save()
	return n


# ---------------------------------------------------------------- look

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 17
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_focus_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_stylebox("normal", "Button", _box(CARD, 8))
	th.set_stylebox("hover", "Button", _box(CARD.lightened(0.12), 8))
	th.set_stylebox("pressed", "Button", _box(CARD.lightened(0.2), 8))
	th.set_stylebox("disabled", "Button", _box(CARD.darkened(0.3), 8))
	var focus := _box(Color(0, 0, 0, 0), 8)
	focus.border_color = ACCENT
	focus.set_border_width_all(3)
	th.set_stylebox("focus", "Button", focus)
	th.set_stylebox("panel", "PanelContainer", _box(PANEL, 12))
	th.set_stylebox("normal", "LineEdit", _box(Color("222536"), 6))
	th.set_stylebox("focus", "LineEdit", focus)
	th.set_stylebox("normal", "OptionButton", _box(CARD, 8))
	th.set_stylebox("hover", "OptionButton", _box(CARD.lightened(0.12), 8))
	th.set_stylebox("focus", "OptionButton", focus)
	return th


func _box(c: Color, r: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _label(text: String, size := 0, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


# ---------------------------------------------------------------- layout

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root.add_child(head)
	head.add_child(_label("STEVE", 34, ACCENT))
	var sub := _label("i tuoi giochi, i tuoi emulatori" if _mobile else "recomp quando esistono, emulatori per il resto", 15, DIM)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sub)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var find := LineEdit.new()
	find.placeholder_text = "Cerca…"
	find.custom_minimum_size = Vector2(220, 0)
	find.text_changed.connect(func(t: String) -> void:
		search = t.strip_edges().to_lower()
		_fill_grid())
	head.add_child(find)
	head.add_child(_button("Libreria", _show_library))
	head.add_child(_button("Impostazioni", _show_settings))
	head.add_child(_button("Aggiorna", _rescan))
	if _tv or Paths.is_batocera():
		head.add_child(_button("Esci", func() -> void: get_tree().quit()))

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	# library: systems | games | the game's page
	var lib := HBoxContainer.new()
	lib.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lib.add_theme_constant_override("separation", 12)
	body.add_child(lib)
	_library = lib

	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(210, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lib.add_child(side_scroll)
	_sidebar = VBoxContainer.new()
	_sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(_sidebar)

	var center := Control.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lib.add_child(center)
	_grid_scroll = ScrollContainer.new()
	_grid_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center.add_child(_grid_scroll)
	_grid = HFlowContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid_scroll.add_child(_grid)

	_empty = VBoxContainer.new()
	_empty.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_empty.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_empty.grow_vertical = Control.GROW_DIRECTION_BOTH
	_empty.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty.add_child(_label("La libreria è vuota", 26))
	_empty.add_child(_label("Aggiungi la cartella dove tieni le tue ROM: STEVE trova i giochi da solo.", 16, DIM))
	var add := _button("Aggiungi una cartella…", func() -> void: _browse("folder"))
	add.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_empty.add_child(add)
	center.add_child(_empty)

	_build_detail(lib)

	# settings
	_settings = ScrollContainer.new()
	_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings.visible = false
	body.add_child(_settings)

	_status = _label("", 14, DIM)
	root.add_child(_status)

	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "Sì"
	_confirm.cancel_button_text = "No"
	_confirm.confirmed.connect(func() -> void:
		if _confirm_cb.is_valid():
			_confirm_cb.call())
	add_child(_confirm)

	_fd = FileDialog.new()
	_fd.access = FileDialog.ACCESS_FILESYSTEM
	_fd.use_native_dialog = not _mobile
	_fd.dir_selected.connect(_picked)
	_fd.file_selected.connect(_picked)
	add_child(_fd)


func _build_detail(parent: Control) -> void:
	_detail = PanelContainer.new()
	_detail.custom_minimum_size = Vector2(380, 0)
	_detail.visible = false
	parent.add_child(_detail)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	_d_cover = TextureRect.new()
	_d_cover.custom_minimum_size = Vector2(0, 200)
	_d_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_d_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(_d_cover)
	_d_title = _label("", 22)
	_d_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_d_title)
	_d_meta = _label("", 14, DIM)
	_d_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_d_meta)
	v.add_child(_label("Avvio con", 15, DIM))
	_d_choice = OptionButton.new()
	_d_choice.item_selected.connect(_choice_changed)
	v.add_child(_d_choice)
	_d_play = _button("Gioca", _play)
	_d_play.custom_minimum_size = Vector2(0, 52)
	_d_play.add_theme_font_size_override("font_size", 22)
	_d_play.add_theme_stylebox_override("normal", _box(ACCENT.darkened(0.15), 10))
	_d_play.add_theme_stylebox_override("hover", _box(ACCENT, 10))
	_d_play.add_theme_color_override("font_color", Color("1a1308"))
	_d_play.add_theme_color_override("font_hover_color", Color("1a1308"))
	_d_play.add_theme_color_override("font_focus_color", Color("1a1308"))
	v.add_child(_d_play)
	_d_credits = RichTextLabel.new()
	_d_credits.bbcode_enabled = true
	_d_credits.fit_content = true
	_d_credits.scroll_active = false
	_d_credits.add_theme_color_override("default_color", TEXT)
	_d_credits.add_theme_font_size_override("normal_font_size", 15)
	_d_credits.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	v.add_child(_d_credits)
	_d_note = _label("", 14, Color("f0c674"))
	_d_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_d_note)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	v.add_child(dv)
	_d_desktop = dv
	dv.add_child(HSeparator.new())
	dv.add_child(_label("Salvataggi", 15, DIM))
	_d_saves_info = _label("", 14)
	_d_saves_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_d_saves_info)
	var sb := HBoxContainer.new()
	sb.add_theme_constant_override("separation", 6)
	dv.add_child(sb)
	_d_backup = _button("Backup", _backup_now)
	sb.add_child(_d_backup)
	_d_restore = _button("Ripristina", _restore_last)
	sb.add_child(_d_restore)
	_d_open_saves = _button("Apri", func() -> void:
		if not _cur_locs.is_empty():
			var path: String = _cur_locs[0]["path"]
			if FileAccess.file_exists(path):
				OS.shell_show_in_file_manager(path)
			else:
				OS.shell_open(path))
	sb.add_child(_d_open_saves)

	dv.add_child(HSeparator.new())
	dv.add_child(_label("Mod", 15, DIM))
	_d_mods_box = VBoxContainer.new()
	dv.add_child(_d_mods_box)
	_d_mods_note = _label("", 13, DIM)
	_d_mods_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_d_mods_note)
	var om := _button("Apri la cartella delle mod", func() -> void:
		if selected.is_empty():
			return
		var r := Mods.root(selected)
		DirAccess.make_dir_recursive_absolute(r)
		OS.shell_open(r))
	om.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	dv.add_child(om)
	_d_time = _label("", 14, DIM)
	v.add_child(_d_time)
	_d_show = _button("Mostra il file", func() -> void:
		if not selected.is_empty():
			OS.shell_show_in_file_manager(selected["path"]))
	v.add_child(_d_show)
	if _mobile:
		_d_desktop.visible = false
		_d_show.visible = false


# ---------------------------------------------------------------- library

func _rescan() -> void:
	_status.text = "Cerco i giochi…"
	await get_tree().process_frame
	games = Library.scan(Cfg.folders)
	for g in games:
		g["recomps"] = [] if _mobile else Library.recomps_for(g, db)
	var with_recomp := games.filter(func(g: Dictionary) -> bool: return not g["recomps"].is_empty()).size()
	_status.text = "%d giochi, %d con un recomp o un port nativo." % [games.size(), with_recomp]
	if _mobile:
		_status.text = "%d giochi." % games.size()
		if games.is_empty():
			_status.text = ("Nessun gioco: metti le ROM in File > Sul mio iPhone > STEVE > ROMs." if IosBridge.is_ios()
				else "Nessun gioco: metti le ROM in ROMs (una cartella per console) o aggiungi una cartella nelle Impostazioni.")
	if games.is_empty() and Cfg.folders.is_empty():
		_status.text = "Nessuna cartella delle ROM: aggiungine una."
	_fill_sidebar()
	_fill_grid()
	if _settings.visible:
		_fill_settings()


func _fill_sidebar() -> void:
	for c in _sidebar.get_children():
		c.queue_free()
	var counts := {}
	var recomp_count := 0
	for g in games:
		counts[g["system"]] = int(counts.get(g["system"], 0)) + 1
		if not g["recomps"].is_empty():
			recomp_count += 1
	_sidebar.add_child(_side_button("Tutti", games.size(), ""))
	if not _mobile:
		_sidebar.add_child(_side_button("Con recomp", recomp_count, "_recomp"))
	var sep := HSeparator.new()
	_sidebar.add_child(sep)
	for s in Systems.LIST:
		if counts.has(s["id"]):
			_sidebar.add_child(_side_button(s["name"], counts[s["id"]], s["id"]))


func _side_button(text: String, n: int, f: String) -> Button:
	var b := _button("%s  (%d)" % [text, n], func() -> void:
		filter = f
		_fill_sidebar()
		_fill_grid())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if filter == f:
		b.add_theme_stylebox_override("normal", _box(ACCENT.darkened(0.55), 8))
	return b


func _visible_games() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in games:
		if filter == "_recomp" and g["recomps"].is_empty():
			continue
		if filter != "" and filter != "_recomp" and g["system"] != filter:
			continue
		if search != "" and not String(g["name"]).to_lower().contains(search):
			continue
		out.append(g)
	return out


func _fill_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_cover_rects.clear()
	var list := _visible_games()
	_empty.visible = games.is_empty()
	_grid_scroll.visible = not games.is_empty()
	var first: Button = null
	for g in list:
		var card := _make_card(g)
		_grid.add_child(card)
		if first == null:
			first = card
	if first != null and not _settings.visible:
		first.grab_focus.call_deferred()


func _short(name: String) -> String:
	var i := name.find(" (")
	return name.substr(0, i) if i > 0 else name


func _placeholder(system: String) -> Texture2D:
	if _placeholders.has(system):
		return _placeholders[system]
	var hue := float(abs(hash(system)) % 360) / 360.0
	var gt := GradientTexture2D.new()
	gt.width = 64
	gt.height = 90
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	var gr := Gradient.new()
	gr.set_color(0, Color.from_hsv(hue, 0.45, 0.35))
	gr.set_color(1, Color.from_hsv(hue, 0.55, 0.15))
	gt.gradient = gr
	_placeholders[system] = gt
	return gt


func _make_card(g: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(176, 260)
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = g["name"]
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 8
	v.offset_right = -8
	v.offset_top = 8
	v.offset_bottom = -8
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(holder)
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(tr)
	var cover := Covers.get_cover(g)
	if cover != null:
		tr.texture = cover
	else:
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture = _placeholder(g["system"])
		var sys := _label(Systems.name_of(g["system"]), 14, Color(1, 1, 1, 0.7))
		sys.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		sys.grow_horizontal = Control.GROW_DIRECTION_BOTH
		sys.grow_vertical = Control.GROW_DIRECTION_BOTH
		sys.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sys.name = "SystemName"
		holder.add_child(sys)
		var key := Covers.key_of(g)
		if not _cover_rects.has(key):
			_cover_rects[key] = []
		_cover_rects[key].append(tr)
	if not g["recomps"].is_empty():
		var tag := _label(" RECOMP ", 11, Color("1a1308"))
		var st := _box(ACCENT, 4)
		st.content_margin_top = 2
		st.content_margin_bottom = 2
		st.content_margin_left = 4
		st.content_margin_right = 4
		tag.add_theme_stylebox_override("normal", st)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(tag)
	var l := _label(_short(g["name"]), 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	l.custom_minimum_size = Vector2(0, 40)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.focus_entered.connect(_select.bind(g))
	b.pressed.connect(func() -> void:
		_select(g)
		_d_play.grab_focus())
	return b


func _on_cover(key: String, tex: Texture2D) -> void:
	for tr in _cover_rects.get(key, []):
		if is_instance_valid(tr):
			tr.texture = tex
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var n: Node = tr.get_parent().get_node_or_null("SystemName")
			if n != null:
				n.queue_free()
	if not selected.is_empty() and Covers.key_of(selected) == key:
		_d_cover.texture = tex
	_cover_rects.erase(key)


# ---------------------------------------------------------------- a game's page

func _select(g: Dictionary) -> void:
	selected = g
	_detail.visible = true
	var cover := Covers.get_cover(g)
	_d_cover.texture = cover if cover != null else _placeholder(g["system"])
	_d_title.text = g["name"]
	var meta := Systems.name_of(g["system"])
	if g["id"] != "":
		meta += "  •  ID " + g["id"]
	if g["internal"] != "":
		meta += "  •  " + g["internal"]
	_d_meta.text = meta
	_d_choice.clear()
	var pick: String = Cfg.choice.get(g["path"], "")
	var sel := 0
	var i := 0
	if _mobile:
		var p0 := Launcher.plan(g, [], Cfg)
		var cur: String = "a:" + String(p0.get("emu", {}).get("id", ""))
		for e in Mobile.for_system(g["system"]):
			var inst := not Mobile.installed_app(e).is_empty()
			_d_choice.add_item("%s%s" % [e["name"], "" if inst else " (da installare)"])
			_d_choice.set_item_metadata(i, "a:" + String(e["id"]))
			if "a:" + String(e["id"]) == cur:
				sel = i
			i += 1
		if _d_choice.item_count > 0:
			_d_choice.select(sel)
		_refresh_plan()
		var asecs := int(Cfg.playtime.get(g["path"], 0))
		_d_time.text = "Giocato: %s" % _duration(asecs) if asecs > 0 else "Mai giocato con STEVE"
		return
	for r in g["recomps"]:
		_d_choice.add_item("%s (%s)" % [r["name"], r.get("type", "recomp")])
		_d_choice.set_item_metadata(i, r["id"])
		if r["id"] == pick:
			sel = i
		i += 1
	var emu_name: String = Systems.get_system(g["system"]).get("emu", "")
	if emu_name != "":
		_d_choice.add_item("Emulatore: " + emu_name)
		_d_choice.set_item_metadata(i, "emu")
		if pick == "emu":
			sel = i
	if _d_choice.item_count > 0:
		_d_choice.select(sel)
	_refresh_plan()
	var secs := int(Cfg.playtime.get(g["path"], 0))
	_d_time.text = "Giocato: %s" % _duration(secs) if secs > 0 else "Mai giocato con STEVE"


func _choice_changed(index: int) -> void:
	if selected.is_empty():
		return
	Cfg.choice[selected["path"]] = _d_choice.get_item_metadata(index)
	Cfg.save()
	_refresh_plan()


func _current_recomp() -> Dictionary:
	if _d_choice.item_count == 0:
		return {}
	var id = _d_choice.get_item_metadata(_d_choice.selected)
	for r in selected.get("recomps", []):
		if r["id"] == id:
			return r
	return {}


func _refresh_plan() -> void:
	if selected.is_empty():
		return
	if _d_choice.item_count > 0:
		Cfg.choice[selected["path"]] = _d_choice.get_item_metadata(_d_choice.selected)
	var r := _current_recomp()
	if _mobile:
		var ap := Launcher.plan(selected, [], Cfg)
		var e: Dictionary = ap.get("emu", {})
		_d_credits.text = "" if e.is_empty() else "[b]%s[/b]\n[url=%s]%s[/url]%s" % [e["name"], e["get"], e["get"],
			("\n[color=#9a9caa]%s[/color]" % e["note"]) if e.has("note") else ""]
		_d_note.text = "" if ap["ok"] else ap["error"]
		_d_play.disabled = not ap["ok"] and not ap.get("missing", false)
		_d_play.text = ("Scarica %s" % e["name"]) if ap.get("missing", false) else "Gioca"
		return
	if not r.is_empty():
		_d_credits.text = "[b]%s[/b] di [b]%s[/b]\n[url=%s]%s[/url]\n[color=#9a9caa]%s[/color]" % [
			r["name"], r["author"], r["url"], r["url"], r.get("requires", "")]
	else:
		var sys := Systems.get_system(selected["system"])
		if sys.get("emu", "") != "":
			_d_credits.text = "[b]%s[/b]\n[url=%s]%s[/url]" % [sys["emu"], sys["url"], sys["url"]]
		else:
			_d_credits.text = ""
	var p := Launcher.plan(selected, selected["recomps"], Cfg)
	_d_note.text = "" if p["ok"] else p["error"]
	_d_play.disabled = not p["ok"]
	_refresh_saves(p)
	_refresh_mods(p)
	if _is_running(selected["path"]):
		_d_play.disabled = true
		_d_play.text = "In esecuzione…"
	else:
		_d_play.text = "Gioca"


func _refresh_saves(p: Dictionary) -> void:
	_cur_locs = Saves.locations(selected, p) if p.get("ok", false) else []
	var backups := Saves.list_backups(selected)
	var t := ""
	if _cur_locs.is_empty():
		t = "Non trovati per questo modo di avvio (forse non hai ancora salvato)."
	else:
		var names: Array = []
		for l in _cur_locs:
			names.append(l["label"])
		t = "Trovati: " + ", ".join(PackedStringArray(names))
	if not backups.is_empty():
		t += "\nUltimo backup: %s (%d in tutto)" % [backups[0], backups.size()]
	_d_saves_info.text = t
	_d_backup.disabled = _cur_locs.is_empty()
	_d_restore.disabled = backups.is_empty() or _cur_locs.is_empty()
	_d_open_saves.disabled = _cur_locs.is_empty()


func _backup_now() -> void:
	var dest := Saves.backup(selected, _cur_locs)
	_status.text = ("Backup fatto: " + dest) if dest != "" else "Backup non riuscito."
	_refresh_plan()


func _restore_last() -> void:
	var backups := Saves.list_backups(selected)
	if backups.is_empty():
		return
	var name: String = backups[0]
	_confirm.dialog_text = "Rimetto il backup %s?\nQuello che c'è adesso lo salvo prima in un altro backup." % name
	_confirm_cb = func() -> void:
		var e := Saves.restore(selected, name, _cur_locs)
		_status.text = "Backup %s ripristinato." % name if e == OK else "Ripristino non riuscito."
		_refresh_plan()
	_confirm.popup_centered()


func _refresh_mods(p: Dictionary) -> void:
	for c in _d_mods_box.get_children():
		c.queue_free()
	var mods := Mods.available(selected)
	var active: Array = Cfg.mods.get(selected["path"], [])
	var why := Mods.why_not(selected, p) if p.get("ok", false) else ""
	if mods.is_empty():
		_d_mods_note.text = "Nessuna mod. Metti ogni mod in una sua cartella dentro la cartella delle mod di questo gioco." + ("\n" + why if why != "" else "")
	else:
		_d_mods_note.text = why
	for m in mods:
		var cb := CheckBox.new()
		cb.text = m
		cb.button_pressed = m in active
		var path: String = selected["path"]
		cb.toggled.connect(func(on: bool) -> void:
			var list: Array = Cfg.mods.get(path, []).duplicate()
			if on and not m in list:
				list.append(m)
			elif not on:
				list.erase(m)
			Cfg.mods[path] = list
			Cfg.save())
		_d_mods_box.add_child(cb)


func _duration(secs: int) -> String:
	if secs < 3600:
		return "%d min" % max(1, secs / 60)
	return "%d h %02d min" % [secs / 3600, (secs % 3600) / 60]


func _play() -> void:
	if selected.is_empty():
		return
	var p := Launcher.plan(selected, selected["recomps"], Cfg)
	if _mobile:
		if p.get("missing", false):
			Mobile.open_url(p["emu"]["get"])
			return
		if not p["ok"]:
			_d_note.text = p["error"]
			return
		var err := Mobile.launch(p["emu"], selected, Cfg.folders)
		if err != "":
			_d_note.text = err
			return
		_mobile_game = {"path": selected["path"], "start": Time.get_unix_time_from_system()}
		if String(p["emu"].get("mode", "")) == "open":
			_status.text = "Aperto %s: scegli lì %s." % [p["label"], _short(selected["name"])]
		else:
			_status.text = "Avviato %s con %s." % [_short(selected["name"]), p["label"]]
		return
	if not p["ok"]:
		_d_note.text = p["error"]
		return
	if p["kind"] == "emu":
		var warn := Mods.apply(selected, p, Cfg.mods.get(selected["path"], []))
		if warn != "":
			_status.text = warn
	var pid := Launcher.start(p)
	if pid <= 0:
		_d_note.text = "Non sono riuscito ad avviare %s." % p["program"]
		return
	running[pid] = {"path": selected["path"], "start": Time.get_unix_time_from_system()}
	_status.text = "Avviato %s con %s." % [_short(selected["name"]), p["label"]]
	_refresh_plan()


func _is_running(path: String) -> bool:
	for pid in running:
		if running[pid]["path"] == path:
			return true
	return false


func _check_running() -> void:
	var share := Net.download_share()
	if share >= 0.0:
		_status.text = "Scarico… %d%%" % int(share * 100.0)
	for pid in running.keys():
		if not OS.is_process_running(pid):
			var r: Dictionary = running[pid]
			Cfg.add_playtime(r["path"], int(Time.get_unix_time_from_system() - float(r["start"])))
			running.erase(pid)
			if not selected.is_empty() and selected["path"] == r["path"]:
				_select(selected)


# ---------------------------------------------------------------- settings

func _show_library() -> void:
	_settings.visible = false
	_library.visible = true
	_fill_grid()


func _show_settings() -> void:
	_library.visible = false
	_settings.visible = true
	_fill_settings()


func _section(parent: Container, title: String, hint := "") -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(_label(title, 21, ACCENT))
	if hint != "":
		var h := _label(hint, 14, DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(h)
	return v


func _fill_settings() -> void:
	for c in _settings.get_children():
		c.queue_free()
	_path_edits.clear()
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 14)
	_settings.add_child(page)

	var f := _section(page, "Cartelle delle ROM", "STEVE cerca i giochi qui dentro, anche nelle sottocartelle.")
	for folder in Cfg.folders:
		var row := HBoxContainer.new()
		var l := _label(String(folder))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		row.add_child(_button("Rimuovi", func() -> void:
			Cfg.folders.erase(folder)
			Cfg.save()
			_rescan()))
		f.add_child(row)
	var add := _button("Aggiungi una cartella…", func() -> void: _browse("folder"))
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	f.add_child(add)

	if _mobile:
		_fill_mobile_settings(page)
		return
	var e := _section(page, "Emulatori",
		"Il programma di ogni emulatore e i suoi argomenti ({rom} è il gioco). Lascia vuoti gli argomenti per quelli consigliati. "
		+ "\"Scarica\" prende l'ultima versione ufficiale dalla pagina GitHub dell'emulatore.")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	e.add_child(top)
	top.add_child(_button("Trova quelli installati", func() -> void:
		var n := _detect_emulators(false)
		_status.text = "Trovati %d emulatori." % n if n > 0 else "Non ho trovato altri emulatori installati."
		_fill_settings()))
	var all_dl := _button("Scarica quelli che mancano", _download_missing)
	all_dl.disabled = _downloading
	top.add_child(all_dl)
	for s in Systems.LIST:
		if s["emu"] == "":
			continue
		var emu := Emulators.for_system(s["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_l := _label("%s — %s" % [s["name"], s["emu"]], 15)
		name_l.custom_minimum_size = Vector2(250, 0)
		row.add_child(name_l)
		var path := LineEdit.new()
		path.placeholder_text = "dove si trova il programma"
		path.text = Cfg.emulators.get(s["id"], "")
		path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sid: String = s["id"]
		path.text_changed.connect(func(t: String) -> void:
			Cfg.emulators[sid] = t.strip_edges()
			Cfg.save())
		row.add_child(path)
		_path_edits["emu:" + sid] = path
		row.add_child(_button("Sfoglia…", func() -> void: _browse("emu:" + sid)))
		row.add_child(_button("Trova", func() -> void:
			var d := Emulators.detect(sid)
			if d.is_empty():
				_status.text = "%s non è installato qui: puoi scaricarlo." % s["emu"]
			else:
				Cfg.emulators[sid] = d["program"]
				Cfg.emu_args[sid] = d["args"]
				Cfg.save()
				_status.text = "%s trovato (%s)." % [s["emu"], d["how"]]
				_fill_settings()))
		var dl := _button("Scarica", func() -> void: _download_emu(emu))
		dl.disabled = _downloading or emu.is_empty() or String(emu.get("github", "")) == ""
		if String(emu.get("github", "")) == "":
			dl.tooltip_text = emu.get("note", "")
		row.add_child(dl)
		var args := LineEdit.new()
		args.placeholder_text = s["args"]
		args.text = Cfg.emu_args.get(sid, "")
		args.custom_minimum_size = Vector2(130, 0)
		args.text_changed.connect(func(t: String) -> void:
			Cfg.emu_args[sid] = t
			Cfg.save())
		row.add_child(args)
		var url: String = s["url"]
		row.add_child(_button("Sito", func() -> void: OS.shell_open(url)))
		e.add_child(row)

	var r := _section(page, "Recomp e port nativi",
		"Il programma di ogni recomp che hai installato. I crediti vanno ai loro autori: la pagina di ogni progetto è a destra.")
	for rc in db:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name_l := _label("%s — %s" % [rc["name"], rc["author"]], 15)
		name_l.custom_minimum_size = Vector2(300, 0)
		name_l.clip_text = true
		row.add_child(name_l)
		var path := LineEdit.new()
		path.placeholder_text = "dove si trova il programma"
		var rid: String = rc["id"]
		path.text = Cfg.recomps.get(rid, "")
		path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		path.text_changed.connect(func(t: String) -> void:
			Cfg.recomps[rid] = t.strip_edges()
			Cfg.save())
		row.add_child(path)
		_path_edits["recomp:" + rid] = path
		row.add_child(_button("Sfoglia…", func() -> void: _browse("recomp:" + rid)))
		var url: String = rc["url"]
		row.add_child(_button("Pagina", func() -> void: OS.shell_open(url)))
		r.add_child(row)

	var sc := _section(page, "Schermo")
	var fs := CheckButton.new()
	fs.text = "Schermo intero (anche con F11)"
	fs.button_pressed = Cfg.fullscreen
	fs.toggled.connect(func(on: bool) -> void:
		Cfg.fullscreen = on
		Cfg.save()
		_apply_fullscreen())
	sc.add_child(fs)

	var info := _section(page, "Informazioni")
	var t := _label("Project STEVE %s. STEVE non contiene giochi, BIOS, firmware o chiavi: usa le copie dei tuoi giochi. "
		% ProjectSettings.get_setting("application/config/version") + "Le copertine vengono da libretro-thumbnails.", 14, DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(t)


func _fill_mobile_settings(page: VBoxContainer) -> void:
	var ios := IosBridge.is_ios()
	if ios:
		var where := _section(page, "Dove mettere le ROM",
			"Nell'app File: Sul mio iPhone > STEVE > ROMs (anche in sottocartelle). STEVE le trova da solo.")
		where.add_child(_label(IosBridge.rom_folder(), 13, DIM))
	else:
		var perm := _section(page, "Accesso ai file",
			"STEVE deve poter leggere le cartelle delle ROM (permesso \"Accesso a tutti i file\").")
		var has := "android.permission.MANAGE_EXTERNAL_STORAGE" in OS.get_granted_permissions()
		perm.add_child(_label("Permesso dato." if has else "Permesso non ancora dato.", 15, TEXT if has else Color("f0c674")))
		if not has:
			var b := _button("Dai il permesso", func() -> void: Mobile.ensure_storage())
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			perm.add_child(b)

	var hint := ("Su iPhone un'app non può passare un gioco a un'altra: Delta però si apre direttamente sul gioco, "
		+ "se il gioco è anche nella sua libreria. Gli altri si aprono e il gioco lo scegli lì. In ogni gioco, \"Avvio con\" sceglie quale usare.") if ios else (
		"STEVE avvia questi emulatori con il gioco scelto. In ogni emulatore, la prima volta, dai l'accesso alla cartella "
		+ "della console (per esempio ROMs/3ds): così l'emulatore può aprire il gioco che STEVE gli passa. "
		+ "In ogni gioco, \"Avvio con\" sceglie quale usare.")
	var e := _section(page, "Emulatori su " + Mobile.platform_name(), hint)
	for emu in Mobile.catalog():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var inst := not Mobile.installed_app(emu).is_empty()
		var names: Array = []
		for sid in emu["systems"]:
			names.append(Systems.name_of(sid))
		var l := _label("%s — %s" % [emu["name"], ", ".join(PackedStringArray(names))], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		if Mobile.knows_installed():
			row.add_child(_label("installato" if inst else "non installato", 14, Color("8fd18f") if inst else DIM))
		var url: String = emu["get"]
		var btn := "App Store" if ios else ("Pagina" if inst else "Scarica")
		row.add_child(_button(btn, func() -> void: Mobile.open_url(url)))
		e.add_child(row)
		if emu.has("note"):
			var n := _label(emu["note"], 13, DIM)
			n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			e.add_child(n)

	var info := _section(page, "Informazioni")
	var t := _label("Project STEVE %s per %s. STEVE non contiene giochi, BIOS, firmware o chiavi: usa le copie dei tuoi giochi. "
		% [ProjectSettings.get_setting("application/config/version"), Mobile.platform_name()] + "Le copertine vengono da libretro-thumbnails"
		+ ("." if ios else "; il modo di avviare ogni emulatore viene dalle regole di ES-DE."), 14, DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(t)


func _download_emu(emu: Dictionary) -> void:
	if _downloading or emu.is_empty():
		return
	_downloading = true
	_fill_settings()
	var res: Dictionary = await Net.install(emu)
	_downloading = false
	if res.has("program"):
		for sid in emu["systems"]:
			Cfg.emulators[sid] = res["program"]
			Cfg.emu_args[sid] = ""
		Cfg.save()
		_status.text = "%s installato (%s)." % [emu["name"], res["version"]] + ("  " + emu["note"] if emu.has("note") else "")
	else:
		_status.text = res["error"]
	if _settings.visible:
		_fill_settings()
	if not selected.is_empty():
		_select(selected)


func _download_missing() -> void:
	for emu in Emulators.all():
		if String(emu.get("github", "")) == "":
			continue
		var missing := false
		for sid in emu["systems"]:
			if String(Cfg.emulators.get(sid, "")) == "":
				missing = true
		if missing:
			await _download_emu(emu)


func _browse(target: String) -> void:
	_fd_target = target
	if target == "folder":
		_fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		_fd.title = "Scegli la cartella delle ROM"
		_fd.filters = PackedStringArray()
	else:
		_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_fd.title = "Scegli il programma"
		_fd.filters = PackedStringArray(["*.exe ; Programmi"]) if OS.get_name() == "Windows" else PackedStringArray()
	_fd.popup_centered_ratio(0.7)


func _picked(path: String) -> void:
	if _fd_target == "folder":
		if not Cfg.folders.has(path):
			Cfg.folders.append(path)
			Cfg.save()
		_rescan()
		return
	var parts := _fd_target.split(":", true, 1)
	if parts.size() != 2:
		return
	if parts[0] == "emu":
		Cfg.emulators[parts[1]] = path
	else:
		Cfg.recomps[parts[1]] = path
	Cfg.save()
	var edit: LineEdit = _path_edits.get(_fd_target)
	if edit != null:
		edit.text = path
	if not selected.is_empty():
		_select(selected)


func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if Cfg.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _mobile:
		if not _mobile_game.is_empty():
			var secs := int(Time.get_unix_time_from_system() - float(_mobile_game["start"]))
			if secs > 20:
				Cfg.add_playtime(_mobile_game["path"], secs)
			_mobile_game = {}
		Mobile.forget_installed()
		_rescan()
		if _settings.visible:
			_fill_settings()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _settings.visible:
			_show_library()
		else:
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		Cfg.fullscreen = not Cfg.fullscreen
		Cfg.save()
		_apply_fullscreen()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _settings.visible:
		_show_library()
		get_viewport().set_input_as_handled()
