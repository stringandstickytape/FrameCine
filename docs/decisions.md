# Design decisions

Each entry: what was decided, why, and what would change it. Dates are when the decision was made on evidence from the
device (Steam Frame, SteamOS 0.4.5, kernel 6.18, Mesa 26.3-devel Turnip, SteamVR 2.19).

## D1. Engine: our Godot fork, patched directly (2026-10-30)

Godot 4.7 Mobile renderer on Vulkan, built from `stringandstickytape/godot` branch `frame/4.7` (from 4.7.2-stable) with the
new `modules/hwvideo`. No GDExtension: the zero-copy path needs engine internals (`texture_create_from_extension` with a
plane, queue-family ownership transfer in the render graph, YCbCr sampler support) that the extension API does not reach.
We can already build and ship a patched engine (the x86 game does). Would change if: a GDExtension-reachable path to import
a multi-planar `VkImage` appeared upstream.

## D2. XR: OpenXR only, projection layer + quad layers (2026-10-30)

SteamVR on the Frame exposes projection and quad composition layers only (no equirect, cylinder or cube). So 180/360/fisheye
/EAC are meshes drawn in the projection layer, flat video and UI can go in quad layers (sharper, composited by the runtime).
OpenXR 1.1 instance creation fails on this runtime; Godot falls back to 1.0, which is fine. Refresh rate is fixed per package
via `vrpreferences.json`, not switchable at runtime (it is, through SteamVR's `vrcmd`: D35). Launching from ssh inside the gamescope session works with
`DISPLAY=:0 --display-driver x11`.

## D3. Decode: our own V4L2 stateful M2M client, hardware only above 1080p (2026-10-30)

`/dev/video-dec0` is Valve's fork of Qualcomm's `iris` driver. Characterised in spike 01: H.264/HEVC/VP9 input up to
8192x8192; NV12 or Q08C (UBWC) output for 8-bit; 10-bit only to Q10C, which Turnip cannot sample (P010 needs the 7.2
preview kernel). HEVC 8-bit decodes 8192x4096 at 118 fps. An admission check (`mbpf × max(30, queued_rate) × sessions ≤
7,833,600`) rejects re-setup with ENOMEM if input is fed faster than real time, so input is paced. FFmpeg's `v4l2m2m`
cannot export dmabufs and GStreamer's `v4l2videodec` crashes on the fork's SOURCE_CHANGE behaviour, so the client is ours;
FFmpeg never decodes video (D9). Software decode (dav1d/ffmpeg) is the fallback for AV1 and for anything the firmware
rejects.

## D4. Frame transport: dmabuf → VkImage, imported once per buffer and cached (2026-10-30)

Decoder CAPTURE buffers are exported once (EXPBUF) and each imported once as a two-plane NV12 `VkImage` with the DRM
modifier. Both are verified on the device: `0x0` linear (NV12), and `0x0500000000000001` UBWC (Q08C), whose planes read
back byte-identical to NV12 at a lower GPU time. Q08C is the default since PLAYER_P010; NV12 is the automatic fallback
when the import fails, and `--capture-format=NV12` in the spike. Per-frame import oopses the 6.18
kernel (`msm_gem_import` error path; fixed upstream in 7.3). Ownership moves FOREIGN ↔ graphics through the render graph so
no transition discards externally written contents. One shader does YUV→RGB (BT.709 limited), crop to the visible rect and
stereo eye selection. Verified flat and in VR (spike 02, spike 03).

## D5. A/V sync: audio is the master clock (2026-10-31)

Godot's audio output position (+ time since last mix − output latency + user offset) drives frame selection; the newest
frame at or before the clock is shown, late frames dropped. Measured +1…+40 ms, no drift, over a 6 min XR run. Display
latency in XR is not compensated yet; a user-adjustable offset exists.

## D6. Build: Ubuntu aarch64 cross toolchain, full optimisation (2026-10-31)

`build/build-frame.sh` cross-builds from WSL with Ubuntu's `aarch64-linux-gnu-g++` 13.3 (`use_sowrap=yes`, Vulkan only).
Stock Godot 4.7 drew no 3D at `-O2` with this toolchain because of strict-aliasing UB in the forward renderers'
`InstanceData` setters; fixed in the fork (`baa246e765`), see `spikes/02-import/results/FINDINGS.md`. For shipping, Godot's
buildroot SDK (gcc 15) remains an option for glibc compatibility. The Vulkan loader's dlclose of the Turnip ICD at exit
(crash under live worker threads) is worked around in the fork by pinning the ICD. A `WorkerThreadPool` task that is
never waited for kept its Callable until after the script languages shut down, and freeing a GDScript lambda then
corrupted the heap at quit ("corrupted size vs. prev_size"). The fork releases those Callables just before the languages
finish and warns with the count (`42175b2a3c`). Scripts should still wait for every task.

## D7. Nothing goes upstream (2026-10-31)

Fixes and evidence live in the fork and in this public repo only.

## D8. Power budget: measure worn, with real content (2026-10-31)

First worn run (5 min, 3840x1080 SBS H.264 + stereo audio, 72 Hz): 7.9 W average, ~3 h projected, GPU ~300 MHz, no
throttling. The CPU is the cost; the GPU is nearly idle for 2D-per-eye video. SteamVR's tracking threads are a large
fixed share. See `spikes/04-power/results/`.

## D9. Containers and audio: a static LGPL FFmpeg in the engine module (2026-10-31)

`MediaSource` (modules/hwvideo) opens MKV/WebM, MP4/MOV, MPEG-TS and AVI with libavformat on one worker thread, hands the
video's access units (Annex-B, parameter sets in band after every seek, PTS in seconds) to the V4L2 decoder, and decodes
the selected audio track with libavcodec + libswresample to stereo float at the mix rate, into the `AudioStreamMedia` that
is the master clock (D5). FFmpeg `n8.1.3`, static, LGPL configuration, only the needed components (`build/ffmpeg-build.sh`):
no video decoders, no network; zlib from the engine's own copy; +3.1 MB on the arm64 binary, no new shared libraries. Static linking keeps the
binary self-contained on SteamOS. The LGPL asks that users can relink against a modified FFmpeg; the engine fork's public
source should provide that (to confirm before a release). Would change if: we need network protocols (then shared
FFmpeg, or more components), or the LGPL terms of a release require shared libraries. Tested headless on x86_64 with
13 files (MKV, MP4, TS, AVI); the first build played a full-SBS 3D MKV on the Frame.

After every seek, an end-of-sequence NAL unit goes in front of the keyframe by default (`V4L2Decoder.seek_eos`), so a
keyframe that isn't an IDR picture (HEVC CRA, H.264 recovery point) is treated as a random access point. On the device it
goes in an OUTPUT buffer of its own (default 2): in the keyframe's buffer iris rejects it, one decoder error per seek;
on its own, no error and the same settle time. MPEG-TS plays through iris. Subtitle events come from the same demux thread (text decoded by FFmpeg,
bitmaps as raw packets); rendering is a later layer.

## D10. Network files: libsmb2 in the engine, read ahead on its own thread (2026-10-31)

Films are played straight from SMB shares (a PC or NAS on the LAN): `MediaSource.open("smb://host/share/path")`, with
`MediaBrowser` listing shares and folders. libsmb2 (SMB2/3, NTLMSSP), static like FFmpeg, feeds FFmpeg through a custom
AVIOContext over a 16 MiB readahead ring filled by a thread of its own (1 MiB requests, 4 in flight), so Wi-Fi latency
never reaches the demuxer; lost connections are reopened and reading resumes. Credentials live in a static registry
(`set_smb_credentials`), never in paths or logs. Rejected: FFmpeg's `smb` protocol (libsmbclient, Samba, GPL) and mounting
the share (needs root in a shipped app). libsmb2's client library is LGPL 2.1 or later, not BSD-2 as first thought; the
same static-linking note as D9 applies. SMB3 signing, which the PC requires, cost a whole host core at 900 Mbit/s in
libsmb2's own AES-CMAC; our patch (`build/libsmb2-patches/`) uses the CPU's AES instructions and no copy (0.43 ms per
MiB on the host). Would change if: Kerberos-only servers matter (libsmb2 can use libkrb5/GSSAPI), or NFS is wanted.

## D11. UI: one front panel, opened and pointed at with either controller (2026-10-31, revised the same day)

The menu is a single borderless panel in front of the headset. The menu button on either controller opens it about
0.6 m in front of the head at eye height, facing the head, wherever the head points; it then stays world-locked. It
is always level (no roll, its top edge horizontal); only when looking nearly straight up or down (lying back) does it
take the head's up. A short press closes it; a 0.6 s hold recentres it. The controller that opened it is the pointer
(laser, trigger click, stick scroll and slider nudge, stick focus without aiming); the other controller's position
never matters, and one controller is enough. The header carries the clock, time left and battery. Inside it is a
normal tabbed application (Files / Picture / Sound / Subtitles / Room / System) with the existing list browser; no
library menu, no metadata scraping (revised by D19: the user asked for a local Library with artwork, inside Files). Styled from one token set so themes come later without touching code.
Settings: `[pane] distance` (0.6 m), `scale` (1.6, 38 cm wide: what read well in the headset; 0.9 m did not),
`recentre_hold`, `world_locked` (false: a lazy head follow). Full spec: `docs/ui-design.md`, "Revision 2"; the first
design and its mockups are kept there as history.

Changed because the headset run showed the hand-held pane and glance state unusable; one controller must suffice.
The first version was a pane carried by the left controller, with hidden / glance / open states chosen by a reading
pose (view and face cones with hysteresis), a freeze while the right laser pointed at it, and a docked state on the
menu button. The docked state is now the only state, as this entry anticipated. Would change if: the device run shows
the world-locked panel is in the way of the film often enough that a smaller or dimmed panel is needed.
## D12. The P010 decoder module: a signed, self-updating install the app does once (2026-10-31)

The patched `iris.ko` (P010) passed every device test when loaded in memory (P010 bit-exact with software decode,
8-bit NV12 unchanged, 8K P010 at 93 fps, 720p/2160p/HDR10 played in the engine). It is installed persistently by
`build/iris-module/iris-setup.sh`, which the app runs: the user types the headset password once in the app, and from
then on every step is automatic, also after a SteamOS kernel update (a later player release brings the module for the
new kernel, and the app installs it with no question). Nothing in the OS image changes: the files go to a root-owned
`/home/.framecine-iris` (persistent; `/var` is per slot), plus a systemd unit, a sudoers rule and a keep list in
`/etc` that atomic updates keep. A start-up service swaps the module before user sessions start; a marker on disk
skips the swap after a start-up that crashed or hung during it. A live swap kills only the processes that hold the
decoder (Steam's web helper, which restarts by itself), because stopping `steam.service` would kill the player in its
cgroup. Updates through `sudo` need no password but take only modules signed with the key recorded at install (RSA,
private key on the build PC only). The signed modules are committed in `build/iris-module/dist`, so a package can be
built without WSL. Rejected: loading with `load-temporary.sh` at every app start (a password every time, or a much
wider sudo rule); `/etc/modprobe.d` or files under `/lib/modules` (lost at the next atomic update, and the rootfs is
read-only); stopping `steam.service` for the swap. Would change if: Valve's kernel ships P010 (the 7.2 driver may),
or SteamOS adds a supported way to add kernel modules. Tested on the PC only so far (`tests/test-iris-setup.sh`);
the device test is in `docs/morning-checklist.md` F.

Superseded by D21 (2026-11-02): the module and its setup are removed.

## D13. VP9 in hardware, one session at a time (2026-10-31)

On the device, sequential VP9 sessions decode cleanly (8-bit and 10-bit, about 1000 fps, VP9 and HEVC sessions in
turn), but two VP9 sessions at once crashed the decoder firmware, and killing the process afterwards oopsed the kernel
and needed a reboot (SteamOS #2865). The engine therefore decodes VP9 in hardware with at most one VP9 session per
process: a second VP9 video (gapless next item, picture in picture, thumbnails, crossfade) decodes in software up to
D36's limits, or fails with the reason, and never opens a second session. A VP9 session that shows decoder faults
(DQBUF failures, a run of error buffers, no picture for its input, a hang) closes the device itself and the player goes
on in software from the same position. The next VP9 video tries the hardware again; after the decoder stopped
answering in two sessions hardware VP9 stays off until the player restarts, and the viewer is told once what happened
and what to do (2026-12-05, changed by D36 on 2026-12-07; docs/features.md, "Hardware 10-bit video"). A setting
(`[hwvideo] hw_vp9`, `HWVIDEO_HW_VP9=0/1`) turns hardware VP9 off. Rejected: refusing VP9 in hardware altogether (the
earlier policy; it wastes the CPU on the most common web format, and 2160p VP9 can't decode in software at all);
serialising sessions across processes with a lock file (other programs that decode VP9 wouldn't take it). Would change
if: Valve fixes the concurrent-session crash, or the device run shows that seeks or long sessions also crash it.

## D14. 10-bit without the patched module: Q10C through the GPU's YCbCr sampler, checked, else software (2026-10-31)

The stock iris module writes 10-bit video only as Q10C (UBWC-compressed TP10). Another player on the same headset
imports Q10C into Vulkan as a multi-planar image with a DRM format modifier and samples it through a YCbCr sampler, so
Valve's Turnip must decompress it; upstream Mesa can't (no TP10 code, and its `G10X6` 2-plane UBWC layout is P010).
The engine now does the same: each Q10C buffer is one multi-planar image read only through a sampler with a YCbCr
conversion (RGB_IDENTITY, full range: the raw codes), by a compute pass recorded in the RenderingDevice graph that writes
P010-like R16 and R16G16 textures. So the app's shader (matrix, range, PQ/HLG tone mapping, BT.2020) stays the one
source of truth and needs no change. The format, modifier and plane layout come from what the driver lists, with
environment overrides, and the first candidate that imports is kept. Order: P010 when the decoder offers it, then
Q10C, then software. A wrong guess must not show noise: the first frames are read back once (no stall) and judged (a
decoded picture is smooth, a misread one is noise); an import or check failure goes on in software and turns Q10C off
for the run. Rejected: patching RenderingDevice to bind YCbCr samplers in materials (invasive: immutable samplers would be
needed on combined image samplers, and views with conversions, in every material); unpacking TP10 in our shader (the
texture unit returns wrong data, closed earlier). The spike-04 probe settles which candidate is right in one device run.
Would change if: the probe shows none works (then 10-bit without the module stays software), or Valve ships P010.

## D15. Assistant on a PC: a consumer link on 47801, paired with a code, the headset dialling out (2026-10-31)

The dev link (47800) stays a developer tool: no authentication, code with `--dev-code`, every command. Consumers get a
separate link on 47801 (`docs/assistant.md`): off by default, a fixed command whitelist (read; playback control and
room changes each behind their own switch; cards), no code, and its own protocol version. The headset dials out to
the PC and never listens (the standing rule: Claude listens, the headset talks). Pairing needs no typing in the
headset: the headset shows a 6-digit code derived from an RSA key exchange with committed nonces, the user types it
on the PC, and the user confirms in the headset that the PC says "Paired". After that, every session is an HMAC
challenge both ways and every line is signed with a sequence number, so no secret crosses the wire and no TLS is
needed on the LAN. The PC side is one port for the headset and a local HTTP API (127.0.0.1 unless the user allows
the LAN with a token), self-describing (a guide at `GET /` for an AI agent, OpenAPI), with server-sent events; MCP is
one adapter over it, not the product. Room changes are data (a versioned room document), shown as a preview with
Keep and Undo, and kept as recipes. Rejected: reusing the dev link with a permission mode (too wide, and its
unauthenticated port would still be open); TLS with certificates (a trust store to manage, and nothing secret is
sent); a password typed in VR; a PIN check without a key exchange (the PIN would leak to a passive listener); an
MCP-only PC side (it can't push to the model, and only MCP clients could use it); assistant-supplied scripts in rooms
(the assistant runs its code on its own machine and sends the result). Would change if: an MCP client gains a way for
a server to start a turn (then the adapter can push), or the headset gains a system-wide pairing service.

## D16. The assistant service lives on the headset: HTTPS on 47801, paired with a code, nothing on the PC (2026-10-31)

Supersedes D15's transport. The acceptance test is a new Claude Code or Codex session that knows nothing about the
project and is told only the headset's address: it must pull the guide from the headset, pair, keep listening to the
viewer, answer on the card, and control playback or the room when allowed, with no program installed and nothing run
by hand. A PC server can't meet that (someone has to start it), so the headset serves the API itself
(`docs/assistant.md`). Off by default; the port opens only while "Let an assistant find me" runs (60 minutes, the
user's number; the guide and pairing need no token then) or once an assistant is paired (then only paired assistants
get past the guide). Pairing: the assistant asks with its name, the headset shows a 6-digit code, the viewer reads it
out; three wrong codes end the attempt, nine close the window, one attempt at a time. The token is 32 random bytes;
the headset keeps only its SHA-256. HTTPS with a self-signed certificate made once on the headset; its public-key pin
comes with the token, so after pairing curl (`--pinnedpubkey`) and Python check they talk to this headset. Only
private source addresses are served, as the phone remote. The whitelist, permissions and room documents stay as D15
had them (Keep/Undo was dropped later the same night, at the user's word "just assume keep; the AI can always change
it back": every room change is kept at once); speech to text moves to the headset (D17), and a message without text carries an audio link
the assistant can transcribe itself. The guide is markdown for an AI reading cold and avoids JSON on the command line
so it works with curl.exe in PowerShell. Rejected: keeping the PC server (a program to run); a cloud relay (WAN, never);
no TLS (the token would cross the LAN in clear); pairing that binds the code to the TLS channel (needs a PAKE; the
residual risk is an active attacker on the LAN during the minute of pairing). Would change if: the engine's TLS
client learns to read TLS 1.3 replies from its own server (then the in-engine test can use HTTPS too).

## D17. Speech to text on the headset: whisper.cpp's server as a child process, CPU first (2026-10-31)

The assistant moves onto the headset (D16), so push-to-talk speech is transcribed there too, not on a PC. whisper.cpp
(MIT; tag v1.9.5, pinned by commit in `build/whisper-build.sh`) is built for aarch64 with NEON, dotprod, i8mm and fp16,
libstdc++ static and nothing newer than glibc 2.38 (as the engine), and ships in the package's `whisper/` folder with
one model (`small.en` q8_0, 264 MB; MIT weights; chosen after the device benchmark: an 11 s clip in 2.3 s with 6
threads, and a 2160p film dropped no frames meanwhile). The app starts `whisper-server` only when the assistant needs it
(`scripts/voice/whisper_backend.gd`), on 127.0.0.1, a free port and a random route prefix, with the model loaded once;
clips go to it as WAV over HTTP from a worker thread, so a frame never waits. Finals use beam 5 and the vocabulary
prompt (as on the PC), live partials are greedy and dropped while a request runs. The server restarts once if it dies; a
missing binary, model or CPU feature leaves `Transcriber.available()` false with one log line. A Vulkan build (the GPU
through Turnip) is built and deployed for comparison, not used by default: the GPU renders the film and the compositor's
frames, while hardware decoding leaves CPU cores free (the benchmark checks both). Rejected: linking whisper.cpp into
the engine (a crash, or a model of up to 264 MB, in the player's process; a rebuild of the engine for each model or flag
change); a GDExtension (the same, plus the ABI); a resident process started with the app (memory for a feature used now
and then); faster-whisper on the headset (Python, CTranslate2 and its wheels in the package); sending audio to a PC or a
cloud service (the point is that it runs on the device). Would change if: the headset benchmark
(`tools/whisper-bench.sh`) shows `base.en` finals too slow or `small.en` fast enough with a 4K film playing (then the
default model changes), or the Vulkan build is faster without costing the film frames.

## D18. Every format: every FFmpeg decoder in software, LGPL only, dav1d for AV1, no licence fees (2026-11-01)

The engine's FFmpeg (`build/ffmpeg-build.sh`, prefixes `~/src/ffmpeg-<arch>-all`) now has every native decoder
(video, audio, subtitles), every file demuxer, all parsers and bitstream filters, and libswscale; AV1 is decoded by
dav1d (`build/dav1d-build.sh`). The hardware path is unchanged: H.264, HEVC and VP9 go to the iris decoder (the
only formats `/dev/video-dec0` takes). Everything else goes to `SoftwareVideoDecoder` on the CPU: FFmpeg's decoder
with frame threads (where it has them; dav1d its own), each picture converted to 8-bit NV12 (4:2:0 copied, the rest
through swscale to the matrix and range the shader uses), shown by the same shader. Engine branch `frame/codecs`.

Why: a real library (2359 videos) is 62 % formats the hardware can't decode: MPEG-4 part 2
(DivX/Xvid, 1016 files, nearly all 576 lines or fewer), MS-MPEG4 v3 (264), MPEG-2 (123, mostly DVD VOBs), MPEG-1
(34), WMV 8 (17), Flash H.263 (9), RealVideo 4 (8) and VC-1 (2, 1080p). They are SD and old: an 8-core ARM CPU
decodes them with room to spare.

| Goes to | Formats |
|---|---|
| Hardware (iris, V4L2) | H.264, HEVC, VP9 (8-bit; 10-bit as in D14), as before |
| Software, up to 1920 x 1088 (`software_max_pixels`; since D36 up to 4K at 30 fps, by the frame rate) | MPEG-4 part 2 (DivX 4/5, Xvid, MP4V, 3ivx), MS-MPEG4 v1/v2/v3 (DivX 3), MPEG-1, MPEG-2 (DVD, SVCD, 1080i TV), H.263 / H.263+, H.261, Flash H.263 (FLV1), VP6, WMV 7/8/9, VC-1, RealVideo 1-4, Theora, VP3, VP8, MJPEG, DV, ProRes, DNxHD, Cinepak, Indeo, Sorenson, HuffYUV, FFV1, ... (every FFmpeg video decoder); and H.264/HEVC/VP9 the hardware path can't show (as before) |
| Software, more pixels | AV1 (dav1d): up to 3840 x 2160 at 30 fps, 2560 x 1440 at 60 (a pixel rate of 4K30) |
| Audio (always software) | every FFmpeg audio decoder: MP3, MP2, AAC, AC-3, E-AC-3, DTS, TrueHD, Vorbis, Opus, FLAC, WMA 1/2/Pro/Lossless/Voice, Cook (RealAudio), ATRAC, AMR-NB/WB, ADPCM variants, Nellymoser, PCM of every kind, ... |

- **Licences.** FFmpeg is configured LGPL-2.1: no `--enable-gpl`, no `--enable-nonfree`, no external library but
  dav1d (BSD-2-Clause); the build script refuses a configuration with GPL or nonfree on. No decoder we need is
  GPL-only or nonfree: those switches add encoders and filters (x264, x265, fdk-aac, some filters), and this player
  only decodes. dav1d rather than libaom (also BSD) because it is several times faster, with NEON; FFmpeg's own
  `av1` decoder only drives hardware decoders. The notices: `LICENSES/` and `THIRD-PARTY.md` in the package
  (`docs/packaging.md`).
- **Patents, briefly (not legal advice).** No licence fees are paid. The patents on most of these formats have
  expired: MPEG-1, MPEG-2, MP3, H.263, AC-3, and MPEG-4 part 2 for the most part. Several are royalty-free by design:
  VP8, VP9, AV1, Theora, Vorbis, Opus and FLAC. H.264 and HEVC were already in the build (decoded by the headset's
  hardware, and FFmpeg's decoders for the fallback).
- **Size limits.** 1920 x 1088 for every codec, as before for H.264/HEVC/VP9 (`HWVideoTexture.software_max_pixels`
  changes it): SD, 720p and 1080p of the old codecs are cheap. AV1 gets more because dav1d is the fastest software
  decoder there is (NEON assembly, tiles and frame threads across all cores), AV1 is what 4K web and VR video
  increasingly uses, and the hardware can't take it: up to a pixel rate of 3840 x 2160 at 30 fps (2560 x 1440 at 60).
  4K60 AV1 is refused with the reason. That limit is an estimate from x86 speeds and published ARM figures, to
  check on the headset (the overlay shows dropped frames). What is beyond a limit shows the stand-in with the reason
  ("1920x1080 AV1 at 120 fps is too much to decode in software on the Frame (...)"). Measured on the headset on
  2026-12-07, and one limit for every codec since: D36.
- **Old-container timing.** AVI gives video no PTS (a frame counter as DTS), and MPEG-PS gives one on some frames
  only. `MediaSource` now says which timestamps the container gave (`VideoPacket.pts_valid`, `dts_valid`), and the
  software decoder passes only those, so FFmpeg's `best_effort_timestamp` reorders B-frames from the DTS. DivX 5's
  "packed B-frames" (two pictures in one AVI chunk) go through `mpeg4_unpack_bframes`. Variable frame rate keeps the
  container's times. Some AVIs lose their keyframe flags after a seek in FFmpeg's demuxer (an index in
  milliseconds, frames counted differently): after 300 packets without one, the file is seeked again and the first
  packet taken as the keyframe, its pictures hidden until one is. Files without an index or a timestamp search (FLV
  without its keyframe table) are seeked by bytes at the average bitrate. Damaged pictures are concealed and
  decoding goes on (100 errors in a row end it).
- **Aspect and interlacing.** The sample aspect ratio (anamorphic DVD 64:45 and 16:15, SVCD 4:3, MPEG-1 49:33) comes
  from the container or the codec as before, and the app already folds it into the screen's width. MPEG-2's field
  order comes from the parser (`field_order` tt or bb for DVDs and TV recordings), so the deinterlace feature's
  "auto" engages; the decoder's own count is `software_field_order` in the stats.
- **Size of the binary.** The arm64 engine (template_debug, no symbols) grows by 11.1 MB, from 96.1 to 107.1 MB;
  nearly all of it is FFmpeg's 500 decoders (libavcodec.a alone is 18.3 MB of objects for aarch64; the linker keeps
  what is referenced). dav1d's library is 1.3 MB. Still no shared libraries.

Would change if: the device run shows a codec too slow at its limit (lower that codec's limit), or Valve's iris
firmware exposes more codecs (MPEG-2, VC-1, AV1) to V4L2 (AV1 came with SteamOS 0.5.10: D34). Rejected: a GPL build (would make the engine GPL, and
gives the decoders nothing); shared FFmpeg libraries (see D9); transcoding on the PC (not standalone).

## D19. A local Library, inside Files (2026-11-01)

The user's decision, reversing the "no library, no artwork" of D11: a beautiful local library on the headset rather than
cataloguing the network archives. `~/Videos/Library`, in the layout Kodi and Jellyfin expect, shows as posters, seasons
and episodes (`docs/library.md`).

What D11 protected stays. The menu keeps its tabs: the Library is a place in the Files tab, and its rows open like any
other. It is a view of one local folder, not a database: nothing is indexed or scanned in the background, and network
shares are never scanned. The app scrapes nothing and fetches nothing from the web. Agents and assistants fill the folder,
which is why the app's part is small: it reads NFO files and draws them.

`copy_to_library` is how a file gets there from a share, because the headset has no SMB mount and an agent must not see the
login. It needed a read of any size from the engine (`MediaBrowser.open_read`), since `read_file` holds a whole file in
memory and stops at 64 MiB.

Would change if: the library outgrows what a folder read can do when a view opens, or the user wants the shares
catalogued after all.

## D20. The command registry is the assistant's one list; MCP is the agents' main client, HTTP stays the core (2026-11-02)

The goal: an assistant can do everything the viewer can do with the controllers and the menus, and nothing a
developer's tools can. Until now the assistant API had its own hand-written list of 41 commands
(`assistant_commands.gd` SPECS), beside the registry of the dev link and the phone remote (`dev_commands.gd`), and the
guide, `/describe`, the OpenAPI and the MCP adapter each repeated parts of it. Every new feature had to be added in
four places or the assistant could not reach it.

Now the registry is the one source. A command is open to the assistant when its spec carries `"assistant": "<level>"`;
`/describe`, the guide's tables, the OpenAPI and the MCP adapter's tools are made from those tags while the app runs.
The levels are read and card (always), and control, room, settings, files and apps, each behind its own switch in the
System tab, off by default (`docs/assistant.md`, "Levels and switches"). A command at the dev level `code` can't carry
a tag (`register()` drops it), so running code, hot reload and scene editing stay off the API. The dev level and the
consumer level are separate keys because the two permission systems are separate: the dev link's ring trusts a
developer for a while, the assistant's switches stay as the viewer set them.

MCP is how the agents on the headset use the player: each gets the adapter as its own server, and the adapter builds a
tool for every command in `/describe` and follows the `permissions` and `commands` events. HTTP stays the core: the
adapter is a client of it like curl, every check is in the service, and an assistant with only a shell needs nothing
else. Rejected: putting MCP in the engine (a second protocol to secure on the headset, for one kind of client); a
separate consumer registry (the same drift as before); a list of allowed names kept beside the registry (a renamed
command would drop off it without a word).

Would change if: two clients need different views of one command (then a per-client tag), or MCP clients can reach
the headset without the adapter.

## D21. No decoder module: 10-bit plays on Valve's stock driver, P010 waits for the kernel (2026-11-02)

D12's patched `iris.ko` and its one-time setup are removed: `build/iris-module/` (the P010 and AV1 patches, the
targets, the signing key, the signed `kernel-modules` bundle, `iris-setup.sh` with its sudoers rule and boot service,
the tests), the app's setup card with the headset password, the System row's Set up and Remove the setup, the
update, uninstall and restart runs, and the packaging and deploy steps for them. The owner's headset install was
removed first.

Why: on 2026-11-02 the headset played 10-bit HEVC and HDR10 in hardware with Valve's stock driver through Q10C and the
GPU's YCbCr sampler (D14; the log says "Q10C through a YCbCr sampler" and "the Q10C picture looks right"). So the
module bought nothing the stock driver doesn't give, and it was the heaviest part to keep: a GPL subtree, a signing
key, a build per SteamOS kernel, root-owned files in `/home`, and the app's only password prompt. Mainline Linux 7.2
offers P010 natively, so a later SteamOS kernel brings it with no work from us.

Kept: the engine's P010 path and the app's handling of a P010 capture format. When the driver offers both, the engine
takes P010 first (`V4L2Decoder` asks for it when it is offered, and `HWVideoTexture` tries Q10C only without it), so
a kernel with P010 is used as soon as it ships. The System tab's Hardware video row and the read command
`hwvideo_status` (was `hwsetup_status`) say which path 10-bit takes: P010, Q10C or software. Old settings files may
still hold `[hwvideo] iris_bundle` and `iris_setup_prompt`; they are ignored. `tools/morning-deploy.sh --no-kernel`
and `tools/package.sh --no-kernel-modules` are accepted and do nothing.

Would change if: a SteamOS update breaks Q10C through the sampler before its kernel offers P010 (then 10-bit up to
1080p plays in software until it does; a module would come back only if that gap is long).

## D22. Foveated rendering at Low, eye-tracked, without subsampled images (2026-11-03)

The headset renders the eye images with eye-tracked foveation at level Low (`[xr]` in project.godot), and the main
viewport uses VRS XR, set once at start: switching the viewport's VRS mode at run time (tried 2026-11-04 to calm a
thin strip that strobed in the periphery with the level at Off) left the eye images low resolution all over, then
unfoveated whatever the level, with distortions. Thin bright things that strobe are the room's to fix. The engine fork carries one line from upstream PR 124811 (branch `frame/foveation`): subpass
dependencies by region. Without it the Frame's Mesa driver leaves tiled mode and ignores the density map, so foveation
had no effect.

Measured on 2026-11-03 with a fill-heavy test sphere around the viewer (GPU time per frame, both eyes, median of 360
frames): off 8.4 ms, Low 3.6 ms, Medium 3.6 ms, High 3.1 ms. The viewer could not see Low; High showed blocks at the
edges of the view, on our flat high-contrast surfaces. Low takes almost all of the saving. At Low the edges of the
panel's text still softened, so foveation is off while the panel or the agent pane shows (text is cheap to draw).
The viewer can change both in System, Rendering (`[view] foveation`, default "low", and `foveation_sharp_panel`, default
on; the `foveation` command): project.godot keeps level 1 so the swapchain is made foveated, and the app sets
`OpenXRInterface.foveation_level` from the setting at run time.

The engine makes the eye swapchains foveated only if the level is above 0 when it creates them, on the session's
first frames. Until 2026-11-09 the app set the level in `_ready`, and the panel rule makes it 0 there (the panel shows
at start), so the swapchains were made without foveation and no level changed anything. The app now keeps
project.godot's level until the session has been visible for 10 frames (`foveation_live` in main.gd), and goes back to
it when the session stops. Checked with a bare test project, sphere test (GPU per frame): Off 36.5 ms, Low 14.1 ms, High
5.9 ms, the same with and without Valve's FDM injection layers, which Steam adds since the 2026-11-03 SteamOS update.

Rejected: subsampled images (Godot's default), which the Frame doesn't support yet: with them the whole picture warps
as the head turns (Godot issue 124520); dynamic foveation, which the runtime ignores. Would change if: the Frame adds
subsampled images, or a later engine merges PR 124811 (then the fork's line goes).

**Revised 2026-11-23: no foveation.** `xr/openxr/foveation_level` is 0 in project.godot, the main viewport's VRS
mode stays off, and the System tab's Foveation rows, the `[view]` keys and the `foveation` command are gone. The
user's reasons: it clashed badly with films, and the scenery went blocky anyway. What the headset showed that day
(SteamOS 0.5.7 and 0.5.10, Mesa 26.3 and 27.0):

- With a foveated swapchain, a late frame (a tab's first show, the browser's start) was followed by one to two
  seconds at half rate, with vertically flipped patches in one eye. Without one, the same hitch was one late frame
  and nothing to see. Fixed and eye-tracked foveation both did it, at level 0 and at Medium.
- It was not Valve's FDM injection layer (its Vulkan half is not active in our app), nor the driver's auto-tuning
  (`TU_AUTOTUNE_FLAGS` unset and `TU_DEBUG=gmem`: still there). The cause was not found.
- GPU time per frame in the flagship room with the panel open: level 0 on a foveated swapchain 7.3 ms, no foveation
  4.6 ms, Medium 3.1 to 4.0 ms. So "off while the panel shows" cost more than no foveation at all.

The fork's `frame/foveation` line stays in the engine; nothing uses it. `--long-frames` (or `[dev] long_frames`;
`app/scripts/dev/long_frames.gd`) logs each long frame and a summary each second, which is how this was measured.

## D23. Spatial audio: our own binaural renderer in the engine, not Steam Audio (2026-11-03)

The film's channels and the sound field of 360 videos are rendered binaurally by `BinauralRenderer` in the fork's
hwvideo module (branch `frame/binaural`, `docs/features.md` #21). Godot's own 3D audio only pans with volume and has
no HRTF: front and back, up and down sound alike, and the sound sits inside the head.

- **How:** each virtual speaker gets a fractional delay per ear and a 128-tap FIR, direct convolution with no FFT.
  Both come from an HRTF grid of 192 x 14 directions, interpolated bilinearly and crossfaded when the head moves.
  The filters are minimum-phase and smoothed across azimuth, and the delays are a spherical head's fitted to the
  measured ones: the measured data made head turns pulse in pitch and brightness (2026-11-03).
  - The renderer runs inside `MediaSource`'s mix, as the audio is taken, so it adds no latency and the audio clock
    stays the A/V master (D5).
  - Ambisonics are decoded to virtual speakers through the same path.
  - The room is first-order image-source reflections and an 8-line FDN.
  - HRTFs come from SOFA files through a vendored libmysofa (BSD-3-Clause), converted to a 350 KB grid pack.
  - CPU on the desktop: 3.9 % of a core for 12 channels with the head moving, 6.3 % for third-order ambisonics.
- **Rejected: Steam Audio** (Apache 2.0, so the licence was fine).
  - No Linux arm64 build is published. It would be a new CMake dependency (with its own FFT and flatbuffers) to
    cross-build and keep.
  - It processes fixed frames, so it adds a block of latency and needs a second clock path beside the media ring.
  - Its reflections need scene geometry and ray tracing on the CPU that decodes the video.
  - It has no hooks for tuning to a listener (the ITD scale, the pinna warp, the concha gain of phase 2).
- **Rejected: partitioned FFT convolution** (the "libmysofa plus FFT" plan). At 128 taps, direct convolution
  vectorises well (NEON, 4 lanes). It has no block latency and crossfades per 64 frames, for a few percent of a core.
- **Bundled data:** SADIE II (Apache 2.0), six sets, 2 MB. Sets under other licences (CC BY, CC BY-SA, CIPIC's own
  terms) are fetched on request with the licence shown, never committed. Object-based audio (Atmos, DTS:X objects)
  has no open decoder; its channel bed plays.
- **Would change if:** the headset's CPU proves short (then partitioned FFT convolution, or the sources summed into
  a third-order sound field and decoded once); or Steam Audio ships arm64 Linux, if its reflections were wanted.

## D24. Rooms are made of objects (2026-11-05)

Every part of a kept room is a placement of an object from the object library: `{name, object, position, rotation,
scale, material}`, with a widget, motion, a text's words or a particles area where it has one. The library is the one
source of a room's models and pictures; a kept room holds ids, never a model or a picture of its own (schema 3,
`docs/assistant.md` "Rooms"). Before, a room kept a copy of every model and picture in its own folder, so a poster an
assistant made for one room could not be put in another, the same model was stored once per room, and the viewer's
Objects tab saw only what came from the library.

- **The built-ins** (`object_builtins.gd`): a 1 m box, sphere, cylinder and plane, whose placement's scale is their
  size, and two generators made per placement, text and particles. A shape in a room is a placement of one of these.
- **An assistant still sends shapes.** A part with `type`, `size`, an inline `model` or a `texture` stays the way to
  describe one, because that is what an assistant can make on its own machine. The app keeps it as a placement when
  the change is applied (`room_keep.gd`): a plain shape becomes the built-in, an inline model a user object (the same
  bytes once, by the md5 in its manifest), and a shape or model with a picture becomes a picture object. That is the
  mesh with the picture as its unlit material, written as a `.glb`. The reply says what was kept, so the assistant can
  place its poster in any room.
- **The picture goes in as it came.** It is spliced into the `.glb`'s own buffer (`RoomModel.with_picture`), not
  re-encoded by the engine's exporter. That would read it back from the GPU and turn a JPEG photo into a large PNG.
- **Old rooms:** a kept room of schema 1 or 2 is converted once when it is loaded and saved back. One that can't be
  converted is built as it was, and the log says why. The showrooms stay schema-2 documents shipped read-only. Only a
  viewer's kept room puts things into the viewer's library.
- **Delete:** an object a kept room places can't be deleted (`object_delete` and the Objects tab name the rooms). A
  room built from a library that has lost an object would show a gap.
- **Kept as files beside a room, still:** the pictures of `recolour` entries (a stock wall, a part inside an object),
  the sky's picture and a `base_model`. They belong to the room's own surfaces, not to anything placed.
- **Rejected:** building the primitives from their `.glb` (a non-uniform scale would stretch a widget's face, and a
  box's picture layouts need its own mesh). A built-in shape is made at its size by the room builder, from the same
  mesh the library's `.glb` is written from. Also rejected: keeping inline models in rooms beside the library (two
  sources again).
- **Would change if:** rooms need to travel between headsets with their objects (then an export that bundles them),
  or a picture should be shared by shapes of different sizes (then a picture as its own library item).

## D25. The watch party is removed (2026-11-06)

The watch party (idea #51: two or more headsets on the LAN play one file on one clock over UDP, and each shows the
others in the seats beside it) is removed: the code (`app/scripts/party/watch_party.gd`), its commands (`party_host`,
`party_join`, `party_leave`, `party_status`, `party_settings`), the Room tab's section, `--party`, the `[party]`
settings, the PC peer (`tools/party_peer.py`) and `docs/watch-party.md`.

- **Why:** it was never tested with a second headset, and there is no prospect that it will be. Nobody used it. An
  untested feature that nobody uses is code and menu space with no return.
- **Kept:** everything is in git history (the last commit with it is the parent of this removal). A settings file that
  still has a `[party]` section loads as before; the section is not read.
- **Would change if:** users ask for it. Then it comes back from git history and is tested on two headsets.

## D26. Object physics: Jolt, static until picked up, our own interpolation (2026-11-06)

Library objects can be picked up, dropped and thrown (`docs/physics.md`). Jolt is the 3D physics engine (it is in
the device build). Placed objects are static bodies; only a picked-up object is rigid, and it is static again where it
rests, its place kept in the room document with its `home` for Put back and Tidy up. The room collides as simple
shapes (the cinema as boxes, two a seat).

- **Why static until picked up:** the user's choice; it also means physics costs next to nothing at rest (0.035 ms a
  tick in the cinema with 24 objects), which matters on a CPU that also decodes 4K video.
- **Why our own interpolation:** 60 ticks a second against a 72 Hz (or other) display judders. The engine's physics
  interpolation is global and would delay every node the app moves in `_process` (controllers, lasers, tablet,
  screen) by a tick; a 72 Hz tick rate would not follow other refresh rates or dropped frames. The moving bodies are
  drawn between their last two ticks by `object_physics.gd` itself.
- **Would change if:** Jolt's step on the Frame costs too much while things move (on a 30-thread desktop it is mostly
  the job fan-out over every worker thread: 1.4 ms, against 0.23 ms on one or two threads). Then a fork setting for
  Jolt's thread count, or a smaller worker pool.

## D27. Fab in the app: Fab's own site endpoints, the licence first, gentle on Fab (2026-11-06)

The app searches Fab for Quixel Megascans' free 3D models and imports them into the object library, with no browser
and no sign-in (`docs/features.md` "Fab in the app", `app/scripts/assistant/fab_store.gd`). The viewer does it in
Objects → Your objects → Fab; an assistant asks the app with `fab_search`, `fab_import`, `fab_status` and
`fab_cancel`, and the app makes every request.

- **The endpoints:** the site's own (`/i/listings/search`, `/i/listings/{uid}/asset-formats`, `.../download-info`),
  plain GETs with no sign-in. There is no published API. Every answer is read with care: a shape that changed is an
  error (`shape`), never a crash. The signed link of `/p/egl/...` needs a Bearer token and is not used.
- **The licence first:** the viewer accepts Fab's licence (its EULA) in the headset's menu before the app asks Fab
  anything; `[fab] eula_accepted` keeps the date, and Withdraw takes it back. No command can accept it: the user's
  acceptance must be the user's.
- **Megascans and free only:** every search sends `seller=Quixel Megascans` and `is_free=1` (and only 3D models). No
  licence price is checked: the user is certain that all Megascans are free. Downloads are the end user's matter;
  the project distributes nothing of Fab's.
- **Gentle on Fab:** search on demand, the next page only when asked, one request at a time, 1 s before each of Fab's
  pages, a back-off on 429 and 5xx (Retry-After, else exponential), searches kept a day and thumbnails until cleared.
  No crawl of the catalogue and no bundled list.
- **The FBX zip, mid:** what `fab_import.gd` already reads and what was proved on the headset; mid's 2K maps suit the
  Frame's memory. The gltf zips hold a `.gltf` with Unreal-packed maps, which the importer does not read.
- **An honest User-Agent:** the app's own name, version and project URL, not a browser's. Fab accepted it.
- **Rejected:** a bundled list of the catalogue, or a crawl to make one (slow, and a load on Fab's servers); the
  assistant downloading on its own machine (the app must make every call); a command to accept the licence.
- **Would change if:** Fab publishes an API (then that), changes these endpoints (then the `shape` errors say so), or
  refuses the app's User-Agent (then the plainest name it accepts).

## D28. The browser: a stick pointer chosen by the gaze, the cursor in the picture, voice into the field (2026-11-06)

On a captured window, the right stick moves a cursor while the viewer looks at the screen. While they look away, it
scrolls and sends the arrow keys. The talk button types into the page's selected field when one is selected, and
otherwise talks to the assistant as before (`app/docs/window-source.md`).

- **Why the gaze picks the mode:** the user's design. One stick does both jobs with no switch to remember: the
  cursor's presence is the cue. Hysteresis (0.1 s on, 0.4 s off, a 5 % margin) and a latch (stick pushed, trigger
  held) keep the mode from flickering at the edge or ending mid-drag.
- **Why the cursor is in the picture:** the film layer is drawn over everything in front of the screen
  (`play/film_layer.gd`), so a cursor quad would be hidden, and so would the laser's dot. The shader draws it
  (`video_common.gdshaderinc`), and the layer's SubViewport copies the uniforms.
- **Why the laser is off on a window by default:** in front of the screen, it made the layer hide whenever it
  pointed there, and it competed with the cursor. `[browser] laser` keeps it as an alternative.
- **Why DevTools for the field:** only the page can say what has focus and whether it is a password field.
  `Input.insertText` types any Unicode, which the synthetic X key events can't do reliably. The outline lives in the
  page (a separate shadow-root element), so it sits on the field and follows scrolling. Without DevTools nothing can
  tell a password field, so the talk button stays the assistant's there.
- **Would change if:** the gaze switch feels wrong in the headset (then a button to hold for the cursor), or
  Chromium refuses flatten auto-attach on a page socket (then the browser-level socket, `/json/version`).

## D29. Pictures kept from the browser, surfaces from three sites, one way to apply them (2026-11-06)

The viewer keeps pictures while browsing and finds materials on Megascans (through Fab), Poly Haven and ambientCG,
all on the headset, and puts either on any part of the room with the laser (`docs/features.md` "Pictures",
"Surfaces", "Apply to a part").

- **The viewer browses, the app keeps.** `pictures_search` and Find pictures only open Google's image search in the
  browser. The app never scrapes a page or works one by itself: the user chooses each picture. Keeping them for
  personal use on your own headset is your call; the app never uploads or shares them, none go into the repository
  or a release, and their source addresses stay in the user's data, never in a log.
- **Three ways to keep one:** the right stick click on an image (DevTools says what is there; the full-size source,
  else a crop of the captured window), Chromium's Copy image (the clipboard) and Save image (Downloads). The first is
  the quick one. The other two need nothing of the app's own and work where DevTools doesn't.
- **The right stick click:** on the Frame's profile it was a second menu button. It is now its own action, which
  falls back to the menu everywhere but over the browser in pointer mode. The other profiles are as they were.
- **Pictures become objects of the library**, made at the picture's shape once for each kind (poster, framed,
  canvas, cut-out). So Place, Move, physics, the film layer's cover and kept rooms need nothing new.
- **Surfaces: only CC0 ships.** The bundled materials stay CC0. Imports are the user's, in `user://materials`, and
  read by the same library. No Megascans file or id list is in the repository; a Megascans import is under the
  viewer's own Fab licence, behind the same acceptance as Fab's objects (D27).
- **Poly Haven's terms:** no key, ever; an honest User-Agent; a credit with no endorsement. Its whole texture list is
  one request a day at most, searched on the headset: kinder to its API than a search request for each word.
- **Go slow, the same for all:** one shared gate (`host_gate.gd`): one request at a time for each site, 1 s apart,
  back-off on 429 and 5xx, caches.
- **1K uncompressed for user materials:** the export templates decode ASTC but can't encode it
  (`docs/materials.md`, "User materials"). 12.6 MB of GPU memory a material is acceptable for the few a room uses.
  2K with ASTC needs a fork change; the import code is ready for it.
- **One apply mode** for a material and a picture: the laser picks the part (a ray against the room's and the placed
  objects' triangles), the part shows it before the trigger, the stick sizes and turns the pattern. It is kept
  through the paths a room already has: `recolour` with `library_material` (and the new `turn`) for a room's part,
  a part-level entry for an object's.
- **Rejected:** fetching search results for the user (scraping); bundling Megascans or a list of them; compressing
  on a PC and copying back (the headset must do it all); a separate apply mode for each kind.
- **Would change if:** the fork's templates get the ASTC encoder (then 2K, compressed), Poly Haven asks for a different
  use of its API, or Chromium's DevTools stops answering on the page socket (then only Copy image and Downloads).

## D30. Environments are data over trusted systems (2026-11-07)

A room is a version 4 room document that names systems from a registry and gives them parameters
(`docs/environments.md`). The systems (builders, light, the screen's frame, the showing, the mirror floor; later sky,
weather, life, sound beds, music, presentation, seats, motion) are GDScript in the app. A document never holds code:
a parameter can follow a film signal or a setting only through a binding (`{bind, range | keys | map, smooth}`), and a
cue only names what the systems already have. The cinema, 1000 lines of code, is now a document over the auditorium
builder and renders the same, pixel for pixel; the Void is the second.

- **Why:** 17 cinemas and the TV-era rooms written as code would be 17 copies of the same lighting, seats, ritual and
  sound with their own bugs; as documents they share tested systems, and an assistant can build one too. Every
  document passes the same checks (schema, the headset's budget, sight lines, comfort, licences, names, no people).
- **Versions 1 to 3 read as before.** Version 4 is version 3 with sections; `room_schema.gd` hands them to
  `env_doc.gd`. A kept room is written as 4 only when it uses them.
- **Room settings per room**, declared in the document, built into the Room tab and the assistant's commands from the
  same declarations, kept as `[room:<id>]` only where they differ from the default.
- **Three buses.** The film on Film, the room on Environment (ducked under Film by a sidechain compressor, its own
  slider, 18 dB under by default), tools on Interface. The rain never drowns the film. The film's analysis listens
  to Film only.
- **Rejected:** a scripting language or expressions in documents (an assistant's room would be code again); one
  scene file per room (no checks, no assistant); one bus with gains per sound (no duck, no slider).
- **Would change if:** a room needs behaviour no system can express (then a new system in the app, never code in the
  document), or the compressor's duck sounds wrong in the headset (then a duck of our own on the bus's volume).

## D31. PC windows as panes: the PC captures and sends, the headset owns the pointer (2026-11-08)

The PC's windows (and whole monitors) come into the headset as panes, beside the film or on the big screen, and are
used there with a mouse and keyboard paired with the headset (`docs/pc-windows.md`). Not a game streamer: Steam Link
does low-latency games better, but its picture can't be our screen, our room's presentation or a pane where we put it.

- **The PC app** (`pc/`, C++, Windows 10 2004 and later, MIT): a tray app that lists the top-level windows and the
  monitors (titles, sizes, small thumbnails), captures the ones the headset asks for with Windows.Graphics.Capture
  (by window handle, no picker; the yellow border off where Windows allows), encodes each on the PC's GPU through
  Media Foundation's hardware encoders (NVIDIA, AMD and Intel ship them; HEVC, H.264 where a GPU has no HEVC), and
  sends it, captures the PC's sound (WASAPI loopback, AAC from Windows' own encoder), and replays the headset's mouse
  and key events with `SendInput`. Nothing to install beside it: Windows has every part. No installer for now: one
  folder, one exe.
- **The headset owns the pointer.** A Bluetooth mouse and keyboard pair with the Frame; Godot gets them as normal
  input (checked 2026-11-08: motion, buttons and focus). The cursor is drawn in the headset on a sphere round the
  head (captured mouse mode, relative motion), so it has no lag; over a pane it sends the PC "move to (x, y) in this
  window", the buttons, the wheel and keys with their key codes (shortcuts work). The PC never captures its own
  mouse. Apps that lock the cursor and read raw motion (games, 3D viewports) are out of scope.
- **The PC dials the headset**, as an assistant does (D16): the headset hosts the service, nothing listens on the PC.
  TCP 47803 on the headset, TLS with the assistant service's self-signed certificate and pin, paired once with a code
  shown in the headset (a token, its hash kept on the headset, never logged). One control connection (JSON lines,
  both ways) and one stream connection per open window and one for the sound, in our own packet framing (a kind, a
  time, a length, the bytes: an HEVC or H.264 access unit, or an AAC frame), so the headset hands packets to its
  decoder with no demuxer and no MPEG-TS on either side. Private addresses only, off until switched on in System.
- **Quality, not latency:** the target is a steady picture and readable text within about 150 ms. A window that
  doesn't change sends nothing (Windows.Graphics.Capture gives frames only on change); the pane being looked at and
  the big screen get the full rate and bitrate, the others a few frames a second. One PC pixel to about one headset
  pixel by default.
- **Private:** window pictures and titles stay in the headset: the panes are on the private render layer (snapshots
  for assistants leave them out), never logged, never kept.
- **Focus by gaze:** the pane looked at (a short dwell, so a glance doesn't steal it) takes the keyboard and voice;
  the PC window is brought to the front only when it gets a click or a key.
- **Rejected:** Desktop Duplication (whole monitors only); FFmpeg on the PC (a build to carry for what Windows has);
  MPEG-TS (a muxer and a demuxer for packets we can frame ourselves); the PC capturing its own mouse (lag, and a mouse tied to
  the PC); a browser-based sender (no hardware encode, no loopback sound); RDP or VNC (no hardware video, no room
  presentation, a server on the PC).
- **Would change if:** the headset's decoder can't hold several streams beside a film (then fewer live panes, the
  others as stills), or text is too soft in 4:2:0 (then a higher bitrate for still windows, or a lossless tile path
  for them).

## D32. Release: first install through FrameDrop, then the player updates itself (2026-11-08, planned)

Users get the player with an "Install with FrameDrop" link on the README, and after that the player updates itself
from GitHub Releases (`docs/framedrop.md`). Not tested on the device.

- **FrameDrop only delivers.** It runs ARM64 Linux builds in Steam Linux Runtime 4.0, a container with its own
  `/usr`. Android apps, the agent terminal and some smaller features start host programs that are not there, and
  hardware decode and OpenXR in the container are not known. So the first launch from FrameDrop installs the
  player into `~/framecine` (the steps of `tools/install-on-frame.sh`) and adds the normal library entry; the
  player then runs outside the container, as now.
- **Our own updates.** FrameDrop has no update method. At start and once a day the player gets `latest.json` from
  the latest GitHub release (a file download, not the REST API, so no rate limit), checks its signature (a key that
  is not on GitHub), downloads the package it names, checks the package's SHA-256, and unpacks it beside the
  install. `run.sh` swaps it in at the next start (never while the engine runs, because it reads `app/` as it
  needs files), and puts the old install back if the new one does not start. A setting stops the check.
  Nothing waits for the network: the check runs in the background after the first frame with short timeouts, a
  failure is one log line, and a stopped download continues at the next check.
- **The speech model is downloaded, not bundled.** whisper.cpp and the Whisper weights are MIT, so bundling is
  permitted; but the default model is 264 MB of a package that each update carries again. `whisper-server` (4 MB)
  stays in the package; the model downloads once, on first voice use, from our own release asset (hash in the app)
  into the data folder, outside the install folder.
- **Rejected:** FrameDrop as the update path (users would click the button for each release, and it has no
  rollback); the player in the container (features lost); a store (the player is free and all on GitHub); the
  REST API for the check (a rate limit and a response format we don't control); a manual "Check for updates" only
  (most users would never update).
- **Would change if:** a Devkit Game can run without a compat tool (then no copy step, but the updater stays);
  the container cannot write the home folder or add the library entry (then `tools/install-on-frame.sh` stays the
  first install); FrameDrop adds updates or a launch-file field.

## D33. A room with seats hangs its own screen (2026-11-23)

In a room that has seats, the screen is where the room hangs it, at the room's size and curve. The viewer changes
seat to sit nearer or further; the right squeeze still turns the viewer on the spot. The Picture tab's Size,
Distance, Height, Size in degrees, its presets and Curvature, and the Room tab's Reset screen, do not show there, the
`set_screen` command refuses those fields, and no `[screen_<room>]` placement is kept or read (`main.gd
room_owns_screen()`, `screen_fixed()`).

Why: the room is built round its screen (masking, frame, curve, light), so a moved screen was wrong even in front of
the wall. And behind it the film was black: the user's Flagship screen was kept at 22.17 m, 4 m behind the wall at
18.2 m, so the mesh was hidden wherever it drew the film (the menu open, the laser or a controller in front, the film
layer or cylinder layers off), while the headset-drawn cylinder layer, which is not depth-tested, still showed.

Still free: a room without seats (the Void, the Bathysphere, the Nave), the passthrough room, and while lying down
(the pose places the screen; nothing is kept from it in a room with seats). Not decided: head follow in a room with
seats, which still moves the screen.

## D34. AV1 in hardware where the decoder lists it, with the units fed again after a failed picture (2026-12-06)

The decoder driver of SteamOS 0.5.10 and later lists AV1 (`AV01`). The engine reads the list
(`V4L2Decoder.is_av1_available()`), and where AV1 is on it, AV1 in the Main profile, 4:2:0, 8-bit or 10-bit, goes to
the hardware like HEVC: measured to 7680x3840 at 60 fps, 10-bit through P010. Without it (an older SteamOS, the PC
build) and for the other profiles, AV1 stays in software with D18's limits. `HWVIDEO_HW_AV1=0` sends AV1 to software.
Engine branch `frame/av1`; `spikes/07-av1/RESULTS.md` has the measurements.

The firmware has a fault of its own with AV1: in the decode-only client, 2 to 13 % of sessions failed on their first
keyframe, and every picture after it failed until the next keyframe (HEVC: 0 of 120). Feeding the units again from
the keyframe cured every one (260 starts, 14 faults, no picture lost). So the engine keeps the units since the latest
keyframe (up to 64 units or 64 MB), feeds them again when a picture fails (at most 3 times for one keyframe), and
drops the pictures that come out a second time. 8 failed pictures in a row that this did not cure are a decoder
fault: the app's decoder recovery opens the film again at its position.

Not done: the one-session rule of VP9 (D13). Two AV1 sessions at once are not tested yet; if the firmware crashes
that way, AV1 gets the same rule.

Rejected: leaving AV1 in software (4K at 60 fps and everything above 4K are refused there, and the CPU runs hot for
what the hardware decodes at more than 200 fps); waiting for the next keyframe after a failed picture (seconds of a
frozen picture at the start of a film); a longer wait before the first keyframe (measured: it changes nothing).

Would change if: the fault shows in the engine in a form that feeding again does not cure, or a later firmware
loses the fault (then the list of kept units can go).

## D35. The refresh rate follows the video: 120 Hz for 30 and 60 fps, 72 Hz for the rest (2026-12-06)

SteamVR on the Frame changes the refresh rate of a running program when the program's own setting is written with
`vrcmd --set-settings-float steam.app.<SteamAppId>.preferredRefreshRate <rate>` (measured: 72, 90 and 120 Hz, each
reached in a few seconds, with a short black picture and SteamVR's notice). So D2's "fixed per package" no longer
holds, and the player sets the rate itself when a video opens (`scripts/play/display_rate.gd`, `docs/features.md`
"Refresh rate that fits the video"): 120 Hz where the frame rate fits 60 or 120 Hz and not 72 Hz, else 72 Hz. The
Picture tab's Refresh rate has Match the video (the default), 72 Hz and 120 Hz.

Why 120 Hz and never 90 Hz: at 90 and at 120 Hz the player drew every second frame in the room it was measured in,
and SteamVR reprojected the rest. A video at 30 or 60 fps is even at 60 pictures a second as well as at 120; at 45
it is not. 24 fps film stays at 72 Hz, where it was even already and where the rooms hold the full rate.

Why only as a video opens or closes: each change costs the black picture. With no video playing the rate goes back to
72 Hz, because 120 Hz costs power and the rooms do not hold it. A pause is not a close: the rate stays.

Not known: the power cost of 120 Hz (the Open list), and whether the half rate comes from the rooms' cost or from
SteamVR's own policy.

Rejected: `vrpreferences.json` (one rate for the whole program: 120 Hz would make 24 fps film uneven at the half
rate, and costs power for nothing); `XR_FB_display_refresh_rate` (SteamVR only reports the rate through it).

Would change if: the rooms hold 90 Hz (then 90 Hz for 30 fps is cheaper than 120), SteamVR adds 75 or 100 Hz (25
and 50 fps, which fit nothing now), or the black picture at a change proves worse than the judder it removes.

## D36. What the decoder refuses goes to software, by measured limits; faults are told from damage (2026-12-07)

Seven follow-ups of the decoder work, measured on the headset (SteamOS 0.5.11; `spikes/08-decoder-followups/
RESULTS.md`; engine branch `frame/decoder-followups`).

- **Interlaced and 10-bit H.264 go to software.** The hardware decoder refuses every H.264 stream that allows field
  pictures ("unsupported content", also when its pictures are whole frames) and every H.264 stream above 8 bits
  ("unsupported stream"). The first showed nothing; the second ended in the hang check after 5 s, three times over.
- **One software limit for every codec, by the frame rate.** A frame up to 3840 x 2176 at a pixel rate up to
  3840 x 2160 at 30 fps (2560 x 1440 at 60). Pictures that swscale converts (not 4:2:0 at 8 or 10 bits): up to
  2560 x 1440 at a pixel rate up to 1920 x 1088 at 60. Before: 1920 x 1088 for all but AV1, an estimate. H.264 (8 and
  10-bit) and VP9 kept up at these sizes with three busy loops beside the player; HEVC at 4K60 did not, and 4:2:2
  at 4K did not start.
- **A run of error buffers is not a fault on H.264 and HEVC.** Damaged streams gave 70 to 190 error buffers in a
  row and played on from the next clean keyframe, where there was one. A rule that ends the session would stop
  films that play through today, and neither codec has shown a session fault. The run is noted in the log only.
- **Hardware VP9 is tried again.** A run of errors ends that session (D13's rule); the next VP9 video goes to the
  hardware. Only a decoder that stopped answering is counted, and two such sessions turn hardware VP9 off for the
  run. Before, one fault of either kind did, so one bad start in 25 cost every later 4K VP9 video until a restart.
- **The device opens on the decoder's worker.** The second the decoder needs between a close and an open was spent
  on the main thread, which stopped the picture in the headset. The film starts as late as before.
- **The deinterlacer goes by the decoder's pictures** before the container's field order, which writers fill in
  two ways (`tb` from FFmpeg's tools means top field first).

Not judged in VR: 4K in software with a room drawn, and real files at higher bit rates. Not tested: H.264 with
separate field pictures (PAFF; the same flag, so the same way).

Rejected: a count of error buffers that ends an H.264 or HEVC session; clamping the buffer count in the stream
header (it would break a stream that uses what it declares); keeping hardware VP9 off after any fault.

Would change if: 4K in software drops frames in VR (then the limit comes down to what holds), or a session fault
shows on H.264 or HEVC that damage does not explain.

## Open

- Quad layer for flat video vs. drawing in the projection layer: sharpness and bandwidth comparison (spike 03-layer).
- 120 Hz panel mode vs. 72 Hz: power cost for video.
- Subtitle rendering (libass and PGS/VobSub → quad layer), environments: not started. Ambisonic audio: D23.
