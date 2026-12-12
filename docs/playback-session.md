# Main playback session

PlaybackController owns a PlaybackSession for the main screen. Main owns playlist selection,
screen presentation and publication to features. A preloaded, fading or small-screen source
has its own transport until adoption.

- Open, adoption and close advance the generation, including a retry of the same path.
  Use player.opening_id() to invalidate asynchronous work. The controller discards stale
  worker results and closes their media. Only the main source forwards format changes.
- main.current_path reads the requested identity even during opening. player.opened and
  main.file_opened also announce stand-ins so recovery controls can show an explanation.
  Use session.opened_successfully() to check that the attempt bound a real source.
- player.is_playing() is intent for a bound, playable source. BUFFERING means waiting
  for the first frame or the audio clock to start. PLAYING means clocks started with play
  requested. For later network stalls see Playback Health. Pausing retains the current target.
- player.get_position() returns the desired position. During SEEKING it follows consecutive
  skips, even when session.actual_position() still reports the previous decoded frame.
  The controller holds audio until the decoder settles or reaches the frame limit.
- RECOVERING carries position and play intent into one opening. It supersedes saved resume.
  Another opening cancels the deferred retry. FAILED covers an unsuccessful open or a broken
  hardware stream. Only clean ENDED signals may advance the queue. CLOSED has no source or intent.

Run test_playback_session, test_playback_repairs, test_watched_history, test_queue_edit,
test_decoder_recovery and test_playback_failure headless. Run test_gapless, test_crossfade
and test_pip on the playback fork with a renderer and the fixtures specified in those tests.
