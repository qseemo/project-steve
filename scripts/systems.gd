class_name Systems
## The consoles STEVE knows: their files, the emulator it suggests and the folder of the
## libretro-thumbnails covers.

const LIST: Array[Dictionary] = [
	{"id": "nes", "name": "NES", "exts": ["nes", "fds", "unf"],
		"thumbs": "Nintendo - Nintendo Entertainment System",
		"emu": "Mesen", "url": "https://www.mesen.ca/", "args": "{rom}"},
	{"id": "snes", "name": "Super Nintendo", "exts": ["sfc", "smc"],
		"thumbs": "Nintendo - Super Nintendo Entertainment System",
		"emu": "Mesen o bsnes", "url": "https://www.mesen.ca/", "args": "{rom}"},
	{"id": "gb", "name": "Game Boy", "exts": ["gb"],
		"thumbs": "Nintendo - Game Boy",
		"emu": "mGBA", "url": "https://mgba.io/", "args": "{rom}"},
	{"id": "gbc", "name": "Game Boy Color", "exts": ["gbc"],
		"thumbs": "Nintendo - Game Boy Color",
		"emu": "mGBA", "url": "https://mgba.io/", "args": "{rom}"},
	{"id": "gba", "name": "Game Boy Advance", "exts": ["gba"],
		"thumbs": "Nintendo - Game Boy Advance",
		"emu": "mGBA", "url": "https://mgba.io/", "args": "{rom}"},
	{"id": "vb", "name": "Virtual Boy", "exts": ["vb", "vboy"],
		"thumbs": "Nintendo - Virtual Boy",
		"emu": "Mednafen", "url": "https://mednafen.github.io/", "args": "{rom}"},
	{"id": "n64", "name": "Nintendo 64", "exts": ["z64", "n64", "v64"],
		"thumbs": "Nintendo - Nintendo 64",
		"emu": "Rosalie's Mupen GUI", "url": "https://github.com/Rosalie241/RMG", "args": "{rom}"},
	{"id": "nds", "name": "Nintendo DS", "exts": ["nds", "dsi"],
		"thumbs": "Nintendo - Nintendo DS",
		"emu": "melonDS", "url": "https://melonds.kuribo64.net/", "args": "{rom}"},
	{"id": "3ds", "name": "Nintendo 3DS", "exts": ["3ds", "cci", "cxi"],
		"thumbs": "Nintendo - Nintendo 3DS",
		"emu": "Azahar", "url": "https://azahar-emu.org/", "args": "{rom}"},
	{"id": "gc", "name": "GameCube", "exts": ["gcm"],
		"thumbs": "Nintendo - GameCube",
		"emu": "Dolphin", "url": "https://dolphin-emu.org/", "args": "-b -e {rom}"},
	{"id": "wii", "name": "Wii", "exts": ["wbfs", "wad"],
		"thumbs": "Nintendo - Wii",
		"emu": "Dolphin", "url": "https://dolphin-emu.org/", "args": "-b -e {rom}"},
	{"id": "wiiu", "name": "Wii U", "exts": ["wua", "wux", "wud", "rpx"],
		"thumbs": "Nintendo - Wii U",
		"emu": "Cemu", "url": "https://cemu.info/", "args": "-g {rom}"},
	{"id": "switch", "name": "Switch", "exts": ["nsp", "xci"],
		"thumbs": "",
		"emu": "", "url": "", "args": "{rom}"},
]

## Disc images shared by GameCube and Wii: the header says which.
const DISC_EXTS := ["iso", "rvz", "wia", "ciso"]


static func get_system(id: String) -> Dictionary:
	for s in LIST:
		if s["id"] == id:
			return s
	return {}


static func name_of(id: String) -> String:
	var s := get_system(id)
	return s.get("name", id)


## The system of a file by its extension ("" if STEVE doesn't know it; "disc" for GameCube/Wii images).
static func by_extension(ext: String) -> String:
	ext = ext.to_lower()
	if ext in DISC_EXTS:
		return "disc"
	for s in LIST:
		if ext in s["exts"]:
			return s["id"]
	return ""
