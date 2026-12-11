extends RefCounted

## Describe the failed file, never the stand-in's format. Keep raw engine messages
## off the viewing surface and strip addresses before showing technical details.
const Hosts := preload("res://scripts/net/network_hosts.gd")
const Fetch := preload("res://scripts/assistant/assistant_fetch.gd")
const Library := preload("res://scripts/library/library_index.gd")
const Copy := preload("res://scripts/library/library_copy.gd")
const Factory := preload("res://scripts/video/video_source_factory.gd")


static func on_drive(path: String, mounts: Dictionary) -> bool:
	for base: String in mounts.values():
		if base != "" and path.begins_with(base.trim_suffix("/") + "/"):
			return true
	return path.begins_with("/run/media/") or path.begins_with("/media/") or path.begins_with("/mnt/")


static func network(path: String) -> bool:
	return Hosts.is_smb(path) or path.begins_with("https://") or path.begins_with("http://") or path.begins_with("udp://")


static func classify(path: String, reason: String, info: Dictionary, drive: bool) -> String:
	var error := reason.to_lower()
	if drive and not FileAccess.file_exists(path):
		return "drive"
	if not bool(info.get("playable", true)) or error.contains("unsupported") or error.contains("not supported") \
			or error.contains("no video stream") or error.contains("invalid data") or error.contains("codec"):
		return "format"
	if network(path):
		if error.contains("denied") or error.contains("logon") or error.contains("authentication") or error.contains("401"):
			return "access"
		return "network"
	if error.contains("file not found") or error.contains("no such file"):
		return "missing"
	return "format"


static func file_name(path: String) -> String:
	return path.get_slice("?", 0).get_slice("#", 0).get_file() if network(path) else path.get_file()


static func safe_error(raw: String) -> String:
	var urls := RegEx.new()
	urls.compile("(?i)(?:smb|https?|udp)://[^\\s]+")
	return urls.sub(raw, "…", true).strip_edges().left(600)


static func details(path: String, info: Dictionary, reason: String, stats: Dictionary) -> String:
	var lines := PackedStringArray()
	var parts := PackedStringArray()
	for part in [file_name(path).get_extension().to_upper(), str(info.get("codec", "")).to_upper(),
			str(info.get("profile", ""))]:
		if part != "":
			parts.append(part)
	if int(info.get("width", 0)) > 0:
		parts.append("%d × %d" % [info.width, info.get("height", 0)])
	if float(info.get("fps", 0)) > 0.0:
		parts.append("%.2f fps" % info.fps)
	if int(info.get("bit_depth", 0)) > 0:
		parts.append("%d bit" % info.bit_depth)
	if not parts.is_empty():
		lines.append("  ·  ".join(parts))
	if stats.get("network", false):
		lines.append(TranslationServer.translate("%.1f Mbit/s, %d stalls, %d reconnects") % [
				stats.get("net_average_mbps", 0.0), stats.get("net_stalls", 0), stats.get("net_reconnects", 0)])
	for message in [info.get("unplayable_reason", ""), reason, stats.get("last_error", "")]:
		var clean := safe_error(str(message))
		if clean != "" and not lines.has(clean):
			lines.append(clean)
	return "\n".join(lines)


## Use the existing Library workers for saved shares and direct LAN file URLs.
## Never download a stream playlist, a live feed or an address with embedded login details.
static func copy_target(path: String) -> String:
	if Hosts.is_smb(path):
		if Hosts.find_host(Hosts.host_of(path)).is_empty():
			return ""
	else:
		var url := Fetch.parse_url(path)
		if url.has("error") or path.contains("?") or path.contains("#"):
			return ""
		if str(url.host).is_valid_ip_address() and Fetch.address_refusal(url.host) != "":
			return ""
	var name := Fetch.clean_name(file_name(path))
	if not Factory.is_video_file(name) or name.get_extension().to_lower() in ["m3u", "m3u8", "mpd"]:
		return ""
	var dir := Library.MOVIES.path_join(Fetch.clean_name(name.get_basename()))
	var free := Fetch.free_path(Library.root().path_join(dir), name)
	var to := dir.path_join(free.get_file())
	return to if Copy.to_refusal(to) == "" else ""
