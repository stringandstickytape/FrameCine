# UI design: the pane

## Revision 3 (2026-11-06): the tablet

Status: current. The menu is on the tablet (`ui/tablet.gd`): a landscape panel below and in front of the eyes,
tilted up towards them, placed from the head's heading when the menu button opens it and then fixed in the room.
Its top pane has a small header line (the chapter; the clock, time left and end, battery, low controllers,
Listening), the title, the time (LIVE, the trick play speed) and the time bar with chapter ticks and the seek bar's
picture, and under them a band: the transport as icons on the left (previous, -10 s, play / pause, stop, +10 s, next, 4x
and 8x held) and the picture's switches on the right (Steady detail, Smooth banding); the menu's panel reaches up
over the gap into the band, so they are its own buttons. The main pane has the tabs as a rail down the left (in a scroll of its own, for larger text) with each tab's places or sections beside it, the section
picked filling the rest, and the footer. It all fits the main pane's 961 x 463 layout pixels at the default text
size (tests/test_tablet.gd); a keyboard form takes the whole pane, the rail and transport hidden meanwhile. The front
panel below (Revision 2) is gone (the user, 2026-11-06): its size, distance and head follow (`[pane] scale`,
`distance`, `world_locked`, System's Size, Distance and Follow my head) and the switch between the two (`[pane]
tablet`, System's Tablet menu) went with it. Revision 2 stays below for its reasons.

### Returning to a session

The tablet opens on **Source → Home**. Choose **Last folder** to return to the most recent local
folder. Visiting a test pattern, PC or network source leaves that shortcut intact. An unplugged
drive drops out of Home. If you reconnect the drive at the same path, Home can show it again.
See [resume and episode behaviour](features.md#7-resume-per-file).

Selecting a settings tab brings back its last section, or its first available section if the saved
one is unavailable. [Scroll positions](../app/ui/scroll_memory.gd) are separate for each section
and each folder and view combination. The player stores up to 64 offsets under hashed keys. It waits
for the listing and layout before scrolling. Navigating away cancels the pending restore.

Moving an agent window or PC pane saves its width, position and orientation relative to the viewer's
level heading. Reopening it after a restart uses the new seat as the origin. Unknown or invalid
placements use the usual defaults. **Reset layout** clears the saved placements. The player
never opens a terminal or PC stream just to restore its position.

### Quick playback controls

Pick **Quick**, just below **Source**, to keep the current film in view while adjusting playback.
Use the usual transport and timeline above the card. The first row controls volume and screen width.
Rooms that set their own screen size explain why the width slider is unavailable. Choose a speed
directly, or select **Audio track**, **Subtitles** or **Room** to expand a list under the controls.
Select the same button to collapse the list. Select **Off** in the subtitle list to hide captions.
The rail keeps the full Picture, Sound, Subtitles and Room settings available.

The card uses the same player and room controls as those tabs. When the media changes, the list
closes so a track number from one film cannot select a track in the next. The rail positions Quick
second while preserving the numeric IDs that existing commands use.

### Skip intros and recaps

Open **Quick → Playback** during an opening or recap and press **Skip intro** or **Skip recap**.
The seek keeps the current play or pause state. During credits, **Play next** opens the next item
in the queue, even with continuous play off. It disappears at the end of the marked credits, so
a later bonus scene plays normally. There is no wrap from the last item. A brief reminder appears
once per kind when watching with the tablet closed, subject to cinema mode. All three actions are optional.

For a seekable video, open **Skip markers** and choose **Intro**, **Recap** or **Credits**. Pause
and scrub to each boundary, press **Set start here** or **Set end here**, then **Save**. You can
change just one boundary of a suggestion. New credits run to the end of the video unless you set
an earlier end. **Reset** discards a draft first. With no draft it removes the saved edit or
suppression and brings back any suggestion. **Disable marker** hides that kind for this file.
Edits follow the same per-file key as resume positions. A saved range takes priority when it
overlaps a suggested range.

Chapter names such as “Opening credits”, “OP”, “Previously on …” and “End credits” supply the
initial times. Without an intro marker, **Compare local subtitles** tries a neighbouring episode
in the queue with matching folder, series prefix and season and consecutive S01E02-style numbers.
It checks same-basename .srt or .vtt files up to 512 KiB each, looking for at least four distinct
matching lines spanning 15 seconds in the first five minutes. Timing can shift between episodes.
This experiment works best with subtitled theme songs or recurring narration. It can miss
instrumental openings and mistake repeated dialogue for an intro. The suggestion lasts for this
opening of the file. Nothing is uploaded. To keep the times, set a boundary and save.

### Scene bookmarks

In **Quick → Bookmarks**, press **Bookmark here** during playback or on a paused frame.
The button becomes available once the first frame arrives or a seek settles. Pick a thumbnail or timestamp
to return to that moment. Playback stays paused if you were paused. The list belongs to the open
video and shows five moments at a time, in playback order. **Note** opens the tablet keyboard for
an optional note of up to 120 characters. Press **Done** or **Save** to keep it. To remove a mark,
press **Delete** and confirm within four seconds.

For 180°, 360° and fisheye video, face the scene before opening the tablet. The bookmark remembers
that direction even if you look down at the controls. The thumbnail shows the corresponding view
through the video's projection. Returning to the moment brings the subject to the direction you
faced when opening the tablet. Head tracking, grip adjustments and saved horizon correction stay
intact. Use recenter screen to clear this temporary alignment. In flat mode only the time changes.

Each video's timestamps, small JPEG previews, notes and viewing directions stay together under
`user://bookmarks/`, keyed like resume positions. The local recovery backup can contain the previous
version after an edit or deletion. Test runs with `--no-save` keep changes in memory.

### Compare picture settings

In the **Picture** tab, open **Picture** or **HDR** and hold **Hold for original**. Use the laser,
touch or mouse, or focus the button with the stick and hold the trigger. With the tablet closed,
hold the backslash key on a desktop. Release to see the current adjustments again. The comparison
works while playing or paused. It leaves saved values and Undo history untouched.

The original view skips brightness, contrast, saturation, gamma, dark-scene lift, sharpening, Smooth
banding, Steady detail, film grain and gate weave. It still decodes the source's black and white
levels, colour space and HDR transfer function. For HDR, it uses 203 nits as reference white and
bypasses exposure, target brightness and tone mapping. Brighter highlights can clip during the hold.
Projection, stereo alignment and room presentation stay in place. Changing files, closing the
tablet or losing focus ends the comparison.

### Reduce motion and flashes

Choose **System → Accessibility → Reduce motion and flashes** to stay at the
current point in a journey. The setting persists across launches. You can
change rooms or adjust their settings while the override is on.

The player holds the screen in place, pauses automatic era changes, hides
visualisers and reduces animated seat, tablet and television transitions.
It suppresses lightning, reactive room flashes and projector weave. Switch
it off to resume with your current choices.

**The film itself can still flash or move.** Some room animations and custom
shaders may also continue.

### Output calibration

In **Sound → Level and timing**, pick **Auto**, **Headset speakers**, **Wired**,
**Bluetooth** or **PC audio**. The heading shows which calibration is active.
Auto follows the default Linux sound output, including USB headphones and the
headphone jack. If detection is unavailable, select the output yourself.
Choosing a calibration keeps the current audio route. Connecting PC audio
temporarily selects its calibration and disconnecting restores the local one.

Set volume, bass and treble per output. **Calibrate** plays the flash and beep
card. Adjust **A/V offset** at each refresh rate you use. Negative values delay
the picture for slow headphones. Previously saved per-rate corrections still
work until replaced for that output. Live PC delay stays separate.

Head measurements, spatial tuning and measured EQ also follow the output.
These require the spatial renderer. The PC stream carries stereo with volume
and tone adjustments. All Bluetooth devices share one calibration.

### Dialogue mode

Choose **Sound → Night mode → Dialogue mode** for speech that is hard to follow.
The player evens out quiet and loud scenes, raises the centre channel when present,
and reduces echo when spatial sound is active. The panel shows the active settings.
On stereo material the player can level the track but cannot isolate a voice from
other sounds in the same channels.

Switch off **Dialogue mode** to return to the manual mix. Volume, output device
and speaker placement stay as you set them. The sound can take about a second to
change while the player finishes the audio already in its queue.

### Sync subtitles

Select a subtitle track, then open **Subtitles → Look and timing → Sync subtitles**.

1. Tap **Spoken now** as you hear the first word of the line shown. Repeat for at least
   three different lines. **Undo last mark** removes a bad tap.
2. If a line disappears too soon, select **Hold line** while it is visible. If it arrives
   late, hold it and use **Replay line** to start five seconds before its expected time.
   You can also seek manually while holding a line. Tap **Spoken now** to mark and release it.
3. For a steady error, leave **Correct drift** off. If the error changes over the film,
   include lines near the beginning and end, at least a minute apart, and enable **Correct drift**.
4. Select **Preview timing** and watch. **Undo preview** restores the previous timing and keeps
   your marks. **Save timing** remembers the correction for this film and track.

**Cancel sync**, switching track or opening another file discards unsaved work. A manual
delay replaces a saved correction with a constant delay. **Reset delay** clears both.
The second track shares the primary track's timing. Picture subtitles show a time in
the wizard, so you can identify the line on the picture itself.

### Original bitmap positions

For a flat film, open **Subtitles → Look and timing → Original bitmap positions** to keep
picture subtitles such as signs over the objects they label. Each eye sees the artwork from
its own half of a stereo film. Cropping, zooming or panning can move a caption out of view.
Switch the option off to bring picture subtitles back into the adjustable band.

The band is the default and always carries text, including a second language. Its size,
position and depth controls affect only the band. Viewing profiles remember the choice.
Spherical videos always use the band.

### Spherical subtitle placement

While watching a 180°, 360° or fisheye video, open **Subtitles → Look and timing**.

- **Original heading** is the default. Captions stay at the original screen heading as you turn.
  Recentring the screen also moves the captions.
- **Gentle follow** moves captions smoothly with your head and ignores small movements.
- **After a large turn** keeps the text still through brief glances. Once you turn far enough
  and stay there for 0.15 seconds, it catches up smoothly and settles again.

Both moving modes keep the text level when you tilt your head sideways. After a gap, the next
line appears in your current view. A second track moves with the first. The choice is remembered
and saved with viewing profiles. Flat video keeps its separate placement and offset settings.

### Viewing profiles

Open **Room → Profiles**, select a name to preview its settings and press **Use profile** to
apply them. **Restore previous setup** returns to the setup you had just before the last switch.
That one step is available until you use it, apply another profile or close the app.

Try **Film night** for the cinema screen and spatial sound, **TV** for a smaller screen with
clearer dialogue, or **Bedtime** for lying down with night mode and larger subtitles. **Music**
keeps the screen small and the surroundings quiet. **Documentary** combines a wider screen with
subtitles and a dialogue boost. **VR180** pairs spatial sound with a dark room. Select the right
projection for the video separately. All six starters keep your volume and language choices.

Adjust the normal controls, then choose **Save as new profile** and enter a name. A saved profile
includes the room, seat, lighting, screen size and placement, subtitle appearance, language
choices, volume, sound mix and picture settings. Check the volume in the preview before switching.
Select **Update from current** and confirm to replace a profile. **Reset profile** restores a
starter. **Delete** removes a profile you named. Neither action changes the current setup.

These settings take effect like manual adjustments and use the usual settings file. A seated
cinema still positions its own screen. Lying down uses your current head angle. Always-on subtitles
take precedence. Profiles leave headset calibration, A/V sync and per-video projection alone.
When spatial sound needs a new audio stream, a seekable video reopens at the current position.
On a live stream the change can wait until the next open.

### Series languages

Open **Subtitles → Series languages** while watching an episode. Check the series title
and choose the original audio language and a subtitle language from the tagged tracks.
For example, choose Japanese audio and French subtitles for one series, then **Off** for
captions on another. **Default** follows the file's own choice. **Save for series** applies
the choice immediately and remembers the language codes across episodes. Ordinary track
changes while that rule is active last for the current viewing. **Forget series languages**
restores the inherited choice. Always-on accessibility captions still take priority.

The player recognises names such as `City Lights S01E03` and `City Lights 1x03`.
It groups seasons within the same series folder. Files without a title prefix inside
`Season 1`, `Series 1`, `S01` or `Specials` use the parent folder's name. Two shows
in one folder can have different choices, and a copy elsewhere has its own settings.
Use the folder controls for a collection without episode numbers or season folders.

### Folder preferences

Open a local or SMB video, set the playback controls as you like them, then open
**Picture → Folder preferences**. Choose **Speed**, **Languages**, **Room**, **Play on** or
**Picture**. **Save for folder** remembers just that group for this folder and its subfolders.
**Save for file** makes an exception for this video. Repeat for any other groups you want.
Projection has its own controls under **Picture → Mode** and keeps its existing file and sidecar rules.

Each group uses the file's setting first, then the nearest folder with a setting for that group,
then your usual settings. Languages also check the series after the file and before the
folder. For example, save Japanese audio with French subtitles for a series,
1.25× speed for its extras folder, and normal speed for one interview in that folder. The interview
still gets the series' language choices. The player matches languages to the available tracks in
each file. **Languages** includes the subtitles switch and forced subtitles. Always-on captions
still take priority. **Picture** includes Steady detail, the colour controls, sharpening, banding
and HDR tone mapping. The room loads first so its defaults cannot overwrite the picture rule.

The panel shows which rule opened the video, the current value and any change due on the next
open. **Clear file setting** reveals the inherited rule. **Clear folder setting** removes the
displayed folder rule, which can belong to a parent folder. Both ask for confirmation. Saving
and clearing leave the current playback alone. When a rule is active, changes to the controls it
covers last for this open unless you save them. Stopping or opening an unrelated video restores
your usual settings. A missing room leaves the other rules in effect.

### Cinema mode

With a film open, press **Quick → Cinema mode**. This starts or resumes the film and puts away the
tablet, keyboard, terminal, PC panes and picture-in-picture. Connected PC windows stay open with
their sound and input suspended. The overlay, gaze dot and idle controllers disappear. Move a hand
or press a button to wake it. The menu still works. Routine notices and companion remarks stay quiet,
while battery warnings, decoder faults and prompts that need an answer can still appear.

Set **Room → The showing → Cinema mode** to choose the light level, whether to play at normal
speed and whether to mute room sounds. The defaults are 15% light, normal speed and room sounds
on. Pausing or opening the menu brings the lights up. These preferences only affect cinema mode.

Open Quick and press **Cinema mode** again to leave early. Ending the film, stopping it or opening
another film also restores the previous scene. Windows that disconnected stay closed. If you changed
speed during the film, the new speed stays in effect.

### Playback recovery

When a file fails to open, the tablet shows its name and what you can try next. **Technical details**
expands the available format, connection counters and error message. **Browse files** returns to Home.

- Choose **Reconnect** to retry a network file or folder. For a login failure, check the saved account
  and share permissions first.
- Choose **Wait for drive** to reopen the same file when it returns at the same path. Opening something
  else or browsing away cancels the wait.
- If automatic decoder recovery runs out of attempts, **Retry** reopens the film at the last good
  position and preserves whether it was paused.
- After three reported network stalls, choose **Keep playing** to put the suggestion away for the
  rest of this opening. For eligible videos on saved shares and direct LAN links, **Copy to Library**
  saves a separate file under Movies. Playback can continue during the copy. Choose **Play local copy**
  to switch at the current position.

### Playback health

Turn on **System → Views → Playback health** during a video. Put the tablet away, play through
the problem, then reopen the same view. The first readings take a couple of seconds. Pausing keeps
recent findings visible for up to 30 seconds. Seeking, switching audio tracks or changing films
starts a fresh check. Turn the switch off to stop measuring and clear the findings. It starts off
each session.

The view suggests what to try when the network runs dry, the decoder falls behind, drawing the room
takes too long, sound runs out or the decoder reports damaged frames. A dropped frame alone has no
clear cause. **Stats** shows the underlying rates and queue depths. See [how playback health is
measured](dev/stats.md#playback-health) for the thresholds.

### Adaptive room quality

**System → Rendering → Adaptive room quality** starts on. The line below the switch shows the
current level. If the room consistently takes too long to draw during a film, the player first cuts
decorative effects such as projector beams, reflections and rain particles. Under continued load it
simplifies room surfaces and scenery. It brings the detail back first, then the effects.

The film, subtitles, controllers and audio keep their own settings. You can change room preferences
while detail is reduced. Switching adaptation off, changing rooms or ending the film restores the
room with your latest choices. [Rendering thresholds and test procedure](dev/stats.md#adaptive-room-quality)

### Undo everyday changes

Choose **Undo** in the footer after an edit, or open **Quick** to see which change you can undo
next. Each press goes back one step. A slider drag counts once, even in Pinned settings. Dragging
back to the starting value leaves history alone. The tablet keeps up to 24 changes in memory.

You can undo screen placement and size presets, curvature, zoom and horizon adjustments, picture
and HDR sliders and resets, volume, audio timing, speed, night mode, room effects, lighting, seat
nudges and room choices. Undoing a room choice returns to the previous room with its saved settings.
The history covers these tablet controls. Opening a file or switching rooms from outside the tablet
clears it. If another input changed a setting since your edit, Undo skips that edit. Remote and
assistant prompts keep their own actions in the footer.

### Find settings

Choose **Find settings** in the tablet footer. Enter a name with the keyboard and press Search, or hold
**B** while saying the name. While this form is open, the headset transcribes the search locally. Closing
the menu cancels the request. Without a speech model the keyboard still works.

Search matches section and control names in English and the current menu language. A unique best match
opens the corresponding tab and scrolls to the control. When several results tie, choose one from the list.
Search leaves the value alone. For instance, **rain** focuses the Rain option in a room with weather
controls. Elsewhere it opens Environment sound and explains that the room must support rain.
**Dialogue** finds the centre-channel boost, **sharpness** opens Sharpen, **sleep** opens the sleep timer
and **battery** opens System's battery reading and estimated time remaining on a charge.

### Pinned settings

In **Quick**, choose **Pinned settings → Add a setting**. Pick a tab and select a control.
The new slider, switch or group of choices updates the same setting as the original. Use **Edit pins**
to move controls up or down and remove them. Choose **Done** to return to the controls. The app saves
the order in `[pane] pins` with the other tablet preferences.

The picker offers available controls. Connection and sharing settings stay beside their access notices.
A room-specific pin belongs to that room. If it becomes unavailable, its place is kept until the viewer
returns or removes the pin.

### Room gallery

Open **Room → Gallery** to see each room from its usual seat. Select a card and drag **Look around**
to turn through a full circle. **Cancel** takes you back to the same place in the list. **Enter room**
switches rooms with the current film. **Room → Environment** still switches directly.
Passthrough and personal rooms use a room icon and skip the panorama. The gallery never photographs
a viewer's space or uses their media to make a thumbnail.

Open **Filters** to combine experiences. **Moving** and **Music**, for example, find journeys
with a musical instrument. **Clear** restores the full list. **Room → Current** shows who built
the active room. Gallery keeps filters while you browse other tabs, until you close the app.

**Measured power** limits results to rooms at or below the selected wattage. Cards show the
latest average of three battery readings taken 20 seconds apart while playing video in the same
room on this device. It measures the entire device. The film, volume and display settings also
affect the readings. Compare similar playback conditions. A missing gauge, charging, test patterns
and battery forecasts cannot supply measurements. Without qualifying readings, clear this filter
to see the unmeasured rooms again.

When adding rooms, check [experience tags](../app/scripts/env/env_library.gd). Cosy, Dark and
other mood tags use categories and curated exceptions. Period rooms use a year suffix. Music
comes from the music system and Reclining from the seating model or the Planetarium scene.

![The tablet's Gallery showing Cinema, Bookshop loft, Bernina Line and Bathysphere](shots/room-gallery.png)

The [gallery](../app/ui/room_gallery.gd) creates buttons for visible rows plus a row on either side.
It requests at most one image per frame. The Library image worker decodes the packaged 384 × 216 JPEGs
without rewriting them into the poster cache. It retains at most 18 gallery textures. Leaving the
section releases its buttons and cancels queued work. A late reply can only fill a card for the same room.

The [preview](../app/ui/room_preview.gd) requests a single strip of four square views on demand and
keeps at most two panoramas in memory. The [shader](../app/shaders/room_panorama.gdshader) projects
the front, right, rear and left faces into a 90° view. This is a silent snapshot at the default seat.
Looking around has no effect on the running environment, audio, seat or playback position.

![Cinema preview with the view turned 60 degrees to the left](shots/room-preview.png)

Regenerate shipped images from the repository root with the Linux playback engine in `$GODOT`.
The [renderer](../app/tools/room_cards.gd) uses the same viewport, lighting and stand-in screen
as the room render tests. It follows the default seat height and forward shift. For journeys it
turns towards a window, and for exhibit rooms it faces the display. It runs outside the player.

```sh
xvfb-run -a "$GODOT" --xr-mode off --audio-driver Dummy --path app --script res://tools/room_cards.gd
ROOM_PANORAMAS=1 xvfb-run -a "$GODOT" --xr-mode off --audio-driver Dummy --path app --script res://tools/room_cards.gd
```

Append `-- cinema bathysphere` to select rooms. Set `ROOM_CARDS` to a scratch output folder for review
or `ROOM_CARDS_SKIP=1` to generate missing images only. Commit the JPEGs in `app/ui/room_cards`
and `app/ui/room_panoramas` with the room change. The normal package includes them and omits the render tool.

To measure the cold opening while playing a generated clip, run the following from the same directory.
The test also checks all the shipped JPEGs when `GALLERY_AUDIT=1`. The timing covers the Room tab,
switching to Gallery, the time until the Cinema image is assigned, and the longest interval between
process frames in the sample. These measurements depend on the renderer, storage and hardware.

```sh
work=$(mktemp -d)
ffmpeg -v error -f lavfi -i testsrc2=size=640x360:rate=24 -t 120 -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$work/movie.mp4"
GALLERY_CLIP="$work/movie.mp4" GALLERY_AUDIT=1 xvfb-run -a "$GODOT" --resolution 640x360 --disable-vsync \
  --xr-mode off --audio-driver Dummy --path app --script res://tests/test_room_gallery.gd -- --no-save
```

## Revision 2 (2026-10-31): a front panel

Status: replaced by Revision 3. It replaces the hand-held pane below (decision D11 in `decisions.md`). The headset run on
2026-10-31 showed that the pane on the left controller, with its glance state and the hand-position rules, is not
usable. One controller must be enough.

**The object.** The same pane (the same 740 × 600 px contents, halo, tokens and fades), now a standard panel in
front of the headset. By default it is 38 × 31 cm at 0.6 m from the eyes (about 35° wide). The headset run gave these
values: at 0.9 m the docked pane was not readable, and at 0.6 m with `[pane] scale` 1.4 it was "better, maybe a little
bigger". Thus the defaults are 0.6 m and scale 1.6 (1.0 is the theme's 24 cm).

**Opening and closing.** The menu button on either controller opens the panel. The panel appears about 0.6 m in front
of the head, at eye height, and faces the head. Its position comes from the direction of the head at that moment.
A short press of the menu button closes the panel.

**Always level.** The top edge of the panel is always horizontal (world up). The panel does not roll with the head,
also when you look up or down. Only when the head looks nearly straight up or down (more than about 64°, for example
when you lie back and look at the ceiling) the panel uses the up direction of the head, so it appears above you, the
correct way up for your face.

**Recentre.** Hold the menu button for 0.6 s while the panel is open. The panel moves to the front of the head again.

**World-locked.** After the panel opens, it stays at its position in the world. It does not follow the head and it
does not move. For persons who prefer a panel that follows the head, set `[pane] world_locked = false` (System,
Panel, "Follow my head"). Then the panel stays still until the head turns about 25° away from it, and it then moves
smoothly back to the front of the head.

**The pointer.** The controller whose menu button opened the panel is the pointer. If you then push the menu button
on the other controller, the panel closes. When you open the panel again with that controller, it becomes the
pointer. The laser of the pointer shows only while it points at the panel. The trigger clicks. The stick scrolls the
list below the laser. If a slider is below the laser, the stick moves the slider (up or right increases the value).
When the laser is not on the panel, the stick of the pointer moves a focus highlight and the trigger activates the
focused control, so you do not have to aim. The other controller keeps its usual functions (trigger: play / pause,
stick: seek and distance, grip: move the screen). The position of the other controller has no effect. If the pointer
controller has no tracking and the other controller has tracking, the other controller becomes the pointer.

**At launch** the panel is open in front of you, and the right controller is the pointer (the left controller if
Left-handed is set). `--no-ui` starts with the panel closed.

**The header** has the clock, the time left with the end time, and the headset battery, where the glance state had
them. When a controller battery is low, or push-to-talk is recording, the header shows that too. The info overlay
(`--overlay`, the left stick click) gives the quick look while the panel is closed.

**Readability.** With the defaults (38 cm at 0.6 m), the 740 px panel gives about 21 px per degree, which is about
the same as the display (about 20 px per degree): one panel pixel for each display pixel. Thus 15 px body text is
about 0.7°, 11 px labels are about 0.5°, and 40 px rows are about 1.9°. This is less than the targets in "Numbers"
below (body text about 1°, targets not less than about 2.5°), but it is the size that read well in the headset, and
it is two times the angle of the docked pane at 0.9 m. The pixel size stays the same. For larger text, increase
`scale` (the text gets larger and slightly softer) or decrease `distance`.

**Settings** (`[pane]` in `user://settings.cfg`, and System, Panel):

| Key | Default | Meaning |
|---|---|---|
| `distance` | 0.6 | metres from the eyes when the panel opens or recentres (0.4 to 3.0) |
| `scale` | 1.6 | size multiplier: 1.0 is the theme's 24 cm wide, 1.6 is 38 cm (times Accessibility, Larger panel) |
| `recentre_hold` | 0.6 | seconds to hold the menu button for a recentre |
| `world_locked` | true | false: the panel follows the head with a lazy catch-up |

**Help lines.** The user found many controls unclear. Under each control whose name does not say what it does, the
panel shows one short line in plain words, in the muted label style of the theme (no new colour or font). Examples:
"Gate weave": "Adds the small sideways wobble of film in an old projector."; "Dialogue boost": "Makes voices louder.
Only for 5.1 sound and more." Under a slider the line is the text only. Under a row of buttons the line starts with
the button's name. A line shows and hides with its control. The lines do not wrap, so each text must fit one line of
the panel (about 80 characters with the name; `tests/test_pane.gd` checks). The texts are in `app/ui/help_texts.gd`,
one dictionary for each tab, keyed by the visible name of the control. The Picture and Sound tabs have their texts
now. The Files, Subtitles, Room and System tabs get theirs when the user names what is unclear. Later, if the lines
take too much space: a smaller "HelpLabel" theme variation (made by `tools/make_pane_theme.gd`), or a System
setting to hide them.

**Curvature** (Picture tab) is 0 to 100 %, not a radius. 100 % is a radius equal to the screen distance (the screen
wraps evenly around the viewer); the radius is never smaller than the distance, and it follows the distance so the
percentage stays (`docs/features.md`, #31).

**Removed** (the text below the line is the history of these): the attachment to the left controller, the hidden /
glance / open states, the reading pose with its 45° / 55° cones and hysteresis, the freeze while pointed at, the
slide from the dock to the hand, the "Docked" tag and the difference between docked and not docked (the panel is
always what "docked" was), and the `[pane] dock_distance` and `glance_opacity` settings. The controller labels did
not depend on the hand-held pane. On the headset's controller profile, the left view button is now a menu button,
and the info overlay moves to the left stick click.

**Tests.** `tests/test_pane.gd` checks the front pose (level, looking down, lying back), the head follow and the
menu button's press, hold and release. `--ui-test` opens and closes the panel with either controller's menu button,
recentres it with a hold, turns the head (world-locked), lies back, and checks the head follow and the slider nudge.

---

## History: the hand-held pane (superseded by Revision 2)

Everything from here to the end describes the first design, which was built, tried in the headset and replaced. The
tabs, the contents of the pane, the style, the tokens and the theming still apply. The object, its states, the
reading pose, the freeze and the dock do not.

Status: approved 2026-10-31, until it is coded and we change our minds. Mockups (private canvas, four frames):
https://claude.ai/artifact/FYDVQ4ardGLY2ZDvJezChP

The app launches straight into the selected environment. There is no main menu. The whole interface is one object,
the pane, carried by the left controller and operated by the right. Everything below is that object.

## Principles

1. **Intuitive first, stylish second.** The thing you hold is the menu, the other hand is the pointer. Nothing to learn.
2. **Nothing moves under the pointer.** Targets are still while you aim at them (see Freeze).
3. **It is a normal application inside.** Tabs, lists, sliders, buttons. No spatial gimmicks for choosing files.
4. **Quiet hardware, slightly sci-fi.** A lit pane, not a tablet, not a hologram. Matte, opaque, one accent.
5. **Themed from one token set.** No colour or font is ever written inline in menu code.
6. **The screen is for the film.** The pane never covers it unless you hold the pane up in front of it yourself.
7. **No trademarks** anywhere in the interface.

## The object

A borderless near-black pane, about 24 cm wide and 20 cm tall, with a faint lit edge and a soft halo. No bezel, no
thickness, no frame. It floats about 15 cm above the left controller's grip pose, tilted toward the face, and is never
closer than 0.5 m to the eyes, because focusing nearer than that for a minute hurts on this headset.

It has three states.

| State | When | Shows |
|---|---|---|
| Hidden | left controller down or out of view | nothing; the controller model only |
| Glance | raised into a reading pose, not pointed at | time, time left and end time, battery, film name, a thin progress line; nothing clickable; pane at reduced opacity |
| Open | raised and the right laser is on it, or docked | the full interface |

**Reading pose:** the controller is above about chest height, inside the view, and its face points within about 40° of
the head. Enter and leave thresholds differ (hysteresis) so it does not flicker at the boundary. Fade in and out over
150 ms. The pane follows the grip pose with light smoothing so it feels held, not welded.

**Freeze while pointed at:** the moment the right laser enters the pane, the pane stops following the left hand and
holds its world pose. It stays frozen until the laser has been off it for about 0.5 s, or the left hand moves more than
a few centimetres, then eases back to the hand over 150 ms. The same rule applies while a stick is scrolling it. Only the
glance state follows the hand freely. This is the rule that makes the pane usable: a hand-held panel with moving targets
is unusable.

**Dock:** the menu button pins the pane in world space, about 0.9 m ahead and slightly below eye level, facing the head,
with a small "Docked" tag in its corner. Docked, the right stick moves a focus highlight and the trigger activates it,
so you never need to aim. This is the lying-down mode. Press menu again to hide it. At launch the pane starts docked in
front of you; raising the left controller into the reading pose takes it into the hand (a short slide from the dock to
the hand, never toward the face).

## The pointer

The right controller's laser appears only while it is aimed at the pane, white with a dot at the hit point. Hover gives a
highlight and one haptic tick. Trigger clicks. Either stick scrolls the list under the laser. Poking the pane with the
controller's tip also clicks, because people will try it. Left-handed swap is a setting.

While the pane is hidden the controllers keep their direct bindings as today: trigger play/pause, stick seek, grip
moves the screen, A/B next/previous.

## Inside the pane

Top to bottom:

1. **Header:** "Now playing" label, the film's title, and the time as `0:42:17 / 2:06:33` in tabular numerals.
2. **Seek bar:** a 2 px track, the played part in the accent, chapter ticks, a 12 px knob. Later: thumbnails above it.
3. **Transport:** previous, −10 s, play/pause (ringed, 52 px), +10 s, next. 44 px targets.
4. **Tabs:** Files, Picture, Sound, Subtitles, Room, System. Uppercase, letter-spaced, accent underline on the active tab.
5. **Body:** the tab's content.
6. **Footer:** one line of context, for example the mode guess and its reason, and the item count.

| Tab | Holds |
|---|---|
| Files | the existing browser: places column (device, SD card, saved shares, test patterns), breadcrumb, list rows with name, duration, resume marker and a mode chip; add-host form and on-pane keyboard slide up over the list |
| Picture | mode as small layout diagrams (mono, SBS, TB, 180, 360, fisheye, dual 360) with Auto and its reason, half and swap, 3D depth, screen size, distance, height, curvature, picture controls |
| Sound | audio track, volume, A/V offset, night mode, output (headset or PC sync when it exists) |
| Subtitles | track, on/off, size, depth, delay, external files |
| Room | environment, room light, seat, screen placement reset, recentre |
| System | stats overlay, test patterns and calibration cards, network hosts, hot-reload, about |

List rows are 40 px tall on a 740 px wide pane, which is just under 3° at 0.55 m. Names clip with an ellipsis. The
resume marker on the last-played file is a small accent time, for example `0:42 ▸`. There is no artwork, no library
and no metadata scraping. The filename is the poster.

## Numbers

| | |
|---|---|
| Pane size | 24 × 20 cm, 740 × 600 px in the SubViewport (about 3080 px/m) |
| Distance from eyes | 0.5 m minimum when held, 0.9 m docked |
| Body text | 15 px, about 1° at 0.55 m (9.6 mm) |
| Labels | 11 px uppercase, 0.14 em tracking |
| Title | 22 px semibold; glance clock 96 px light |
| Targets | rows 40 px, buttons 44 px, play 52 px; nothing under about 2.5° |
| Fades | 150 ms, in place, from the object's own anchor |
| Freeze release | laser off the pane 0.5 s, or left hand moved a few cm |
| Reading pose | above chest height, in view, face within about 40° of the head, with hysteresis |

All of these are to be tuned in the headset, not on a monitor.

## Style

One set of tokens, nothing else:

| Token | Default | Used for |
|---|---|---|
| surface | #0C0F13 at 94 % | the pane |
| edge | accent at 28 % | the 1 px pane edge and the halo |
| text | #E6EAEE | body text, titles, numerals |
| muted | #8B95A1 | labels, metadata, inactive tabs |
| accent | #9CCBE8 (pale ice) | focus bar, seek progress and knob, mode chips, active tab, laser tint |
| font | one neutral sans, 400/500/600, tabular numerals | everything |

Hairline rules at 9 % white separate regions. Corner radius 8 px on the pane, 6 px on rows. Focus is a 2 px accent bar
at the row's left edge plus a 10 % accent fill; docked focus adds a 1 px accent outline. Hover on buttons is a 14 %
accent fill with a 1 px accent inset ring. Sounds, if any: a tick, a confirm, an error, all soft.

Not allowed: blur or glass, glow on text, scanlines, 3D buttons, curved panels, head-locked anything, continuous follow
while pointed at, hint text telling you how to use it, icons where a word does, sci-fi sounds, flying panels.

### Theming

Every colour, size and font above comes from one Theme resource plus a small dictionary for the custom parts (laser,
pane edge, chips). Menu code never sets a colour or font inline. A theme later is a new resource and nothing else.
Multiple themes are a much-later feature; the discipline starts with the first restyle.

## What this replaces

The current panel (1.5 m ahead, 0.3 m below eye level, summoned by the menu button, follows after 65° for 1 s) becomes
the docked state. Its tabs Files / Mode / Screen / Audio become Files / Picture / Sound / Subtitles / Room / System. The
info overlay stays a separate debug layer under System. The on-pane keyboard stays, for hosts and passwords, and gets a
phone-remote code when that exists.

## Later, on this object

Chapter thumbnails above the seek bar; the battery-versus-film-end line in the glance state; PC audio sync state in the
glance state and the Sound tab; subtitle rendering on its own quad below the picture, not on the pane; the AI listener
and phone remote as views of the same app state as the pane. See `ideas.md`.

## Corrections from implementation

Found while building the pane (2026-10-31). The approved text above is unchanged; these say how the code differs and
why.

1. **Alpha is mapped for linear blending.** The renderer blends in linear light, so the surface at 94 % let a bright
   film show through at about a quarter of its brightness, and the glance state's reduced opacity looked almost
   clear. The pane quad uses 1 - (1 - a)^2.2 for its alpha (fades and glance included), which gives about what the
   same alpha gives composited in sRGB, as the mockups were.
2. **The view cone of the reading pose is 45° to enter and 55° to leave**, not 40°. A controller held at the chest
   while looking straight ahead is about 41° below the line of sight, so 40° missed the natural reading pose. The face
   test stays at about 40° (40° to enter, 55° to leave); the chest height is 40 cm below the eyes to enter and 50 cm to
   leave.
3. **Size versus angles is open.** At 740 px on 24 cm (3080 px/m), 15 px body text is about 0.5° at 0.55 m, not
   1°, and 40 px rows are about 1.4°. The code uses the size as written; `[pane] scale` (System, Pane, Size) scales it
   for the headset test.
4. **No card between the tabs and the body.** The hardware 10-bit setup's card, which asked once for the headset's
   password and sat above the tab body, was removed with the setup (`docs/decisions.md` D21). Hardware 10-bit video is
   a read-only row in the System tab (`docs/features.md`, "Hardware 10-bit video").
