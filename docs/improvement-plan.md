# FrameCine improvement plan

Review of main at `0ae36ee`, 11 December 2026. The goal is to make choosing a film, settling into a room and
watching to the end effortless. Keep local playback independent of online services. Protect the things that
already work well, especially the film layer, spatial sound, controller legends and the choice of environments.

Numbers are stable references to the original review. The first ten are the initial repair batch.
Release groupings are suggestions. Each entry records its scope, evidence and outstanding checks.
Record desktop results separately from checks made while wearing the headset.

| Suggested release | Focus | Main work |
| --- | --- | --- |
| 0.2.x | Reliability | 1–10, with regression tests. Start collecting evidence for 58–60. |
| 0.3 | Everyday use | Home, quick controls, visual room browser, library, private sessions and clearer sharing information |
| 0.4 | Cinema | Playback quality, sound, subtitles, accessibility, performance and companion behaviour |
| 0.5 | Experiences | Personal rooms, journeys, period screenings, soundscapes and workspaces |
| 0.6 | Creativity | Room editor, portable packages and collections |

The five most promising larger projects are the visual room browser (15), a personalised home cinema
(11, 28, 46), journey planning (47), period screenings (49) and room creation and sharing (52).
The main engineering risk is interaction between features when media opens, seeks, fails or changes.

## First repairs

**Implemented on main, 11 December 2026.** Items 1–10 have headless regression coverage.
The original failure descriptions below explain what each regression test protects.

| Headless checks on the Linux playback fork (4.7.2, `3705e22cf`) | Result |
| --- | --- |
| [Playback repairs](../app/tests/test_playback_repairs.gd) | 37 passed using a delayed source, the real playback controller and simulated failures |
| [Settings and resume storage](../app/tests/test_config_store.gd) | 18 passed, including deliberate parse and write failures |
| [Introduction](../app/tests/test_intro.gd) | 27 passed |
| Existing features, decoder recovery and video modes | 201, 9 and 81 passed respectively |
| Localisation | 115 passed. Resource and node errors were logged during teardown. All 2,059 translation keys passed the catalogue check. |

The features and decoder recovery runs also reported outstanding worker tasks on exit. These results
cover assertions, not a clean shutdown or a worn-headset run. Still to check on the Frame with real
media are tutorial fit and controls, failed NAS opens, repeated skips during decode, slow and fast
end-of-file fades, long subtitles and save recovery across restarts.

1. **Protect watch history on open failure.** A failed open can replace a 33-minute bookmark with the
   120-second stand-in's completed state. Exclude failed sources from resume reads and writes. Retry the real
   film and check its original position, duration and watched mark. Keep deliberate test patterns usable.
2. **Teach today's controls.** Align the introduction, translations and user guide with the live bindings.
   Check A for playback, tap B for keyboard, hold B for voice, X for interface visibility and the always
   printed labels. Check tutorial navigation separately and remove obsolete gaze and terminal instructions.
3. **Finish short videos fairly.** Five seconds of a 45-second clip must not count as watched. Scale the end
   margin for short media, retain the long-film rule and test natural completion and accidental opens.
4. **Accumulate rapid skips.** Use the pending target during decoder catch-up. Two +10 presses from 10 seconds
   must request 30 seconds. Check reverse skips and clamping at both ends.
5. **Reset seeks on source changes.** Close, replace or adopt a source mid-seek. The next file must start with
   its own clock and no inherited seek or audio hold.
6. **Bind delayed resume to an opening.** Invalidate outstanding work on close, switch or reopen, even for the
   same path. Exercise two opens in one frame and check recovery and picture-in-picture swaps too.
7. **Fade to sleep in real time.** At half speed the end-of-file timer can stop 30 media seconds early.
   Test 0.5×, 1×, 2×, changing speed, pauses and a stalled clock. Preserve the ordinary wall-clock timer.
8. **Respect long subtitle end times.** A 90-second cue must remain at 61 seconds and end at 90, including
   when other cues overlap. Preserve sensible limits for cues without an end.
9. **Evict subtitle events and duplicate keys together.** Go past 20,000 cues, seek back and reload an old
   line exactly once. Bound both collections and keep ordinary per-frame lookup fast.
10. **Save settings and history reliably.** Write and validate a temporary file, keep a known good backup,
    replace the saved file and retry failed writes. Simulate an interrupted write, malformed file and failed
    replacement. Check that read-only runs touch nothing.

Key code lives in [playback_controller.gd](../app/scripts/playback_controller.gd),
[resume.gd](../app/scripts/play/resume.gd), [intro.gd](../app/ui/intro.gd),
[sleep_timer.gd](../app/scripts/comfort/sleep_timer.gd), [subtitles.gd](../app/scripts/play/subtitles.gd)
and [app_settings.gd](../app/scripts/app_settings.gd).

