class_name Mobile
## Phones and tablets: the same calls for Android (AndroidBridge) and iOS (IosBridge).


static func is_mobile() -> bool:
	return IosBridge.is_ios() or AndroidBridge.is_android()


static func platform_name() -> String:
	return "iPhone" if IosBridge.is_ios() else "Android"


static func _b() -> Variant:
	return IosBridge if IosBridge.is_ios() else AndroidBridge


static func catalog() -> Array:
	return _b().catalog()


static func for_system(system: String) -> Array:
	return _b().for_system(system)


static func installed_app(emu: Dictionary) -> Array:
	return _b().installed_app(emu)


static func forget_installed() -> void:
	_b().forget_installed()


static func launch(emu: Dictionary, game: Dictionary, folders: Array) -> String:
	return _b().launch(emu, game, folders)


static func open_url(url: String) -> void:
	OS.shell_open(url)


static func ensure_storage() -> bool:
	return _b().ensure_storage()


## Where ROMs go by default on this device.
static func default_rom_folder() -> String:
	return IosBridge.rom_folder() if IosBridge.is_ios() else AndroidBridge.EXTERNAL + "/ROMs"


## Whether "installed / not installed" is known here (Android yes, iOS no).
static func knows_installed() -> bool:
	return not IosBridge.is_ios()
