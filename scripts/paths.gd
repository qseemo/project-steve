class_name Paths
## Where things are on this computer: Windows, Linux, Batocera.


static func is_windows() -> bool:
	return OS.get_name() == "Windows"


static func is_batocera() -> bool:
	return not is_windows() and FileAccess.file_exists("/usr/bin/batocera-version")


static func home() -> String:
	if is_windows():
		return OS.get_environment("USERPROFILE").replace("\\", "/")
	return OS.get_environment("HOME")


static func appdata() -> String:
	return OS.get_environment("APPDATA").replace("\\", "/")


static func localappdata() -> String:
	return OS.get_environment("LOCALAPPDATA").replace("\\", "/")


## The folders where a 3DS emulator (Azahar, Lime3DS, Citra) keeps its data, for the program given.
static func emu3ds_user_dirs(program: String) -> Array:
	var out: Array = []
	if program != "":
		var portable := program.get_base_dir().path_join("user")
		if DirAccess.dir_exists_absolute(portable):
			out.append(portable)
	var p := program.to_lower()
	var names: Array = []
	if p.contains("citra"):
		names = [["Citra", "citra-emu"]]
	elif p.contains("lime3ds"):
		names = [["Lime3DS", "lime3ds-emu"]]
	else:
		names = [["Azahar", "azahar-emu"], ["Lime3DS", "lime3ds-emu"], ["Citra", "citra-emu"]]
	for n in names:
		if is_batocera():
			out.append("/userdata/saves/3ds/" + n[1])
		elif is_windows():
			out.append(appdata().path_join(n[0]))
		else:
			var xdg := OS.get_environment("XDG_DATA_HOME")
			if xdg == "":
				xdg = home().path_join(".local/share")
			out.append(xdg.path_join(n[1]))
			# (Flatpak: ~/.var/app/<id>/data/<name>)
			out.append(home().path_join(".var/app/org.azahar_emu.Azahar/data").path_join(n[1]))
	return out


## The first of those folders that exists ("" if none).
static func emu3ds_user_dir(program: String) -> String:
	for d in emu3ds_user_dirs(program):
		if DirAccess.dir_exists_absolute(d):
			return d
	var all := emu3ds_user_dirs(program)
	return all[0] if not all.is_empty() else ""


## The 3DS save layout ("sdmc/Nintendo 3DS/<id0>/<id1>/...") under an sdmc folder: the folders of one title.
static func sdmc_title_dirs(sdmc: String, title_id: String) -> Array:
	var out: Array = []
	if title_id.length() != 16:
		return out
	var high := title_id.substr(0, 8).to_lower()
	var low := title_id.substr(8, 8).to_lower()
	var ext := "%08x" % (low.hex_to_int() >> 8)
	var base := sdmc.path_join("Nintendo 3DS")
	var d := DirAccess.open(base)
	if d == null:
		return out
	for id0 in d.get_directories():
		var d1 := DirAccess.open(base.path_join(id0))
		if d1 == null:
			continue
		for id1 in d1.get_directories():
			var root := base.path_join(id0).path_join(id1)
			for sub in ["title/%s/%s/data" % [high, low], "extdata/00000000/%s" % ext]:
				var p := root.path_join(sub)
				if DirAccess.dir_exists_absolute(p):
					out.append(p)
	return out


## Copies a folder (or a file) with everything in it.
static func copy_tree(from: String, to: String) -> int:
	if FileAccess.file_exists(from):
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		return DirAccess.copy_absolute(from, to)
	var d := DirAccess.open(from)
	if d == null:
		return ERR_CANT_OPEN
	DirAccess.make_dir_recursive_absolute(to)
	d.include_hidden = true
	for f in d.get_files():
		var e := DirAccess.copy_absolute(from.path_join(f), to.path_join(f))
		if e != OK:
			return e
	for sub in d.get_directories():
		var e := copy_tree(from.path_join(sub), to.path_join(sub))
		if e != OK:
			return e
	return OK


## Removes a folder with everything in it.
static func remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	for sub in d.get_directories():
		remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)
