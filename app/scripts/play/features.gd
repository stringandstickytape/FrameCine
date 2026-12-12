extends Node

const Pointing := preload("res://scripts/pointing/pointing.gd")
const StillVideo := preload("res://scripts/video/hw_video_source.gd")

## The playback features hub (docs/features.md). main.gd creates it as "Features" before the menu's setup, so the
## menu (or the pane) reaches every feature as main.features.<name>. Each feature is a small node or helper with
## properties, signals and its own settings section; this node only creates them, hands them `main`, and offers a
## few shared conveniences. Nothing here is required by the core: delete the hub and playback still works.
##
## Features:
##   end_time   scripts/play/end_time.gd (static): "ends 23:20" for a remaining duration (#36)
##   battery    scripts/comfort/battery_forecast.gd: battery end versus film end, forecast_changed(info) (#2)
##   depth      scripts/play/stereo_depth.gd: 3D depth shift, per file and global (#4)
##   resume     scripts/play/resume.gd: resume per file, continue-watching data (#7)
##   subtitles  scripts/play/subtitles.gd: tracks, on/off, the lines now; the renderer below the picture (#67, #65)
##   catch_up   scripts/play/catch_up.gd: replay the last 10 s with subtitles forced on (#11)
##   chapters   scripts/play/chapters.gd: chapter list, skip, titles, seek-bar ticks (#15)
##   skips      scripts/play/episode_skips.gd: optional intro, recap and credits actions
##   room_light scripts/env/room_light.gd: the user's room light times feature factors (sleep, playback)
##   sleep      scripts/comfort/sleep_timer.gd: dim, fade out, pause, save (#17)
##   light_follow scripts/env/light_follow.gd: the room dims while playing, up on pause or menu (#20)
##   picture    scripts/play/picture_controls.gd: brightness, contrast, saturation, gamma, lift, sharpen per environment
##              (#27, #90)
##   languages  scripts/play/language_memory.gd: remembered audio and subtitle languages (#28)
##   curve      scripts/play/curved_screen.gd: the flat screen as a cylinder section, radius per environment (#31)
##   haptics    scripts/comfort/haptics.gd: ticks on seek steps and menu hover (#32)
##   zoom       scripts/play/zoom_pan.gd: manual zoom and pan, per file (#35)
##   two_d      scripts/play/two_d.gd: one eye's picture to both views (#59)
##   horizon    scripts/play/horizon.gd: pitch and roll trim for 180 / 360, per file (#77)
##   edge_fade  scripts/play/edge_fade.gd: soft screen edges for flat 3D (#79)
##   sub_delay  scripts/play/subtitle_delay.gd: subtitle timing per file and track (#61)
##   sidecar    scripts/play/sidecar.gd: the chosen mode written next to the file (#60)
##   queue      scripts/play/play_queue.gd: shuffle, repeat, queue editing on main.playlist (#78)
##   step_loop  scripts/play/frame_step_loop.gd: frame step and A-B loop (#80)
##   library    scripts/play/favourites_search.gd: favourites and search, the data side (#76)
##   access     scripts/comfort/accessibility.gd: UI scale, left-handed, monocular, subtitles always on (#74)
##   sub_files  scripts/play/external_subtitles.gd: subtitle files next to the video, loaded as tracks (#50)
##   speed      scripts/play/playback_speed.gd: 0.5x to 2x with the pitch kept (#69)
##   hdr        scripts/play/hdr_tone_map.gd: colour matrix and range, HDR (PQ, HLG) tone mapped to the display (#85)
##   slideshow  scripts/play/slideshow.gd: pictures one after another with a crossfade (#22; image_source.gd)
##   reflection scripts/env/floor_reflection.gd: the screen's reflection on the floor (#62)
##   pose       scripts/comfort/screen_pose.gd: lying down (#12), head-follow screen with a pin (#33)
##   angle      scripts/comfort/screen_angle.gd: screen size in degrees, presets (#55)
##   seat       scripts/comfort/seat_choice.gd: sit elsewhere in the room (#19)
##   up_next    scripts/play/up_next.gd: the countdown card to the next file (#34)
##   preshow    scripts/env/preshow.gd: curtains open on play, close at the end (#37)
##   intermission scripts/play/intermission.gd: a pause at the middle chapter of long films (#39)
##   jog        scripts/play/jog_wheel.gd: circle the stick to scrub (#63)
##   screenshot scripts/play/stereo_screenshot.gd: the frame as a stereo picture (#66)
##   bookmarks  scripts/play/scene_bookmarks.gd: saved moments, notes and spherical views
##   profiles   scripts/play/viewing_profiles.gd: recall a room and its playback preferences together
##   lens       scripts/play/fisheye_lens.gd: fisheye lens profiles, per file and default (#73)
##   dual_fisheye scripts/play/dual_fisheye.gd: dual fisheye 360 lens profiles (a 360 camera's, generic) and alignment
##   folder_modes scripts/play/folder_modes.gd: a mode per folder for files without their own (#83)
##   folder_preferences scripts/play/folder_preferences.gd: playback settings per folder and file
##   deinterlace scripts/play/deinterlace.gd: GPU bob or edge deinterlace for interlaced video (#95)
##   speakers   scripts/play/spatial_audio.gd: spatial audio, every channel from its place in the room (#21, #47)
##   spatial_tune scripts/play/spatial_tune.gd: "Tune spatial sound", the HRTF fitted to the ears by A / B picks (#21)
##   bias       scripts/env/bias_light.gd: the screen's light on the room takes the picture's colour (#29)
##   night      scripts/play/night_mode.gd: night mode (levelled loudness) and dialogue boost (#26)
##   audio_analysis scripts/play/audio_analysis.gd: one analysis of the film's sound for the reactions and visualisers
##   visualisers_service scripts/visualisers/visualiser_service.gd: making visualisers on the headset (the user folder
##              watched, the README, test signals, the visualiser_* commands)
##   react      scripts/env/film_react.gd: bass pulses in the controllers, room flashes on loud moments (#81)
##   projector  scripts/env/projector.gd: a projector's beam with dust motes, film grain, gate weave (#92)
##   time_of_day scripts/env/time_of_day.gd: the outdoor rooms' sky from the clock and a latitude (#84)
##   gaze       scripts/xr/eye_gaze.gd: where the viewer looks (calibrated), the look-and-pull calibration, the pip
##   zoom_lens  scripts/play/zoom_lens.gd: grip + trigger magnifies the aimed part of a 180 / 360 picture (#38)
##   latency    scripts/play/av_latency.gd: the A/V offset per display refresh rate (#24; lab://av_sync)
##   display_rate scripts/play/display_rate.gd: the headset's refresh rate fits the video (120 Hz for 30 and 60 fps)
##   eye_size   scripts/play/eye_size.gd: a larger eye image for 180 and 360 video (a setting, off by default)
##   steam_dashboard scripts/play/steam_dashboard.gd: closes Steam's dashboard when it stays open at the start
##   drives     scripts/play/drives.gd: mounts exFAT, NTFS and FAT cards and USB drives, read-only, with no password
##   auto_crop  scripts/play/auto_crop.gd: crop letterbox / pillarbox bars, the screen grows to keep its height (#42)
##   trick      scripts/play/trick_play.gd: hold the stick right to scan at 4x, then 8x, pictures shown (#46)
##   live       scripts/play/live_stream.gd: udp:// and length-less HTTP streams, no seeking, latency setting
##   gapless    scripts/play/gapless.gd: the next file opens behind the current one and takes over at its end (#44)
##   pip        scripts/play/picture_in_picture.gd: a second film, silent, in a corner of the screen; swap (#87)
##   thumbs     scripts/play/seek_thumbnails.gd: pictures for the seek bar from a second session (#40), off by default
##   crossfade  scripts/play/crossfade.gd: music and videos overlap into the next item (#94), off by default
##   hwvideo    scripts/play/hw_video.gd: which way 10-bit video plays (P010, Q10C or software; read-only), hw_vp9
##   film_layer scripts/play/film_layer.gd: the flat film as an OpenXR layer (#70), on by default
##   lightmaps  scripts/env/room_lightmaps.gd: a room built for it bakes its own lightmap on the headset the first
##              time it is shown, and keeps it; on by default
##   physics    scripts/play/object_physics.gd: placed objects picked up, thrown, bouncing off the room and the screen,
##              resting where they land (docs/physics.md); its thud (scripts/play/thud.gd)
##   grab       scripts/play/object_grab.gd: the controllers pick objects up (laser or hand), turn, drop and throw them
##   pc_windows scripts/pc/pc_windows.gd: a PC's windows as panes, used with the mouse and keyboard paired with the
##              headset (docs/pc-windows.md); off until System, PC windows is on
##   update     scripts/update/updater.gd: the player's own updates from GitHub Releases, checked in the background,
##              staged beside the install, swapped in by run.sh at the next start (docs/framedrop.md); System, Updates
##   assets     scripts/update/assets.gd: the asset packs (the journeys' plants, roads and lines), downloaded apart
##              from the package and kept across updates (docs/packaging.md, "Asset packs")
##   companion  scripts/companion/companion.gd: an AI companion that watches with you and remarks in toasts, from the
##              subtitles (docs/companion.md); off until System, Companion is on (experimental)

