class_name Mods
## STEVE's mods: one folder per mod in user://mods/<console>/<game>/, turned on and off per game,
## and put in the emulator's mod folder when the game starts (3DS: Azahar/Lime3DS/Citra LayeredFS,
## GameCube/Wii: Dolphin's texture packs).

const MARK := ".steve-mods"


static func key_of(game: Dictionary) -> String:
	return game["id"] if game["id"] != "" else String(game["name"]).validate_filename()


static func root(game: Dictionary) -> String:
	return ProjectSettings.globalize_path("user://mods").path_join(game["system"]).path_join(key_of(game))


## The mods there are for this game (the folders in its mod folder).
static func available(game: Dictionary) -> Array:
	var d := DirAccess.open(root(game))
	if d == null:
		return []
	var out: Array = Array(d.get_directories())
	out.sort()
	return out


## Where the mods of this game go for the way it starts ("" if STEVE can't put mods there).
static func target(game: Dictionary, p: Dictionary) -> String:
	if p.get("kind", "") != "emu":
		return ""
	var system: String = game["system"]
	if system == "3ds" and String(game["id"]).length() == 16:
		var user := Paths.emu3ds_user_dir(p.get("program", ""))
		return user.path_join("load/mods").path_join(String(game["id"]).to_upper()) if user != "" else ""
	if system in ["gc", "wii"] and String(game["id"]).length() == 6:
		for u in Saves.dolphin_user_dirs():
			if DirAccess.dir_exists_absolute(u):
				return String(u).path_join("Load/Textures").path_join(game["id"])
	return ""


## Why mods can't be used ("" if they can).
static func why_not(game: Dictionary, p: Dictionary) -> String:
	if p.get("kind", "") == "recomp":
		return "Questo recomp ha le sue mod: si gestiscono dal programma (in 4u-native: F1 → Mods)."
	if target(game, p) == "":
		return "Per ora STEVE mette le mod solo nei giochi 3DS (Azahar) e GameCube/Wii (texture di Dolphin)."
	return ""


## Puts the mods turned on for this game in its emulator's folder. "" or a warning.
static func apply(game: Dictionary, p: Dictionary, active: Array) -> String:
	var t := target(game, p)
	if t == "":
		return ""
	var exists := DirAccess.dir_exists_absolute(t)
	var ours := FileAccess.file_exists(t.path_join(MARK))
	if exists and not ours:
		var d := DirAccess.open(t)
		if d != null and (d.get_files().size() > 0 or d.get_directories().size() > 0):
			if active.is_empty():
				return ""
			return "In %s c'è già una mod che non ha messo STEVE: la lascio com'è e non aggiungo le tue." % t
	if exists:
		Paths.remove_tree(t)
	var on: Array = []
	for m in available(game):
		if m in active:
			on.append(m)
	if on.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(t)
	var dolphin: bool = game["system"] in ["gc", "wii"]
	for m in on:
		var src := root(game).path_join(m)
		var e := Paths.copy_tree(src, t.path_join(m) if dolphin else t)
		if e != OK:
			return "Non riesco a copiare la mod %s." % m
	var f := FileAccess.open(t.path_join(MARK), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(PackedStringArray(on)))
		f.close()
	return ""
