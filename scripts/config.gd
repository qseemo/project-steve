extends Node
## STEVE's settings and data, kept in user://steve.cfg: the ROM folders, the emulators'
## and the recomps' programs, the choice of how each game starts, the time played.

const PATH := "user://steve.cfg"

var folders: Array = []          # ROM folders
var emulators: Dictionary = {}   # system id -> program path
var emu_args: Dictionary = {}    # system id -> arguments ("{rom}" is the game)
var recomps: Dictionary = {}     # recomp id -> program path
var choice: Dictionary = {}      # game path -> "emu" or a recomp id
var playtime: Dictionary = {}    # game path -> seconds
var last_played: Dictionary = {} # game path -> unix time
var mods: Dictionary = {}        # game path -> [mod names turned on]
var fullscreen := false
var android_emu: Dictionary = {}  # system id -> Android emulator id (when the game has no choice of its own)


func _ready() -> void:
	load_cfg()


func load_cfg() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	folders = c.get_value("steve", "folders", [])
	emulators = c.get_value("steve", "emulators", {})
	emu_args = c.get_value("steve", "emu_args", {})
	recomps = c.get_value("steve", "recomps", {})
	choice = c.get_value("steve", "choice", {})
	playtime = c.get_value("steve", "playtime", {})
	last_played = c.get_value("steve", "last_played", {})
	mods = c.get_value("steve", "mods", {})
	fullscreen = c.get_value("steve", "fullscreen", false)
	android_emu = c.get_value("steve", "android_emu", {})


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("steve", "folders", folders)
	c.set_value("steve", "emulators", emulators)
	c.set_value("steve", "emu_args", emu_args)
	c.set_value("steve", "recomps", recomps)
	c.set_value("steve", "choice", choice)
	c.set_value("steve", "playtime", playtime)
	c.set_value("steve", "last_played", last_played)
	c.set_value("steve", "mods", mods)
	c.set_value("steve", "fullscreen", fullscreen)
	c.set_value("steve", "android_emu", android_emu)
	c.save(PATH)


func args_for(system: String) -> String:
	var a: String = emu_args.get(system, "")
	if a.strip_edges() == "":
		a = Systems.get_system(system).get("args", "{rom}")
	return a


func add_playtime(game_path: String, seconds: int) -> void:
	playtime[game_path] = int(playtime.get(game_path, 0)) + seconds
	last_played[game_path] = int(Time.get_unix_time_from_system())
	save()
