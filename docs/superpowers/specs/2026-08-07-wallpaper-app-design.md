# TotallyTiles — Live Masonry Wallpaper App (Design Spec)

Date: 2026-08-07
Status: Approved for planning

## Summary

TotallyTiles is a native macOS application that renders an animated, masonry-style
photo gallery as the desktop wallpaper. Instead of a single static image, the desktop
is tiled into a grid (fixed presets or a dynamic auto-packed masonry layout). Each
tile independently and continuously cross-fades between images drawn from a
user-selected local folder, on a randomized per-tile schedule — inspired by, and
directly reusing the proven approach from, the concept-art gallery in
`tomes_towers_and_transmutation`'s `MainMenu.ts` (preload → crossfade → promote,
staggered per-tile timers, no visible flicker).

Windows support, online image sources, and video tiles are explicitly out of scope
for v1 and noted as future directions only.

## Goals

- A macOS desktop wallpaper that is a living masonry gallery of the user's own local
  images, not a single static picture.
- Multiple layout options: hand-designed presets plus a dynamic auto-masonry packer
  driven by actual image aspect ratios.
- Multiple transition styles beyond plain crossfade, with tunable timing.
- Low resource footprint: pause/reduce animation when not visible or on battery.
- A clean settings app with a live preview, so users can tune everything without
  minimizing all windows to check the real desktop.

## Non-Goals (v1)

- Windows support (macOS-only; no portable engine abstraction is being built for it).
- Online/curated image sources (Unsplash, etc.) — local folders only.
- Video wallpaper tiles — images only; video is a documented future stretch goal.
- Per-monitor independent content — v1 mirrors the same collection/layout across all
  connected displays.
- Tagging/collections metadata beyond "a folder is a collection."

## Architecture

- **Language/frameworks**: Swift, AppKit + SwiftUI hybrid. No cross-platform runtime
  (Electron/Tauri) — chosen for best performance and native desktop-level window
  integration.
- **Desktop rendering**: One borderless `NSWindow` per connected `NSScreen`, window
  level set below the desktop-icon layer (`.desktopIconWindow - 1`) so it renders
  above the OS desktop picture but behind Finder icons, `ignoresMouseEvents = true`
  (click-through), all windows mirror identical content in v1.
- **Tile rendering**: Each tile is a `CALayer`-backed view containing two image
  sub-layers (`front`/`back`). Crossfades are driven by direct layer opacity changes
  (optionally wrapped in `CABasicAnimation` for eased timing), mirroring the reference
  implementation's front/back swap technique exactly.
- **Engine/UI separation**:
  - `WallpaperEngine` (pure Swift module, AppKit/CoreAnimation only, no SwiftUI
    dependency): owns layout computation, the image pool, per-tile scheduling,
    transition execution, and reactions to power/visibility state. Independently
    testable in isolation.
  - SwiftUI views (`SettingsStore`-driven) only read and write settings/collections
    state; they never touch the rendering layers directly. This boundary is kept
    intentionally clean so the engine could, in principle, be extracted for a future
    non-Mac target — but no such target is being built now.
- **App shell**: Standard Dock app (regular `NSApplication` activation policy) with a
  SwiftUI main settings window, plus an `NSStatusItem` (menu bar icon) for quick
  actions.

## Data Model & Content Sources

- **Collections**: A user-added folder (chosen via `NSOpenPanel`, persisted as a
  security-scoped bookmark so access survives relaunch) is a *Collection*. Multiple
  collections may exist; exactly one is *active* at a time and is mirrored to all
  displays.
- **Image pool**: Recursive scan of a collection's folder for supported image types
  (jpg, png, heic, gif, webp) builds the active pool. Only local images are supported;
  there is no tagging or curation layer beyond "which folder(s) are in this
  collection."
- **Folder watching**: Each active collection folder is monitored via `FSEventStream`
  (or `DispatchSource` file-system events) so file adds/removes update the live image
  pool without restarting the app. If a currently-displayed tile's image is deleted
  from disk, that tile simply swaps to a different pool image on its next scheduled
  cycle instead of erroring.
- **Persistence**: `SettingsStore` combines `UserDefaults` (small scalar prefs) with a
  JSON file in `Application Support` (collections list + security-scoped bookmarks,
  active collection/layout/transition, timing settings, power-saving toggles).

## Layout System

- **Presets** (`LayoutPreset`): declarative arrays of grid cells
  `(colSpan, rowSpan, position)`, expressed in fractional/proportional units (not
  fixed pixels like the original reference) so a preset scales correctly across any
  monitor resolution. Shipping with v1:
  1. **Classic Masonry** — the 8-tile asymmetric layout from the reference game
     (tall left/right tiles, wide mid/bottom tiles).
  2. **Uniform Grid** — even NxM grid, tile count configurable.
  3. **Columns** — 3–4 vertical strips, tiles stacked within each column.
  4. **Asymmetric Grid** — fewer, larger tiles for a bolder look.
  5. **Hero + Thumbnails** — one large focal tile plus a strip of small tiles.
