extends SceneTree
## iOS parts that can be checked away from an iPhone: Delta's game link, the emulator lists.

var fails := 0


func check(name: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", name)
	else:
		fails += 1
		print("FAIL ", name, ": ", got, " != ", want)


func _init() -> void:
	var I = load("res://scripts/ios.gd")
	var p := "/tmp/steve-ios-test.gba"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("hello delta")
	f.close()
	# sha1("hello delta"), the same as `sha1sum`
	var out: Array = []
	OS.execute("sha1sum", [p], out)
	var want: String = String(out[0]).split(" ")[0]
	var game := {"path": p, "system": "gba", "name": "x", "id": "", "internal": "", "recomps": []}
	check("delta link", I.link_for(I.EMULATORS[0], game), "delta://game/" + want)
	check("manic link", I.link_for(I.EMULATORS[1], game), "manicemu://")
	check("folium link", I.link_for(I.EMULATORS[2], game), "")
	check("3ds on iOS", I.for_system("3ds").map(func(e): return e["id"]), ["manic", "folium"])
	for s in load("res://scripts/systems.gd").LIST:
		if s["id"] in ["vb", "wiiu", "switch"]:
			continue
		check("iOS emu for " + s["id"], I.for_system(s["id"]).size() > 0, true)
	print("FAILS: ", fails)
	quit()