const EndTime := preload("res://scripts/play/end_time.gd")
const RoomLightmaps := preload("res://scripts/env/room_lightmaps.gd")
const BatteryForecast := preload("res://scripts/comfort/battery_forecast.gd")
const StereoDepth := preload("res://scripts/play/stereo_depth.gd")
const Resume := preload("res://scripts/play/resume.gd")
const Subtitles := preload("res://scripts/play/subtitles.gd")
const CatchUp := preload("res://scripts/play/catch_up.gd")
const Chapters := preload("res://scripts/play/chapters.gd")
const EpisodeSkips := preload("res://scripts/play/episode_skips.gd")
const RoomLight := preload("res://scripts/env/room_light.gd")
const RealWindows := preload("res://scripts/play/real_windows.gd")
const SleepTimer := preload("res://scripts/comfort/sleep_timer.gd")
const LightFollow := preload("res://scripts/env/light_follow.gd")
const PictureControls := preload("res://scripts/play/picture_controls.gd")
const LanguageMemory := preload("res://scripts/play/language_memory.gd")
const CurvedScreen := preload("res://scripts/play/curved_screen.gd")
const Haptics := preload("res://scripts/comfort/haptics.gd")
const ZoomPan := preload("res://scripts/play/zoom_pan.gd")
const TwoD := preload("res://scripts/play/two_d.gd")
const Horizon := preload("res://scripts/play/horizon.gd")
const EdgeFade := preload("res://scripts/play/edge_fade.gd")
const SubtitleDelay := preload("res://scripts/play/subtitle_delay.gd")
const Sidecar := preload("res://scripts/play/sidecar.gd")
const PlayQueue := preload("res://scripts/play/play_queue.gd")
const FrameStepLoop := preload("res://scripts/play/frame_step_loop.gd")
const FavouritesSearch := preload("res://scripts/play/favourites_search.gd")
const Accessibility := preload("res://scripts/comfort/accessibility.gd")
const ExternalSubtitles := preload("res://scripts/play/external_subtitles.gd")
const GeneratedSubtitles := preload("res://scripts/play/generated_subtitles.gd")
const PlaybackSpeed := preload("res://scripts/play/playback_speed.gd")
const HdrToneMap := preload("res://scripts/play/hdr_tone_map.gd")
const Slideshow := preload("res://scripts/play/slideshow.gd")
const FloorReflection := preload("res://scripts/env/floor_reflection.gd")
const ScreenPose := preload("res://scripts/comfort/screen_pose.gd")
const ScreenAngle := preload("res://scripts/comfort/screen_angle.gd")
const SeatChoice := preload("res://scripts/comfort/seat_choice.gd")
const UpNext := preload("res://scripts/play/up_next.gd")
const Preshow := preload("res://scripts/env/preshow.gd")
const Intermission := preload("res://scripts/play/intermission.gd")
const JogWheel := preload("res://scripts/play/jog_wheel.gd")
const StereoScreenshot := preload("res://scripts/play/stereo_screenshot.gd")
const SceneBookmarks := preload("res://scripts/play/scene_bookmarks.gd")
const LocalAudience := preload("res://scripts/env/local_audience.gd")
const Journeys := preload("res://scripts/env/journey_planner.gd")
const PersonalRooms := preload("res://scripts/env/personal_rooms.gd")
const ViewingProfiles := preload("res://scripts/play/viewing_profiles.gd")
const FisheyeLens := preload("res://scripts/play/fisheye_lens.gd")
const DualFisheye := preload("res://scripts/play/dual_fisheye.gd")
const FolderModes := preload("res://scripts/play/folder_modes.gd")
const FolderPreferences := preload("res://scripts/play/folder_preferences.gd")
const Deinterlace := preload("res://scripts/play/deinterlace.gd")
const SpatialAudio := preload("res://scripts/play/spatial_audio.gd")
const SpatialTune := preload("res://scripts/play/spatial_tune.gd")
const BiasLight := preload("res://scripts/env/bias_light.gd")
const NightMode := preload("res://scripts/play/night_mode.gd")
const FilmReact := preload("res://scripts/env/film_react.gd")
const AudioAnalysis := preload("res://scripts/play/audio_analysis.gd")
const VisualiserRegistry := preload("res://scripts/visualisers/visualiser_registry.gd")
const VisualiserService := preload("res://scripts/visualisers/visualiser_service.gd")
const Projector := preload("res://scripts/env/projector.gd")
const TimeOfDay := preload("res://scripts/env/time_of_day.gd")
const ZoomLens := preload("res://scripts/play/zoom_lens.gd")
const EyeGaze := preload("res://scripts/xr/eye_gaze.gd")
const AvLatency := preload("res://scripts/play/av_latency.gd")
const DisplayRate := preload("res://scripts/play/display_rate.gd")
const EyeSize := preload("res://scripts/play/eye_size.gd")
const SteamDashboard := preload("res://scripts/play/steam_dashboard.gd")
const Drives := preload("res://scripts/play/drives.gd")
const AutoCrop := preload("res://scripts/play/auto_crop.gd")
const TrickPlay := preload("res://scripts/play/trick_play.gd")
const LiveStream := preload("res://scripts/play/live_stream.gd")
const Gapless := preload("res://scripts/play/gapless.gd")
const DecoderRecovery := preload("res://scripts/play/decoder_recovery.gd")
const PlaybackHealth := preload("res://scripts/play/playback_health.gd")
const RoomQuality := preload("res://scripts/env/room_quality.gd")
const PictureInPicture := preload("res://scripts/play/picture_in_picture.gd")
const SeekThumbnails := preload("res://scripts/play/seek_thumbnails.gd")
const Crossfade := preload("res://scripts/play/crossfade.gd")
const MusicSource := preload("res://scripts/play/music_source.gd")

