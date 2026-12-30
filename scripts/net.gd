extends Node
## Downloads: the latest official release of an emulator on GitHub, its file, unpacking it.

signal progress(text: String)

var api_base := "https://api.github.com"
var current: HTTPRequest = null   # the download in progress (for its progress)


func _ready() -> void:
	if OS.get_environment("STEVE_API_BASE") != "":
		api_base = OS.get_environment("STEVE_API_BASE")


func _http() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.timeout = 60.0
	h.max_redirects = 10
	add_child(h)
	return h


## The files of a repository's latest release ([] if it can't be read).
func latest_assets(repo: String) -> Array:
	var h := _http()
	var err := h.request("%s/repos/%s/releases/latest" % [api_base, repo],
		PackedStringArray(["User-Agent: ProjectSTEVE", "Accept: application/vnd.github+json"]))
	if err != OK:
		h.queue_free()
		return []
	var res: Array = await h.request_completed
	h.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		return []
	var data = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if not data is Dictionary:
		return []
	var out: Array = []
	for a in data.get("assets", []):
		out.append({"name": a.get("name", ""), "url": a.get("browser_download_url", ""), "size": a.get("size", 0)})
	return out


## Downloads a file to a path; OK or an error.
func download(url: String, file: String) -> int:
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var h := _http()
	h.timeout = 0.0
	h.download_file = file
	h.download_chunk_size = 1 << 16
	current = h
	var err := h.request(url, PackedStringArray(["User-Agent: ProjectSTEVE"]))
	if err != OK:
		current = null
		h.queue_free()
		return err
	var res: Array = await h.request_completed
	current = null
	h.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		DirAccess.remove_absolute(file)
		return FAILED
	return OK


## The share of the download in progress (0..1, -1 if not known).
func download_share() -> float:
	if current == null or current.get_body_size() <= 0:
		return -1.0
	return float(current.get_downloaded_bytes()) / float(current.get_body_size())


## Unpacks an archive into a folder: .zip by itself, the others (.7z, .tar.*) with tar (on Windows 10 and later too).
func unpack(archive: String, dest: String) -> int:
	DirAccess.make_dir_recursive_absolute(dest)
	if archive.to_lower().ends_with(".zip"):
		var z := ZIPReader.new()
		if z.open(archive) != OK:
			return ERR_FILE_CORRUPT
		for f in z.get_files():
			if f.ends_with("/"):
				DirAccess.make_dir_recursive_absolute(dest.path_join(f))
				continue
			var out := dest.path_join(f)
			DirAccess.make_dir_recursive_absolute(out.get_base_dir())
			var fa := FileAccess.open(out, FileAccess.WRITE)
			if fa == null:
				z.close()
				return ERR_CANT_CREATE
			fa.store_buffer(z.read_file(f))
			fa.close()
		z.close()
		return OK
	var output: Array = []
	var code := OS.execute("tar", PackedStringArray(["-xf", archive, "-C", dest]), output, true)
	return OK if code == 0 else FAILED


## Downloads and installs an emulator from its official GitHub releases: {"program"} or {"error"}.
func install(emu: Dictionary) -> Dictionary:
	var repo: String = emu.get("github", "")
	if repo == "":
		return {"error": "%s non si scarica da GitHub: %s" % [emu["name"], emu.get("note", emu["url"])]}
	progress.emit("Cerco l'ultima versione di %s…" % emu["name"])
	var assets: Array = await latest_assets(repo)
	if assets.is_empty():
		return {"error": "Non riesco a leggere le versioni di %s su GitHub." % emu["name"]}
	var asset := Emulators.pick_asset(assets, Paths.is_windows())
	if asset.is_empty():
		return {"error": "Nell'ultima versione di %s non c'è un file per questo sistema." % emu["name"]}
	progress.emit("Scarico %s…" % asset["name"])
	var tmp := ProjectSettings.globalize_path("user://downloads").path_join(asset["name"])
	if await download(asset["url"], tmp) != OK:
		return {"error": "Download di %s non riuscito." % asset["name"]}
	var dest := Emulators.install_dir(emu["id"])
	Paths.remove_tree(dest)
	DirAccess.make_dir_recursive_absolute(dest)
	var lower := String(asset["name"]).to_lower()
	if lower.ends_with(".appimage"):
		var target := dest.path_join(asset["name"])
		DirAccess.rename_absolute(tmp, target)
		OS.execute("chmod", PackedStringArray(["+x", target]))
	else:
		progress.emit("Estraggo %s…" % asset["name"])
		var e := unpack(tmp, dest)
		DirAccess.remove_absolute(tmp)
		if e != OK:
			return {"error": "Non riesco a estrarre %s." % asset["name"]}
	var program := Emulators.find_exe(dest, emu["exe"])
	if program == "":
		return {"error": "Ho scaricato %s ma non trovo il programma dentro." % asset["name"]}
	if not Paths.is_windows():
		OS.execute("chmod", PackedStringArray(["+x", program]))
	progress.emit("%s installato." % emu["name"])
	return {"program": program, "version": asset["name"]}
