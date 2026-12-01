# TotallyTiles for Windows — Implementation Plan

> **Execution note:** This is a gated port plan. Complete the shell-host
> feasibility spike and get a go/no-go decision before implementing the full
> Windows app. Follow the design in
> `docs/superpowers/specs/2026-12-01-windows-wallpaper-app-design.md`.

**Goal:** Deliver a native Windows counterpart that reproduces the current
TotallyTiles Masonry Grid and Vintage Prints wallpaper features behind desktop
icons, with settings, preview, notification-area controls, and reliable
multi-monitor behavior.

**Recommended stack:** C#/.NET 10, WPF for app UI and off-screen scene
composition, a native Win32 HWND desktop surface host, and a plain .NET engine
library with no UI or Windows-specific dependencies. The WPF-to-bitmap-to-GDI
path is a demonstrated prototype; production adoption still depends on
full-resolution image and animation performance measurements.

## Global Constraints

- Do not modify or replace the macOS Swift app as part of this port.
- Preserve behavior and defaults from the macOS feature set; use parity tests
  rather than assumptions when translating algorithms.
- The engine must not depend on WPF or Win32. The shell integration must not
  leak into layout, scheduling, or settings code.
- The wallpaper window must fail closed if it cannot be positioned safely
  behind icons and taskbar.
- Validate the shell-host behavior on Windows 11 x64 and Windows 10 22H2 x64.
  Narrow the supported OS list if the spike does not pass.
- Do not commit generated binaries, user data, or machine-specific settings.

## Phase 0: Desktop Shell Feasibility (Go/No-Go)

### Task 1: Prototype live background hosting

**Files:** Create a temporary or isolated Windows prototype; no production app
features yet.

- [x] Create a minimal native Win32 application that opens a borderless,
  non-activating, click-through test surface.
- [ ] Investigate and implement an isolated `IDesktopSurfaceHost` prototype
  that detects the live Explorer hierarchy and exercises both paths: a
  separate `WorkerW` behind the icon view when present, and the Windows 11
  `Progman` parent with z-order relative to `SHELLDLL_DefView` otherwise. Keep
  all shell discovery, HWND parenting/z-order, and recovery code in this
  component.
- [x] Verify the test surface is behind icons and taskbar; the user confirmed
  icon selection, right-click menus, taskbar interaction, and ordinary desktop
  actions work on this Windows 11 machine.
- [ ] Test Explorer restart, monitor add/remove, resolution and mixed-DPI
  changes, lock/unlock, and virtual desktop switching on Windows 11 and Windows
  10 22H2.
- [ ] Measure stability over a full workday and verify clean exit restores the
  normal desktop without leaving orphan windows.
- [ ] Record tested OS/builds, known shell behaviors, failure modes, and a
  go/no-go decision. Do not proceed to the full port until safe placement and
  recovery pass.

**Progress:** On this Windows 11 Pro x64 machine (build 26300), the hidden
attachment check verified the `Progman` parent and z-order behind
`SHELLDLL_DefView`. The native GDI surface was visibly confirmed behind the
icons; the user also confirmed icon selection, context menus, and taskbar/Start
interaction work. The WorkerW path, Explorer/display recovery,
multi-monitor/DPI, long-run stability, and other Windows versions remain
untested.

**Renderer feasibility update:** A WPF `HwndSource` attached to Explorer passed
parent/z-order inspection but did not render visibly and has been removed. The
working path keeps the proven native HWND, renders a WPF visual to an off-screen
bitmap, then uses GDI `StretchDIBits` to display those pixels. Automated
off-screen readback verified the expected background pixel
(`0x002E2218`), and the user confirmed the colored test visual appeared behind
desktop icons. This validates only the rendering handoff—not photo decoding,
animation, multi-monitor input, or performance.

Run the automated checks with `dotnet test Windows\TotallyTiles.Windows.slnx
-c Debug`, then run
`dotnet Windows\WallpaperHostSpike\bin\Debug\net10.0-windows\WallpaperHostSpike.dll
--verify-wpf-bitmap-offscreen`.

**Exit criteria:** The host stays below desktop icons, does not intercept input,
recovers from tested shell/display changes, and can fail safely. If these
criteria fail, stop and decide the compatibility/UX limitation with the user
before continuing.

## Phase 1: App and Engine Foundations

### Task 2: Create the Windows solution and build pipeline

- [ ] Create a .NET solution with a plain `TotallyTiles.Engine` class library,
  `TotallyTiles.Windows` WPF app, and focused unit-test project.
- [ ] Target .NET 10; keep the engine target framework portable and the UI
  target Windows-only.
- [ ] Add formatting, analyzers, and CI build/test commands using the repository
  conventions where applicable.
- [ ] Add a minimal app with a settings window and notification-area icon; keep
  the tested shell host behind an interface.
- [ ] Verify clean build and test commands on a Windows machine before adding
  features.

### Task 3: Port engine data models and geometry

