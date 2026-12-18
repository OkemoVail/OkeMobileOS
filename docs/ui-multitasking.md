# Mobile multitasking

- Swipe up from Home or an app's bottom edge, pause for 220 ms after at least 70 logical
  pixels of travel to open Recents while holding. A continuous flick still goes
  Home. `Alt+Tab` opens Recents for simulator keyboard users.
- On Home, an upward bottom-edge flick without a pause opens App Library.
- Stopping motion can enter a held switcher peek; a 220 ms tolerant dwell remains
  a fallback for sparse simulator events, not a claimed Apple algorithm. The same
  contact can move the live card, reverse down to the app, continue upward toward
  Home, or release with substantial lateral travel to select a recent app.
- Bottom-edge lateral travel with little upward movement quick-switches to the
  previous recent app on release. This is still a simplified quick-switch path.
- Browse overlapping portrait cards horizontally, tap a preview to resume, and
  swipe a preview up at least 80 pixels to commit a spring-driven offscreen exit,
  then remove the task. Small app labels sit
  above previews over blurred wallpaper; no toolbar, close buttons, or large
  instructional heading compete with the app content.
- Back dismisses Recents and returns to the current app. Home exits to Home.
- App order and previews are session-local. App views retain their state.
  Removing a task does not erase notes, stop timers, or kill terminal processes.
- Recents blocks interaction with underlying apps until its exit spring settles.
- Entering from an app captures its current rendered swipe rectangle and moves
  the live app surface into its task preview with shared position/size springs.
  The matching snapshot is hidden during live ownership. Resume expands the
  live surface from the task rectangle back to fullscreen. Other background
  task cards still use retained snapshots.
- This is not split screen or an OS process lifecycle manager. The active app
  geometry is continuous at entry; exact iOS gesture curves and momentum are
  not claimed.

## Deck continuity

Recents samples the live Home wallpaper and Home page for its blurred backdrop,
rather than substituting an unrelated wallpaper layer. During held navigation,
the whole deck follows lateral finger displacement. On release its shared spring
uses the sampled horizontal velocity; the live card settles to the deck's resting
rectangle, not the transient translated rectangle. Vertical release velocity also
feeds the live-card settle. These are implementation heuristics, not measured
Apple physics constants.
