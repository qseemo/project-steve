class_name Emulators
## The emulators STEVE knows (data/emulators.json): finding the ones already installed, choosing the
## right file of an official release, finding the program in what was downloaded.

static var _catalog: Dictionary = {}


static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/emulators.json"))
		_catalog = data if data is Dictionary else {"emulators": [], "batocera_systems": {}}
	return _catalog


static func all() -> Array:
	return catalog()["emulators"]


static func for_system(system: String) -> Dictionary:
	for e in all():
		if system in e["systems"]:
			return e
	return {}


static func by_id(id: String) -> Dictionary:
	for e in all():
		if e["id"] == id:
			return e
	return {}


## Where STEVE puts the emulators it downloads.
static func install_dir(emu_id: String) -> String:
	return ProjectSettings.globalize_path("user://emulators").path_join(emu_id)


## An emulator already on this computer, for this system: {"program", "args", "how"}, or {}.
static func detect(system: String) -> Dictionary:
	var e := for_system(system)
	if e.is_empty():
		return {}
	var default_args: String = Systems.get_system(system).get("args", "{rom}")
	# Batocera: its own launcher, with its settings and controllers
	if Paths.is_batocera():
		var launcher := which("batocera-launch")
		if launcher == "":
			launcher = which("emulatorlauncher")
		var bsys: String = catalog()["batocera_systems"].get(system, "")
		if launcher != "" and bsys != "":
			return {"program": launcher, "args": "-system %s -rom {rom}" % bsys, "how": "Batocera"}
	# one STEVE downloaded
	var mine := find_exe(install_dir(e["id"]), e["exe"])
	if mine != "":
		return {"program": mine, "args": "", "how": "scaricato da STEVE"}
	# on the PATH
	for n in e.get("path_names", []):
		var p := which(String(n))
		if p != "":
			return {"program": p, "args": "", "how": "installato"}
	# the usual folders
	if Paths.is_windows():
		var dirs: Array = []
		for base in [OS.get_environment("ProgramFiles"), OS.get_environment("ProgramFiles(x86)"),
				Paths.localappdata().path_join("Programs"), Paths.home().path_join("scoop/apps")]:
			if String(base) == "":
				continue
			for n in [e["name"], e["id"], String(e["name"]).replace(" ", "")]:
				dirs.append(String(base).replace("\\", "/").path_join(n))
				dirs.append(String(base).replace("\\", "/").path_join(n).path_join("current"))
		for d in dirs:
			var p := find_exe(d, e["exe"], 1)
			if p != "":
				return {"program": p, "args": "", "how": "installato"}
	else:
		var fp: String = e.get("flatpak", "")
		if fp != "":
			for root in ["/var/lib/flatpak/app/", Paths.home().path_join(".local/share/flatpak/app/")]:
				if DirAccess.dir_exists_absolute(root + fp):
					var flatpak := which("flatpak")
					if flatpak != "":
						return {"program": flatpak, "args": "run %s %s" % [fp, default_args], "how": "Flatpak"}
	return {}


## A program on the PATH ("" if not there).
static func which(name: String) -> String:
	var sep := ";" if Paths.is_windows() else ":"
	for d in OS.get_environment("PATH").split(sep, false):
		var base := d.replace("\\", "/")
		for n in ([name + ".exe", name] if Paths.is_windows() else [name]):
			var p := base.path_join(n)
			if FileAccess.file_exists(p):
				return p
	return ""


## The program of an emulator inside a folder: by its known names, else an .AppImage (Linux), else the biggest .exe (Windows).
static func find_exe(dir: String, names: Array, max_depth := 4) -> String:
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	var files: Array = []
	_list(dir, 0, max_depth, files)
	var wanted: Array = []
	for n in names:
		wanted.append(String(n).to_lower())
	for f in files:
		var fname := String(f).get_file().to_lower()
		if fname in wanted and (Paths.is_windows() == fname.ends_with(".exe")):
			return f
	if not Paths.is_windows():
		for f in files:
			if String(f).to_lower().ends_with(".appimage"):
				return f
		return ""
	var best := ""
	var best_size := -1
	for f in files:
		var fname := String(f).get_file().to_lower()
		if not fname.ends_with(".exe"):
			continue
		if fname.begins_with("unins") or fname.contains("crash") or fname.contains("updater") or fname.contains("vc_redist"):
			continue
		var fa := FileAccess.open(f, FileAccess.READ)
		var size := fa.get_length() if fa != null else 0
		if size > best_size:
			best_size = size
			best = f
	return best


static func _list(dir: String, depth: int, max_depth: int, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		out.append(dir.path_join(f))
	if depth < max_depth:
		for sub in d.get_directories():
			_list(dir.path_join(sub), depth + 1, max_depth, out)


## The file of a release to download for this computer ({} if none fits).
static func pick_asset(assets: Array, windows: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0
	for a in assets:
		var n := String(a.get("name", "")).to_lower()
		var s := asset_score(n, windows)
		if s > best_score:
			best_score = s
			best = a
	return best


static func asset_score(n: String, windows: bool) -> int:
	for bad in ["source", "src.", "-src", "debug", ".pdb", "symbols", ".sha", ".sig", ".asc", ".txt", "installer",
			"setup", ".msi", "arm64", "aarch64", "armhf", "android", ".apk", "macos", "mac-", "-mac", "osx",
			".dmg", "ios", "flatpak", "snap", "x86_32", "win32", "i686", "-x86.", "_x86."]:
		if n.contains(bad):
			return 0
	var score := 0
	if windows:
		if not (n.contains("win") or n.contains("msvc") or n.contains("mingw") or n.contains("msys")):
			return 0
		if n.ends_with(".zip"):
			score += 30
		elif n.ends_with(".7z"):
			score += 20
		else:
			return 0
		if n.contains("msvc"):
			score += 2
		if n.contains("portable"):
			score += 2
	else:
		if n.ends_with(".appimage"):
			score += 30
		elif (n.contains("linux") or n.contains("ubuntu") or n.contains("appimage")) and \
				(n.ends_with(".zip") or n.ends_with(".tar.gz") or n.ends_with(".tar.xz") or n.ends_with(".7z")):
			score += 20
		else:
			return 0
		if n.contains("appimage"):
			score += 5
	if n.contains("x64") or n.contains("x86_64") or n.contains("64"):
		score += 3
	return score