**Parity source:** `Sources/WallpaperEngineKit/Layout/`,
`Sources/WallpaperEngineKit/Transitions/`, and
`Sources/WallpaperEngineKit/VintagePrints/`.

- [x] Define platform-neutral collection, timing, settings, transition, and
  wallpaper-mode models in C#.
- [x] Define platform-neutral image and image-pool models.
- [x] Port fractional grid geometry and all five layout presets using
  platform-neutral numeric geometry types.
- [x] Port Auto-Masonry packing with deterministic aspect-ratio inputs.
- [ ] Port timing validation, effective fade/swap calculations, jitter, and
  speed multiplier behavior.
- [ ] Port Vintage Prints scene composition, placement ranges, asset selection,
  and scene-duration settings.
- [ ] Add parity tests using fixed inputs and expected results from the Swift
  implementation; cover screen aspect ratios and edge cases.

**Progress:** The Windows engine now has the five Mac layout presets, normalized
grid geometry, Auto-Masonry packing, timing and mode models, and persisted
collection/settings models. Its versioned JSON store validates supported ranges,
writes atomically, and preserves malformed input by reporting an error rather
than replacing it with defaults. Seventeen focused .NET tests pass, covering
these initial parity behaviors. Image-pool, scheduling, and Vintage Prints
scene-composition parity remain unimplemented.

## Phase 2: Image and Scheduling Services

### Task 4: Implement collection discovery and image pool

- [x] Implement recursive discovery for JPEG, PNG, HEIC, GIF, and WebP files.
- [ ] Select and document a decoder strategy that meets format support on a
  clean supported Windows installation; do not assume optional OS codec
  extensions exist.
- [ ] Implement image metadata/aspect-ratio extraction and bounded decoding.
- [x] Decode preview photos with a 1600-pixel longest-edge bound while
  preserving their aspect ratios; log and skip photos unsupported by the
  current Windows codecs.
- [ ] Implement collection model, stable IDs, active collection, missing-folder
  and unreadable-folder state.
- [x] Watch the active folder for additions, removals, and renames. Debounce
  events, rescan after watcher errors, and expose degraded monitoring state.
- [ ] Test empty pools, unsupported/corrupt files, deletion of displayed files,
  duplicate events, and collection switching.

**Progress:** Recursive file discovery, a thread-safe image pool, and a
debounced `FileSystemWatcher` are implemented. The scanner recognizes the five
required extensions and reports missing/unreadable collection paths rather
than treating them as empty. The WPF preview now decodes selected photos,
limits their longest edge to 1600 pixels while preserving aspect ratio, and
logs/skips files the installed Windows codecs cannot decode. Decoder coverage
on clean Windows installs, watcher overflow recovery validation, and
collection switching remain open.

### Task 5: Implement central scheduling and lifecycle

- [x] Port independent jittered per-tile scheduling, preload-before-swap
  behavior, initial stagger, speed multiplier, and next-image selection.
- [ ] Centralize scheduling so all monitor surfaces receive the same swaps and
  do not diverge.
- [ ] Implement pause/resume preserving remaining schedule and continuous
  animation state; changing settings should update active scheduling without
  requiring an app restart.
- [x] Port deterministic-input Vintage Prints scene composition, including
  print placement and focal/camera motion ranges.
- [x] Implement preview scene scheduling and a 1.5-second whole-scene
  crossfade, sharing each generated scene across monitor surfaces.
- [ ] Unit-test timing bounds, empty/single-item pools, preload failures,
  pauses, mode changes, and stop/restart behavior.

**Progress:** Tile scheduling now keeps independent per-tile timers, preloads
before swapping, applies initial stagger and randomized timing, and prevents a
late preload completion from swapping after stop. Vintage Prints scene
composition now matches the Swift asset selection, placement, and motion
ranges, with deterministic random inputs for tests. Thirty-three .NET tests
pass. The desktop preview now regenerates a mirrored Vintage Prints scene every
15 seconds and crossfades the whole scene over 1.5 seconds; pause/resume,
focal/camera motion, and multi-monitor validation remain outstanding.

## Phase 3: Windows Background Renderer

### Task 6: Productize the validated desktop-surface host

- [ ] Move the Phase 0 prototype into the Windows app behind
  `IDesktopSurfaceHost`.
- [ ] Implement per-monitor bounds, DPI awareness, correct z-order, click
  transparency, and non-activation.
- [ ] Verify parent/root and z-order after attachment and before applying
  monitor-sized bounds; do not promote or resize an unattached surface.
- [ ] Detect Explorer restart and display topology/DPI changes; rebuild surfaces
  without losing the active scene.
- [ ] Add a bounded shell watchdog that revalidates parent, z-order, and monitor
  geometry, repairing only known safe states and hiding the surface otherwise.
- [ ] Ensure host failure tears down surfaces and reports a useful error rather
  than showing an ordinary floating window.
- [ ] Add Windows integration tests for z-order, interaction, recovery, and
  clean shutdown.

