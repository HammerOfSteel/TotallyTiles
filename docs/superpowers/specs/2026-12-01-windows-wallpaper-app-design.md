# TotallyTiles for Windows — Design Spec

Date: 2026-12-01
Status: Proposed

## Summary

Build a native Windows counterpart to TotallyTiles that renders the existing
animated Masonry Grid and Vintage Prints modes as the user's desktop background,
behind desktop icons and in front of the ordinary static wallpaper. It must
remain click-through, cover every connected monitor, mirror the same scene on
each monitor, and avoid replacing the user's configured static wallpaper.

The macOS Swift/AppKit application remains unchanged. The Windows application is
a separate C#/.NET desktop application. This is a platform port, not a
cross-platform rewrite of the shipping macOS app.

## Goals

- Match the current macOS feature set on Windows: collections, image discovery,
  all layouts, both wallpaper modes, all Masonry Grid transition styles and
  timing controls, live preview, settings persistence, notification-area
  controls, launch-at-login, pause controls, power/visibility awareness, and
  multi-monitor mirroring.
- Render as a live desktop background behind icons and taskbar, not as a normal
  top-level window, a video player, or a rapidly replaced static wallpaper.
- Keep the rendering/engine logic independent of WPF and Win32 so it can be
  unit-tested without a desktop session.
- Fail safely if the shell integration stops working: do not leave a window
  above desktop icons or intercept clicks.

## Non-goals

- Changing or replacing the existing macOS app or its AppKit implementation.
- Sharing the Swift package at runtime with Windows. Its app and geometry
  dependencies are macOS-specific; the Windows engine will be a C# port.
- Online image sources, video wallpaper, independent content per monitor,
  tagging, or a Windows service running outside the signed-in user session.
- ARM64 support in the first release.
- Reliance on the undocumented shell integration without an early feasibility
  and reliability gate.

## Platform and Architecture

- **Language/runtime:** C# on .NET 10 (LTS), with a Windows-only WPF application
  for app UI and a native Win32 HWND host for desktop surfaces. The current
  prototype renders a WPF visual to an off-screen bitmap and blits it into the
  native HWND with GDI. This path has passed a pixel readback and a visible
  Windows 11 test. It is a feasibility proof, not a production renderer
  decision; measure full-resolution photo rendering and animation performance
  before adopting it. Do not parent WPF `HwndSource` windows directly to the
  Explorer desktop. The engine and layout math live in a plain .NET class
  library and must not reference WPF, Win32, or Windows App SDK types.
- **Why not Swift:** Swift can target Windows, but this application depends on
  AppKit, SwiftUI, CoreAnimation, IOKit, and CoreImage. Those frameworks do not
  provide the Windows desktop integration or renderer; using Swift would still
  require a new Windows UI, rendering stack, and shell interop layer.
- **Why not only `IDesktopWallpaper`:** Microsoft's `IDesktopWallpaper`
  interface manages static wallpaper images and OS-managed image slideshows. It
  does not host a continuously rendered, multi-layer animated scene. It is not
  the rendering mechanism for this app.
- **Windows shell host:** A prototype must validate a per-monitor, click-through
  rendering window hosted at the desktop-icon layer. Support the two observed
  Explorer arrangements: attach below the icon view through a separate
  `WorkerW` when present; otherwise parent to `Progman` and order the surface
  relative to `SHELLDLL_DefView`. Determine the path from the live window
  hierarchy rather than assuming a `WorkerW` exists. This is not a documented
  public wallpaper-rendering contract. Treat it as a compatibility risk:
  isolate it behind `IDesktopSurfaceHost`, verify the resulting parent/root and
  z-order before sizing or showing the surface, monitor Explorer/shell restarts
  and display changes, and fail closed if the window cannot be safely placed.
- **Shell watchdog:** Revalidate the host parent, z-order, and monitor bounds
  after activation, display changes, and shell recreation. Repair only known
  safe states; hide the surface if validation fails. Keep this recovery loop
  separate from image scheduling and scene composition.
- **Supported OS gate:** Validate Windows 11 x64 and Windows 10 22H2 x64 in the
  shell-host prototype. A release must list only versions that pass the
  compatibility matrix; ARM64 is deferred.
