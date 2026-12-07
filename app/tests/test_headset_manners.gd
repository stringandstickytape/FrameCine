extends SceneTree

## Tests for four small things the player does for the headset it runs on:
##   scripts/i18n.gd               with no language chosen, the menus take Steam's language
##   scripts/play/eye_size.gd      a larger eye image while a 180 or 360 video shows
##   scripts/play/steam_dashboard.gd   Steam's dashboard is closed when it stays open at the start
##   scripts/play/drives.gd        cards and USB drives the system does not mount are mounted read-only
## Nothing of the system is run: each feature has a stand-in for its tool (setter, runner, lister, mounter).
## Settings are read-only.
## Run: godot --xr-mode off --path app --script res://tests/test_headset_manners.gd

const I18n := preload("res://scripts/i18n.gd")
const EyeSize := preload("res://scripts/play/eye_size.gd")
const SteamDashboard := preload("res://scripts/play/steam_dashboard.gd")
const Drives := preload("res://scripts/play/drives.gd")

var _failures := 0
var _checks := 0
var main: Node3D


func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	main.settings.read_only = true
	root.add_child(main)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	_steam_language()
	await _eye_size()
	await _dashboard()
	_drives_choice()
	_drives_flow()
	print("test_headset_manners: %d checks, %s" % [_checks, "all passed" if _failures == 0 else "%d FAILED" % _failures])
	quit(_failures)


# --- Steam's language -------------------------------------------------------------------------------------------

func _registry(global_language: String, steam: String) -> String:
	var path := OS.get_user_data_dir().path_join("test_registry.vdf")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\"Registry\"\n{\n\t\"HKCU\"\n\t{\n\t\t\"Software\"\n\t\t{\n\t\t\t\"Valve\"\n\t\t\t{\n"
			+ "\t\t\t\t\"Steamsteamglobal\"\n\t\t\t\t{\n\t\t\t\t\t\"language\"\t\t\"%s\"\n\t\t\t\t}\n" % global_language
			+ "\t\t\t\t\"Steam\"\n\t\t\t\t{\n\t\t\t\t\t\"language\"\t\t\"%s\"\n\t\t\t\t\t\"Other\"\t\t\"1\"\n\t\t\t\t}\n" % steam
			+ "\t\t\t}\n\t\t}\n\t}\n}\n")
	f.close()
	return path


func _steam_language() -> void:
	var saved_language: Variant = main.settings.get_value(I18n.SECTION, I18n.KEY, "") if main.settings.has_value(I18n.SECTION, I18n.KEY) else null
	I18n.steam_registry_path = OS.get_user_data_dir().path_join("no_such_registry.vdf")
	_check("no registry: no Steam language, English", I18n.steam_language() == "" and I18n.default_language() == "en")
	I18n.steam_registry_path = _registry("english", "schinese")
	_check("Steam's own block is read, not the first \"language\" (%s)" % I18n.steam_language(), I18n.steam_language() == "schinese")
	_check("Simplified Chinese in Steam: the menus' zh_CN", I18n.default_language() == "zh_CN")
	main.settings.set_value(I18n.SECTION, I18n.KEY, null)
	I18n.setup(main.settings)
	_check("no choice saved: the menus follow Steam (%s)" % I18n.language, I18n.language == "zh_CN")
	I18n.choose(main.settings, "en")
	_check("English chosen where Steam is Chinese: saved as a choice",
			I18n.language == "en" and str(main.settings.get_value(I18n.SECTION, I18n.KEY, "")) == "en")
	I18n.setup(main.settings)
	_check("and kept at the next start", I18n.language == "en")
	I18n.steam_registry_path = _registry("schinese", "german")
	main.settings.set_value(I18n.SECTION, I18n.KEY, null)
	I18n.setup(main.settings)
	_check("a language the menus do not have: English", I18n.steam_language() == "german" and I18n.language == "en")
	I18n.choose(main.settings, "zh_CN")
	_check("a choice wins over Steam", I18n.language == "zh_CN" and str(main.settings.get_value(I18n.SECTION, I18n.KEY, "")) == "zh_CN")
	I18n.choose(main.settings, "en")
	_check("English where Steam gives English too: no value saved", not main.settings.has_value(I18n.SECTION, I18n.KEY))
	DirAccess.remove_absolute(I18n.steam_registry_path)
	I18n.steam_registry_path = ""
	main.settings.set_value(I18n.SECTION, I18n.KEY, saved_language)
	I18n.setup(main.settings)


# --- The eye image ----------------------------------------------------------------------------------------------

