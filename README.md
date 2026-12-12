# FrameCine

A free VR video player for the Steam Frame, cinema first: your films on a big screen in a real room, with
spatial sound. It plays files on the headset and on your PC or NAS, flat or 3D, and 180 and 360 video too.

[![Latest release](https://img.shields.io/github/v/release/stringandstickytape/FrameCine?style=flat&label=release)](https://github.com/stringandstickytape/FrameCine/releases/latest)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue?style=flat)](LICENSE)

<p align="center">
  <a href="https://stringandstickytape.github.io/FrameCine/frame-control.html"><img src="docs/images/install-frame-control.svg" alt="Install with Frame Control" width="260"></a>
  <!-- FrameDrop's install link names a GitHub download after the storage address's ID, not the file, and refuses it
       (tested 2026-11-10). Back once FrameDrop is fixed:
  <a href="https://framedropvr.com/install?manifest=https%3A%2F%2Fgithub.com%2Fstringandstickytape%2FFrameCine%2Freleases%2Flatest%2Fdownload%2Finstall-manifest.json"><img src="docs/images/install-framedrop.svg" alt="Install with FrameDrop" width="260"></a>
  -->
</p>

> **Optional AI services are off by default.** Voice typing runs on the headset after the speech
> model downloads. The companion can contact Anthropic and OpenAI directly using your API keys.
> Optional preparation sends programme audio and subtitles to Google Gemini. A separate paired
> assistant can receive voice clips. Review **System → Privacy** and [what gets shared](#privacy)
> before enabling these services. Menu translations were made with AI.

## What it does

- **Rooms to watch in.** Cinemas from several eras, a screening room, a drive-in, a planetarium, a home theatre,
  outdoor terraces and stranger places, or your own room through the cameras. The room's light follows the film.
- **Sound that stays put.** Spatial audio on by default: the sound comes from the screen and the room's speakers,
  and stays there when you turn your head. Each room sounds like itself (its echo can be turned down).
- **Every kind of video.** Flat, side-by-side and top-bottom 3D, 180 and 360 (also fisheye and dual fisheye),
  HEVC up to 8K and 10-bit HDR in hardware, MKV, MP4, TS, AVI and WebM, with subtitles, chapters,
  resume, playlists and live streams.
- **Your library where it is.** Files on the headset, shares on your PC or NAS (SMB), and media servers on your
  network (UPnP/DLNA). Local playback works offline.
- **Your PC's windows in the headset** (optional): a small Windows app sends a window or a whole screen to the
  headset, and a mouse and keyboard paired with the headset use it.
- **Updates itself** from this page's releases, and asks before it installs one.

## Install

You need a Steam Frame and, once, a PC on the same network.

1. **On the headset:** Steam Settings > System > turn on **Developer Mode**.
2. **On the PC:** install [Frame Control](https://github.com/saphid/frame-control) (Windows, macOS, Linux; open
   source) or [FrameDrop](https://framedropvr.com/) (Windows), start it, and pair the headset with it (on the
   headset: Settings > Developer > **Pair new host**).
3. **Press the button above** on the PC (Frame Control asks before it installs), or download
   `framecine-<version>-arm64.zip` from the [latest release](https://github.com/stringandstickytape/FrameCine/releases/latest)
   and drop it on Frame Control or FrameDrop.
   > **FrameDrop:** its one-click install links can't download from GitHub at the moment (it names the download
   > after GitHub's storage ID instead of the file, then refuses it), so it has no button here yet. Dropping the
   > downloaded zip on FrameDrop is the way meanwhile.
4. **On the headset:** FrameCine is in the Steam library under **Non-Steam**. The first start shows a short
   introduction covering eye calibration and the controls. Press **Start** to watch a local film, even offline.
   The one-time speech model download for voice typing can finish in the background.
   The journeys' scenery (about 330 MB) also downloads once, in the background; the journeys open when it is in.

After that it updates itself; the PC program isn't needed again. [docs/install.md](docs/install.md) has the details,
installing over ssh, how updates work, and how to uninstall.

### Your PC's windows in the headset (optional)

Download `framecine-pc-<version>-windows-x64.zip` from the [latest release](https://github.com/stringandstickytape/FrameCine/releases/latest),
unzip it and run `pc-windows.exe`. It sits in the tray and pairs with the headset once; then choose a window or a
screen from the headset's menu. [docs/install.md](docs/install.md#pc-windows-your-pcs-windows-in-the-headset) has
the pairing, privacy and how to stop it.

## Privacy

**System → Privacy** shows the services turned on, paired PCs and assistants, and the
provider selected for each companion task. The panel shows configuration. It does not track individual requests.
To remove a pairing, use **Forget** under the service. The phone remote and file sharing
use a link with a code, so individual phones do not appear in the paired list.

| Feature | What leaves the headset |
|---|---|
| Local playback and dictation | Playback, scene bookmarks, watch history and speech recognition run locally. Dictated text goes to its destination, which could be a web page, PC or assistant. [Temporary viewing](docs/library.md#temporary-viewing) keeps new history and bookmarks out of your profile. |
| [Companion](docs/companion.md) | The selected providers can receive programme details, subtitle text, notes, transcribed questions and conversation history for comments and notes. Lookups can send questions to OpenAI for web search. Suggestions can include library titles by default. You can disable title sharing, whole-script access and preparation separately. API calls can cost money. |
| [Listen first](docs/companion-prepare.md) | Google Gemini receives programme sound and subtitle text. Prepared scripts are cached locally and may be saved beside the video. |
| [Paired assistant](docs/assistant.md) | Paired software can read playback state and folder information, receive voice clips or transcripts, and send them on to its own providers. Additional controls require separate permissions. |
| [PC windows](docs/pc-windows.md) | Window previews, streams and system sound come from the PC. Input goes to that PC. Use [view only](pc/README.md#sharing-controls) to block it. |
| [File sharing](docs/share.md) and [phone remote](docs/remote.md) | Devices with the link on the local network can use the enabled service over HTTP. Sharing allows downloads, uploads and screenshots. The remote can browse and control playback. Use a trusted network. |
| Downloads and network playback | Updates normally contact GitHub. Asset packs, speech models and other optional downloads contact their respective hosts. A server you browse or play from receives your requests. |

## Documentation

| Page | What |
|---|---|
| [`docs/install.md`](docs/install.md) | Installing, updating, uninstalling; the PC windows app |
| [`docs/USAGE.md`](docs/USAGE.md) | Every setting, the controls, command-line flags, the PC tools |
| [`docs/features.md`](docs/features.md) | The playback features, one section each |
| [`docs/improvement-plan.md`](docs/improvement-plan.md) | Proposed improvements and how to check them |
| [`docs/environments.md`](docs/environments.md) | The rooms |
| [`docs/assistant.md`](docs/assistant.md) | The optional AI assistant link (off by default) |

## For developers

The player is a project for our fork of the Godot engine (OpenXR, hardware video decode through V4L2, FFmpeg for
containers and audio). [`docs/dev/architecture.md`](docs/dev/architecture.md) has the stack, the constraints, the
repository's layout and the results behind each part; [`docs/BUILD.md`](docs/BUILD.md) builds the engine;
[`docs/packaging.md`](docs/packaging.md) makes a release; [`docs/dev/README.md`](docs/dev/README.md) has the tools
for working on the app in the headset; [`app/README.md`](app/README.md) the app's structure and its tests.

## Licences

- The controller models in `app/models/controllers/` are derived from Valve Corporation's Steam Frame controller CAD
  and are under their own licence, CC BY-NC-SA 4.0 (non-commercial, share-alike; no endorsement by Valve implied):
  see `app/models/controllers/LICENSE-controller.md`. The rest of the repository is not covered by it.
- The room textures in `app/materials/` are CC0 1.0 (public domain), from Poly Haven and ambientCG: each one's source
  and author are in `app/materials/CREDITS.md` (`docs/materials.md`).
- FFmpeg and libsmb2 are linked statically under the LGPL-2.1, and dav1d (AV1) under the BSD-2-Clause licence: see
  `docs/BUILD.md` and `docs/packaging.md`.
- Everything else in this repository is MIT (`LICENSE`).
