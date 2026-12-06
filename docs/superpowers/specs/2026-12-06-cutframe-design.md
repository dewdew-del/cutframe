# CutFrame design

**Date:** 2026-12-06
**Status:** Approved by Dewdew (approach + design), 2026-12-06
**Source of truth for decisions:** `CLAUDE.md` in this folder (locked decisions). This doc adds the how. Where they differ, the "Calls made in this doc" section says so.

## Intent

School publication staff shoot many short clips at an event. Each one has dead time at the start and end, and some are too dark. CutFrame lets them open the whole set, trim each clip, fix its light, and press Apply. The edit is written into the original file, so there are no duplicate copies to sort out. The old version goes to the Recycle Bin.

It is PressFrame's sister app: same dark theme, same layout, same widgets, so staff who know PressFrame already know CutFrame.

Dewdew's quality bar: fast, smooth UI, no crashes or data loss, clean architecture, good UI/UX. He tests once the build is finished.

## Goals
- Batch trim (start + end, one piece kept), with keyframe snapping so the result matches what was shown.
- Light edits (Brightness, Contrast, Shadows, Highlights, Whites, Blacks), previewed live and matching the output.
- Permanent in-place edit with the Recycle Bin as the safety net.
- PressFrame look and keyboard feel.
- Installable Windows build.

## Non-goals (v1)
Exact (frame-accurate) trim mode, multi-cut, "same trim for all", mute/rotate/merge, presets, session restore, phone layout, Android, cloud.

## Anti-goals (a failure even if it "works")
- An original lost or damaged with no way back.
- A saved clip that looks different from the preview.
- UI that stutters while thumbnails load or files are being applied.
- Trim-only clips getting re-encoded (needless slowness and quality loss).

## Constraints
- Windows only. Ryzen 7 5700U, no dedicated GPU, 16 GB RAM.
- Free (₱0), offline, no account.
- Flutter desktop at `D:\flutter`.
- ffmpeg/ffprobe bundled with the app. Source: the gyan.dev 9.0.2 full build already installed via winget (has `eq`, `curves`, `libx264`). It gets copied into the repo's `windows/ffmpeg/` and installed next to the exe by CMake. Nothing is downloaded by hand.

## Approaches considered
1. **Spike first, then three parallel builders (picked).** Prove the risky part alone (mpv live filter preview == ffmpeg output), then split the work into engine / player / screens, each owning its own files. Fastest overall, and the big risk is settled before anyone builds on it.
2. **One builder, top to bottom.** Simpler coordination but slower, and Dewdew asked for parallel agents.
3. **Shared UI package with PressFrame.** Real code sharing, but any change could break PressFrame (a finished, released app). Rejected: copy the widgets instead.

## Architecture

Layered (UI → logic → data), following the `flutter-apply-architecture-best-practices` skill but kept small. No state-management package: PressFrame's `ChangeNotifier` + `ValueNotifier` pattern is enough and already proven.

```
lib/
  main.dart                  app start, MediaKit.ensureInitialized, theme, shell
  models/
    light_params.dart        6 sliders, -1..1, neutral = 0, == / hashCode / toJson
    clip.dart                path, ProbeInfo, trimStart, trimEnd, LightParams; derived: isEdited, needsReencode
    probe_info.dart          duration, width, height, codec, size, rotation, keyframes, fps, isHdr
  session.dart               ChangeNotifier: clips, selection, per-clip undo/redo, liveEdit notifier (copied pattern from PressFrame)
  engine/                    pure Dart + Process; no Flutter imports
    tools.dart               finds bundled ffmpeg/ffprobe next to the exe (dev fallback: PATH); runs with timeout + kill
    probe.dart               ffprobe JSON → ProbeInfo; keyframes from packet flags (no decoding)
    filters.dart             LightParams → filter string (shared by preview and output)
    trim.dart                snap start to keyframe, clamp, min length
    commands.dart            Clip → ffmpeg argument list (fast path / re-encode path)
    apply_job.dart           temp → verify → recycle → rename → restore dates; FileOps injected for tests
    win_files.dart           Win32 FFI: Recycle Bin (SHFileOperationW), creation/modified times (SetFileTime), drive type
    thumbnails.dart          frame grabs, disk cache in temp, bounded worker pool, cancellable
    apply_queue.dart         runs jobs: trim-only 2 at a time, re-encode 1 at a time; progress stream; cancel
  ui/
    theme.dart               copied from PressFrame
    shell.dart               top bar, step bar (1 Edit › 2 Review › 3 Apply), layout, drag-and-drop import
    player_view.dart         media_kit Video, play/pause, scrub, frame step, live vf preview, floating toolbar
    trim_timeline.dart       thumbnail strip, two handles, dimmed cut-off areas, playhead
    panels.dart              Trim / Light / File info sections (LabeledSlider copied from PressFrame)
    filmstrip.dart           adapted from PressFrame; marks for trimmed / light-edited
    review_view.dart         grid: old → new length, "re-encode" tag, untouched clips marked "skipped"
    apply_view.dart          warning, per-file progress, summary (edited / skipped / failed)
    shortcuts.dart           Space, I, O, ←/→, ↑/↓, Ctrl+Z / Ctrl+Y
```

