# CutFrame

**Status:** In progress (v1.0.0 built 2026-12-07, waiting for Dewdew's testing)
**Sister app of:** PressFrame (`D:\dev\pressframe`). Same look and flow, but for video.

## What it is
A Windows desktop app for batch trimming videos, plus basic light editing. Import a set of clips, set the start and end of each one, adjust the light if needed, then apply. The edit is written **into the original file** (permanent edit), not exported as a new copy. The old version goes to the Recycle Bin.

Example: a school publication shoots 30 clips at an event. Each clip has dead time at the start and end, and some are too dark. Open all 30, trim each one, brighten the dark ones, press Apply, done. No duplicate files.

## UI / UX (copied from PressFrame)
Same layout, same dark theme, same widgets. Reuse PressFrame's theme, top bar, filmstrip, step bar, collapsible panel sections, sliders and number boxes where possible.

- **Top bar:** app logo + name, `Import ▾` (files / folder), step bar `1 Edit › 2 Review › 3 Apply`, `⋮` menu, `?` help.
- **Center:** video player for the current clip (play/pause, scrub, frame step). "Scroll to zoom, drag to move" like PressFrame is not needed.
- **Floating toolbar on the player** (same spot as PressFrame's): Before / After (light edits), undo, redo, reset, delete the file (to the Recycle Bin).
- **Below the player:** trim timeline. It's a thumbnail strip of the clip with two handles (start, end). The cut-off area is dimmed and a playhead shows the current time. The handles snap to keyframes (see Trim below), so what you see is what you get.
- **Right panel** (collapsible sections, like PressFrame):
  - **Trim:** Start and End time boxes (editable), "Set start here" / "Set end here" buttons, resulting length.
  - **Light:** Brightness, Contrast, Shadows, Highlights, Whites, Blacks (same sliders and number boxes as PressFrame). The preview updates live.
  - **File info:** name, length, resolution, size, codec.
- **Bottom filmstrip:** clip thumbnails, `12 / 33` counter, blue `Next` button. Small marks on clips that have a trim and/or light edit.
- **Review step:** grid of all clips showing old length → new length, a "light edited" tag, and which clips are untouched (those are skipped on Apply).
- **Apply step:** progress bar per file, then a summary (edited / skipped / failed). Show a warning first: "Originals will be moved to the Recycle Bin."

Keyboard: Space play/pause, `I` set start, `O` set end, ←/→ step one frame, ↑/↓ prev/next clip, Ctrl+Z / Ctrl+Y undo/redo (match PressFrame's shortcuts).

## How the permanent edit works (technical, decided)
- Tool: **ffmpeg** bundled with the app.
- For each edited clip:
  1. Write the result to a temp file in the **same folder** (`.<name>.cutframe.tmp.<ext>`, same extension as the original).
  2. Check it: ffmpeg exit code 0, file size > 0, ffprobe duration within ~0.5 s of the expected length.
  3. Move the original to the **Recycle Bin** (Windows shell `SHFileOperation` with `FOF_ALLOWUNDO`, or `IFileOperation`).
  4. Rename the temp file to the original name.
- If any step fails, the original stays where it is and the temp file is deleted. If step 3 fails, stop that file and report it.
- Copy the original's "date created" / "date modified" onto the new file (people sort clips by date).
- Keep metadata (`-map_metadata 0`) and all streams (`-map 0`).
- Never run two jobs on the same file at once. Skip files that are open/locked and report them.

### Trim (Fast only)
- Trim-only clips: stream copy (`-c copy`). No quality loss and it takes seconds, but cuts land on keyframes (can be ~1–2 s off on phone/camera clips). Use ffprobe to read keyframe times and snap the handles to them in the UI.

### Light edits (needs re-encoding)
- Light changes can't be done with stream copy, so **only clips with light edits get re-encoded** (`-c:v libx264 -crf 18 -preset medium`, audio copied with `-c:a copy`). Trim-only clips still use the fast path above.
- Re-encoding is slower (about real-time or slower on the Ryzen 5700U, no GPU) and has a very small quality loss at CRF 18. The Review step marks these clips "re-encode" so the user knows.
- Since a re-encoded clip is decoded fully anyway, its cut can be frame-exact. Still keep keyframe snapping for consistency in v1.
- Slider → ffmpeg filter mapping:
  - Brightness / Contrast → `eq=brightness=..:contrast=..`
  - Shadows / Highlights / Whites / Blacks → `curves` (build the curve points from the slider values)
- Preview: apply the same filter string live in the player through mpv's `vf` property (media_kit is built on mpv), so the preview matches the output.
- Output container: keep the original's extension. If the original codec/container can't hold H.264 (rare), report that clip as failed instead of changing its format.

## Stack (decided)
- Flutter desktop, Windows only. Shares UI code with PressFrame.
- Video playback + live filter preview: `media_kit` (mpv).
- Editing: bundled `ffmpeg.exe` / `ffprobe.exe`, run via `Process`.
- Recycle Bin: Win32 shell call through `package:win32` (FFI).
- Thumbnails for the timeline/filmstrip: ffmpeg frame grabs, cached in a temp folder.
- No server, no account, fully offline. ₱0.

## Locked decisions (Dewdew, 2026-12-06)
1. **Platform:** Windows only.
2. **Safety net:** originals go to the Recycle Bin, not deleted for good.
3. **Trim mode:** Fast (keyframe) only. No Exact mode.
4. **Cut type:** start + end only (one piece kept).
5. **Batch:** trim each clip on its own. No "same N seconds for all clips" button.
6. **Formats:** whatever ffmpeg can open. No fixed list.
7. **Extras:** basic light editing (PressFrame's Light section). No mute, rotate or merge.
8. **Name:** CutFrame.

## Done checklist
- [x] Installable build (EXE / installer): `build/installer/CutFrame-Setup-1.0.1.exe`
- [ ] README with screenshots + download link near the top
- [ ] 30-second demo video
- [ ] "Problem I solved" note
- [x] Pushed to GitHub (`dewdew-del/cutframe`)