## A visualiser was chosen, a parameter set, or the visualiser folders changed (the Picture tab's Visualisations).
signal visualisers_changed
const HwVideo := preload("res://scripts/play/hw_video.gd")
const FilmLayer := preload("res://scripts/play/film_layer.gd")
const ObjectPhysics := preload("res://scripts/play/object_physics.gd")
const ObjectGrab := preload("res://scripts/play/object_grab.gd")
const EnvAudio := preload("res://scripts/env/env_audio.gd")
const RoomSettings := preload("res://scripts/env/room_settings.gd")
const TimeTravel := preload("res://scripts/env/time_travel.gd")
const PcWindows := preload("res://scripts/pc/pc_windows.gd")
const Updater := preload("res://scripts/update/updater.gd")
const Assets := preload("res://scripts/update/assets.gd")
const ScreenVisualiser := preload("res://scripts/play/screen_visualiser.gd")
const WindowAudio := preload("res://scripts/play/window_audio.gd")
const Companion := preload("res://scripts/companion/companion.gd")

## The app core (scripts/main.gd). Untyped: main.gd preloads this script, so a typed reference would be circular.
var main: Node3D
var battery: BatteryForecast
var depth: StereoDepth
var resume: Resume
var subtitles: Subtitles
var catch_up: CatchUp
var chapters: Chapters
var skips: EpisodeSkips
var room_light: RoomLight
var sleep: SleepTimer
var light_follow: LightFollow
var picture: PictureControls
var languages: LanguageMemory
var curve: CurvedScreen
var haptics: Haptics
var zoom: ZoomPan
var two_d: TwoD
var horizon: Horizon
var edge_fade: EdgeFade
var sub_delay: SubtitleDelay
var sidecar: Sidecar
var queue: PlayQueue
var step_loop: FrameStepLoop
var library: FavouritesSearch
var access: Accessibility
var sub_files: ExternalSubtitles
var generated: GeneratedSubtitles
var speed: PlaybackSpeed
var hdr: HdrToneMap
var slideshow: Slideshow
var reflection: FloorReflection
var pose: ScreenPose
var angle: ScreenAngle
var seat: SeatChoice
var up_next: UpNext
var preshow: Preshow
var intermission: Intermission
var jog: JogWheel
var screenshot: StereoScreenshot
var bookmarks: SceneBookmarks
var profiles: ViewingProfiles
var audience: LocalAudience
var journeys: Journeys
var personal_rooms: PersonalRooms
var lens: FisheyeLens
var dual_fisheye: DualFisheye
var folder_modes: FolderModes
var folder_preferences: FolderPreferences
var deinterlace: Deinterlace
var speakers: SpatialAudio
var spatial_tune: SpatialTune
var bias: BiasLight
var night: NightMode
var audio_analysis: AudioAnalysis
var visualisers_service: VisualiserService
var react: FilmReact
var projector: Projector
var time_of_day: TimeOfDay
var zoom_lens: ZoomLens
## A visualiser on the screen in place of a film's or a window's picture (scripts/play/screen_visualiser.gd).
var screen_vis: ScreenVisualiser
## A captured window's sound for the analysis, while the screen's visualiser shows over it (scripts/play/window_audio.gd).
var window_audio: WindowAudio
var gaze: EyeGaze
var latency: AvLatency
var display_rate: DisplayRate
var eye_size: EyeSize
var steam_dashboard: SteamDashboard
var drives: Drives
var auto_crop: AutoCrop
var trick: TrickPlay
var live: LiveStream
var gapless: Gapless
var decoder_recovery: DecoderRecovery
var playback_health: PlaybackHealth
var room_quality: RoomQuality
var pip: PictureInPicture
var thumbs: SeekThumbnails
var crossfade: Crossfade
var hwvideo: HwVideo
var film_layer: FilmLayer
## Windows to the real room: marked places where the headset's cameras show (scripts/play/real_windows.gd).
var real_windows: RealWindows
var lightmaps: RoomLightmaps
var physics: ObjectPhysics
var grab: ObjectGrab
## The audio buses: Film, Environment (ducked under the film; the Environment sound slider), Interface
## (scripts/env/env_audio.gd, docs/environments.md).
var env_audio: EnvAudio
## Every room's own settings: the common ones and the room's document's (scripts/env/room_settings.gd).
var room_settings: RoomSettings
## Time travel through television: the room moves forward an era at a time while the film plays
## (scripts/env/time_travel.gd).
var time_travel: TimeTravel
## PC windows as panes (scripts/pc/pc_windows.gd, docs/pc-windows.md).
var pc_windows: PcWindows
## The player's own updates (scripts/update/updater.gd, docs/framedrop.md).
var update: Updater
## The asset packs (scripts/update/assets.gd, docs/packaging.md).
var assets: Assets
## The watch-along companion (scripts/companion/companion.gd, docs/companion.md).
var companion: Companion


