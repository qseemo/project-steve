extends SceneTree
## godot --headless --path . --script res://tests/test_v02.gd   (with STEVE_API_BASE set to the mock server)

var fails := 0

func check(what: String, got, want) -> void:
	if str(got) != str(want):
		fails += 1
		print("FAIL ", what, ": ", got, " != ", want)
	else:
		print("ok   ", what, " = ", got)

func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func names(list: Array) -> Array:
	var out := []
	for a in list:
		out.append({"name": a, "url": "x/" + a})
	return out

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# --- release files
	var sets := {
		"azahar": ["azahar-2125.0-windows-msvc.zip", "azahar-2125.0-windows-msys2.zip", "azahar-2125.0-macos-universal.zip",
			"azahar-2125.0-linux-x86_64.AppImage", "azahar-2125.0-android-googleplay.apk", "azahar-unified-source-2125.0.tar.xz"],
		"melonds": ["melonDS-1.1-windows-x86_64.zip", "melonDS-1.1-ubuntu-x86_64.zip", "melonDS-1.1-ubuntu-aarch64.zip",
			"melonDS-1.1-macOS-universal.zip", "melonDS-1.1-appimage-x86_64.zip"],
		"mgba": ["mGBA-0.10.5-win64.7z", "mGBA-0.10.5-win64-installer.exe", "mGBA-0.10.5-win32.7z",
			"mGBA-0.10.5-appimage-x64.appimage", "mGBA-0.10.5-ubuntu64-noble.tar.xz", "mGBA-0.10.5-macos.dmg"],
		"cemu": ["cemu-2.6-windows-x64.zip", "Cemu-2.6-x86_64.AppImage", "cemu-2.6-macos-12-x64.dmg", "cemu-2.6-ubuntu-22.04-x64.zip"],
		"rmg": ["RMG-Portable-Windows64-v0.8.6.zip", "RMG-Portable-Linux64-v0.8.6.AppImage", "RMG-Setup-Windows64-v0.8.6.exe"],
		"mesen": ["Mesen_2.1.1_Windows.zip", "Mesen_2.1.1_Linux_x64.zip", "Mesen_2.1.1_Linux_ARM64.zip", "Mesen_2.1.1_macOS_x64.zip"],
	}
	var want_win := {"azahar": "azahar-2125.0-windows-msvc.zip", "melonds": "melonDS-1.1-windows-x86_64.zip",
		"mgba": "mGBA-0.10.5-win64.7z", "cemu": "cemu-2.6-windows-x64.zip", "rmg": "RMG-Portable-Windows64-v0.8.6.zip",
		"mesen": "Mesen_2.1.1_Windows.zip"}
	var want_lin := {"azahar": "azahar-2125.0-linux-x86_64.AppImage", "melonds": "melonDS-1.1-appimage-x86_64.zip",
		"mgba": "mGBA-0.10.5-appimage-x64.appimage", "cemu": "Cemu-2.6-x86_64.AppImage", "rmg": "RMG-Portable-Linux64-v0.8.6.AppImage",
		"mesen": "Mesen_2.1.1_Linux_x64.zip"}
	for k in sets:
		check("asset win " + k, Emulators.pick_asset(names(sets[k]), true).get("name", ""), want_win[k])
		check("asset linux " + k, Emulators.pick_asset(names(sets[k]), false).get("name", ""), want_lin[k])

	var tmp := ProjectSettings.globalize_path("user://t02")
	Paths.remove_tree(tmp)
	# --- find_exe (Linux rules here)
	put(tmp + "/emu1/bin/azahar", "x")
	put(tmp + "/emu1/lib/libfoo.so", "x")
	check("find_exe by name", Emulators.find_exe(tmp + "/emu1", ["azahar.exe", "azahar"]).get_file(), "azahar")
	put(tmp + "/emu2/Foo-1.0.AppImage", "x")
	check("find_exe appimage", Emulators.find_exe(tmp + "/emu2", ["foo"]).get_file(), "Foo-1.0.AppImage")

	# --- unpack a zip
	var net = load("res://scripts/net.gd").new()
	get_root().add_child(net)
	var zp := ZIPPacker.new()
	zp.open(tmp + "/a.zip")
	zp.start_file("dir/inner.txt")
	zp.write_file("hello".to_utf8_buffer())
	zp.close_file()
	zp.close()
	check("unpack zip", net.unpack(tmp + "/a.zip", tmp + "/un"), OK)
	check("unpacked file", FileAccess.get_file_as_string(tmp + "/un/dir/inner.txt"), "hello")

	# --- install from the mock GitHub
	if OS.get_environment("STEVE_API_BASE") != "":
		net.api_base = OS.get_environment("STEVE_API_BASE")
		var emu := {"id": "fakeemu", "name": "FakeEmu", "github": "test/fake", "exe": ["fakeemu"], "systems": ["3ds"]}
		var res: Dictionary = await net.install(emu)
		check("install program", String(res.get("program", res.get("error", ""))).get_file(), "fakeemu")
		check("install version", res.get("version", ""), "fakeemu-1.0-linux-x86_64.zip")
		var emu2 := {"id": "fakeemu2", "name": "FakeEmu2", "github": "test/none", "exe": ["x"], "systems": ["3ds"]}
		var res2: Dictionary = await net.install(emu2)
		check("install no release", res2.has("error"), true)

	# --- saves of a 3DS game in a (portable) Azahar
	var game := {"system": "3ds", "id": "0004000000126100", "name": "Monster Hunter 4 Ultimate (Europe)", "path": tmp + "/mh4u.3ds",
		"recomps": Library.load_recomps().filter(func(r): return r["id"] == "4u-native")}
	put(tmp + "/azahar/azahar", "x")
	var sd := tmp + "/azahar/user/sdmc/Nintendo 3DS/00000000000000000000000000000000/00000000000000000000000000000000"
	put(sd + "/title/00040000/00126100/data/00000001/user1", "SAVE-A")
	put(sd + "/extdata/00000000/00001261/user/card1", "CARD")
	var plan_emu := {"ok": true, "kind": "emu", "program": tmp + "/azahar/azahar", "label": "Azahar"}
	Paths.remove_tree(Saves.backup_root(game))
	var locs := Saves.locations(game, plan_emu)
	check("3ds save places", locs.size(), 2)
	var b1 := Saves.backup(game, locs)
	check("backup made", b1 != "", true)
	check("backup has user1", FileAccess.file_exists(b1 + "/0-data/00000001/user1"), true)
	put(sd + "/title/00040000/00126100/data/00000001/user1", "SAVE-B")
	var bl := Saves.list_backups(game)
	check("backups listed", bl.size(), 1)
	OS.delay_msec(1100)
	check("restore", Saves.restore(game, bl[0], locs), OK)
	check("restored content", FileAccess.get_file_as_string(sd + "/title/00040000/00126100/data/00000001/user1"), "SAVE-A")
	check("backup before restore", Saves.list_backups(game).size(), 2)

	# --- saves of 4u-native (its save_folder.txt)
	put(tmp + "/4u/MH4U.exe", "x")
	put(tmp + "/4u/save_folder.txt", tmp + "/4usave\r\n")
	var sd4 := tmp + "/4usave/sdmc/Nintendo 3DS/00000000000000000000000000000000/00000000000000000000000000000000"
	put(sd4 + "/title/00040000/00126100/data/00000001/user1", "4U")
	var plan_rc := {"ok": true, "kind": "recomp", "program": tmp + "/4u/MH4U.exe", "label": "4u-native"}
	check("4u-native save places", Saves.locations(game, plan_rc).size(), 1)

	# --- saves next to a ROM
	var gba := {"system": "gba", "id": "AXVE", "name": "Pokemon Ruby (USA)", "path": tmp + "/roms/Pokemon Ruby (USA).gba", "recomps": []}
	put(tmp + "/roms/Pokemon Ruby (USA).sav", "s")
	check("gba save", Saves.locations(gba, {"ok": true, "kind": "emu", "program": "/x/mgba"}).size(), 1)

	# --- mods into Azahar's LayeredFS folder
	Paths.remove_tree(Mods.root(game))
	put(Mods.root(game) + "/ModA/romfs/a.txt", "A")
	put(Mods.root(game) + "/ModB/romfs/b.txt", "B")
	check("mods available", Mods.available(game), ["ModA", "ModB"])
	var target := Mods.target(game, plan_emu)
	check("mod target", target.ends_with("/user/load/mods/0004000000126100"), true)
	check("apply A", Mods.apply(game, plan_emu, ["ModA"]), "")
	check("A in place", FileAccess.file_exists(target + "/romfs/a.txt"), true)
	check("B not", FileAccess.file_exists(target + "/romfs/b.txt"), false)
	check("apply none", Mods.apply(game, plan_emu, []), "")
	check("removed", DirAccess.dir_exists_absolute(target), false)
	put(target + "/romfs/theirs.txt", "T")
	check("foreign mod kept", Mods.apply(game, plan_emu, ["ModA"]) != "", true)
	check("foreign untouched", FileAccess.file_exists(target + "/romfs/theirs.txt") and not FileAccess.file_exists(target + "/romfs/a.txt"), true)
	check("recomp mods", Mods.why_not(game, plan_rc) != "", true)

	# --- covers: closest name
	var covers = load("res://scripts/covers.gd")
	var list := PackedStringArray(["Monster Hunter 4 Ultimate (Europe) (En,Fr,De,Es,It)", "Monster Hunter 4 Ultimate (USA)",
		"Monster Hunter 3 Ultimate (Europe) (En,Fr,De,Es,It)", "Mario Kart 7 (Europe) (En,Fr,De,Es,It,Nl,Pt,Ru)"])
	check("closest eu", covers.closest("Monster Hunter 4 Ultimate (Europe)", list), "Monster Hunter 4 Ultimate (Europe) (En,Fr,De,Es,It)")
	check("closest us", covers.closest("Monster Hunter 4 Ultimate (USA) (Rev 1)", list), "Monster Hunter 4 Ultimate (USA)")
	check("closest none", covers.closest("Monster Hunter Stories (Europe)", list), "")
	check("parse list", covers.parse_list('<a href="Mario%20Kart%207%20%28Europe%29.png">x</a><a href="../">up</a>'), ["Mario Kart 7 (Europe)"])

	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
