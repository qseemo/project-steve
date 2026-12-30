class_name RomId
## Reads the ID a game carries inside its file (3DS title ID, DS/GBA game code, N64 code,
## GameCube/Wii disc ID), so STEVE can match it against the recomp database.


static func read_bytes(path: String, offset: int, count: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	if offset + count > f.get_length():
		f.close()
		return PackedByteArray()
	f.seek(offset)
	var b := f.get_buffer(count)
	f.close()
	return b


static func ascii(b: PackedByteArray) -> String:
	var out := ""
	for c in b:
		if c == 0:
			break
		if c >= 32 and c < 127:
			out += char(c)
	return out.strip_edges()


static func u64_le(b: PackedByteArray, at: int) -> int:
	var v := 0
	for i in range(7, -1, -1):
		v = (v << 8) | b[at + i]
	return v


static func u32_be(b: PackedByteArray, at: int) -> int:
	return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]


## {"system": ..., "id": ..., "internal": ...}; "system" can change for GameCube/Wii discs.
static func identify(path: String, system: String) -> Dictionary:
	var r := {"system": system, "id": "", "internal": ""}
	match system:
		"3ds":
			var h := read_bytes(path, 0x100, 0x20)
			if h.size() == 0x20:
				var magic := h.slice(0, 4).get_string_from_ascii()
				if magic == "NCSD":
					r["id"] = "%016X" % u64_le(h, 0x08)
				elif magic == "NCCH":
					r["id"] = "%016X" % u64_le(h, 0x18)
		"nds":
			var h := read_bytes(path, 0, 0x10)
			if h.size() == 0x10:
				r["internal"] = ascii(h.slice(0, 12))
				r["id"] = ascii(h.slice(12, 16))
		"gba":
			var h := read_bytes(path, 0xA0, 0x10)
			if h.size() == 0x10:
				r["internal"] = ascii(h.slice(0, 12))
				r["id"] = ascii(h.slice(12, 16))
		"gb", "gbc":
			var h := read_bytes(path, 0x134, 0x10)
			if h.size() == 0x10:
				r["internal"] = ascii(h.slice(0, 15))
		"n64":
			var h := _n64_header(path)
			if h.size() == 0x40:
				r["internal"] = ascii(h.slice(0x20, 0x34))
				r["id"] = ascii(h.slice(0x3B, 0x3F))
		"disc", "gc", "wii":
			var d := _disc_header(path)
			if not d.is_empty():
				r["id"] = d["id"]
				r["internal"] = d["title"]
				r["system"] = d["system"]
			elif system == "disc":
				r["system"] = ""
	return r


## The N64 header in its big-endian (.z64) order, whatever the file's byte order.
static func _n64_header(path: String) -> PackedByteArray:
	var h := read_bytes(path, 0, 0x40)
	if h.size() != 0x40:
		return PackedByteArray()
	var first := u32_be(h, 0)
	if first == 0x80371240:
		return h
	var out := PackedByteArray()
	out.resize(0x40)
	if first == 0x37804012:  # .v64: bytes swapped in pairs
		for i in range(0, 0x40, 2):
			out[i] = h[i + 1]
			out[i + 1] = h[i]
		return out
	if first == 0x40123780:  # .n64: 32-bit words little-endian
		for i in range(0, 0x40, 4):
			out[i] = h[i + 3]
			out[i + 1] = h[i + 2]
			out[i + 2] = h[i + 1]
			out[i + 3] = h[i]
		return out
	return PackedByteArray()


## The disc header of a GameCube/Wii image (.iso/.gcm, .wbfs, .rvz/.wia): its ID, title and system.
static func _disc_header(path: String) -> Dictionary:
	var head := read_bytes(path, 0, 0x100)
	if head.size() < 0x100:
		return {}
	var magic := head.slice(0, 4).get_string_from_ascii()
	if magic == "WBFS":
		head = read_bytes(path, 0x200, 0x80)
	elif magic == "RVZ" + char(1) or magic == "WIA" + char(1):
		head = head.slice(0x58, 0x58 + 0x80)
	if head.size() < 0x80:
		return {}
	var wii := u32_be(head, 0x18) == 0x5D1C9EA3
	var gc := u32_be(head, 0x1C) == 0xC2339F3D
	if not wii and not gc:
		return {}
	return {"id": ascii(head.slice(0, 6)), "title": ascii(head.slice(0x20, 0x80)),
		"system": "wii" if wii else "gc"}
