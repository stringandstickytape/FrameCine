extends Node

## Cards and USB drives the system does not mount by itself (docs/features.md, "Cards and USB drives"). SteamOS on
## the Frame mounts a card it formatted itself (ext4). A card or a USB drive from a PC or a camera (exFAT, NTFS,
## FAT32) stays unmounted, and so never shows under Files. The kernel reads all three (/proc/filesystems on the
## headset, 2026-12-07: exfat, ntfs3, vfat), and udisks mounts a drive for the person at the headset with no
## password (polkit: org.freedesktop.udisks2.filesystem-mount is "yes" for the active session, which the player is
## in). So the player asks for it: `udisksctl mount -b <device> --no-user-interaction -o ro`, and the drive shows
## under /run/media/<user>/<label>, where Files already looks.
##
## Read-only: the player only reads films from such a drive, and a card pulled out while mounted read-only cannot
## be damaged. Never the headset's own disk: only a disk that is removable (or a card slot) and holds none of the
## system's mounts. A drive is mounted only when two looks in a row find it unmounted, so the system's own mount of
## its own cards comes first.
##
##   available() -> bool      in the headset (XR), on Linux with lsblk and udisksctl (or the tests' stand-ins)
##   static to_mount(devices) -> Array[Dictionary]   the devices of `lsblk -J -l` to mount: [{path, fstype, label}]
##   check()                  looks now (also called when the list of block devices changes, every POLL_SECONDS)
##   mounted                  {device path: mount point} of what this mounted in this run
##   failed                   {device path: the reason} of what would not mount (asked once)
##   lister, mounter          tests: lister() -> Array of lsblk's devices; mounter(path) -> the mount point or ""
##   signal changed           a drive was mounted: Files lists its places again

signal changed

const POLL_SECONDS := 3.0
const LSBLK_COLUMNS := "KNAME,PKNAME,PATH,TYPE,FSTYPE,LABEL,RM,HOTPLUG,MOUNTPOINT"
## What the kernel of the headset mounts and a drive from elsewhere may hold.
const FILESYSTEMS := ["exfat", "ntfs", "vfat", "ext4", "ext3", "ext2", "btrfs", "f2fs", "xfs", "hfsplus", "udf", "iso9660"]
## A disk with one of these mounted is the system's own.
const SYSTEM_MOUNTS := ["/", "/home", "/var", "/boot", "/efi", "/esp", "/etc", "/usr"]

var main: Node3D
var lister := Callable()
var mounter := Callable()
var mounted := {}
var failed := {}
var _timer := 0.0
var _partitions := ""
var _busy := false
## Device paths found unmounted at the last look.
var _seen := {}


func _ready() -> void:
	set_process(available())


func available() -> bool:
	if lister.is_valid():
		return true
	# Only in the headset: a desktop mounts its drives its own way.
	return main != null and main.use_xr and OS.get_name() == "Linux" and FileAccess.file_exists("/usr/bin/udisksctl") 			and FileAccess.file_exists("/usr/bin/lsblk")


func _process(delta: float) -> void:
	_timer += delta
	if _timer < POLL_SECONDS:
		return
	_timer = 0.0
	# /proc/partitions changes when a drive goes in or out. A drive seen once waits for its second look.
	var now := _read_partitions()
	if now != _partitions or not _seen.is_empty():
		_partitions = now
		check()


static func _read_partitions() -> String:
	var f := FileAccess.open("/proc/partitions", FileAccess.READ)
	# A /proc file has no length: read what there is.
	return f.get_buffer(1 << 16).get_string_from_ascii() if f != null else ""


static func _flag(v: Variant) -> bool:
	return v is bool and v or str(v) in ["1", "true"]