func _ready() -> void:
	EndTime.use_24h = bool(main.settings.get_value("display", "clock_24h", true))
	var vis := str(main.settings.get_value("music", "visualiser", MusicSource.DEFAULT_STYLE))
	MusicSource.style = vis if vis in MusicSource.styles() else MusicSource.DEFAULT_STYLE
	_load_visualiser_params()
	StillVideo.still_card = bool(main.settings.get_value("music", "still_card", true))
	battery = _add(BatteryForecast.new(), "Battery")
	depth = _add(StereoDepth.new(), "StereoDepth")
	resume = _add(Resume.new(), "Resume")
	subtitles = _add(Subtitles.new(), "Subtitles")
	catch_up = _add(CatchUp.new(), "CatchUp")
	chapters = _add(Chapters.new(), "Chapters")
	room_light = _add(RoomLight.new(), "RoomLight")
	sleep = _add(SleepTimer.new(), "SleepTimer")
	light_follow = _add(LightFollow.new(), "LightFollow")
	picture = _add(PictureControls.new(), "Picture")
	languages = _add(LanguageMemory.new(), "Languages")
	curve = _add(CurvedScreen.new(), "CurvedScreen")
	haptics = _add(Haptics.new(), "Haptics")
	zoom = _add(ZoomPan.new(), "ZoomPan")
	two_d = _add(TwoD.new(), "TwoD")
	horizon = _add(Horizon.new(), "Horizon")
	edge_fade = _add(EdgeFade.new(), "EdgeFade")
	sub_delay = _add(SubtitleDelay.new(), "SubtitleDelay")
	sidecar = _add(Sidecar.new(), "Sidecar")
	queue = _add(PlayQueue.new(), "Queue")
	step_loop = _add(FrameStepLoop.new(), "StepLoop")
	library = _add(FavouritesSearch.new(), "Library")
	access = _add(Accessibility.new(), "Accessibility")
	sub_files = _add(ExternalSubtitles.new(), "SubtitleFiles")
	generated = _add(GeneratedSubtitles.new(), "GeneratedSubtitles")
	speed = _add(PlaybackSpeed.new(), "PlaybackSpeed")
	hdr = _add(HdrToneMap.new(), "HdrToneMap")
	slideshow = _add(Slideshow.new(), "Slideshow")
	reflection = _add(FloorReflection.new(), "FloorReflection")
	pose = _add(ScreenPose.new(), "ScreenPose")
	angle = _add(ScreenAngle.new(), "ScreenAngle")
	seat = _add(SeatChoice.new(), "SeatChoice")
	up_next = _add(UpNext.new(), "UpNext")
	skips = _add(EpisodeSkips.new(), "EpisodeSkips")
	preshow = _add(Preshow.new(), "Preshow")
	intermission = _add(Intermission.new(), "Intermission")
	jog = _add(JogWheel.new(), "JogWheel")
	screenshot = _add(StereoScreenshot.new(), "StereoScreenshot")
	bookmarks = _add(SceneBookmarks.new(), "SceneBookmarks")
	lens = _add(FisheyeLens.new(), "FisheyeLens")
	dual_fisheye = _add(DualFisheye.new(), "DualFisheye")
	folder_modes = _add(FolderModes.new(), "FolderModes")
	folder_preferences = _add(FolderPreferences.new(), "FolderPreferences")
	deinterlace = _add(Deinterlace.new(), "Deinterlace")
	speakers = _add(SpatialAudio.new(), "SpatialAudio")
	spatial_tune = _add(SpatialTune.new(), "SpatialTune")
	bias = _add(BiasLight.new(), "BiasLight")
	night = _add(NightMode.new(), "NightMode")
	audio_analysis = _add(AudioAnalysis.new(), "AudioAnalysis")
	visualisers_service = _add(VisualiserService.new(), "VisualiserService")
	react = _add(FilmReact.new(), "FilmReact")
	projector = _add(Projector.new(), "Projector")
	time_of_day = _add(TimeOfDay.new(), "TimeOfDay")
	zoom_lens = _add(ZoomLens.new(), "ZoomLens")
	gaze = _add(EyeGaze.new(), "EyeGaze")
	latency = _add(AvLatency.new(), "AvLatency")
	display_rate = _add(DisplayRate.new(), "DisplayRate")
	eye_size = _add(EyeSize.new(), "EyeSize")
	steam_dashboard = _add(SteamDashboard.new(), "SteamDashboard")
	drives = _add(Drives.new(), "Drives")
	auto_crop = _add(AutoCrop.new(), "AutoCrop")
	trick = _add(TrickPlay.new(), "TrickPlay")
	live = _add(LiveStream.new(), "LiveStream")
	gapless = _add(Gapless.new(), "Gapless")
	decoder_recovery = _add(DecoderRecovery.new(), "DecoderRecovery")
	playback_health = _add(PlaybackHealth.new(), "PlaybackHealth")
	room_quality = _add(RoomQuality.new(), "RoomQuality")
	pip = _add(PictureInPicture.new(), "PictureInPicture")
	thumbs = _add(SeekThumbnails.new(), "SeekThumbnails")
	crossfade = _add(Crossfade.new(), "Crossfade")
	hwvideo = _add(HwVideo.new(), "HwVideo")
	film_layer = _add(FilmLayer.new(), "FilmLayer")
	window_audio = _add(WindowAudio.new(), "WindowAudio")
	screen_vis = _add(ScreenVisualiser.new(), "ScreenVisualiser")
	lightmaps = _add(RoomLightmaps.new(), "RoomLightmaps")
	real_windows = _add(RealWindows.new(), "RealWindows")
	physics = _add(ObjectPhysics.new(), "ObjectPhysics")
	grab = _add(ObjectGrab.new(), "ObjectGrab")
	if main.get("pointing") is Pointing:
		main.pointing.add(grab)
	room_settings = _add(RoomSettings.new(), "RoomSettings")
	env_audio = _add(EnvAudio.new(), "EnvAudio")
	time_travel = _add(TimeTravel.new(), "TimeTravel")
	pc_windows = _add(PcWindows.new(), "PcWindows")
	assets = _add(Assets.new(), "Assets")
	profiles = _add(ViewingProfiles.new(), "ViewingProfiles")
	personal_rooms = _add(PersonalRooms.new(), "PersonalRooms")
	journeys = _add(Journeys.new(), "Journeys")
	audience = _add(LocalAudience.new(), "LocalAudience")
	update = _add(Updater.new(), "Update")
	companion = _add(Companion.new(), "Companion")


