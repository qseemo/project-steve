extends Node
## Covers from libretro-thumbnails (thumbnails.libretro.com), by the game's file name
## (No-Intro/Redump names), kept in user://covers so they are fetched only once. When the exact
## name isn't there, the list of the console's covers is read once and the closest name is used
## (same title, as many of the same "(Region) (Languages)" tags as possible).

signal cover_ready(key: String, texture: Texture2D)

const MAX_PARALLEL := 3

var base := "https://thumbnails.libretro.com"
var _cache: Dictionary = {}     # key -> Texture2D
var _missing: Dictionary = {}   # key -> true (no cover online)
var _queue: Array = []          # {"key", "url", "file", "game", "second"}
var _pending: Dictionary = {}   # key -> true (queued or waiting for a list)
var _busy := 0
var _lists: Dictionary = {}     # thumbs folder -> PackedStringArray of names, or "loading"
var _waiting: Dictionary = {}   # thumbs folder -> [jobs waiting for its list]


func _ready() -> void:
	if OS.get_environment("STEVE_THUMBS_BASE") != "":
		base = OS.get_environment("STEVE_THUMBS_BASE")


func key_of(game: Dictionary) -> String:
	return "%s/%s" % [game["system"], game["name"]]


## The cover now, if it is known; otherwise null, and cover_ready comes later if one is found.
func get_cover(game: Dictionary) -> Texture2D:
	var key := key_of(game)
	if _cache.has(key):
		return _cache[key]
	if _missing.has(key) or _pending.has(key):
		return null
	var file := _file_of(game)
	if FileAccess.file_exists(file):
		var tex := _load(FileAccess.get_file_as_bytes(file))
		if tex != null:
			_cache[key] = tex
			return tex
	if FileAccess.file_exists(file + ".none"):
		_missing[key] = true
		return null
	var folder := _folder(game)
	if folder == "":
		_missing[key] = true
		return null
	_pending[key] = true
	_queue.append({"key": key, "url": _url(folder, thumb_name(game["name"])), "file": file, "game": game, "second": false})
	_next()
	return null


func _folder(game: Dictionary) -> String:
	return Systems.get_system(game["system"]).get("thumbs", "")


func _url(folder: String, name: String) -> String:
	return "%s/%s/Named_Boxarts/%s.png" % [base, folder.uri_encode(), name.uri_encode()]


## libretro-thumbnails replaces these characters with "_" in the file names.
static func thumb_name(n: String) -> String:
	for c in ["&", "*", "/", ":", "`", "<", ">", "?", "\\", "|", "\""]:
		n = n.replace(c, "_")
	return n


## A name without its tags, for comparing: "Monster Hunter 4 Ultimate (Europe) (En,Fr)" -> "monster hunter 4 ultimate".
static func plain(n: String) -> String:
	var out := ""
	var depth := 0
	for ch in n.to_lower():
		if ch == "(" or ch == "[":
			depth += 1
		elif ch == ")" or ch == "]":
			depth = max(0, depth - 1)
		elif depth == 0:
			out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else " "
	return " ".join(out.split(" ", false))


static func tags(n: String) -> Array:
	var out: Array = []
	var rx := RegEx.create_from_string("\\(([^)]*)\\)")
	for m in rx.search_all(n):
		out.append(m.get_string(1).to_lower())
	return out


## The closest name in a list for a game's name ("" if no name has the same title).
static func closest(name: String, names: PackedStringArray) -> String:
	var want := thumb_name(name)
	if want in names:
		return want
	var p := plain(name)
	var my_tags := tags(name)
	var best := ""
	var best_score := -1
	for n in names:
		if plain(n) != p:
			continue
		var score := 0
		for t in tags(n):
			if t in my_tags:
				score += 2
			else:
				score -= 1
		for t in my_tags:
			for tt in tags(n):
				for region in ["europe", "usa", "japan", "world", "italy", "germany", "france", "spain"]:
					if t.contains(region) and tt.contains(region):
						score += 3
		if score > best_score:
			best_score = score
			best = n
	return best


func _file_of(game: Dictionary) -> String:
	var safe: String = thumb_name(game["name"]).validate_filename()
	return "user://covers/%s/%s.png" % [game["system"], safe]


func _next() -> void:
	while _busy < MAX_PARALLEL and not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		_busy += 1
		var http := HTTPRequest.new()
		http.timeout = 20.0
		add_child(http)
		http.request_completed.connect(_done.bind(http, job))
		if http.request(job["url"]) != OK:
			_done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray(), http, job)


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray,
		http: HTTPRequest, job: Dictionary) -> void:
	_busy -= 1
	http.queue_free()
	var key: String = job["key"]
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var tex := _load(body)
		if tex != null:
			_save(job["file"], body)
			_cache[key] = tex
			_pending.erase(key)
			cover_ready.emit(key, tex)
		else:
			_give_up(job)
	elif result == HTTPRequest.RESULT_SUCCESS and code == 404 and not job["second"]:
		_try_list(job)
	elif result == HTTPRequest.RESULT_SUCCESS and code == 404:
		_give_up(job)
	else:
		_pending.erase(key)   # (no network: tried again next time)
	_next()


func _give_up(job: Dictionary) -> void:
	_missing[job["key"]] = true
	_pending.erase(job["key"])
	_save(job["file"] + ".none", PackedByteArray())


func _save(file: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(file).get_base_dir())
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()


## The exact name isn't there: the console's list of covers (read once), then the closest name.
func _try_list(job: Dictionary) -> void:
	var folder := _folder(job["game"])
	var cached := "user://covers/%s/_list.txt" % job["game"]["system"]
	if not _lists.has(folder) and FileAccess.file_exists(cached):
		_lists[folder] = FileAccess.get_file_as_string(cached).split("\n", false)
	if _lists.has(folder) and _lists[folder] is PackedStringArray:
		_use_list(job, _lists[folder])
		return
	if not _waiting.has(folder):
		_waiting[folder] = []
	_waiting[folder].append(job)
	if _lists.get(folder, null) is String:
		return
	_lists[folder] = "loading"
	var http := HTTPRequest.new()
	http.timeout = 60.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		var names := PackedStringArray()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			names = parse_list(body.get_string_from_utf8())
			_save(cached, "\n".join(names).to_utf8_buffer())
		_lists[folder] = names
		for j in _waiting.get(folder, []):
			_use_list(j, names)
		_waiting.erase(folder)
		_next())
	http.request("%s/%s/Named_Boxarts/" % [base, folder.uri_encode()])


func _use_list(job: Dictionary, names: PackedStringArray) -> void:
	var n := closest(job["game"]["name"], names)
	if n == "" or n == thumb_name(job["game"]["name"]):
		_give_up(job)
		return
	job["second"] = true
	job["url"] = _url(_folder(job["game"]), n)
	_queue.append(job)
	_next()


## The names in the HTML list of a covers folder ("<a href="Name.png">").
static func parse_list(html: String) -> PackedStringArray:
	var out := PackedStringArray()
	var rx := RegEx.create_from_string("href=\"([^\"]+)\\.png\"")
	for m in rx.search_all(html):
		var n := m.get_string(1).uri_decode()
		if not n.contains("/"):
			out.append(n)
	return out


func _load(bytes: PackedByteArray) -> Texture2D:
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		if img.load_jpg_from_buffer(bytes) != OK:
			return null
	return ImageTexture.create_from_image(img)
