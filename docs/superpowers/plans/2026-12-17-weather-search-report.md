# Weather and Home Search update

- Weather widget now includes current condition artwork and named city/condition
  labels; the hourly row uses a separate responsive region rather than overlapping
  the summary. Weather remains deterministic offline demo data, not a live feed.
- Home Search opens with a critically damped spring, blurred Home, app suggestion
  grid, bottom search field and functional QWERTY touch keyboard. Physical typing,
  backspace, space, submit, Escape and gesture dismissal remain supported.
- Accepted app motion, clipping and corner fixes remain unchanged.
- Windows native build succeeded; QML suite: 84 passed, 0 failed.
  Log: `C:\Users\fredd\AppData\Local\Temp\opencode\weather-search-final.txt`.
- Python suite: 74 run, 66 passed, 6 errors, 2 skipped. Existing errors are
  `test_cli_manifest_mismatch_and_missing_map`,
  `test_cli_unavailable_artifact_is_rejected`, `test_duplicate_json_rejected`,
  `test_exclusive_output_and_regular_input`,
  `test_existing_pinned_payload_validation_and_packaging`, and
  `test_pinned_regular_files_and_no_overwrite`: Linux paths/flags and missing
  kernel build artifacts on Windows. No boot/package behavior was changed.
- Original supplied wallpaper is bundled with provenance uncertainty documented.
  Downloaded personal-use Flyme icons remain outside the repository; default
  icons are the original iOS-inspired generated artwork.
- Offscreen tests do not establish GPU frame pacing or subjective touch feel.
