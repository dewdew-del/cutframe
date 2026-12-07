# CutFrame

**Live demo:** [Download the Windows installer](https://github.com/dewdew-del/cutframe/releases/latest)

CutFrame is a Windows app for batch trimming video clips and fixing their light. Open a whole event's clips, set where each one starts and ends, brighten the dark ones, and press Apply. The edit is written into the original file, so there are no duplicate copies to sort out. The old version goes to the Recycle Bin. It works offline, needs no account and costs nothing.

It is the sister app of [PressFrame](https://github.com/dewdew-del/pressframe) (same look, same flow), made for video.

## Problem I solved

A school publication shoots dozens of short clips at every event. Each one has dead time at the start and end, and some are too dark. Fixing them meant opening each clip in a video editor, trimming it, exporting a copy, and then deleting or sorting the originals. That's slow, and the folder ends up full of duplicates.

CutFrame does the whole batch in one pass. Trim and brighten every clip, review the list, press Apply. Each file is fixed in place, and the originals wait in the Recycle Bin in case you change your mind.

## Features

- **Import** any video ffmpeg can open, by file picker, folder, or drag and drop.
- **Trim** the start and end of each clip on a thumbnail timeline, with the `I` / `O` keys, or by typing the time. Trims are lossless and take seconds. The start snaps to the nearest keyframe so the result matches what you saw.
- **Light**: Brightness, Contrast, Shadows, Highlights, Whites and Blacks, previewed live on the playing video. The preview uses the same filters as the saved file.
- **Before / After** (hold `\`, or press and hold the Before / After button), undo and redo per clip, reset, delete the file (to the Recycle Bin).
- **Review** every clip before applying: old length → new length, which ones get re-encoded, which ones are untouched.
- **Apply** with a progress bar per clip and a plain summary: edited, skipped, failed. One bad file doesn't stop the batch.

## Good to know

- **Originals go to the Recycle Bin.** You can restore any of them from there.
- **USB sticks, SD cards and network drives have no Recycle Bin**, so CutFrame won't edit clips stored on them. Copy the clips to the laptop first.
- **Trim-only clips are not re-encoded**, so there's no quality loss. Clips with a light edit are re-encoded to H.264 (CRF 18): slower, about real time, with a very small quality loss.
- **The start of a trim lands on a keyframe.** On phone and camera clips that can be up to 1–2 s before where you pointed. The timeline shows the exact spot.
- **HDR phone clips** can look washed out after a light edit. Review marks them.
- `.webm` clips can't take a light edit, but trimming them works.

## Download

Download `CutFrame-Setup-1.0.2.exe` from [GitHub Releases](https://github.com/dewdew-del/cutframe/releases/latest). It installs for the current user, so no administrator password is needed.

## Keyboard shortcuts

| Key | Action |
|---|---|
| Space | Play / pause |
| I / O | Set start / end at the playhead |
| Left / Right | One frame back / forward |
| Up / Down | Previous / next clip |
| `\` (hold) | Show the clip before its light edit |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| F1 | Show this list in the app |

## Build from source

Needs the Flutter SDK, ffmpeg (`winget install Gyan.FFmpeg`) and 7-Zip. Then, from the repo root:

```
powershell -ExecutionPolicy Bypass -File tool\get_ffmpeg.ps1
powershell -ExecutionPolicy Bypass -File tool\get_mpv.ps1
flutter pub get
flutter run -d windows
```

The two scripts copy `ffmpeg.exe`, `ffprobe.exe` and a full `libmpv-2.dll` into `windows\`. They're too big for git, so they're ignored. media_kit's own libmpv has no colour filters, so the live light preview needs the full build.

Tests:

```
flutter test
flutter test integration_test/apply_e2e_test.dart -d windows
flutter test integration_test/preview_match_test.dart -d windows
flutter test integration_test/playback_test.dart -d windows
flutter test integration_test/app_smoke_test.dart -d windows
```

Run the integration tests one file at a time (Flutter desktop can't relaunch the app between files).

Release build and installer ([Inno Setup](https://jrsoftware.org/isinfo.php), free):

```
flutter build windows --release
ISCC installer\cutframe.iss
```

## Built with

Flutter and Dart, [media_kit](https://github.com/media-kit/media-kit) (mpv) for playback, [ffmpeg](https://ffmpeg.org) for editing (the [gyan.dev](https://www.gyan.dev/ffmpeg/builds/) build), the full libmpv from [shinchiro's builds](https://github.com/shinchiro/mpv-winbuild-cmake), and `win32`, `file_picker`, `desktop_drop`, `path`.

ffmpeg and mpv are GPL-licensed. CutFrame bundles them unmodified.

The design is in `docs/superpowers/specs/2026-12-06-cutframe-design.md`.