## One optional video decoder alongside the main film. Explicitly opened panes
## have priority. Music fades have no video decoder cost.
func can_prepare_video() -> bool:
	return (pip == null or pip.state == "") and (pc_windows == null or pc_windows.panes.is_empty()) \
			and (gapless == null or gapless.state == "idle") and (crossfade == null or not crossfade.active)


## Called before committing a decoder to an explicit view. Never interrupt a
## handover that has already begun or close a pane the viewer asked to keep.
func reserve_view_decoder() -> void:
	if thumbs != null:
		thumbs.release_decoder()
	if gapless != null:
		gapless.release_preroll()
	if crossfade != null:
		crossfade.release_preroll()


func _add(node: Node, node_name: String) -> Node:
	node.name = node_name
	if "main" in node:
		node.set("main", main)
	add_child(node)
	return node


## Seconds left in what is playing, or 0 when unknown (no source, no duration, a window).
func remaining() -> float:
	var p: Node = main.player
	if not p.has_source():
		return 0.0
	var d: float = p.get_duration()
	return maxf(d - p.get_position(), 0.0) if d > 0.0 else 0.0


## Real seconds until the end at the playback speed (#69).
func remaining_real() -> float:
	return remaining() / (speed.speed if speed != null else 1.0)


## "ends 23:20" for what is playing (at the playback speed), or "" (nothing open, no duration). localised: in the
## menus' language (the menu's header); else English.
func end_text(localised := false) -> String:
	return EndTime.format_end(remaining(), speed.speed if speed != null else 1.0, -1.0, null, localised)


