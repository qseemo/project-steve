class_name IosBridge
## STEVE on iPhone/iPad: iOS does not let an app hand a game file to another app, so STEVE starts
## Delta straight into the game with its link (delta://game/<SHA-1 of the ROM>, Delta's own format)
## and, for the consoles Delta does not have, opens the emulator so the game is picked there.

const EMULATORS := [
	{"id": "delta", "name": "Delta", "systems": ["nes", "snes", "n64", "gb", "gbc", "gba", "nds"], "mode": "delta",
	 "get": "https://apps.apple.com/app/id1048524688",
	 "note": "Delta apre il gioco direttamente, se il gioco è anche nella libreria di Delta: in Delta tocca + > File e scegli le ROM nella cartella di STEVE."},
	{"id": "manic", "name": "Manic EMU", "systems": ["3ds", "nds", "gba", "gb", "gbc", "nes", "snes", "n64", "gc", "wii"], "mode": "open",
	 "url": "manicemu://", "get": "https://apps.apple.com/app/id6743335790",
	 "note": "Manic EMU si apre e lì scegli il gioco (non ha un link per aprire un gioco preciso). Importa le ROM dalla cartella di STEVE."},
	{"id": "folium", "name": "Folium", "systems": ["3ds", "nds", "gba", "gb", "gbc"], "mode": "manual",
	 "get": "https://apps.apple.com/app/id6498623389",
	 "note": "Folium non si può aprire da un'altra app: aprilo tu e scegli il gioco."},
]

static var _sha1: Dictionary = {}   # path -> "size:time:sha1"


static func is_ios() -> bool:
	return OS.get_name() == "iOS" or OS.get_environment("STEVE_FAKE_IOS") != ""


static func catalog() -> Array:
	return EMULATORS


static func for_system(system: String) -> Array:
	var out: Array = []
	for e in EMULATORS:
		if system in e["systems"]:
			out.append(e)
	return out


## STEVE's own folder for ROMs (in Files: On My iPhone > STEVE > ROMs).
static func rom_folder() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs == "" or not DirAccess.dir_exists_absolute(docs):
		docs = OS.get_user_data_dir()
	return docs.path_join("ROMs")


## The SHA-1 of the file, as Delta uses it for the game's ID (kept so it is worked out once).
static func sha1_of(path: String) -> String:
	var size := FileAccess.get_size(path) if FileAccess.file_exists(path) else -1
	var stamp := "%d:%d" % [size, FileAccess.get_modified_time(path)]
	var known: String = _sha1.get(path, "")
	if known.begins_with(stamp + ":"):
		return known.substr(stamp.length() + 1)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA1)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(1 << 20))
	var hex := ctx.finish().hex_encode()
	_sha1[path] = stamp + ":" + hex
	return hex


## The link STEVE opens for this game with this emulator ("" when there is none).
static func link_for(emu: Dictionary, game: Dictionary) -> String:
	match String(emu["mode"]):
		"delta":
			var h := sha1_of(game["path"])
			return "" if h == "" else "delta://game/" + h
		"open":
			return emu["url"]
	return ""


## iOS cannot tell STEVE which apps are installed: every emulator counts as there.
static func installed_app(_emu: Dictionary) -> Array:
	return ["ios"]


static func forget_installed() -> void:
	pass


static func launch(emu: Dictionary, game: Dictionary, _folders: Array) -> String:
	var url := link_for(emu, game)
	if url == "":
		return "Apri %s e scegli il gioco: %s non si può aprire da un'altra app." % [emu["name"], emu["name"]]
	var err := OS.shell_open(url)
	if err != OK:
		return "Non riesco ad aprire %s: è installato? (Impostazioni > Emulatori su iPhone)" % emu["name"]
	return ""


static func open_url(url: String) -> void:
	OS.shell_open(url)


static func ensure_storage() -> bool:
	DirAccess.make_dir_recursive_absolute(rom_folder())
	return true
