class_name Launcher
## Starts a game: with the recomp chosen for it, or with its console's emulator.


## How this game starts now: {"ok", "kind" ("recomp"/"emu"), "program", "args", "label", "error"}.
static func plan(game: Dictionary, recomps: Array, cfg: Node) -> Dictionary:
	if Mobile.is_mobile():
		return plan_android(game, cfg)
	var pick: String = cfg.choice.get(game["path"], "")
	if pick == "" and not recomps.is_empty():
		pick = recomps[0]["id"]
	if pick != "" and pick != "emu":
		for r in recomps:
			if r["id"] == pick:
				var exe: String = cfg.recomps.get(pick, "")
				if exe == "" or not FileAccess.file_exists(exe):
					return {"ok": false, "kind": "recomp", "label": r["name"],
						"error": "Imposta dove si trova %s in Impostazioni → Recomp e port." % r["name"]}
				var a: Array = []
				for x in r.get("args", []):
					a.append(String(x).replace("{rom}", game["path"]))
				return {"ok": true, "kind": "recomp", "program": exe, "args": a, "label": r["name"]}
	var sys := Systems.get_system(game["system"])
	var emu: String = cfg.emulators.get(game["system"], "")
	var emu_name: String = sys.get("emu", "")
	if emu_name == "":
		return {"ok": false, "kind": "emu", "label": "nessun emulatore",
			"error": "Per %s STEVE avvia solo i recomp, e questo gioco non ne ha." % sys.get("name", "")}
	if emu == "" or not FileAccess.file_exists(emu):
		return {"ok": false, "kind": "emu", "label": emu_name,
			"error": "Imposta dove si trova %s in Impostazioni → Emulatori." % emu_name}
	var args := split_args(cfg.args_for(game["system"]), game["path"])
	if emu.get_file() in ["batocera-launch", "emulatorlauncher"]:
		args.append_array(batocera_pads())
		emu_name += " (Batocera)"
	return {"ok": true, "kind": "emu", "program": emu, "args": args, "label": emu_name}


## The controllers for Batocera's launcher, as EmulationStation passes them (-p1index, -p1guid, -p1name…).
static func batocera_pads() -> Array:
	var out: Array = []
	var pads := Input.get_connected_joypads()
	for i in range(min(pads.size(), 4)):
		var id: int = pads[i]
		out.append_array(["-p%dindex" % (i + 1), str(i), "-p%dguid" % (i + 1), Input.get_joy_guid(id),
			"-p%dname" % (i + 1), Input.get_joy_name(id)])
	return out


## The arguments of an emulator, split at the spaces ("quoted parts" stay whole), with {rom} for the game.
static func split_args(text: String, rom: String) -> Array:
	var out: Array = []
	var cur := ""
	var quoted := false
	var started := false
	for ch in text:
		if ch == "\"":
			quoted = not quoted
			started = true
		elif ch == " " and not quoted:
			if started:
				out.append(cur)
			cur = ""
			started = false
		else:
			cur += ch
			started = true
	if started:
		out.append(cur)
	var res: Array = []
	var has_rom := false
	for a in out:
		if String(a).contains("{rom}"):
			has_rom = true
		res.append(String(a).replace("{rom}", rom))
	if not has_rom:
		res.append(rom)
	return res


## Starts the program; the process ID, or -1.
static func start(p: Dictionary) -> int:
	var args := PackedStringArray()
	for a in p["args"]:
		args.append(String(a))
	return OS.create_process(p["program"], args)


## On Android: the emulator app chosen for this game (or the first installed one for its console).
static func plan_android(game: Dictionary, cfg: Node) -> Dictionary:
	var emus := Mobile.for_system(game["system"])
	if emus.is_empty():
		return {"ok": false, "kind": "android", "label": "nessun emulatore",
			"error": "STEVE non conosce emulatori per %s su questo telefono." % Systems.name_of(game["system"])}
	var pick: String = cfg.choice.get(game["path"], "")
	if not pick.begins_with("a:"):
		pick = "a:" + String(cfg.android_emu.get(game["system"], ""))
	var emu := {}
	for e in emus:
		if "a:" + String(e["id"]) == pick:
			emu = e
	if emu.is_empty():
		for e in emus:
			if not Mobile.installed_app(e).is_empty():
				emu = e
				break
	if emu.is_empty():
		emu = emus[0]
	if Mobile.installed_app(emu).is_empty():
		return {"ok": false, "kind": "android", "emu": emu, "label": emu["name"], "missing": true,
			"error": "%s non è installato su questo telefono: \"Gioca\" apre la pagina per scaricarlo." % emu["name"]}
	return {"ok": true, "kind": "android", "emu": emu, "label": emu["name"]}