### Task 7: Render Masonry Grid and Vintage Prints

- [ ] Select and validate a production renderer that can render into the native
  desktop HWND and support a matching in-app preview.
- [ ] Implement reusable scene views for the preview and desktop surfaces.
- [ ] Implement cover/crop-to-fill tiles, five fixed presets, Auto-Masonry, and
  whole-grid fade when layout changes.
- [ ] Implement Crossfade, Slide, Ken Burns idle animation, and Blur-Dissolve;
  verify pause/resume and cleanup when styles change.
- [x] Implement preview photo borders, grayscale background prints, a focal
  color print, scene regeneration, and a whole-scene crossfade.
- [ ] Implement the focal-print and whole-scene zoom/rotation animations.
- [ ] Mirror identical rendered state and animation timing across monitors.
- [ ] Test one monitor and mixed-DPI multi-monitor setups, including 4K load and
  memory behavior.

**Preview progress:** The WPF/GDI prototype now renders real photos as white
paper prints, grayscale backgrounds, and one color focal print. The user
confirmed the appearance and scene crossfade on this Windows machine. First
run saves the Windows Pictures known folder and Vintage Prints defaults to the
versioned settings file. A self-contained x64 single-file preview publish
profile is available; no-argument launches stay active until `Alt+F12`.
Photo formats requiring optional Windows codecs and full-resolution
multi-monitor performance remain unvalidated.

Publish or refresh the local preview with:

```powershell
dotnet publish Windows\WallpaperHostSpike\WallpaperHostSpike.csproj -p:PublishProfile=win-x64 -o <install-directory>
```

## Phase 4: Settings and User Experience

### Task 8: Persist and validate settings

- [x] Implement the versioned JSON settings store with atomic writes and
  validation; connect it to the local app-data path for first-run defaults.
- [ ] Persist collections/paths, active collection, layout and Auto-Masonry
  settings, mode, transition, timing, Vintage Prints duration, power options,
  and launch-at-login preference.
- [ ] Preserve damaged settings for diagnosis and surface load/write failures;
  do not silently overwrite invalid data with defaults.
- [ ] If macOS settings import is included, preserve portable preferences and
  prompt the user to reselect folders whose security-scoped bookmarks cannot
  be used on Windows.
- [ ] Test defaults, round trips, schema upgrades, invalid values, and I/O
  failures.

**Progress:** The preview loads and saves first-run settings under the user's
local app-data directory, defaulting to the Pictures known folder and Vintage
Prints with a 15-second scene duration. The settings editor, applying later
changes, migrations, and recovery UX remain open.

### Task 9: Implement settings UI and live preview

- [ ] Build Collections, Layout, Transitions, General, and About sections.
- [ ] Add folder selection, collection activation/removal, active-collection
  cycling, and clear empty/error states.
- [ ] Add layout and mode controls; show only applicable controls for the
  selected mode.
- [ ] Add all transition/timing controls and Vintage Prints scene-duration
  slider.
- [ ] Embed a live preview backed by the same scene model and renderer; setting
  edits update the preview and desktop immediately.
- [ ] Verify keyboard access, display scaling, and settings persistence.

### Task 10: Add notification-area and startup controls

- [ ] Add Pause/Resume, Next Collection, Open Settings, and Quit menu actions.
- [ ] Keep tray state synchronized with settings changes, power pauses, and
  visibility pauses.
- [ ] Implement opt-in launch-at-login for the current user without requiring
  administrator privileges.
- [ ] Prevent duplicate app instances and define behavior for relaunch,
  installer upgrade, and user-initiated quit.

## Phase 5: Power, Visibility, and Release

### Task 11: Integrate Windows power and visibility behavior

- [ ] Implement pause-on-battery setting with Windows power notifications.
- [ ] Pause when the session is locked and when a full-screen app obscures the
  desktop; resume when the desktop is visible.
- [ ] Use event-driven signals where available and bound any fallback polling.
- [ ] Test transitions between AC/battery, lock/unlock, full-screen/desktop,
  pause/resume, and monitor sleep/wake.

### Task 12: Verify parity, package, and document release

- [ ] Run engine unit tests, Windows integration tests, formatting, analyzers,
  and release build on each supported Windows version.
- [ ] Manually verify every acceptance item in the design spec, including
  Windows shell restart and mixed-DPI multi-monitor behavior.
- [ ] Profile CPU, GPU, and memory with a representative 4K monitor and a large
  collection; fix regressions before release.
- [ ] Package as a per-user Windows desktop app; verify install, upgrade,
  uninstall, launch-at-login behavior, and cleanup.
- [ ] Document supported Windows builds, codec requirements, known limitations,
  diagnostics, privacy/storage behavior, and recovery steps.

**Release gate:** Do not call the Windows version feature-complete unless the
desktop-surface host passes its compatibility matrix and every current macOS
feature listed in the design spec has a corresponding verified Windows test.
