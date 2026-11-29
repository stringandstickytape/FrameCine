# Surfaces: one way to point, select and type (2026-11-11)

Agreed with the user on 2026-11-11, point by point. It replaces the per-mode control tables of `docs/USAGE.md`
as each step lands. Branch `surfaces`.

## Why

The same controls meant different things in about five modes, several of them chosen by where the viewer happened
to look: the trigger was play or pause, a menu click, Enter in a terminal, a web click, or nothing. The user:
reusing buttons for different modes is confusing and needs extreme care. Since those rules were made the player
has also gained several screens at once (PC windows, an agent's terminal, the keyboard, the browser), which they
never allowed for.

## The model

**Everything the viewer can point at is a surface**: the film screen, the menu, each PC window, an agent's
terminal. The floating keyboard is a tool for the selected surface, not a surface to type into.

- **Pointing** is a laser or the mouse. Both follow the same rules. The nearest surface a ray meets has it.
- **The trigger clicks** what the laser is on, and nothing else. **The stick scrolls** it.
- **Gaze never changes what a control does.** It may hint, at most.
- **Selection** is where typing and voice go. It is explicit and it stays put. It changes only when the viewer:
  1. clicks a surface's title bar (selects, and sends the surface nothing);
  2. clicks inside a surface (selects, and the click is delivered);
  3. presses the reserved chord on a keyboard, which goes to the next surface (proposed: Super+Tab; a keyboard
     otherwise passes everything to the selected surface).
  Focus that follows the pointer was considered and rejected: with hands on a paired keyboard there is no pointer,
  and a controller that was put down still points somewhere.
- A controller that has been still for a few seconds stops being a pointer until it moves.

## The buttons (right controller; the left is not decided)

| Control | Meaning, always |
|---|---|
| Trigger | Click what the laser is on |
| Stick | Scroll what the laser is on; on the film or on nothing: seek |
| A | Play or pause |
| B, tap | The floating keyboard, open or closed |
| B, hold | Talk: speech becomes text in the selected surface. Recording starts at button down and is thrown away if it was a tap, so the first word is not cut |
| X | The windows' chrome (title bars, side stacks, glows), shown or hidden. The menu pane is not hidden by it |
| Y | The AI |
| Menu, press | The menu pane, shown or hidden |
| Menu, hold | The menu pane comes back in front of the viewer |
| Grip | On an object: pick it up, in either state. On nothing (right controller): hold the room and turn it about the viewer |

Next and previous are not worth buttons (the user: this is for films, not music). They are on the film's bar.
X as Enter, and the stick, A and B turning into arrows, Space and Escape for a terminal, go: the terminal's side
stack has those as buttons, and the keyboard has the keys. The spoken command words ("one" to "four", "yes",
"no", "enter", "escape") go too: voice is dictation only, which is also what lets it work in other languages.

## The UI: shown or hidden (X)

| | Hidden (watching) | Shown (arranging) |
|---|---|---|
| Title bars, side stacks, glow | Hidden | Shown |
| Click and scroll inside a surface | Works | Works |
| Typing and voice | To the selected surface | The same |
| Move, size, close | Not possible: there is no bar to take | By the bar |
| Which surface is selected | A brief glow when it changes | Always shown |
| The floating keyboard | Not affected | Not affected |
| Objects | Can be picked up | Can be picked up |

No automatic switching: the viewer presses X. The menu pane is not hidden by it (only its own bar goes), and Menu
does not bring the chrome back.

## What a surface looks like

- **Title bar.** Its height is a share of the surface's own height (minimums may come later; sizing by angle was
  rejected: it looks wrong). It must be big enough to hit with a laser. It has the surface's name, which is the
  target that selects it, and Close. **Dragging the bar moves the surface**; the stick while dragging makes it
  bigger or smaller (left, right) and further or nearer (up, down). With a mouse: drag, and the wheel.
- **Side stack.** The surface's other controls, as a column beside it. It has a background of its own and is
  joined to the surface: never words floating in the room.
- **Glow.** Outside the surface, never over its picture. Soft and luminous, not a hard coloured border. Faint for
  pointed at, stronger for selected. One halo goes round the surface, its bar and its stack, which also shows they
  are one thing.
- **The menu** is a surface like the others. The only difference: Menu shows and hides it, and holding Menu
  brings it back.

## Voice