## Finding things and getting started

11. **Home screen.** Lead with Continue watching, the next unwatched episodes, favourite places, recent rooms
    and Browse everything. Use the existing resume API. A returning viewer should resume in one selection.
    **Implemented.** [Home](features.md#7-resume-per-file) uses local Library seasons for episode suggestions.
    Headless checks passed for the library (133), tablet (117) and playback repairs (39). The library run
    logged a freed image callback and skipped MediaBrowser.open_read. Worker and teardown warnings remain.
    Check fit and selection on the Frame with real media.
12. **Quick playback controls.** Offer play, timeline, volume, tracks, subtitles, speed, screen size and room
    together. Keep full settings within reach and test with the headset on.
    **Implemented, headset check pending.** The [Quick tab](ui-design.md#quick-playback-controls) shares the
    tablet's timeline and transport. All 128 tablet and 117 localisation checks passed headlessly, including
    switching rooms and tracks. Teardown logged resource leaks. Check reach and legibility on the Frame.
13. **Settings search.** Typing or saying rain, dialogue, sharpness, battery or sleep should open the matching
    control. Include translated terms and explain when a setting depends on the current room or source.
    **Implemented.** [Find settings](ui-design.md#find-settings) passed 23 headless checks, including both
    languages, room changes, a simulated transcript and stale replies. Tablet (128) and localisation (117)
    passed with resource warnings on exit. Live microphone and speech recognition still need a headset check.
14. **Pinned settings.** Let viewers add, reorder and remove favourite controls on their own quick panel.
    **Implemented.** [Pinned settings](ui-design.md#pinned-settings) mirrors sliders, toggles and choices.
    All 42 search and pin checks passed, including order, reloading preferences, language changes and
    room-specific controls. Tablet (128) and localisation (117) passed headlessly. Resource warnings
    remain on exit. Check the picker and edit buttons with the controllers on the Frame.
15. **Visual room browser.** Generate thumbnails from default seats using the existing rendering tools.
    Load them lazily and measure opening the gallery during playback.
    **Implemented.** [Gallery and benchmark instructions](ui-design.md#room-gallery). The final desktop
    run passed 18 checks, including decoding all 114 shipped JPEGs (2.35 MB total). Passthrough uses an icon.
    During 640 × 360 H.264 playback at 24 fps on Xvfb with software Vulkan, the Room tab took 11.29 ms
    and Gallery took another 0.92 ms. The first card received its image 61.07 ms after opening Room.
    Six images decoded over 20 frames, the longest frame interval was 28.27 ms and playback advanced
    0.303 s. Repeat on the Frame with high-resolution media before drawing conclusions about headset speed.
16. **Choose by experience.** Filter by cosy, immersive, dark, moving, historical, outdoors, music, reclining
    and measured power use. Put authoring credits in room details. Allow combined filters.
    **Implemented.** [Gallery filters](ui-design.md#room-gallery) passed 37 desktop checks during H.264
    playback, including simulated gauge readings, threshold changes, language switching and empty results.
    Battery forecast, localisation (117) and settings (42) passed. Of 531 showroom checks, 530 passed.
    The generated model comparison reported the same eight GLB differences on a clean snapshot of
    `a006aa8`. Outstanding worker tasks and an intermittent spatial audio callback error remain on exit.
    Confirm the whole-device wattage readings on an unplugged Frame with a film playing.
17. **Preview before switching.** Try a panorama, miniature or silent loop. Cancel should leave the current
    seat, film and sound untouched.
    **Implemented.** [Silent 360° previews](ui-design.md#room-gallery) cover 114 rooms (11.90 MB).
    Passthrough and personal rooms have no captured view. All 48 desktop gallery checks passed during
    H.264 playback, including cancelling before decode, inspecting a side view, retaining seat offset,
    volume, playback, scroll and recent rooms, and decoding both sets of images. Localisation (117) and
    settings (42) passed with outstanding worker tasks at shutdown. The offline renderer also reported
    resource leaks on exit. Check slider reach and audio continuity on the headset.
18. **Immediate first use.** Allow playback while the speech model downloads. Offer agent lessons when an
    agent first opens. Check a new installation on slow Wi-Fi and offline.
    **Implemented.** Start always opens the player. The first visible terminal gets a dismissible
    [controls card](assistant.md#the-introduction-at-the-first-start) shared by all agents. Two fresh
    [desktop profiles](../app/tests/test_first_use.gd) passed eight checks each with H.264 playback.
    The simulated slow download advanced from 12% to 18% during playback. An unreachable endpoint left
    Start available without retrying. Introduction (27), agent (193), input (225), model download (100)
    and localisation (117) checks passed. Worker warnings remain at exit. The optional live Whisper server
    test was skipped. Physical Wi-Fi, controller fit and voice recognition still need a headset check.
19. **Restore context.** Remember section, folder, scroll position, episode and useful window arrangements.
    Handle missing folders and devices gracefully.
    **Implemented.** [Returning to a session](ui-design.md#returning-to-a-session) preserves Home at launch.
    Two desktop launches passed [37 checks](../app/tests/test_restore_context.gd) with a local H.264 episode
    and simulated PC windows. They covered missing files and devices, changed window IDs, a new seat and
    heading, reset and scroll restoration. Tablet (128), agent (193), controller input (225), gallery (43),
    library (133), playback repairs (39), settings (42) and localisation (117) passed. The headless
    localisation run logged a mesh error during a house-light fade. Worker and spatial audio teardown
    issues remain. Check the same layout with a real PC and headset.
20. **Undo everyday changes.** Record recent geometry, room, audio and picture edits. One slider drag should
    undo in one step. Reuse the existing remote-change undo experience where appropriate.
    **Implemented.** [Undo in Quick and the footer](ui-design.md#undo-everyday-changes) keeps 24 local
    tablet edits for the current file. [38 checks](../app/tests/test_edit_history.gd) passed, including
    compound presets, detached pins, room changes and competing edits. Controller input (227), tablet
    (128), gallery (43), settings search (42) and localisation (117) passed on Linux. Headless runs
    still report worker and object cleanup warnings. Verify dragging and releasing in the headset.

## Watching films

21. **One-button cinema mode.** Hide idle controllers, pointers and panes, quiet nonessential notifications,
    dim the room and apply playback preferences. Restore the previous scene when the film ends.
    **Implemented.** [Cinema mode](ui-design.md#cinema-mode) is in Quick. Its [38 checks](../app/tests/test_cinema_mode.gd)
    passed with an H.264 film reaching its end, a second film opening late and a simulated PC disconnect.
    Controller input (229), tablet (128), search (42), undo (38), companion panel (105), decoder recovery
    (9), VP9 warnings (31) and localisation (117) passed. PC windows passed 32 unit checks. This Linux
    build lacks MediaSource.open_stream. Check live PC audio and hand tracking on the headset.
    Worker and resource cleanup warnings remain on exit.
22. **Useful failure screens.** Explain the specific problem and offer reconnect for a NAS, wait or browse for
    removed drives, retry at position for a decoder fault, format details or local copying for a slow link.
    Keep technical diagnostics available on request.
    **Implemented.** [Playback recovery](ui-design.md#playback-recovery) keeps failed opens on the tablet.
    Interrupted streams bypass normal end-of-film handling. The [34 desktop checks](../app/tests/test_playback_failure.gd)
    passed with an H.264 film over loopback HTTP, a simulated NAS reader, a file removed and restored
    during playback and injected decoder faults. Controller input (235), tablet (128), playback repairs (39),
    decoder recovery (9), Library (133) and localisation (117) passed. Check physical drive removal, a live NAS and the headset
    decoder on the Frame. The Linux test build still reports script cache and worker cleanup warnings.
23. **Playback health.** Distinguish network starvation, decoder overload, room rendering cost, audio
    buffering and damaged frames using existing counters. Check against deliberately constrained playback.
    **Implemented.** [System → Views → Playback health](ui-design.md#playback-health) can sample with the
    tablet closed and keeps recent findings for 30 seconds. The [desktop test](../tools/test_playback_health.py)
    played H.264/AAC locally and over loopback HTTP. A 12-second delivery pause drained both queues.
    The monitor identified network starvation and cleared it when playback recovered. All 39 checks passed,
    including controlled counter tests for all five diagnoses. Controller input (237), tablet (128), settings search (42) and localisation
    (117) passed. Check thresholds on the Frame with a hardware decoder and a busy room. Linux still logs
    script cache and worker cleanup warnings and an intermittent spatial audio callback error on exit.
24. **Adaptive room quality.** Shed decorative effects and room detail first. Preserve tracking, input, film,
    sound and legible subtitles. Recover gradually when load falls and avoid oscillation.
    **Implemented.** [Adaptive room quality](ui-design.md#adaptive-room-quality) starts on. The
    [rendered test](../tools/test_room_quality.py) used a 1 ms test budget and real H.264, AAC and
    embedded captions. Its 38 checks passed, including both reductions, recovery and resistance to oscillation.
    Controller input (239), room settings (34), materials (95), projector (10), atmosphere (38), weather (46),
    M1 Grand Tour (48), hill road traffic (9), playback health (29) and localisation (117) passed on desktop.
    Linux still logs script cache and cleanup warnings and an intermittent spatial audio callback error on exit.
    Check tracking, controller response, subtitle legibility and thresholds in a busy room on the Frame.
25. **Skip intros and recaps.** Start with chapter names and user markers. Explore local detection of repeated
    sequences across episodes. Offer Play next at credits and let viewers correct the markers.
    **Implemented.** [Quick → Skip markers](ui-design.md#skip-intros-and-recaps) supports chapter suggestions,
    per-file edits and optional local SRT/VTT comparison. The experiment needs repeated timed lines, so it
    misses instrumental intros without captions. [Rendered playback](../tools/test_episode_skips.py) passed
    37 checks with three generated episodes, including shifted openings, post-credits scenes and queue changes.
    Desktop controller input (244), tablet (128), settings search (42) and localisation (117) passed.
    Linux still logs script cache and cleanup warnings and an intermittent spatial audio callback error on exit.
    Check prompt timing and reachability on the Frame.
26. **Scene bookmarks.** Store timestamp, thumbnail, optional note and spherical viewing orientation. Test
    revisiting a concert moment, lesson or VR demonstration.
    **Implemented.** [Quick → Bookmarks](ui-design.md#scene-bookmarks) stores each video's moments locally.
    [Rendered tests](../tools/test_scene_bookmarks.py) use synthetic concert, lesson and 360° demo clips
    with distinctive colours to verify the captured time and viewing direction. They check reopening,
    notes, deletion, play and pause state, and cancellation on seek or file change. Rendered playback (37),
    controller input (251), tablet (128), comfort (26), picture (45 headless), edit history (38), settings
    search (42) and localisation (117) passed on desktop. Linux still logs script cache and cleanup warnings.
    Verify viewing comfort and the direction remembered before opening the tablet on the Frame.
27. **Hold to compare picture settings.** Hold to see the original, release to restore the adjusted picture.
    Include HDR, sharpening, gamma, debanding, black levels and colour without changing saved values.
    **Implemented.** [Hold for original](ui-design.md#compare-picture-settings) in Picture and HDR
    temporarily bypasses adjustments. Backslash does the same with the tablet closed. Rendered desktop
    tests passed for picture controls (74), HDR (47), debanding (16), film layers (44), room presentation
    (177) and 8K filtering (4). Controller (259), keyboard (317), tablet (128) and localisation (117)
    checks passed.
    Linux still logs script cache and cleanup warnings. Verify composition, trigger release and highlight
    clipping in the headset.
28. **Viewing profiles.** Save a room, screen geometry, subtitle, audio and picture preferences as a set.
    Try Film night, TV, Bedtime, Music, Documentary and VR180 with different screen and audio needs.
    **Implemented.** [Room → Profiles](ui-design.md#viewing-profiles) previews the six starters and
    named setups, saves changes and can restore the previous setup. All 37 [profile checks](../app/tests/test_viewing_profiles.gd)
    passed on Linux with [generated media](../tools/test_viewing_profiles.py), including settings
    reload and keeping pause, position and viewing direction across a discrete audio reopen.
    Controller (265), playback features (201), tablet (128), room gallery (43), localisation (117),
    comfort (26), night mode (9) and spatial audio (73) checks passed. The x86 build lacks
    BinauralRenderer, so the engine mixing checks were skipped even with generated fixtures.
    Linux still logs cache and worker cleanup warnings.
    Check perceived volume, seat placement and lying-down comfort in the headset.
29. **Folder preferences.** Extend projection rules to speed, languages, room, continuous play and picture
    settings. Show which rule won and let a single file override it.
    **Implemented.** [Picture → Folder preferences](ui-design.md#folder-preferences) resolves each
    group independently. The [36 playback checks](../app/tests/test_folder_preferences.gd) passed
    with [generated multilingual videos](../tools/test_folder_preferences.py) on Linux, covering
    inheritance, per-file exceptions, disk reload, actual track selection and leaving a folder.
    Controller (271), playback features (201), tablet (128), localisation (117), settings search (42),
    settings storage (21), viewing profiles (30), picture (61), HDR (21) and cinema mode (34)
    checks passed. The headless UI run reported one dummy mesh allocation at shutdown alongside
    cache and worker warnings. SMB path matching was tested without a live share. Check the panel
    in the headset with a long network path.
30. **Compare refresh rates.** Measure cadence, actual presentation, power and switching interruptions at 72
    and 120 Hz. Include British 25/50 fps material alongside 24, 30, 60 and fractional rates.
    **Desktop measured, headset pending.** [Results and procedure](refresh-comparison.md) cover
    16 rendered samples. The Frame was charging with another VR app running. Still needed are
    live compositor, switch interruption and battery measurements. Automatic selection is unchanged.
    Linux passed 61 display-rate checks, 12 simulated SteamVR checks, 9 lab pattern checks,
    9 A/V checks, 117 localisation checks and 5 Python report tests. The renderer logged
    resource cleanup errors on exit.

## Subtitles, sound and accessibility

31. **Spherical subtitle placement.** Offer original heading, gentle follow and reposition after a large turn.
    Check readability during a full turn without distracting movement.
    **Implemented, headset comfort pending.** [Look and timing](ui-design.md#spherical-subtitle-placement)
    offers all three choices. The [65 rendered checks](../app/tests/test_subtitle_heading.gd) included
    both directions at simulated 72 and 120 Hz, a full turn at 45°/s, and pixels from two tracks at
    each quarter turn in both moving modes. A narrower headless view passed 57 checks. Controller
    (275), playback (201), command (284), comfort (26), profile (30), localisation (117) and settings search (42)
    checks passed. Linux still reports cache and worker cleanup warnings. Check movement and reading
    comfort while wearing the Frame.
32. **Original subtitle positions.** Preserve bitmap signs and captions in their intended screen positions as an
    option alongside the existing band. Check stereo placement, cropping and two simultaneous tracks.
    **Implemented, headset check pending.** [Original bitmap positions](ui-design.md#original-bitmap-positions)
    keeps each eye's artwork on flat films. The band remains the default. All 24 [rendered checks](../app/tests/test_bitmap_positions.gd)
    passed using synthetic signs, a second text track, side-by-side and top/bottom stereo, swapped eyes,
    codec padding, cropping, zoom and pan. The 46 rendered film layer checks included changing and clearing
    each eye's artwork while paused. Controller (278), playback (201), commands (284), profiles (30)
    and spherical placement (57) passed on Linux. Check a real stereo subtitle track and comfort on the Frame.
    Linux still logs script cache and worker cleanup warnings.
33. **Subtitle sync wizard.** Mark when several displayed lines are spoken, estimate offset and optionally use
    samples near both ends to correct drift. Preview and undo before saving.
    **Implemented, headset check pending.** [Sync subtitles](ui-design.md#sync-subtitles) supports
    holding and replaying late lines, undoing marks, previewing a fixed delay or drift, and saving
    per file and track. All 37 [rendered checks](../app/tests/test_subtitle_sync.gd) passed with simulated
    speech times, including switching tracks, reopening, preview rollback and tablet layout. Controller
    (283), assistant (287), playback (201), settings search (42), bitmap placement (14) and localisation (117)
    passed on Linux. The engine logged cache and worker cleanup warnings and a headless mesh leak.
    Check reaction time with actual dialogue and controllers on the Frame.
34. **Local subtitle generation.** Explore the offline speech stack, background processing, cached SRT files
    and optional PC processing for longer programmes. Measure battery and playback impact.
    **Desktop measured, headset power pending.** [Local generation and measurements](local-subtitles.md)
    cover FFmpeg, Whisper, per-track SRT caching, cancellation and optional Linux PC sidecars.
    The default English model transcribed 135 seconds in 41 seconds during desktop playback.
    The 95th percentile frame interval rose from 11 to 12 ms, with a 54 ms peak. A separate run
    with the tiny model saw a 140 ms peak. Both [playback tests](../app/tests/test_subtitle_generation.gd)
    passed 25 checks. Controller (284), playback features (201), sync (36), localisation (117),
    settings search (42) and companion preparation (139) passed. Linux logged cache and worker
    warnings. Measure battery draw, presentation and audio underruns on the unplugged Frame.
35. **Programme language preferences.** Remember original audio with translated subtitles for one series and
    another series without captions. Preserve global defaults for unrelated titles.
    **Implemented.** [Series languages](ui-design.md#series-languages) matches tagged tracks across
    seasons and isolates edits from global defaults. All 30 [series checks](../app/tests/test_programme_languages.gd)
    and 36 folder checks passed with [generated multilingual films](../tools/test_folder_preferences.py).
    Tests covered two shows in one folder, changing seasons, a file override, always-on captions,
    settings reload and reverting to the usual languages. Controller (284), playback (201), localisation
    (117) and search (42) passed. Linux logged cache and worker cleanup warnings. Check the editor
    with long track titles on the headset.
36. **Dialogue listening mode.** Combine centre gain, night mode and spatial controls into one speech-focused
    option. Compare quiet dialogue, music and loud effects at matched listening volume.
    **Implemented, headset listening pending.** [Dialogue mode](ui-design.md#dialogue-mode)
    preserves the manual mix. [Matched measurements](features.md#26-night-mode-and-dialogue-boost)
    across 12 settings favoured 35% levelling with +7.5 dB centre gain. Quiet speech gained 1.17 dB
    relative to music and 6.59 dB relative to effects in two runs. The 45 audio checks included stereo,
    5.1 and spatial room settings. Controller (286), assistant (288), profiles (30), spatial audio (73),
    localisation (117) and search (42) passed. The Linux build lacks the binaural renderer. Headless
    media tests logged rendering-device, script cache and resource cleanup errors.
37. **Output calibration.** Remember latency, spatial tuning, volume and EQ per headset speaker, wired,
    Bluetooth or PC output. Combine with per-refresh-rate offsets and test switching during a film.
    **Implemented, physical listening pending.** [Sound → Level and timing](ui-design.md#output-calibration)
    restores the output and rate together. An H.264/AAC clip passed 20 checks on the desktop playback
    fork with simulated device changes, 72/90 Hz overrides and a loopback PC sender. The test checks
    continuous playback, paused switching, stereo samples and restoration after disconnect. Check
    actual device detection, spatial rendering and end-to-end delay on the headset and PC receiver.
38. **Reduce motion and flashes.** Give journeys, lightning, reactive light, visualisers, transitions and
    screen-follow a common override. Offer stationary variants where practical.
    **Implemented, headset comfort trial pending.** [System → Accessibility](ui-design.md#reduce-motion-and-flashes)
    overrides room and player effects without rewriting individual preferences. The coach, Garden Drive
    and M1 Grand Tour stop in place and resume. Desktop tests cover room switching, storms, screen follow,
    transitions, film and music visualisers, and continued playback. This does not filter the film itself.

## Library and queues

39. **Durable watched history.** Separate completed titles from the 500-entry resume cache. Offer Mark watched,
    Mark unwatched and Remove from Continue watching. Check an old series after 501 other files.
    **Implemented.** [Manage](library.md#watch-status) in Source changes a title without opening
    it. A restart test migrates a legacy completion, records 501 other files and finds episode two of
    the original series. Removing a suggestion preserves its saved position. Older completions that
    were already evicted are unavailable. The Library test uses a generated MKV on the Linux playback
    fork so title and episode checks exercise media that can actually open.
40. **Recognise moved media.** Explore optional lightweight fingerprints that preserve progress and preferences
    after renaming or moving a file. Reject ambiguous matches and avoid automatic network scans.
    **Implemented as an opt-in check.** [Manage → Check for moves](library.md#recognise-a-moved-file)
    reads at most 320 KiB per probe on a worker. Confirmation rechecks the selected local file. Tests
    cover renames across folders, matching copies, ambiguity, changed samples, cancellation, conflicts
    and the restored settings. The user must remember the file before the move.
41. **Manage the Library in VR.** Add films and episodes, copy from a NAS, include nearby art and subtitles,
    rename and correct metadata without requiring an agent.
    **Implemented, physical NAS test pending.** [Source → Manage](library.md#manage-films-and-episodes)
    prepares a local or saved-share copy, generates metadata and can include artwork and captions.
    In-place edits preserve external NFOs. Tests use a real local folder and a simulated SMB reader.
    Large SMB transfers require the engine's streaming MediaBrowser API.
42. **Offline downloads.** Extend the library copy worker with progress, space estimates, interruption recovery,
    cancellation and optional removal of watched downloads. Test a disconnected share and low storage.
    **Implemented, physical NAS test pending.** [Offline downloads](library.md#offline-downloads)
    saves progress for tablet imports from a share, verifies partial files on retry and checks the
    local checksum before confirmed removal. Tests simulate disconnection, low space, a changed
    source, shutdown and replacement of a watched video. Streaming support depends on the engine.
43. **Television viewing.** Continue the next unwatched episode across seasons, hide spoiler art and plots,
    show season time remaining and integrate the episode sleep timer. Handle specials and alternative orders.
    **Implemented.** [Series options](library.md#television-viewing) covers spoiler hiding, specials,
    alternative NFO numbering and timed playback. Home and Library use the same sequence across
    seasons. The tablet reports missing runtimes separately and counts double bills as one file.
44. **Queue editing.** Expose Play next, append, drag to reorder, saved queues and restoration. Verify the
    current item stays selected through shuffle, edits and restart.
    **Implemented.** [Queue editing](features.md#78-shuffle-repeat-queue-editing) includes controller
    drag, stick-accessible move buttons and named queues. Explicit restoration keeps both the
    selected path and the original order for turning shuffle off. Tests round-trip settings on disk.
    The three settings and host resources reported at exit cleared after preloading the main scene in item 59.
    Track this with the engine diagnostics in item 59.
45. **Broader search.** Search titles, metadata, episode names, artists, folders and history. Respect the
    existing policy against unsolicited network scans and show where results came from.
    **Implemented.** [Search](features.md#76-favourites-and-search-data-side) combines the local
    Library and last local folder with known favourites, full viewing history and queue entries.
    Results identify matching sources. Share entries are matched from local records only.

## Rooms and journeys

46. **Personal rooms.** Save several named variants with object placement, weather, light, seats, windows and
    sound. Restore a rainy bookshop or midnight sleeper without changing the original.
    **Implemented.** [Personal rooms](environments.md#personal-rooms) saves independent named
    layouts. Tests cover Bookshop Loft, Night Sleeper, a cinema seat, object placement, ambient
    audio and window geometry. Physical passthrough alignment still needs headset testing.
47. **Journey planner.** Combine maps, directions, stops, departure time, seat, weather and film duration.
    Try St. Moritz to Tirano from a left-hand window, arriving at sunset. Support connections and continuing
    tomorrow from the same location.
    **Implemented.** [Journey planner](environments.md#journey-planner) uses the installed lines,
    shared-station connections and a saved timetable. The desktop and rendered suites cover the
    Bernina sunset, return service, map jumps, film seeks and continuing between stations. The
    current routes mostly support connections on the same line. Headset comfort remains untested.
48. **Rooms that change over time.** Coordinate fires burning down, condensation, weather, sunset, town lights,
    passengers and snow accumulation over a feature-length film. Define pause and seek behaviour.
    **Implemented.** [Follow the film](environments.md#rooms-that-change-over-time) is optional in
    Snowed-in Cabin and Night Sleeper 1929. Desktop checks cover a simulated two-hour timeline,
    pause, seeking backwards, clear weather, motion controls and restoring the original room.
49. **Period screenings.** Use programme dates to suggest a period television, living room or picture palace.
    Offer adjustable authenticity so the viewer can retain a clean modern picture.
    **Implemented.** [Period screenings](environments.md#period-screenings) suggests a television
    and cinema using local metadata or a chosen year. Clean, light and period treatments switch
    during playback. Tests cover a 1966 broadcast and a 1928 cinema on the desktop player.
50. **Optional local audience.** Prototype low-cost original figures settling in, moving occasionally and
    leaving during credits. Compare cinema and concert behaviour and measure distraction and frame cost.
    **Prototype implemented.** [Owl audience](environments.md#optional-owl-audience) is local and
    off by default. Desktop measurements cover frame cost and motion frequency in both modes.
    Subjective distraction and headset frame cost need a worn test.
51. **Room sound mixer.** Mix weather, machinery, distant activity, animals, music, reverberation and occasional
    events. Save mixes independently and allow listening with the screen off.
    **Implemented.** The [room mixer](environments/sound.md#room-mixer) has seven controls, three
    independent slots and a session-only switch to hide the main picture during playback.
    The desktop sound-bed run passed 545 checks including 96 rooms with music or ambient beds.
    Headset listening remains outstanding.
52. **Room creation and sharing.** Build a visual editor on the existing environment documents, trusted systems,
    validation and material library. Export portable data packages with previews, credits, dependencies and
    performance information. Verify import on a clean installation.
    **Implemented for bundled assets.** [Room studio](environments.md#room-studio) edits named
    copies and exchanges validated data files with floor-plan previews. A second desktop process
    with fresh data, configuration and caches imported just the package, then reopened it with
    both placements and working sound. Private models and custom assets are excluded.

## PC, privacy and optional AI

53. **PC workspaces.** Restore arrangements of browser, film and messaging windows on reconnection. Clearly
    mark unavailable applications and let viewers replace them.
    **Implemented.** [Workspaces](pc-windows.md#workspaces) opt each pairing into reconnecting
    selected applications. The simulated PC exercises real pairing and reconnect, ambiguous
    matches, missing apps, replacement and forgetting. The initial control build omitted media.
    The later PC stream build (cff3804cf8) passed 152 checks with fake PC audio and video
    after warming the renderer. A cold run missed the 60 ms median pacing target by 3 ms.
54. **PC sharing controls.** Expose window filtering in the Windows UI, plus view-only mode, an application
    allowlist, explicit monitor sharing and a visible indication of active streams.
    **Implemented.** The [Windows controls](../pc/README.md#sharing-controls) filter both previews
    and streams. Monitor grants expire at exit. MSVC build and policy tests passed. Live Windows
    capture, remote input and tray appearance still need a paired-device check.
55. **Private and guest sessions.** Temporarily suppress viewing history, recent files, persisted bookmarks,
    companion memory and unnecessary title logging. Check the next launch for traces in these features.
    **Implemented.** [Temporary viewing](library.md#temporary-viewing) lasts until exit.
    `tools/test_privacy.py` checks five isolated launches, including an in-app switch and
    an ordinary restart with the original profile. Files, OS logs and browsers remain separate.
56. **Privacy dashboard and accurate documentation.** Reconcile the README with direct provider integrations
    and optional Gemini preparation using sound and subtitles. Show enabled services, data recipients and
    paired devices. Explain what stays local before someone enables each service.
    **Implemented.** [Privacy](../README.md#privacy) lists configured services, paired devices and
    companion recipients. The desktop test switches providers without live requests, checks
    redaction and renders the tablet. Service notices remain visible when hints are hidden.
57. **Considerate companion.** Account for playback speed, offer strict silence during dialogue and a spoiler
    mode limited to information already seen. Check gapless handover, show estimated cost per programme and
    provide one-button dismissal for the remainder.
    **Implemented.** System → Companion includes speed-aware scheduling, subtitle-based silence,
    seen-only context, estimated USD spent so far and dismissal through retries. Fake-provider tests
    inspect outgoing context, rewind cancellation, costs and gapless handover. See [Companion](companion.md)
    for limits on subtitle coverage and model knowledge.

## Engineering and evidence

58. **One authoritative playback session.** Define who owns media identity, desired and actual position,
    playback intent, successful opening and asynchronous work. Cover opening, buffering, playing, pausing,
    seeking, recovering, ending and failure. Migrate incrementally with tests for resume, queue, gapless,
    crossfade, sleep, recovery and picture-in-picture interactions.
    **Implemented.** PlaybackController owns a single PlaybackSession. The public paths, source,
    opening ID, intent and seek target now share it. Resume defers to a retry on that attempt.
    [Session contract](playback-session.md) includes the phase and handover rules. Rendered Linux
    fork runs with local clips passed gapless (20), crossfade (14) and picture-in-picture (22).
59. **Trustworthy desktop tests.** Run on a supported desktop engine and the playback fork. Fail on script
    errors, missing completion summaries and timeouts even after a zero exit. Separate desktop, engine and
    worn-headset suites. Add UI snapshots, repeated switches and long runs. At review, the desktop pane
    suite reported five failures, the controller suite reported success alongside parse errors and the
    integrated features suite did not finish cleanly. Investigate optional hardware symbols and helper
    methods named `_get` that conflict with native methods.
    **Implemented.** [Runbook and separate suites](player-regressions.md). Windows stock Godot
    4.7.2 and Linux playback 4.7.2 (3705e22cf) passed pane (109), playback session (15), repairs
    (39) and features (201). Controller checks passed on stock (324, simulated shares) and fork
    (320, native browser). Linux passed 100 switches (401), three tablet snapshots (15) and rendered
    transitions (56). Companion resource retention fixed. A separate panel run still reports a WAV
    and its playback object at shutdown. Worn-headset checks remain separate.
60. **Measured performance budget.** Keep a fixed film, room and interaction matrix for each release. Record
    time to first frame, seek latency, dropped frames, worst and 99th-percentile frame time, power, memory
    after room changes, network recovery, two-hour A/V drift and shader stalls. Exercise simultaneous
    thumbnails, picture-in-picture, gapless, fades and PC streams. Use the results to coordinate scarce
    decoder sessions and set realistic budgets.
    **Desktop measured, headset power pending.** The [release matrix](release-budget.md) includes
    cold and reused-cache timings, frame drops, memory, a real loopback retry and decoded PC video.
    Preparing the next film and generating thumbnails now yield to explicitly opened panes.
    Warm runs passed 29 matrix checks. Separate rendered tests passed for thumbnails (13),
    PC windows (152), gapless (20), crossfade (14) and picture in picture (22). Room changes
    still exceed the 100 ms desktop threshold. The continuous clock test runs separately.

### Validation order

Start with isolated logic tests, then exercise the main scene and simulated media. On the playback fork,
repeat with local files, network shares, real subtitles and a slow decoder. On the headset, check the
controls, comfort, readability, sound and sustained performance. Record engine and firmware versions,
test material characteristics and pass or fail for each run without disclosing private filenames.