func _eye_size() -> void:
	var e: Node = main.features.eye_size
	var asked: Array[float] = []
	_check("the scale: only for 180 and 360 video", EyeSize.scale_for("sharper", false) == 1.0 and EyeSize.scale_for("sharper", true) == 1.5
			and EyeSize.scale_for("sharpest", true) == 2.0 and EyeSize.scale_for("standard", true) == 1.0
			and EyeSize.scale_for("nonsense", true) == 1.0)
	_check("standard by default, not available in a window", e.mode == "standard" and not e.available())
	e.set_mode("sharpest")
	_check("not available: nothing set", is_equal_approx(e.applied, 1.0))
	e.set_mode("standard")
	e.setter = func(scale: float) -> void: asked.append(scale)
	main.open_path("stub://flat_mono")
	await _frames(5)
	e.set_mode("sharper")
	_check("a flat screen in a room: the runtime's size stays (%s)" % str(asked), is_equal_approx(e.wanted(), 1.0) and asked.is_empty())
	main.open_path("stub://180_sbs")
	await _frames(5)
	_check("a 180 video: 1.5 times (%s)" % str(asked), main.mode.is_spherical() and asked == [1.5])
	e.set_mode("sharpest")
	_check("sharpest: 2 times (%s)" % str(asked), asked == [1.5, 2.0])
	main.open_path("stub://flat_mono")
	await _frames(5)
	_check("back to a flat screen: the runtime's size again (%s)" % str(asked), asked == [1.5, 2.0, 1.0])
	main.open_path("stub://360_mono")
	await _frames(5)
	e.set_mode("standard")
	_check("standard while a 360 video shows: the runtime's size (%s)" % str(asked), asked == [1.5, 2.0, 1.0, 2.0, 1.0])
	_check("the setting is cleared for the default", not main.settings.has_value("picture", "vr_sharpness"))
	e.setter = Callable()
	main.open_path("stub://flat_mono")
	await _frames(3)


# --- Steam's dashboard ------------------------------------------------------------------------------------------

func _new_dashboard(hides: Array) -> Node:
	var d := SteamDashboard.new()
	d.main = main
	d.runner = func() -> void: hides.append(1)
	d.wait_seconds = 0.2
	d.start_window_seconds = 1.0e9
	root.add_child(d)
	return d


func _dashboard() -> void:
	_check("not available in a window", not main.features.steam_dashboard.available())
	var hides: Array = []
	var d := _new_dashboard(hides)
	d.on_state("session_visible")
	d.on_state("session_focussed")
	await create_timer(0.4).timeout
	_check("focus comes by itself: nothing closed", hides.is_empty() and not d.hidden)
	d.queue_free()

	d = _new_dashboard(hides)
	d.on_state("session_visible")
	await create_timer(0.1).timeout
	_check("visible without focus: waits a moment first", hides.is_empty())
	await create_timer(0.3).timeout
	_check("still no focus: the dashboard is closed", hides.size() == 1 and d.hidden)
	d.on_state("session_focussed")
	d.on_state("session_visible")
	await create_timer(0.4).timeout
	_check("once in a run only", hides.size() == 1)
	d.queue_free()

	d = _new_dashboard(hides)
	d.start_window_seconds = 0.0
	d.on_state("session_visible")
	await create_timer(0.4).timeout
	_check("long after the start: an open dashboard is the viewer's own", hides.size() == 1 and not d.hidden)
	d.queue_free()


# --- Drives -----------------------------------------------------------------------------------------------------

func _dev(kname: String, parent: Variant, type: String, fstype: Variant, mountpoint: Variant, rm := false,
		hotplug := false, label: Variant = null) -> Dictionary:
	return {"kname": kname, "pkname": parent, "path": "/dev/" + kname, "type": type, "fstype": fstype, "label": label,
			"rm": rm, "hotplug": hotplug, "mountpoint": mountpoint}


## The headset's own disk as lsblk lists it, with the unmounted second system slot and its firmware partitions.
func _own_disk() -> Array:
	return [_dev("zram0", null, "disk", null, "[SWAP]"),
			_dev("sda", null, "disk", null, null), _dev("sda1", "sda", "part", "vfat", null, false, false, "esp"),
			_dev("sda4", "sda", "part", "btrfs", "/"), _dev("sda5", "sda", "part", "btrfs", null),
			_dev("sda7", "sda", "part", "ext4", null, false, false, "var-B"), _dev("sda8", "sda", "part", "ext4", "/home"),
			_dev("sdb", null, "disk", null, null), _dev("sdb1", "sdb", "part", null, null)]