- **Window behavior:** One borderless, non-activating, mouse-transparent
  surface per monitor. Windows must remain below desktop icons and taskbar,
  cover the monitor's usable desktop bounds correctly at mixed DPI/scales, and
  display the same composed scene on all monitors. Test behavior on virtual
  desktops and after Explorer restarts before declaring parity with macOS
  Spaces behavior.
- **Composition:** Masonry Grid and Vintage Prints use the same scene model and
  rendering behavior for both desktop surfaces and the in-app preview. The
  renderer must target the native Win32 surface host; keep scheduling and
  image selection centralized so mirrored monitors do not drift.
- **Process model:** A per-user-session app, started on login only when the user
  enables that setting. Do not install a service or request administrator
  privileges.
- **Preview packaging:** Provide a self-contained Windows x64 single-file
  preview executable that does not require the user to install the .NET
  runtime. A normal preview launch remains active until the user presses
  `Alt+F12`; an optional duration argument supports bounded manual tests.

## Feature Requirements

### Collections and image pool

- Users can add, remove, and activate multiple local folder collections.
- Scan folders recursively and watch the active folder for changes. If a
  watcher reports overflow or fails, perform a rescan and expose/log degraded
  monitoring rather than silently leaving stale content.
- Preserve the current supported formats: JPEG, PNG, HEIC, GIF, and WebP.
  Validate decoder availability on clean supported Windows installations;
  unsupported/corrupt files must be reported or skipped with a useful
  diagnostic, not silently treated as valid images.
- Handle file deletion, rename, unreadable folders, empty pools, and collection
  path changes without crashing or showing a permanent broken-image tile.
- Persist regular Windows paths and collection IDs. Mac security-scoped
  bookmarks are not reusable on Windows. If importing a macOS settings file is
  provided, preserve settings where possible and prompt users to reselect
  collection folders when bookmark data cannot be resolved.

### Masonry Grid mode

- Preserve the five existing layouts: Classic Masonry, Uniform Grid, Columns,
  Asymmetric Grid, and Hero + Thumbnails.
- Preserve Auto-Masonry layout and its configurable column count, computed from
  the current image aspect ratios.
- Keep cover/crop-to-fill behavior and whole-scene fade when the grid structure
  changes.
- Preserve all current transition styles: Crossfade, Slide, Ken Burns, and
  Blur-Dissolve. Ken Burns remains active while a tile is idle and pauses and
  resumes without a jump.
- Preserve configurable minimum/maximum randomized swap interval, fade
  duration, initial stagger, and global animation speed multiplier. Tiles
  preload the next image before transitioning and use independent jittered
  schedules.

### Vintage Prints mode

- Preserve the separate full-screen wallpaper mode; it is not a Masonry Grid
  transition style.
- Render 10–16 scattered tilted background prints with white borders and
  desaturated photos, plus one full-color focal print that slowly zooms and
  rotates.
- Periodically compose a fresh scene and crossfade the whole scene. Preserve
  the configurable scene duration (5–60 seconds; default 15 seconds), random
  placement, and duplicate-avoidance behavior when enough photos exist.
- Pause/resume both the scene timer and focal animation. Mirror the same
  scene and timing on every monitor.

### App shell, settings, and preview

- Provide Collections, Layout, Transitions, General, and About settings.
- Provide an in-app live preview using the same rendering and scene state as
  the desktop background.
- Provide a notification-area icon/menu with Pause/Resume, Next Collection,
  Open Settings, and Quit actions.
- Provide opt-in launch-at-login, persisted settings, and apply setting changes
  immediately without requiring a restart.
- Preserve Masonry Grid and Vintage Prints as distinct modes. Controls that do
  not apply to the selected mode must be clearly disabled or explained.
- On first run, default to the Windows Pictures known folder as the active
  collection, Vintage Prints mode, a 15-second scene duration, and no
  launch-at-login.

### Power, visibility, and display changes

- Provide the existing configurable pause-on-battery and pause-when-not-visible
  behavior.
- Pause when the session is locked and when a full-screen application obscures
  the desktop; resume when the desktop is visible again. Avoid busy polling;
  use Windows session, power, display, and window events where available.
