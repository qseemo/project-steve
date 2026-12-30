extends SceneTree
## Android parts that can be checked away from a phone: SAF URIs, intents, the plan.

var fails := 0


func check(name: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", name)
	else:
		fails += 1
		print("FAIL ", name, ": ", got, " != ", want)


func _init() -> void:
	var A = load("res://scripts/android.gd")
	var folders := ["/storage/emulated/0/ROMs"]
	check("doc id", A.doc_id("/storage/emulated/0/ROMs/3ds/MH4U.3ds"), "primary:ROMs/3ds/MH4U.3ds")
	check("doc id sd", A.doc_id("/storage/1A2B-3C4D/Giochi/x.nds"), "1A2B-3C4D:Giochi/x.nds")
	check("encode", A.uri_encode("primary:ROMs/3ds/Monster Hunter 4 (Europe).3ds"),
		"primary%3AROMs%2F3ds%2FMonster%20Hunter%204%20(Europe).3ds")
	check("access folder", A.access_folder("/storage/emulated/0/ROMs/3ds/sub/g.3ds", folders), "/storage/emulated/0/ROMs/3ds")
	check("access folder flat", A.access_folder("/storage/emulated/0/ROMs/g.3ds", folders), "/storage/emulated/0/ROMs")
	var uri: String = A.saf_uri("/storage/emulated/0/ROMs/3ds/MH4U.3ds", folders)
	check("saf uri", uri, "content://com.android.externalstorage.documents/tree/primary%3AROMs%2F3ds/document/primary%3AROMs%2F3ds%2FMH4U.3ds")

	var game := {"path": "/storage/emulated/0/ROMs/3ds/MH4U.3ds", "system": "3ds", "name": "MH4U", "id": "", "internal": "", "recomps": []}
	var az: Dictionary = A.by_id("azahar")
	var sp: Dictionary = A.intent_spec(az, az["apps"][0], game, folders)
	check("azahar pkg", sp["package"], "org.azahar_emu.azahar")
	check("azahar data", sp["data"], uri)
	check("azahar flags", sp["flags"], 0x10000000 | 0x00008000 | 0x04000000)
	var mel: Dictionary = A.by_id("melonds")
	var g2 := game.duplicate()
	g2["path"] = "/storage/emulated/0/ROMs/nds/x.nds"
	g2["system"] = "nds"
	sp = A.intent_spec(mel, mel["apps"][0], g2, folders)
	check("melonds action", sp["action"], "me.magnum.melonds.LAUNCH_ROM")
	check("melonds extra", sp["extras"].keys(), ["uri"])
	var ra: Dictionary = A.by_id("retroarch")
	g2["system"] = "gba"
	g2["path"] = "/storage/emulated/0/ROMs/gba/p.gba"
	sp = A.intent_spec(ra, ra["apps"][0], g2, folders)
	check("retroarch core", sp["extras"]["LIBRETRO"], "/data/user/0/com.retroarch.aarch64/cores/mgba_libretro_android.so")
	check("retroarch rom", sp["extras"]["ROM"], "/storage/emulated/0/ROMs/gba/p.gba")
	var dol: Dictionary = A.by_id("dolphin")
	g2["system"] = "wii"
	sp = A.intent_spec(dol, dol["apps"][0], g2, folders)
	check("dolphin", [sp["action"], sp["category"], sp["extras"].keys()], ["android.intent.action.MAIN", "android.intent.category.LEANBACK_LAUNCHER", ["AutoStartFile"]])
	# every system with an emulator has an Android one
	for s in load("res://scripts/systems.gd").LIST:
		check("android emu for " + s["id"], A.for_system(s["id"]).size() > 0, true)
	print("FAILS: ", fails)
	quit()
