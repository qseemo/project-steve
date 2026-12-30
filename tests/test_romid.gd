extends SceneTree
## godot --headless --path . --script res://tests/test_romid.gd

var fails := 0

func check(what: String, got, want) -> void:
	if str(got) != str(want):
		fails += 1
		print("FAIL ", what, ": ", got, " != ", want)
	else:
		print("ok   ", what, " = ", got)

func write(path: String, size: int, patches: Array) -> void:
	var b := PackedByteArray()
	b.resize(size)
	for p in patches:
		var at: int = p[0]
		var data: PackedByteArray = p[1]
		for i in data.size():
			b[at + i] = data[i]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()

func le64(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	for i in 8:
		b.append((v >> (8 * i)) & 0xFF)
	return b

func _init() -> void:
	var d := "user://test_roms"
	DirAccess.make_dir_recursive_absolute(d + "/sub")
	var dir := ProjectSettings.globalize_path(d)
	# 3DS (NCSD): title ID at 0x108
	write(d + "/Monster Hunter 4 Ultimate (Europe) (En,Fr,De,Es,It).3ds", 0x400,
		[[0x100, "NCSD".to_ascii_buffer()], [0x108, le64(0x0004000000126100)]])
	# DS: title 0x00, code 0x0C
	write(d + "/sub/Mario Kart DS (Europe).nds", 0x200, [[0, "MARIOKARTDS".to_ascii_buffer()], [0x0C, "AMCP".to_ascii_buffer()]])
	# N64 .z64 / .v64
	var z := PackedByteArray([0x80, 0x37, 0x12, 0x40])
	var hdr := PackedByteArray()
	hdr.resize(0x40)
	for i in 4: hdr[i] = z[i]
	var title := "ZELDA MAJORA'S MASK".to_ascii_buffer()
	for i in title.size(): hdr[0x20 + i] = title[i]
	var code := "NZSE".to_ascii_buffer()
	for i in 4: hdr[0x3B + i] = code[i]
	write(d + "/Legend of Zelda, The - Majora's Mask (USA).z64", 0x1000, [[0, hdr]])
	var sw := PackedByteArray()
	sw.resize(0x40)
	for i in range(0, 0x40, 2):
		sw[i] = hdr[i + 1]
		sw[i + 1] = hdr[i]
	write(d + "/Majora (byteswapped).v64", 0x1000, [[0, sw]])
	# GameCube iso: id at 0, magic at 0x1C
	write(d + "/Super Smash Bros. Melee (USA).iso", 0x1000, [[0, "GALE01".to_ascii_buffer()],
		[0x1C, PackedByteArray([0xC2, 0x33, 0x9F, 0x3D])], [0x20, "Super Smash Bros Melee".to_ascii_buffer()]])
	# Wii rvz: type at 0x48, disc header at 0x58
	write(d + "/Wii Sports (Europe).rvz", 0x1000, [[0, PackedByteArray([0x52, 0x56, 0x5A, 0x01])],
		[0x58, "RSPP01".to_ascii_buffer()], [0x58 + 0x18, PackedByteArray([0x5D, 0x1C, 0x9E, 0xA3])]])
	# a random iso that is no disc: skipped
	write(d + "/not a game.iso", 0x1000, [])
	# Switch by name
	write(d + "/Monster Hunter Generations Ultimate [0100770008DD8000].nsp", 0x100, [])
	write(d + "/notes.txt", 10, [])

	var games := Library.scan([dir])
	var db := Library.load_recomps()
	check("games found", games.size(), 7)
	var by := {}
	for g in games:
		by[g["file"]] = g
		g["recomps"] = Library.recomps_for(g, db)
	var mh: Dictionary = by["Monster Hunter 4 Ultimate (Europe) (En,Fr,De,Es,It).3ds"]
	check("3ds id", mh["id"], "0004000000126100")
	check("3ds recomps", mh["recomps"].map(func(r): return r["id"]), ["4u-native", "heavenfall-pc"])
	var mk: Dictionary = by["Mario Kart DS (Europe).nds"]
	check("nds code", mk["id"], "AMCP")
	check("nds title", mk["internal"], "MARIOKARTDS")
	check("z64 code", by["Legend of Zelda, The - Majora's Mask (USA).z64"]["id"], "NZSE")
	check("v64 code", by["Majora (byteswapped).v64"]["id"], "NZSE")
	check("z64 recomps", by["Legend of Zelda, The - Majora's Mask (USA).z64"]["recomps"].size(), 2)
	var gc: Dictionary = by["Super Smash Bros. Melee (USA).iso"]
	check("gc system", gc["system"], "gc")
	check("gc id", gc["id"], "GALE01")
	var wii: Dictionary = by["Wii Sports (Europe).rvz"]
	check("rvz system", wii["system"], "wii")
	check("rvz id", wii["id"], "RSPP01")
	var mhgu: Dictionary = by["Monster Hunter Generations Ultimate [0100770008DD8000].nsp"]
	check("switch by name", mhgu["recomps"].map(func(r): return r["id"]), ["mhgu-recomp"])
	check("args", Launcher.split_args("-b -e {rom}", "C:/g/a b.iso"), ["-b", "-e", "C:/g/a b.iso"])
	check("args quoted", Launcher.split_args("--x \"a b\"", "r.z64"), ["--x", "a b", "r.z64"])
	check("thumb name", load("res://scripts/covers.gd").thumb_name("A: B & C?"), "A_ B _ C_")
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