Rules:
- `engine/` never imports Flutter, so it is unit-testable with plain `dart test` logic and fakes.
- Only `session.dart` mutates clip state. The UI reads it and calls its methods.
- Slider drags notify only `liveEdit` (repaints the preview), and the edit is committed to undo history on drag end. Same as PressFrame.
- Every `Process` call has a timeout and is killed on cancel or app exit.

## Key behaviours

### Import
Files or a folder (one level deep), plus drag and drop. Each file is probed with ffprobe, and anything ffprobe can't read as video is skipped and listed. Duplicates are dropped. Files named `.*.cutframe.tmp.*` are ignored. Probing runs a few files at a time, and clips show up in the filmstrip as they finish.

### Keyframes and trim
- Keyframes: `ffprobe -select_streams v:0 -show_entries packet=pts_time,flags -of csv` and keep packets flagged `K`. This reads packets without decoding, so it's fast even on long clips. Loaded in the background after import. Until it's done, the start handle can't be dragged and shows a small spinner.
- **Start** snaps to the nearest keyframe at or before the chosen time. **End** is free (see Calls made).
- Minimum kept length: 0.5 s.
- `I` / `O` / "Set start here" / "Set end here" use the playhead.

### Light edits → filter string (shared by preview and output)
All values -1..1, neutral = 0. If every value is 0, there's no filter and no re-encode.
- `eq=brightness={0.15*b}:contrast={1+0.5*c}`, left out if both are 0.
- `curves=master='...'`, built from points that are only included when their slider is non-zero:
  - Blacks: `bl>0 → (0, 0.12*bl)`; `bl<0 → (-0.12*bl, 0)`. Otherwise `(0,0)`.
  - Shadows: `(0.25, 0.25+0.10*s)`
  - Highlights: `(0.75, 0.75+0.10*h)`
  - Whites: `w>0 → (1-0.12*w, 1)`; `w<0 → (1, 1+0.12*w)`. Otherwise `(1,1)`.
  - x values stay strictly increasing for all inputs (≤0.12 < 0.25 < 0.75 < ≥0.88). A unit test checks this.
- Strength constants are tuned by eye during the spike and live only in `filters.dart`.
- Output chain: `{eq},{curves},format=yuv420p`.
- Preview: the same `{eq},{curves}` string set on mpv as `vf=lavfi=[...]`. mpv runs with `hwdec=auto-copy` so filters work. Before/After clears or restores `vf`.

### ffmpeg commands
Common flags: `-hide_banner -nostdin -y -map 0 -map_metadata 0 -ignore_unknown`. Add `-movflags +faststart` for mp4/mov/m4v.
- **Trim-only (fast):** `-ss {start} -i in -t {end-start} -c copy -avoid_negative_ts make_zero`
- **Light edit (re-encode):** `-ss {start} -i in -t {len} -c copy -filter:v:0 "{chain}" -c:v:0 libx264 -crf 18 -preset medium`. Only the first video stream is re-encoded. Audio and other streams are copied.
- Progress is read from `-progress pipe:1` (`out_time_us`) for the per-file progress bar.
- If the container can't hold H.264 (e.g. `.webm`), the clip fails with a plain message and the format isn't changed.

### Apply job (per clip, in this order)
0. Skip untouched clips. Stop the player if it holds this file, and cancel its thumbnail work, so our own app never locks it.
1. Write `.<name>.cutframe.tmp.<ext>` in the same folder.
2. Verify: exit code 0, size > 0, ffprobe duration within 0.5 s of `end - snappedStart`.
3. Move the original to the Recycle Bin: `SHFileOperationW(FO_DELETE, FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI)`. Check both the return value and `fAnyOperationsAborted`.
4. Rename the temp file to the original name.
5. Copy the original's creation and modified times onto the new file. These are read before step 3.

On any failure before step 3 the temp file is deleted and the original isn't touched. If step 3 fails (file locked, etc.) the temp file is deleted and the clip is reported failed. If step 4 fails after step 3, the temp file is **kept** and its path goes in the failure message, and the original can be restored from the Recycle Bin. Each clip runs exactly once. The queue never holds two jobs for the same path.

