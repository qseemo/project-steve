class_name AndroidBridge
## STEVE on Android: which emulator apps are installed and how to start them with a game,
## the way ES-DE and Daijisho do it (intents with the game's storage URI).

const DATA := "res://data/android_emulators.json"
const EXTERNAL := "/storage/emulated/0"
const INTERNAL := "/data/user/0"
const FLAG_NEW_TASK := 0x10000000
const FLAG_CLEAR_TASK := 0x00008000
const FLAG_CLEAR_TOP := 0x04000000
const FLAG_READ_URI := 0x00000001

static var _cat: Array = []
static var _installed: Dictionary = {}   # package -> bool


static func is_android() -> bool:
	return OS.get_name() == "Android" or OS.get_environment("STEVE_FAKE_ANDROID") != ""


static func catalog() -> Array:
	if _cat.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if j is Dictionary:
			_cat = j.get("emulators", [])
	return _cat


static func by_id(id: String) -> Dictionary:
	for e in catalog():
		if e["id"] == id:
			return e
	return {}


static func for_system(system: String) -> Array:
	var out: Array = []
	for e in catalog():
		if system in e["systems"]:
			out.append(e)
	return out


# ------------------------------------------------------------------ storage URIs

## Percent-encoding like Java's Uri.encode (keeps letters, digits and _-!.~'()*).
static func uri_encode(s: String) -> String:
	var keep := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-!.~'()*"
	var out := ""
	for b in s.to_utf8_buffer():
		var ch := char(b)
		if b < 128 and keep.contains(ch):
			out += ch
		else:
			out += "%%%02X" % b
	return out


## The storage document ID of a path: /storage/emulated/0/ROMs/x -> "primary:ROMs/x", /storage/1234-ABCD/x -> "1234-ABCD:x".
static func doc_id(path: String) -> String:
	var p := path.simplify_path()
	if p == EXTERNAL or p.begins_with(EXTERNAL + "/"):
		return "primary:" + p.substr(EXTERNAL.length() + 1)
	if p.begins_with("/sdcard/") or p == "/sdcard":
		return "primary:" + p.substr(8)
	if p.begins_with("/storage/"):
		var rest := p.substr(9)
		var slash := rest.find("/")
		if slash < 0:
			return rest + ":"
		return rest.substr(0, slash) + ":" + rest.substr(slash + 1)
	return ""


## The folder the emulator must have access to for this game: the console's folder inside the
## ROM folder (ROMs/3ds for ROMs/3ds/game.3ds), as ES-DE asks too.
static func access_folder(rom: String, folders: Array) -> String:
	var best := ""
	for f in folders:
		var base := String(f).simplify_path()
		if rom.begins_with(base + "/") and base.length() > best.length():
			best = base
	if best == "":
		return rom.get_base_dir()
	var rel := rom.substr(best.length() + 1)
	var slash := rel.find("/")
	return best if slash < 0 else best + "/" + rel.substr(0, slash)


## The game's SAF URI under that folder: content://…/tree/<folder>/document/<game>.
static func saf_uri(rom: String, folders: Array) -> String:
	var tree := doc_id(access_folder(rom, folders))
	var doc := doc_id(rom)
	if tree == "" or doc == "":
		return ""
	return "content://com.android.externalstorage.documents/tree/%s/document/%s" % [uri_encode(tree), uri_encode(doc)]


## What the intent will carry for this emulator and game (also used by the tests).
static func intent_spec(emu: Dictionary, app: Array, game: Dictionary, folders: Array) -> Dictionary:
	var spec := {"package": app[0], "activity": app[1], "action": emu.get("action", ""),
		"category": emu.get("category", ""), "data": "", "extras": {}, "flags": FLAG_NEW_TASK}
	if emu.get("clear", false):
		spec["flags"] = FLAG_NEW_TASK | FLAG_CLEAR_TASK | FLAG_CLEAR_TOP
	var rom: String = game["path"]
	match String(emu["mode"]):
		"saf-data":
			spec["data"] = saf_uri(rom, folders)
			if spec["action"] == "":
				spec["action"] = "android.intent.action.VIEW"
		"saf-extra":
			spec["extras"][emu["extra"]] = saf_uri(rom, folders)
		"retroarch":
			var core: String = emu["cores"].get(game["system"], "")
			spec["extras"] = {"ROM": rom,
				"LIBRETRO": "%s/%s/cores/%s_libretro_android.so" % [INTERNAL, app[0], core],
				"CONFIGFILE": "%s/Android/data/%s/files/retroarch.cfg" % [EXTERNAL, app[0]]}
		"open":
			spec["activity"] = ""
	return spec


# ------------------------------------------------------------------ Java

static func _runtime() -> Object:
	if not is_android() or not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime")


static func _exception() -> String:
	var e = JavaClassWrapper.get_exception()
	return "" if e == null else str(e)


## The installed app of this emulator ([package, activity]), or [] when none is.
static func installed_app(emu: Dictionary) -> Array:
	var rt := _runtime()
	for app in emu["apps"]:
		var pkg: String = app[0]
		if not _installed.has(pkg):
			var ok := false
			if rt != null:
				var pm = rt.getActivity().getPackageManager()
				ok = pm.getLaunchIntentForPackage(pkg) != null
				_exception()
			_installed[pkg] = ok
		if _installed[pkg]:
			return app
	return []


static func forget_installed() -> void:
	_installed.clear()


## Starts the emulator with the game; "" when it went, else what went wrong.
static func launch(emu: Dictionary, game: Dictionary, folders: Array) -> String:
	var rt := _runtime()
	if rt == null:
		return "Funziona solo su Android."
	var app := installed_app(emu)
	if app.is_empty():
		return "%s non è installato." % emu["name"]
	var spec := intent_spec(emu, app, game, folders)
	var activity = rt.getActivity()
	var Intent := JavaClassWrapper.wrap("android.content.Intent")
	var intent
	if String(spec["activity"]) == "":
		intent = activity.getPackageManager().getLaunchIntentForPackage(spec["package"])
		if intent == null:
			return "%s non si apre." % emu["name"]
	else:
		intent = Intent.Intent()
		intent.setClassName(spec["package"], spec["activity"])
		if spec["action"] != "":
			intent.setAction(spec["action"])
		if spec["category"] != "":
			intent.addCategory(spec["category"])
		if spec["data"] != "":
			var Uri := JavaClassWrapper.wrap("android.net.Uri")
			intent.setData(Uri.parse(spec["data"]))
		for k in spec["extras"]:
			intent.putExtra(String(k), String(spec["extras"][k]))
	intent.addFlags(int(spec["flags"]) | FLAG_READ_URI)
	_exception()
	activity.startActivity(intent)
	var err := _exception()
	if err != "":
		return "%s non è partito: %s" % [emu["name"], err]
	return ""


## Opens a web page or the Play Store page.
static func open_url(url: String) -> void:
	OS.shell_open(url)


## Asks for access to all files (needed to read the ROM folders); true if STEVE has it already.
static func ensure_storage() -> bool:
	if not is_android():
		return true
	var granted := OS.get_granted_permissions()
	if "android.permission.MANAGE_EXTERNAL_STORAGE" in granted:
		return true
	OS.request_permissions()
	OS.request_permission("android.permission.MANAGE_EXTERNAL_STORAGE")
	return false
