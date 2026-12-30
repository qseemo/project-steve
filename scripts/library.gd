class_name Library
## Finds the games in the ROM folders and the recomps that can run them.

const MAX_DEPTH := 4


static func scan(folders: Array) -> Array[Dictionary]:
	var games: Array[Dictionary] = []
	var seen := {}
	for folder in folders:
		_scan_dir(String(folder), 0, games, seen)
	games.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).naturalnocasecmp_to(String(b["name"])) < 0)
	return games


static func _scan_dir(dir_path: String, depth: int, games: Array[Dictionary], seen: Dictionary) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.include_hidden = false
	for f in d.get_files():
		var system := Systems.by_extension(f.get_extension())
		if system == "":
			continue
		var path := dir_path.path_join(f)
		if seen.has(path):
			continue
		seen[path] = true
		var info := RomId.identify(path, system)
		if info["system"] == "":
			continue
		games.append({
			"path": path,
			"file": f,
			"name": f.get_basename(),
			"system": info["system"],
			"id": info["id"],
			"internal": info["internal"],
		})
	if depth < MAX_DEPTH:
		for sub in d.get_directories():
			_scan_dir(dir_path.path_join(sub), depth + 1, games, seen)


## The recomp database: res://data/recomps.json, or user://recomps.json if there is a newer one there.
static func load_recomps() -> Array:
	for p in ["user://recomps.json", "res://data/recomps.json"]:
		if FileAccess.file_exists(p):
			var data = JSON.parse_string(FileAccess.get_file_as_string(p))
			if data is Dictionary and data.has("recomps"):
				return data["recomps"]
	return []


## The recomps that run this game: by its ID, or by its file name for consoles whose files carry no ID STEVE reads.
static func recomps_for(game: Dictionary, db: Array) -> Array:
	var out := []
	var lname := String(game["name"]).to_lower()
	for r in db:
		var hit := false
		for m in r.get("match", []):
			if m.get("system", "") != game["system"]:
				continue
			if m.has("id") and game["id"] != "" and String(m["id"]).to_upper() == String(game["id"]).to_upper():
				hit = true
			if m.has("name") and lname.contains(String(m["name"]).to_lower()):
				hit = true
		if hit:
			out.append(r)
	return out