## The music card's visualiser (#64, docs/visualisers.md): an id of VisualiserRegistry or "off" (MusicSource.styles();
## names for people in MusicSource.style_names()). [music] visualiser, default "bars". Applies at once to the card
## showing.
func visualiser() -> String:
	return MusicSource.style


## Videos that are a still picture shown as the music card (HWVideoSource.still_card; [music] still_card, default on).
func still_card() -> bool:
	return StillVideo.still_card


## Turns the card for still pictures on or off; a still picture playing now opens again where it was, the other way.
func set_still_card(on: bool) -> void:
	StillVideo.still_card = on
	main.settings.set_value("music", "still_card", null if on else false)
	var src: Object = main.player.source
	if src != null and src.has_method("is_still_video") and src.is_still_video() and src.shows_card() != on \
			and main.current_path != "":
		var at: float = main.player.get_position()
		main.file_opened.connect(func(_p: String) -> void:
			if main.player.can_seek():
				main.player.seek(at), CONNECT_ONE_SHOT)
		main.open_path(main.current_path, false)
	visualisers_changed.emit()


func set_visualiser(s: String) -> void:
	if not s in MusicSource.styles():
		return
	MusicSource.style = s
	main.settings.set_value("music", "visualiser", null if s == MusicSource.DEFAULT_STYLE else s)
	visualisers_changed.emit()