**Drives without a Recycle Bin:** on USB sticks, SD cards and network drives, Windows silently deletes for good instead of recycling. Before Apply, the drive type is checked (`GetDriveTypeW`). Clips not on a fixed drive (`DRIVE_FIXED`) are **blocked** (Dewdew, 2026-12-06): Apply skips them and reports "This drive has no Recycle Bin. Copy the clips to the laptop first." Nothing on that drive is touched. The Review step already marks them "Can't apply: no Recycle Bin on this drive", so it's no surprise at Apply time. The check runs in `apply_job.dart` before step 1 too, so it can't be bypassed.

### Performance
- Thumbnails: one ffmpeg call per clip makes the whole strip (`fps=N/duration,scale=-2:72,tile`), so it's a single process instead of dozens. Cached in `%TEMP%\cutframe\thumbs\` keyed by path + size + mtime. At most 2 workers. Work for clips scrolled out of view or removed gets cancelled.
- Probe and keyframes: at most 3 at a time, off the UI isolate's critical path (async processes; JSON parsing is small).
- Apply: trim-only jobs 2 at a time (disk-bound). Re-encode jobs 1 at a time (x264 already uses all cores). Both kinds can run at once.
- Only the selected clip is open in the player. Switching clips reuses one `Player`.
- `const` widgets and `ListenableBuilder` scoped tightly, as in PressFrame. Filmstrip and grid use lazy builders.

### UI
As described in `CLAUDE.md`, copied from PressFrame. Also:
- The floating player toolbar has Before/After, undo, redo, reset and remove from batch.
- Review: tapping a tile opens that clip in Edit.
- Apply: a confirm dialog warns that originals go to the Recycle Bin before anything starts. Cancel stops after the current files finish. Summary lists failed clips with a plain reason. Applied clips get re-probed and their edits reset, so a second Apply does nothing to them.
- Empty state: a big drop zone with "Import clips".
- Errors are always plain sentences, never raw ffmpeg output. The raw log goes to `%TEMP%\cutframe\logs\`.

## Testing
- Unit tests (`engine/`, models, session): filter strings and curve monotonicity, keyframe snapping, command building, probe parsing from saved JSON, apply job with fake FileOps (every failure step), queue concurrency and cancel, undo/redo.
- Integration tests (real ffmpeg, Windows): generate small clips with `ffmpeg -f lavfi -i testsrc2/sine`, trim them, light-edit them, check durations and that streams are kept. Recycle Bin is faked in automated tests.
- Widget tests for panels, timeline handles, filmstrip marks, review and apply views.
- `dart analyze` clean, `flutter test` green, release build works, all before handover.

## Build order
1. **Spike (gate):** one clip, Brightness slider with live mpv `vf` preview, apply with ffmpeg, compare a preview frame grab with an output frame. If mpv's filters don't work, stop and come back to Dewdew.
2. **Foundation:** project, deps, ffmpeg bundling, theme, models, session, engine interfaces.
3. **Parallel:** A engine / B player + timeline / C shell + panels + filmstrip + review + apply view. Each owns its own files, and none edits files owned by another.
4. **Integration, review, fixes, release build + installer.**

## Spike result (2026-12-06)
media_kit's bundled libmpv has no colour filters (only `format`/`scale`), so live preview failed. Dewdew picked option A: bundle the full libmpv from shinchiro's build (`mpv-dev-x86_64-20261204`, `tool/get_mpv.ps1`, git-ignored, 123 MB), installed over media_kit's copy by `windows/CMakeLists.txt`. With it, preview vs output differs by 1.62/255 (limit 8). Preview == output holds.

## Calls made in this doc (Claude's, not locked by Dewdew)
- **End handle is not snapped.** Stream copy can end on any frame. Only the start has to land on a keyframe. This deviates from "the handles snap to keyframes" in `CLAUDE.md` and makes trims more accurate with no downside.
- PressFrame widgets are copied, not shared.
- Drag-and-drop import (free from PressFrame).
- Light slider strength constants (above) get tuned during the spike.
- Bundled ffmpeg is the full build already on the machine. ffmpeg.exe + ffprobe.exe are ~228 MB each, so the installed app is ~460 MB. The installer's compression makes the download smaller. Each exe is over GitHub's 100 MB file limit, so they are git-ignored and copied in by `tool/get_ffmpeg.ps1`, and the release ships them inside the installer. Switching to the smaller "essentials" build later would need a download.
- HDR (10-bit HLG/PQ) phone clips: trim works normally. A light edit re-encodes to 8-bit SDR and may look washed out, so the Review step tags those clips "HDR: light edit may change colours".

## Open (Dewdew)
None. All decisions are locked.
