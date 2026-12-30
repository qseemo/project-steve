class_name Saves
## Where a game's saves are (for how it starts), backups with the date, putting one back.


## The recomp chosen in a plan ({} if the game starts with an emulator).
static func recomp_of(game: Dictionary, p: Dictionary) -> Dictionary:
	if p.get("kind", "") != "recomp":
		return {}
	for r in game.get("recomps", []):
		if r["name"] == p.get("label", ""):
			return r
	return {}


## The save folder of a 4u-native-like recomp: its save_folder.txt, or its folder in APPDATA.
static func recomp_save_root(program: String, appdata_name: String) -> String:
	var txt := program.get_base_dir().path_join("save_folder.txt")
	if FileAccess.file_exists(txt):
		var line := FileAccess.get_file_as_string(txt).split("\n")[0].strip_edges().replace("\\", "/")
		if line != "":
			if not Paths.is_windows() and line.substr(1, 2) == ":/":
				line = line.substr(2)   # (Z:\userdata\... under Wine is /userdata/...)
			return line
	if Paths.is_windows() and appdata_name != "":
		return Paths.appdata().path_join(appdata_name)
	return ""


## The places that hold this game's saves now: [{"label", "path"}], only the ones that exist.
static func locations(game: Dictionary, p: Dictionary) -> Array:
	var out: Array = []
	var system: String = game["system"]
	var program: String = p.get("program", "")
	var r := recomp_of(game, p)
	if not r.is_empty():
		var s: Dictionary = r.get("saves", {})
		if s.get("layout", "") == "3ds-sdmc":
			var root := recomp_save_root(program, s.get("appdata", ""))
			if root != "":
				for d in Paths.sdmc_title_dirs(root.path_join("sdmc"), game["id"]):
					out.append({"label": _short_label(d), "path": d})
		return out
	if system == "3ds":
		var user := Paths.emu3ds_user_dir(program)
		if user != "":
			for d in Paths.sdmc_title_dirs(user.path_join("sdmc"), game["id"]):
				out.append({"label": _short_label(d), "path": d})
	elif system in ["nes", "snes", "gb", "gbc", "gba", "vb", "nds", "n64"]:
		var base := String(game["path"]).get_basename()
		var cands: Array = []
		for ext in [".sav", ".srm", ".dsv", ".eep", ".fla", ".sra", ".mpk"]:
			cands.append(base + ext)
		if Paths.is_batocera():
			var bsys: String = Emulators.catalog()["batocera_systems"].get(system, system)
			for ext in [".srm", ".sav"]:
				cands.append("/userdata/saves/%s/%s%s" % [bsys, game["name"], ext])
		for c in cands:
			if FileAccess.file_exists(c):
				out.append({"label": String(c).get_file(), "path": c})
	elif system == "wii" and String(game["id"]).length() >= 4:
		var hexid := ""
		for i in 4:
			hexid += "%02x" % String(game["id"]).unicode_at(i)
		for user in dolphin_user_dirs():
			var d := String(user).path_join("Wii/title/00010000").path_join(hexid).path_join("data")
			if DirAccess.dir_exists_absolute(d):
				out.append({"label": "Wii/title/00010000/%s/data" % hexid, "path": d})
	return out


static func dolphin_user_dirs() -> Array:
	if Paths.is_batocera():
		return ["/userdata/saves/dolphin-emu"]
	if Paths.is_windows():
		return [Paths.appdata().path_join("Dolphin Emulator"), Paths.home().path_join("Documents/Dolphin Emulator")]
	return [Paths.home().path_join(".local/share/dolphin-emu"), Paths.home().path_join(".var/app/org.DolphinEmu.dolphin-emu/data/dolphin-emu")]


static func _short_label(path: String) -> String:
	var i := path.find("/title/")
	if i < 0:
		i = path.find("/extdata/")
	return path.substr(i + 1) if i >= 0 else path.get_file()


static func backup_root(game: Dictionary) -> String:
	var key: String = game["id"] if game["id"] != "" else String(game["name"]).validate_filename()
	return ProjectSettings.globalize_path("user://backups").path_join(game["system"]).path_join(key)


## Copies every place to a new dated backup; its folder, or "" if there was nothing to copy.
static func backup(game: Dictionary, locs: Array, note := "") -> String:
	if locs.is_empty():
		return ""
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dest := backup_root(game).path_join(stamp + ("_" + note if note != "" else ""))
	var manifest: Array = []
	var i := 0
	for l in locs:
		var name := "%d-%s" % [i, String(l["path"]).get_file()]
		if Paths.copy_tree(l["path"], dest.path_join(name)) != OK:
			return ""
		manifest.append({"name": name, "path": l["path"], "file": FileAccess.file_exists(l["path"])})
		i += 1
	var f := FileAccess.open(dest.path_join("steve-backup.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": game["name"], "items": manifest}, "\t"))
	f.close()
	return dest


## The backups of a game, newest first.
static func list_backups(game: Dictionary) -> Array:
	var d := DirAccess.open(backup_root(game))
	if d == null:
		return []
	var out: Array = []
	for n in d.get_directories():
		if FileAccess.file_exists(backup_root(game).path_join(n).path_join("steve-backup.json")):
			out.append(n)
	out.sort()
	out.reverse()
	return out


## Puts a backup back where it came from, after backing up what is there now. OK or an error.
static func restore(game: Dictionary, backup_name: String, current: Array) -> int:
	var dir := backup_root(game).path_join(backup_name)
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("steve-backup.json")))
	if not data is Dictionary:
		return ERR_FILE_CORRUPT
	if not current.is_empty():
		backup(game, current, "prima-del-ripristino")
	for it in data["items"]:
		var target: String = it["path"]
		if it.get("file", false):
			DirAccess.remove_absolute(target)
		else:
			Paths.remove_tree(target)
		var e := Paths.copy_tree(dir.path_join(it["name"]), target)
		if e != OK:
			return e
	return OK