- **Dynamic Auto-Masonry mode**: A separate, selectable "layout" that computes a
  Pinterest-style packed grid at runtime from the actual aspect ratios of images
  currently in the pool, parameterized by a user-adjustable density/tile-count
  setting. Recomputed when density changes or the pool changes significantly (e.g.
  after a folder scan/watch event adds/removes a meaningful fraction of images).
- **Fit mode**: Fixed at *cover* (crop-to-fill) for all tiles in v1 — consistent,
  clean grid edges, matching the reference implementation's behavior. Not
  user-configurable in v1.
- **Switching layouts**: Changing the active layout/preset rebuilds the tile grid;
  the transition between grid structures is a simple whole-desktop fade
  out/in rather than an animated reflow.

## Tile Transitions & Timing

- **Transition styles** (global setting, applied on every tile swap):
  - **Crossfade** (default) — direct front/back opacity swap, as in the reference.
  - **Slide** — incoming image slides in over the outgoing one from a randomized
    edge.
  - **Zoom / Ken Burns** — slow continuous scale+pan applied to the front image while
    idle; crossfade still used at the swap boundary.
  - **Blur-Dissolve** — crossfade combined with a brief blur pulse on the incoming
    image for a softer transition.
- **Timing settings** (exposed in Settings → Transitions):
  - Swap interval range (randomized min/max seconds per tile, mirroring the
    reference's `SWAP_MIN_MS`/`SWAP_MAX_MS` jitter).
  - Fade/transition duration.
  - Initial stagger delay so tiles don't swap in visible sync.
  - Global "Animation Speed" multiplier slider for quick overall tuning.
- **Scheduler**: Each tile owns an independent timer with jittered intervals. The
  next image is fully preloaded before a crossfade begins, preventing flicker or
  broken-image states — directly mirroring the reference's preload-then-swap
  pattern.

## App Shell & Settings UI

- **Main window** (SwiftUI, sidebar + detail):
  - **Collections** — add/remove folders, set the active collection.
  - **Layout** — preset picker with live thumbnail previews, plus the Auto-Masonry
    density slider.
  - **Transitions** — style picker and all timing sliders described above.
  - **General** — launch at login, power-saving toggles, multi-monitor mirroring
    note.
  - **About**.
  - **Live preview**: a scaled-down mirror of the actual desktop renderer embedded
    directly in the window, updating live as settings change, so the user doesn't
    need to minimize windows to see the real desktop.
- **Menu bar icon** (`NSStatusItem`): dropdown with Pause/Resume, Next Collection,
  Open Settings, Quit.

## Power & Visibility Awareness

- **Battery awareness**: Engine subscribes to power-source change notifications;
  when on battery, animations are paused (or slowed) per a user-configurable
  toggle.
- **Fullscreen/occlusion awareness**: Engine subscribes to app-activation and window
  occlusion-state notifications so rendering pauses whenever the desktop isn't
  visible (e.g. another app is fullscreen, screen is locked), avoiding wasted
  CPU/GPU work.
- Both behaviors are togglable in Settings → General.

## Error Handling

- Missing/deleted image files: pool entry is dropped; affected tile swaps to another
  pool image on its next cycle rather than showing a broken image.
- Empty pool (no valid images in the active collection): tiles hold their last valid
  image (or a neutral placeholder if none ever loaded) and the app surfaces a
  non-blocking notice in the main window prompting the user to add a folder.
- Revoked/broken security-scoped bookmark (e.g. folder moved or permission revoked):
  collection is marked invalid in the UI; user is prompted to re-select the folder.
- Folder-watch failures (e.g. `FSEventStream` setup error): app falls back to a
  periodic manual rescan of the collection folder and logs the degraded mode.

## Testing

- `WallpaperEngine` module is unit-testable in isolation (no SwiftUI dependency):
  layout preset math (fractional grid → concrete cell rects for arbitrary screen
  sizes), auto-masonry packing algorithm (given known aspect ratios, produces a
  sane packed layout), pool management (add/remove on watch events, deletion
  handling), and scheduler jitter bounds.
- Manual/UI verification for: live preview accuracy vs. actual desktop windows,
  menu bar controls, settings persistence across relaunch, multi-monitor mirroring,
  power/fullscreen pause behavior.

## Future Directions (explicitly out of scope now)

- Video tile support (silent, looping video clips as an alternate tile content
  type).
- Windows support (would require a separate rendering backend; no abstraction is
  being pre-built for this in v1).
- Online/curated image sources.
- Per-monitor independent layouts/collections.
- Tagging, favorites, or smart collections beyond plain folders.
