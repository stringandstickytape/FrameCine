extends Node

## One explicit local job at a time. The worker owns the captured source
## until it returns. Switching films invalidates even a completed late reply.
const Generation := preload("res://scripts/play/subtitle_generation.gd")
const Audio := preload("res://scripts/companion/companion_audio_extract.gd")

signal changed

var main: Node3D
var state := ""
var result: Dictionary = {}
var language := ""
var _task := -1
var _job: Generation
var _serial := 0
var _attached := {}


func _ready() -> void:
	main.file_opened.connect(func(_path: String) -> void:
		cancel()
		_serial += 1
		_attached.clear()
		state = ""
		result = {}
		changed.emit())


func running() -> bool:
	return _task >= 0


func progress() -> float:
	return _job.progress() if _job != null else 0.0


func file_for(index: int) -> String:
	for file: String in _attached:
		if _attached[file] == index:
			return file
	return ""


func cancel() -> void:
	if _job != null:
		_job.cancel()


func start() -> void:
	if running():
		return
	var src: Object = main.player.source
	var path := Audio.local_path(main.current_path)
	if src == null or path.is_empty() or not src.supports_external_subtitles() or src.get_audio_track() < 0:
		state = "source"
		changed.emit()
		return
	var track: int = src.get_audio_track()
	var duration: float = main.player.get_duration()
	var cfg := Generation.config(get_tree())
	language = cfg.language
	var serial := _serial
	var job := Generation.new()
	_job = job
	state = "working"
	result = {}
	var title := tr("Generated subtitles")
	var attached := _attached.duplicate()
	_task = WorkerThreadPool.add_task(func() -> void:
		var response := job.generate(path, track, duration, cfg)
		if response.has("path") and not job.cancelled():
			var file: String = response.path
			var index: int = attached[file] if attached.has(file) else src.add_external_subtitle(file, cfg.language, title)
			if index < 0:
				response.error = "load"
			else:
				response.index = index
		_done.call_deferred(serial, track, response), false, "local subtitles")
	changed.emit()


func _done(serial: int, track: int, response: Dictionary) -> void:
	# Called after the worker has finished all I/O and posted its result.
	if not running():
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var stopped := _job.cancelled()
	_job = null
	if serial != _serial:
		changed.emit()
		return
	result = response
	if response.has("index"):
		_attached[response.path] = response.index
		main.features.subtitles.refresh_tracks()
	if stopped or main.player.source == null or main.player.source.get_audio_track() != track:
		state = "cancelled"
	elif response.has("error"):
		state = response.error
	else:
		state = "cached" if response.cached else "ready"
		main.features.subtitles.select_track(response.index)
	changed.emit()


func _exit_tree() -> void:
	cancel()
	if running():
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