## The devices to mount, from the flat list of `lsblk -J -l -o LSBLK_COLUMNS` (its "blockdevices").
static func to_mount(devices: Array) -> Array[Dictionary]:
	var by_name := {}
	for d: Dictionary in devices:
		by_name[str(d.get("kname", ""))] = d
	# The disk a device is on: itself, or up its parents.
	var disk_of := func(d: Dictionary) -> String:
		var kname := str(d.get("kname", ""))
		for i in 8:
			var parent := str(by_name.get(kname, {}).get("pkname", ""))
			if parent == "" or parent == "null" or not by_name.has(parent):
				break
			kname = parent
		return kname
	var system_disks := {}
	for d: Dictionary in devices:
		if str(d.get("mountpoint", "")) in SYSTEM_MOUNTS:
			system_disks[disk_of.call(d)] = true
	var out: Array[Dictionary] = []
	for d: Dictionary in devices:
		var disk := str(disk_of.call(d))
		var top: Dictionary = by_name.get(disk, {})
		var removable := _flag(top.get("rm")) or _flag(top.get("hotplug")) or disk.begins_with("mmcblk")
		var mount_point: Variant = d.get("mountpoint")
		if not removable or system_disks.has(disk) or str(top.get("type", "")) != "disk":
			continue
		if not str(d.get("type", "")) in ["disk", "part"] or not str(d.get("fstype", "")) in FILESYSTEMS:
			continue
		if mount_point != null and str(mount_point) != "":
			continue
		var label: Variant = d.get("label")
		out.append({"path": str(d.get("path", "")), "fstype": str(d.get("fstype", "")),
				"label": str(label) if label != null else ""})
	return out


func check() -> void:
	if _busy or not available():
		return
	_busy = true
	if lister.is_valid():
		_looked(lister.call())
		return
	WorkerThreadPool.add_task(func() -> void:
		var out: Array = []
		var devices: Array = []
		if OS.execute("lsblk", ["-J", "-l", "-o", LSBLK_COLUMNS], out) == 0 and not out.is_empty():
			var parsed: Variant = JSON.parse_string(str(out[0]))
			if parsed is Dictionary:
				devices = parsed.get("blockdevices", [])
		_looked.call_deferred(devices))


func _looked(devices: Array) -> void:
	var seen_now := {}
	var todo: Array[Dictionary] = []
	for d in to_mount(devices):
		var path := str(d["path"])
		if failed.has(path):
			continue
		seen_now[path] = true
		if _seen.has(path):
			todo.append(d)
	# What was not there this time may be asked again when it comes back (a drive put in again).
	for path: String in failed.keys():
		var still := false
		for d: Dictionary in devices:
			still = still or str(d.get("path", "")) == path
		if not still:
			failed.erase(path)
	for d in todo:
		seen_now.erase(d["path"])
	_seen = seen_now
	if todo.is_empty():
		_busy = false
		return
	if mounter.is_valid():
		var results: Array = []
		for d in todo:
			results.append([d, str(mounter.call(d["path"])), ""])
		_mounted(results)
		return
	WorkerThreadPool.add_task(func() -> void:
		var results: Array = []
		for d in todo:
			var out: Array = []
			var code := OS.execute("udisksctl", ["mount", "-b", str(d["path"]), "--no-user-interaction", "-o", "ro"], out, true)
			var text := " ".join(out).strip_edges()
			# "Mounted /dev/sdc1 at /run/media/steamos/LABEL"
			var where := text.get_slice(" at ", 1).strip_edges().trim_suffix(".") if code == 0 and text.contains(" at ") else ""
			results.append([d, where, text.left(300)])
		_mounted.call_deferred(results))


func _mounted(results: Array) -> void:
	_busy = false
	var any := false
	for r: Array in results:
		var d: Dictionary = r[0]
		var path := str(d["path"])
		var shown := str(d["label"]) if str(d["label"]) != "" else path.get_file()
		if str(r[1]) != "":
			mounted[path] = str(r[1])
			any = true
			print("Drives: mounted %s (%s) read-only at %s" % [path, d["fstype"], r[1]])
			_notify(tr("The drive %s is ready under Source.") % shown)
		else:
			failed[path] = str(r[2])
			print("Drives: %s (%s) did not mount: %s" % [path, d["fstype"], r[2]])
			_notify(tr("The drive %s could not be opened.") % shown)
	if any:
		changed.emit()


func _notify(text: String) -> void:
	var ui: Variant = main.get("ui") if main != null else null
	if ui != null and ui.has_method("notify"):
		ui.notify(text)