## set_visualiser() for a visualiser that must be usable now: "" when chosen, else why not (unknown, or a shader that
## has never compiled, with its first errors).
func set_visualiser_checked(s: String) -> String:
	if s != MusicSource.OFF:
		if not VisualiserRegistry.has(s):
			return "no visualiser %s (%s)" % [s, VisualiserRegistry.errors().get(s, "no folder with that name")]
		if VisualiserRegistry.load_shader(s) == null:
			var errs: Array = VisualiserRegistry.check(s)["errors"]
			return "%s's shader has not compiled yet: %s" % [s, "; ".join(errs.slice(0, 3).map(
					func(e: Dictionary) -> String: return "line %d: %s" % [int(e["line"]), e["message"]]))]
	set_visualiser(s)
	return ""


## Every visualiser, for a menu or an assistant:
## [{id, name, description, category, area, builtin, params: [spec], presets: [name]}].
## A spec is {name, type, label, default, min, max (numbers only), value (now)}.
func visualisers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in VisualiserRegistry.ids():
		var e := VisualiserRegistry.entry(id)
		var vals := VisualiserRegistry.values(id)
		var params: Array[Dictionary] = []
		for pname: String in e["params"]:
			var spec: Dictionary = e["params"][pname].duplicate()
			spec["value"] = vals[pname]
			params.append(spec)
		out.append({"id": id, "name": e["name"], "description": e["description"], "category": e["category"],
				"area": e["area"],
				"builtin": e["builtin"], "params": params, "presets": (e["presets"] as Dictionary).keys()})
	return out


