extends RefCounted

## Local files only. No server, network requests or microphone. Run on a worker.
## Two minutes of 16 kHz mono PCM take under 4 MB even on a feature-length film.
const Audio := preload("res://scripts/companion/companion_audio_extract.gd")
const Cues := preload("res://scripts/play/subtitle_file.gd")
const Whisper := preload("res://scripts/voice/whisper_backend.gd")
const CACHE := "user://generated-subtitles"
const CHUNK := 120.0

var _mutex := Mutex.new()
var _cancelled := false
var _progress := 0.0


static func config(tree: SceneTree) -> Dictionary:
	# Reuse voice settings without starting a server or triggering a model download.
	var voice := Whisper.new()
	voice.configure(Whisper._read_settings(tree), Whisper._read_args())
	var cli := ""
	var model := ""
	for dir in Whisper.candidate_dirs(voice.whisper_dir):
		var candidate := dir.path_join("whisper-cli")
		if FileAccess.file_exists(candidate):
			cli = candidate
			model = Whisper.find_model(voice.model, dir)
			break
	if model.is_empty():
		model = Whisper.find_model(voice.model, ProjectSettings.globalize_path(Whisper.USER_MODELS))
	var language := "en" if model.get_file().contains(".en") else voice.language
	voice.free()
	return {"cli": cli, "model": model, "language": language, "ffmpeg": Audio.find_ffmpeg()}


static func cache_path(path: String, track: int, cfg: Dictionary) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var identity := [path, FileAccess.get_modified_time(path), f.get_length(), track, cfg.language,
			cfg.model.get_file(), FileAccess.get_modified_time(cfg.model) if cfg.model != "" else 0]
	return ProjectSettings.globalize_path(CACHE).path_join(JSON.stringify(identity).sha256_text() + ".srt")


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var value := _cancelled
	_mutex.unlock()
	return value


func progress() -> float:
	_mutex.lock()
	var value := _progress
	_mutex.unlock()
	return value


static func _stamp(seconds: float) -> String:
	var ms := roundi(seconds * 1000.0)
	return "%02d:%02d:%02d,%03d" % [ms / 3600000, ms / 60000 % 60, ms / 1000 % 60, ms % 1000]


static func append_chunk(lines: Array[String], cues: Array, start: float, length: float) -> void:
	for cue: Dictionary in cues:
		var a := clampf(cue.start, 0.0, length)
		var b := clampf(cue.end, 0.0, length)
		var words := str(cue.text).strip_edges()
		if b > a and not words.is_empty():
			lines.append("%d\n%s --> %s\n%s\n\n" % [lines.size() + 1, _stamp(start + a), _stamp(start + b), words])


func _run(program: String, args: PackedStringArray) -> bool:
	if cancelled():
		return false
	if FileAccess.file_exists("/usr/bin/nice"):
		args.insert(0, program)
		args.insert(0, "10")
		args.insert(0, "-n")
		program = "/usr/bin/nice"
	var result := Audio._run(program, args, cancelled, func(_line: String) -> void: pass)
	return result.exit == 0 and not cancelled()


func generate(path: String, track: int, duration: float, cfg: Dictionary) -> Dictionary:
	if track < 0 or duration <= 0 or not is_finite(duration) or not path.is_absolute_path() or path.contains("://"):
		return {"error": "source"}
	var target := cache_path(path, track, cfg)
	if target == "":
		return {"error": "source"}
	if FileAccess.file_exists(target) and not Cues.load_file(target).is_empty():
		return {"path": target, "cached": true}
	if cfg.cli == "" or cfg.model == "" or cfg.ffmpeg == "" or Whisper.cpu_missing_features() != "":
		return {"error": "setup"}
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
		return {"error": "write"}
	var tmp := "%s.%d.%d" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var lines: Array[String] = []
	var at := 0.0
	while at < duration and not cancelled():
		var length := minf(CHUNK, duration - at)
		var error := _chunk(path, track, at, length, cfg, tmp, lines)
		for suffix in [".wav", ".srt"]:
			if FileAccess.file_exists(tmp + suffix):
				DirAccess.remove_absolute(tmp + suffix)
		if error != "":
			return {"error": "cancelled" if cancelled() else error}
		at += length
		_mutex.lock()
		_progress = at / duration
		_mutex.unlock()
	if cancelled():
		return {"error": "cancelled"}
	if lines.is_empty():
		return {"error": "silent"}
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"error": "write"}
	f.store_string("".join(lines))
	f.flush()
	var ok := f.get_error() == OK and f.get_length() <= Cues.MAX_BYTES
	f.close()
	if not ok or cancelled() or DirAccess.rename_absolute(tmp, target) != OK:
		DirAccess.remove_absolute(tmp)
		return {"error": "cancelled" if cancelled() else "write"}
	return {"path": target, "cached": false}


func _chunk(path: String, track: int, at: float, length: float, cfg: Dictionary, tmp: String, lines: Array[String]) -> String:
	var args := PackedStringArray(["-nostdin", "-v", "error", "-protocol_whitelist", "file,pipe",
			"-ss", "%.3f" % at, "-t", "%.3f" % length, "-threads", "1", "-i", path, "-map", "0:a:%d" % track,
			"-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", tmp + ".wav"])
	if not _run(cfg.ffmpeg, args):
		return "audio"
	args = PackedStringArray(["-m", cfg.model, "-l", cfg.language, "-t", "2", "-ng", "-np",
			"-osrt", "-of", tmp, "-f", tmp + ".wav"])
	if not _run(cfg.cli, args) or not FileAccess.file_exists(tmp + ".srt"):
		return "speech"
	append_chunk(lines, Cues.load_file(tmp + ".srt"), at, length)
	return ""
