extends RefCounted

## Keep the local media identity for subtitle and memory lookups. A decoder
## failure placeholder can't play, pause for voice, or supply a visible screen.
static func adopt(main: Node, video: String) -> void:
	var source := preload("res://scripts/video/stub_video_source.gd").new()
	source.attach(main.player)
	source.open("stub://flat_mono")
	source.path = video
	main.adopt_next(video, source)