- Rebuild per-monitor surfaces on monitor connect/disconnect, resolution or DPI
  change, and shell restart, without losing the active scene or settings.
- Respect Windows virtual desktop behavior where supported by the validated
  shell-host approach; document any platform limitation instead of claiming
  parity without testing.

## Settings and Compatibility

- Use a versioned JSON settings document under the user's local application
  data directory. Writes must be atomic, validated, and recoverable from a
  malformed or partially written file.
- Keep setting identifiers and semantics aligned with the existing app where
  practical, so defaults and future import/export remain understandable.
- Never store image contents in settings. Store collection paths, IDs,
  selected layout/mode, transition and timing values, and power/startup
  preferences.
- A failed settings load must surface a diagnostic and recover to safe defaults
  without silently overwriting the damaged file.

## Error Handling and Reliability

- If the desktop surface cannot be attached below icons, do not show it as an
  ordinary floating window. Stop the affected surface and provide a clear
  notification/diagnostic.
- If Explorer restarts or recreates desktop windows, re-discover the desktop
  host and recreate surfaces once; avoid unbounded retry loops.
- If the user exits the app, all wallpaper surfaces and file watchers are
  cleaned up and the regular Windows wallpaper remains in place.
- Bound decoded-image memory; release unused images and animations when
  collections, layouts, displays, or modes change.
- Log operational errors locally without logging image contents or unrelated
  personal data.

## Testing and Acceptance

- Unit tests cover layout geometry, preset coverage, Auto-Masonry, image-pool
  updates, timing bounds, settings validation, scene composition bounds,
  scheduling, and pause/resume state transitions.
- Golden inputs/outputs or equivalent parity cases compare the C# port's
  geometry, layout, timing, and Vintage Prints composition rules with the
  current Swift implementation.
- Windows integration tests cover desktop z-order/click-through, taskbar and
  icon interaction, mixed-DPI multi-monitor layouts, Explorer restart, display
  topology changes, session lock/unlock, full-screen pause, startup behavior,
  and virtual desktop switching.
- Verify on clean Windows 11 x64 and Windows 10 22H2 x64 installations, with
  both single and mixed-DPI multi-monitor setups. Confirm CPU/GPU/memory use
  stays within an agreed budget on a representative 4K monitor.
- Manual acceptance confirms every feature in this spec, settings persistence
  across relaunch, and no disruption to the user's normal wallpaper when the
  app is paused, stopped, or unable to attach.

## Key Risk / Go-No-Go

The ability to display animated content behind desktop icons depends on Windows
shell window behavior that is not exposed as a documented public wallpaper
rendering API. Before porting the full engine, prove on each proposed Windows
version that the app can reliably:

1. Select the correct `WorkerW` or `Progman`/`SHELLDLL_DefView` path from the
   current shell hierarchy.
2. Verify the per-monitor surface is behind desktop icons and taskbar and
   remains below ordinary application windows.
3. Keep normal icon selection, context menus, taskbar, and other desktop
   actions working.
4. Recover from Explorer restart and monitor topology/DPI changes.
5. Remain correctly placed when switching virtual desktops and locking/unlocking
   the session.

If this fails or requires fragile shell manipulation, stop and decide whether
to accept a documented limitation or use a different product approach. Do not
ship a purported wallpaper mode that merely overlays the desktop or silently
falls back to periodically changing static wallpaper.

## References

- [IDesktopWallpaper (Microsoft Learn)](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nn-shobjidl_core-idesktopwallpaper)
- [SetParent function (Microsoft Learn)](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setparent)
- [What is Windows Presentation Foundation (Microsoft Learn)](https://learn.microsoft.com/en-us/dotnet/desktop/wpf/overview/)
- [Build desktop Windows apps with the Windows App SDK (Microsoft Learn)](https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/)
- [Octos Core.cpp — desktop surface creation and placement](https://github.com/underpig1/octos/blob/master/src/Core/Core.cpp)
- [Octos Watchdog.cpp — z-order and monitor recovery](https://github.com/underpig1/octos/blob/master/src/Watchdog/Watchdog.cpp)
- [Octos license](https://github.com/underpig1/octos/blob/master/LICENSE)