func _paths(list: Array) -> Array:
	return list.map(func(d: Dictionary) -> String: return str(d["path"]))


func _drives_choice() -> void:
	_check("the headset's own disk: nothing to mount", Drives.to_mount(_own_disk()).is_empty())
	var usb := [_dev("sdc", null, "disk", null, null, true, true), _dev("sdc1", "sdc", "part", "exfat", null, true, true, "FILMS")]
	var found := Drives.to_mount(_own_disk() + usb)
	_check("an exFAT USB drive: mounted (%s)" % str(found), _paths(found) == ["/dev/sdc1"] and found[0]["label"] == "FILMS"
			and found[0]["fstype"] == "exfat")
	usb[1]["mountpoint"] = "/run/media/steamos/FILMS"
	_check("already mounted: left alone", Drives.to_mount(_own_disk() + usb).is_empty())
	var card := [_dev("mmcblk0", null, "disk", null, null), _dev("mmcblk0p1", "mmcblk0", "part", "ntfs", null)]
	_check("an NTFS card in the slot (not flagged removable): mounted", _paths(Drives.to_mount(_own_disk() + card)) == ["/dev/mmcblk0p1"])
	var whole := [_dev("sdd", null, "disk", "vfat", null, true, false, "CAMERA")]
	_check("a drive with no partition table: mounted", _paths(Drives.to_mount(whole)) == ["/dev/sdd"])
	var fixed := [_dev("nvme0n1", null, "disk", null, null), _dev("nvme0n1p1", "nvme0n1", "part", "ext4", null)]
	_check("a second fixed disk: left alone", Drives.to_mount(fixed).is_empty())
	var other := [_dev("sde", null, "disk", null, null, true, true), _dev("sde1", "sde", "part", "crypto_LUKS", null, true, true),
			_dev("sde2", "sde", "part", "swap", null, true, true), _dev("sde3", "sde", "part", null, null, true, true)]
	_check("encrypted, swap and unformatted partitions: left alone", Drives.to_mount(other).is_empty())
	var live := [_dev("sdf", null, "disk", null, null, true, true), _dev("sdf1", "sdf", "part", "ext4", "/"),
			_dev("sdf2", "sdf", "part", "exfat", null, true, true)]
	_check("a removable disk the system runs from: left alone", Drives.to_mount(live).is_empty())
	var text_flags := [{"kname": "sdg", "pkname": null, "path": "/dev/sdg", "type": "disk", "fstype": null, "rm": "1", "hotplug": "0", "mountpoint": null},
			{"kname": "sdg1", "pkname": "sdg", "path": "/dev/sdg1", "type": "part", "fstype": "ntfs", "rm": "1", "hotplug": "0", "mountpoint": ""}]
	_check("an older lsblk's \"1\" and \"\": read the same", _paths(Drives.to_mount(text_flags)) == ["/dev/sdg1"])


func _drives_flow() -> void:
	var d := Drives.new()
	d.main = main
	var devices := _own_disk() + [_dev("sdc", null, "disk", null, null, true, true),
			_dev("sdc1", "sdc", "part", "exfat", null, true, true, "FILMS"), _dev("sdc2", "sdc", "part", "ntfs", null, true, true)]
	var asked: Array[String] = []
	var changes: Array[int] = [0]
	var now := {"devices": devices}
	d.lister = func() -> Array: return now["devices"]
	d.mounter = func(path: String) -> String:
		asked.append(path)
		return "/run/media/steamos/FILMS" if path == "/dev/sdc1" else ""
	d.changed.connect(func() -> void: changes[0] += 1)
	root.add_child(d)
	d.set_process(false)
	_check("available with stand-ins", d.available())
	d.check()
	_check("the first look mounts nothing (the system's own mount comes first)", asked.is_empty())
	d.check()
	_check("the second look mounts both (%s)" % str(asked), asked == ["/dev/sdc1", "/dev/sdc2"])
	_check("one mounted, one failed, Files told once", d.mounted == {"/dev/sdc1": "/run/media/steamos/FILMS"}
			and d.failed.has("/dev/sdc2") and changes[0] == 1)
	devices[devices.size() - 2]["mountpoint"] = "/run/media/steamos/FILMS"
	d.check()
	d.check()
	_check("a drive that failed is not asked again while it is there (%s)" % str(asked), asked.size() == 2)
	now["devices"] = devices.slice(0, devices.size() - 1)
	d.check()
	now["devices"] = devices
	d.check()
	d.check()
	_check("taken out and put in again: asked again (%s)" % str(asked), asked == ["/dev/sdc1", "/dev/sdc2", "/dev/sdc2"])
	d.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", what)