Dictation into the selected surface, in the language of the setting (default: the menus' language). English keeps
the English-only model; other languages use the multilingual one. Tried by a person: English, and French when it
is done. The others are offered and said to be untried.

## Build order

1. **One answer to "what is this hand on"** (`app/scripts/pointing/pointing.gd`; "surfaces" already names a room's materials in the code): every surface answers a ray with
   a distance, the nearest has the hand, and a surface that holds a hand (a drag, a held key) keeps it. This
   replaces the hand-ordered checks each part made of the others. It also holds the selection.
2. Title bar, side stack, glow and selection on PC windows, the terminal and the keyboard's target.
3. X shows and hides the UI. A, B as above.
4. The menu as a surface.
5. The film screen as a surface (it has the most existing behaviour: the browser's gaze cursor goes here).
6. Voice as dictation only, with the language setting.

## State

- **Step 1, done** (not tried on the headset): `app/scripts/pointing/pointing.gd`.
- **Step 2, done for PC windows and an agent's terminal** (not tried on the headset): `app/ui/surface_frame.gd` and
  `app/shaders/surface_glow.gdshader`. The trigger on a title bar selects and drags; the squeeze no longer moves
  either. The mouse drags a PC window by its bar and sizes it with the wheel meanwhile. PC windows no longer take
  the keyboard by being looked at. The bar is 7.2 % of the picture's height (the user, in the headset: 12 % was too tall); the glow reaches 34 % of it. Both are
  for the user to judge in the headset.
- **Step 3, done** (not tried on the headset): X shows and hides the windows' chrome (frames only: the menu
  pane stays, the user in the headset; Menu does not bring the chrome back). A is play or pause. B: a tap is the floating keyboard, a hold is talking (the voice
  still goes where it went before: step 6 makes it dictation to the selected surface). The trigger on nothing does
  nothing. The bumper is no longer push-to-talk. A terminal takes nothing by being looked at, by a waiting prompt or
  by the squeeze: a laser on its picture scrolls its history with the stick, and Enter, Esc, Up and Down are in its
  side stack. The printed legends are fixed: CLICK, PLAY / PAUSE, HOLD FOR VOICE (above B), MENU. X has no print (the user: no UI,
  SCROLL, CLOSE or PUSH: CLOSE legends). The A, B and X caps have pictures in
  place of their letters, as Y has its sparkle: play and pause, a keyboard, a window with its title bar (the user: X is a window chrome button).
- Owed from step 3: the brief glow when the selection changes while the UI is hidden; B still puts a held object
  back and cancels seat picking; next and previous have no button and no place on a bar yet; `docs/USAGE.md`'s
  control tables still describe the old rules.
- **Step 4, done** (not tried on the headset): the menu wears a surface's frame (`menu_frame` in `app/ui/ui_layer.gd`,
  on the tablet): a title bar as wide as the tablet, with Close. The trigger on the bar selects the menu and moves it
  (the grabbed point stays under the laser; it turns with the hand and never rolls); a click inside selects it; it
  glows while selected. Once moved it opens where it was left; Menu held puts it back in front of the head. Its
  place is not kept across runs.
- **The keyboard is a pane too** (the user, in the headset): a title bar with Close while the chrome shows; the
  trigger on the bar moves it; the squeeze does nothing to it; the Close box in its own picture is gone.
- **Step 5, done** (not tried on the headset): `app/scripts/screen_surface.gd`. The flat film screen wears a frame
  with the chrome: a title bar with what is playing, no Close, and a side stack (Previous and Next for a film; Back
  for a browser or an Android app). The trigger on its bar selects it and does not move it: the big screen is the exception to
  the rule that a bar moves its surface (the user, in the headset). A film's picture answers no ray, so no laser is drawn over a film. A captured
  window on the screen takes the laser as its pointer, with either hand (the right first): the trigger is the left
  button there, the stick scrolls, a squeeze tap is the right button. The gaze-chosen stick cursor, the
  "Laser on the browser" setting and the window's own legends are gone. Dictation into a page is for the selected
  screen, not for where the viewer looks. A 180 or 360 picture is not a surface.
  A browser the player launched has **Bars** under Back (since 2026-11-29): it shows or hides the browser's own tabs
  and address bar (`[browser] bars`; the page is opened again as a plain window or an app window, so the page loads
  anew). A window the page opens (a sign-in's popup) takes the page's place on the screen while it is open and the
  page comes back when it closes (`scripts/video/window_video_source.gd`).
- **The room turns** (the user, 2026-11-12): the right squeeze on no object holds the room and turns it about the
  viewer with the hand's swing (`turn_view()` in `app/scripts/main.gd`: the XR origin turns about the head).
  Recentre puts it straight. Not kept across runs. In 180 / 360 with the zoom lens on, the squeeze is the lens's.
- Owed from step 5: KEEP PICTURE is no longer printed on the stick while the laser is on an image (the legends are
  fixed); `WINDOW_LABELS` and the other per-mode legend tables in `main.gd` are unused and to be removed with the
  `docs/USAGE.md` rewrite; a paired keyboard still goes to a window on the big screen whenever the menu is hidden,
  selected or not.
- **Step 6, done** (not tried on the headset): B held goes into the selected surface when it takes text
  (`voice_route()` in `app/ui/ui_layer.gd`): a text field of the browser on the big screen, a PC window, an agent's
  window (or the agent on the big screen), whichever link the viewer chose for the voice. With anything else selected
  (the film, the menu, nothing), or the browser with no text field, it goes where it went before: the assistant, the
  dev link or the active agent. That keeps talking to an assistant without its window; it is a choice for the user to
  confirm. The menu showing no longer stops voice into a window. No spoken word is a key any more. The language:
  System, Voice language ([voice] language; "Same as the menus" by default); English keeps `small.en`, any other
  takes the multilingual `small` (`ggml-small-q8_0.bin`, 264 MB, downloaded once from the models release when first
  needed; the server starts again with it), and each request names the language. The English vocabulary prompt is
  for English only. Offered: English, French, German, Spanish, Italian, Portuguese, Dutch, Polish, Russian, Chinese;
  English tried, French to be tried by the user.
- Owed from step 4: the menu's own extras (the card, placing an object, picking a seat, marking a window) still take
  the pointer hand whole; the menu still has one pointer hand; the glow's blue is a constant in
  `app/ui/surface_frame.gd`, which `test_pane` flags (it wants a theme token).