## Sets a parameter of a visualiser (the one showing by default), clamped to its range; false when there is no such
## parameter or the value cannot be its type. Kept in [visualiser.<id>] <name>; the default value is not stored.
func set_visualiser_param(pname: String, value: Variant, id := "") -> bool:
	if id == "":
		id = MusicSource.style
	var spec: Dictionary = VisualiserRegistry.entry(id).get("params", {}).get(pname, {})
	if spec.is_empty():
		return false
	var v: Variant = VisualiserRegistry.coerce(spec, value)
	if v == null:
		return false
	var o: Dictionary = VisualiserRegistry.overrides.get(id, {})
	if v == spec["default"]:
		o.erase(pname)
	else:
		o[pname] = v
	VisualiserRegistry.overrides[id] = o
	main.settings.set_value("visualiser." + id, pname, null if v == spec["default"] else v)
	visualisers_changed.emit()
	return true


## Every parameter of a visualiser back to its default.
func reset_visualiser_params(id := "") -> void:
	if id == "":
		id = MusicSource.style
	for pname: String in VisualiserRegistry.entry(id).get("params", {}):
		main.settings.set_value("visualiser." + id, pname, null)
	VisualiserRegistry.overrides.erase(id)
	visualisers_changed.emit()


## A visualiser's preset: its defaults with the preset's values over them. False when there is no such preset.
func apply_visualiser_preset(preset: String, id := "") -> bool:
	if id == "":
		id = MusicSource.style
	var presets: Dictionary = VisualiserRegistry.entry(id).get("presets", {})
	if not presets.has(preset):
		return false
	reset_visualiser_params(id)
	for pname: String in presets[preset]:
		set_visualiser_param(pname, presets[preset][pname], id)
	return true


## The parameters kept in the settings ([visualiser.<id>]), checked against the manifests as they are now.
func _load_visualiser_params() -> void:
	VisualiserRegistry.overrides.clear()
	for id in VisualiserRegistry.ids():
		var params: Dictionary = VisualiserRegistry.entry(id)["params"]
		for pname in main.settings.get_keys("visualiser." + id):
			if params.has(pname):
				var v: Variant = VisualiserRegistry.coerce(params[pname],
						main.settings.get_value("visualiser." + id, pname, null))
				if v != null:
					var o: Dictionary = VisualiserRegistry.overrides.get(id, {})
					o[pname] = v
					VisualiserRegistry.overrides[id] = o


## One line of feature state for the overlay ("chapter 3/12 Title  |  sleep in 23 min ..."), or "".
func status_line() -> String:
	var parts: Array[String] = []
	if chapters.current >= 0:
		parts.append("chapter " + chapters.title_text().left(40))
	if sleep.active:
		parts.append(sleep.status_text())
	if step_loop.text() != "":
		parts.append(step_loop.text())
	if speed.text() != "":
		parts.append("speed " + speed.text())
	if hdr.is_hdr():
		parts.append("HDR10" if int(hdr.current["transfer"]) == hdr.TRANSFER_PQ else "HLG")
	if trick.speed > 0.0:
		parts.append("scan %dx" % int(trick.speed))
	if live.live:
		parts.append("LIVE (%.1f s buffer)" % live.latency)
	return "  |  ".join(parts)


## The battery line for the overlay: "battery 72 %, ends 23:20 | film ends 22:47", or "no battery".
func battery_text() -> String:
	var f := battery.get_forecast()
	if not bool(f.get("available", false)):
		return "no battery"
	return str(f["text"])
