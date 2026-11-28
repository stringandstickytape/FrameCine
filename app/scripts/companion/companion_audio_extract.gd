extends RefCounted

## Audio out of a programme for the preparation pass (docs/companion-prepare.md, "Audio"): one stretch of the
## viewer's audio track as mono 16 kHz FLAC, written to a temporary file. Google's audio guide says the model takes
## audio down to 16 kbps and one channel whatever is sent, so nothing above mono 16 kHz is worth uploading; FLAC is
## lossless, accepted (audio/flac), and about 12 to 15 MB for half an hour where 16-bit WAV is 58 MB.
##
## Way 1, the only one built: the system's ffmpeg (the headset's image has /usr/bin/ffmpeg), one process per stretch,
## run with OS.execute_with_pipe so that it can be stopped (OS.kill) and its "-progress pipe:1" lines read for the
## progress. Blocking: call it off the main thread (the preparation's worker does). Local files only: a file on a
## share that the engine opens itself (smb://) has no path ffmpeg can read, so it is refused with "share". Way 2, the
## engine's own decoder (a second MediaSource and read_audio_frames to WAV), is not built: see the docs page for what
## was found and what the engine would have to expose.
##
##   var x := preload("res://scripts/companion/companion_audio_extract.gd").new()
##   x.extract(media_path, track, from_s, length_s, out_path, cancelled: Callable -> bool,
##       on_progress: Callable(fraction)) -> {ok, path, mime: "audio/flac", bytes, error ("" | "share" | "no_ffmpeg" |
##       "cancelled" | "failed: ..."), way: "ffmpeg"}
##   static: find_ffmpeg() -> path or "", args(media_path, track, from_s, length_s, out_path) -> PackedStringArray,
##       local_path(media_path) -> the file's path, or "" when it is not a local file
## Tests: ffmpeg (the program's path; "" = find it), runner (Callable(exe, args, cancelled, on_line) -> {exit,
## error}: replaces the process).

const MIME := "audio/flac"
const CANDIDATES: Array[String] = ["/usr/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/bin/ffmpeg"]
## The longest one stretch may take before the process is stopped (a 35-minute stretch takes seconds).
const TIMEOUT_MSEC := 600000

var ffmpeg := ""
var runner: Callable


static func find_ffmpeg() -> String:
	for c in CANDIDATES:
		if FileAccess.file_exists(c):
			return c
	return ""


static func local_path(media_path: String) -> String:
	var p := media_path
	if p.begins_with("file://"):
		p = p.substr(7).uri_decode()
	if p == "" or p.contains("://"):
		return ""
	if p.begins_with("res://") or p.begins_with("user://"):
		p = ProjectSettings.globalize_path(p)
	return p


static func args(media_path: String, track: int, from_s: float, length_s: float, out_path: String) -> PackedStringArray:
	return PackedStringArray(["-nostdin", "-v", "error", "-y", "-ss", "%.3f" % maxf(from_s, 0.0), "-t",
		"%.3f" % maxf(length_s, 0.1), "-i", media_path, "-map", "0:a:%d" % maxi(track, 0), "-vn", "-ac", "1",
		"-ar", "16000", "-c:a", "flac", "-progress", "pipe:1", "-nostats", out_path])


func extract(media_path: String, track: int, from_s: float, length_s: float, out_path: String,
		cancelled: Callable, on_progress: Callable) -> Dictionary:
	var res := {"ok": false, "path": out_path, "mime": MIME, "bytes": 0, "error": "", "way": "ffmpeg"}
	var local := local_path(media_path)
	if local == "":
		res["error"] = "share"
		return res
	var exe := ffmpeg if ffmpeg != "" else find_ffmpeg()
	if exe == "" and not runner.is_valid():
		res["error"] = "no_ffmpeg"
		return res
	var out_global := ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(out_global.get_base_dir())
	var on_line := func(line: String) -> void:
		# "out_time_us=12345678" (also out_time_ms, in microseconds too, in ffmpeg's own words).
		if line.begins_with("out_time_us=") or line.begins_with("out_time_ms="):
			var us := line.get_slice("=", 1).strip_edges()
			if us.is_valid_int() and length_s > 0.0:
				on_progress.call(clampf(float(us) / 1000000.0 / length_s, 0.0, 1.0))
	var r: Dictionary = runner.call(exe, args(local, track, from_s, length_s, out_global), cancelled, on_line) \
			if runner.is_valid() else _run(exe, args(local, track, from_s, length_s, out_global), cancelled, on_line)
	if bool(cancelled.call()):
		res["error"] = "cancelled"
		return res
	if int(r.get("exit", -1)) != 0 or not FileAccess.file_exists(out_path):
		res["error"] = "failed: %s" % str(r.get("error", "exit %d" % int(r.get("exit", -1)))).left(200)
		return res
	var f := FileAccess.open(out_path, FileAccess.READ)
	res["bytes"] = f.get_length() if f != null else 0
	if int(res["bytes"]) <= 0:
		res["error"] = "failed: no audio written"
		return res
	on_progress.call(1.0)
	res["ok"] = true
	return res


## Runs the process with pipes, reading its progress lines, until it exits, is cancelled or times out.
static func _run(exe: String, a: PackedStringArray, cancelled: Callable, on_line: Callable) -> Dictionary:
	var info := OS.execute_with_pipe(exe, a, false)
	if info.is_empty():
		return {"exit": -1, "error": "can't start %s" % exe.get_file()}
	var pid := int(info["pid"])
	var out: FileAccess = info["stdio"]
	var err: FileAccess = info["stderr"]
	var t0 := Time.get_ticks_msec()
	var pending := ""
	var err_text := ""
	while true:
		var chunk := out.get_buffer(4096) if out != null else PackedByteArray()
		if not chunk.is_empty():
			pending += chunk.get_string_from_utf8()
			var parts := pending.split("\n")
			for i in parts.size() - 1:
				on_line.call(parts[i].strip_edges())
			pending = parts[parts.size() - 1]
		if err != null:
			var e := err.get_buffer(4096)
			if not e.is_empty() and err_text.length() < 2000:
				err_text += e.get_string_from_utf8()
		if not OS.is_process_running(pid):
			break
		if bool(cancelled.call()) or Time.get_ticks_msec() - t0 > TIMEOUT_MSEC:
			OS.kill(pid)
			return {"exit": -1, "error": "stopped"}
		if chunk.is_empty():
			OS.delay_msec(20)
	var code := OS.get_process_exit_code(pid)
	return {"exit": code, "error": err_text.strip_edges()}
