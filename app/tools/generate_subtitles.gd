extends SceneTree

## Offline PC preparation. See docs/local-subtitles.md for invocation.
const Generation := preload("res://scripts/play/subtitle_generation.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var movie := ""
	var track := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--movie="):
			movie = arg.trim_prefix("--movie=")
		elif arg.begins_with("--audio-index="):
			var index := arg.trim_prefix("--audio-index=")
			track = int(index) if index.is_valid_int() else -1
	if not movie.is_absolute_path() or movie.contains("://") or not FileAccess.file_exists(movie) or track < 0:
		printerr("Supply --movie=/absolute/path/to/film and optionally --audio-index=0")
		quit(2)
		return
	var cfg := Generation.config(self)
	var output := movie.get_basename() + "." + str(cfg.language) + ".srt"
	if FileAccess.file_exists(output):
		printerr("Keeping existing file ", output)
		quit(2)
		return
	var probe: Array = []
	var rc := OS.execute("ffprobe", ["-v", "error", "-protocol_whitelist", "file,pipe", "-show_entries",
			"format=duration", "-of", "csv=p=0", movie], probe)
	if rc != 0 or probe.is_empty() or not str(probe[0]).strip_edges().is_valid_float():
		printerr("Cannot read duration. Check ffprobe and the movie path.")
		quit(2)
		return
	var job := Generation.new()
	var result := job.generate(movie, track, float(probe[0]), cfg)
	if result.has("error"):
		printerr("Local subtitle generation failed (", result.error, "). See docs/local-subtitles.md")
		quit(1)
		return
	if FileAccess.file_exists(output) or DirAccess.copy_absolute(result.path, output) != OK:
		printerr("Could not create ", output, ". Cached SRT is at ", result.path)
		quit(1)
		return
	print("Created ", output)
	quit(0)
