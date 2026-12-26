# Rebuild the Silmarillion course

The [Studio release](https://github.com/JaimeOrtegaxyz/silmarillion/releases/tag/studio-v1) preserves the exact finished sound and picture. For a website change or a fresh preview, [build from that release](../../studio/README.md). You do not need the original Mac, voice model, intermediate WAVs or a new render.

Use the steps below to change the lessons or regenerate the course. For the original app and renderer, start from `studio-v1` in a fresh checkout. Run commands from the repository root in a graphical macOS session. Use a path without apostrophes for FFmpeg's concat lists. Allow at least 8 GB of free disk space.

## Set up local narration

The original render used Apple Silicon, Swift 6.3.2, Python 3.11.4 and FFmpeg 9.0.2. Install Xcode Command Line Tools and use an FFmpeg build with `ffprobe`, `libx264` and AAC. The built-in audio bank is in `Materials/Reels.pcm`.

```sh
mkdir -p build/CourseModels build/swift-cache
python3.11 -m venv build/CourseTools
py=build/CourseTools/bin/python
"$py" -m pip install kokoro-onnx==0.7.0 numpy==2.4.6 onnxruntime==1.32.0 phonemizer==3.6.0 espeakng-loader==0.2.4
gh release download model-files-v1.0 --repo thewh1teagle/kokoro-onnx \
  -p kokoro-v1.0.onnx -p voices-v1.0.bin -D build/CourseModels
shasum -a 256 -c <<'SUMS'
7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5  build/CourseModels/kokoro-v1.0.onnx
bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d  build/CourseModels/voices-v1.0.bin
SUMS
```

After setup, speech and picture generation run locally without API keys. `voice.py` blends `bm_fable` at 68% and `bm_lewis` at 32% in British English. It adjusts pronunciations, fits two readings per step and writes 24 kHz mono speech to `build/Course/Audio/`. The clip cache is disposable. Regenerated speech may vary slightly. If changing the voice or timing, change the cache prefix in `destination()` or use a fresh build tree.

## Render

```sh
py=build/CourseTools/bin/python
"$py" -B Video/Course/voice.py
"$py" -B Video/Course/build.py
```

For a short first check, run `voice.py 1` then `build.py --end 1`. The full commands above resume a partial run. For a range, use `build.py --start 3 --end 4` after rendering chapters 1 and 2. Chapter 3 onwards opens the previous numbered sketch. Chapter 8 saves the sampled version as `Break-Study.json` before restoring the arrangement path. `--join` expects all chapters to be present.

A chapter script starts with `# Title`. Each following row is a 20-second step:

```text
Step name|Shortcut or hint|First spoken line|Second spoken line|0 action;4 action;12 action
```

- `main.swift` advances the real instrument in 2,000-sample blocks at 48 kHz, one block per video frame. `Actions.swift` maps the timestamped actions to app controls and gestures. `Screen.swift` composites the native interface, pointer and lesson text at 1920 × 1080, 24 fps.
- `build.py` streams frames into FFmpeg. It lowers the instrument during speech, brings it back between readings and assembles a second instrument-only soundtrack. The master joins uncompressed sound before AAC encoding to avoid gaps between chapters.
- Intermediate movies, instrument audio, narrated mixes and sketches live in `build/Course/Studio/`. The renderer reopens sketches and checks for dropped engine events. Existing outputs are reused, **not** invalidated by script edits. Use a clean checkout for a revised edition, especially when changing notes that later chapters inherit.

## Verify and archive

```sh
python3 Tests/check_exports.py build/Course/Studio/Export
ffmpeg -v error -xerror -i build/Course/Silmarillion.mp4 -map 0:v -map 0:a -f null -
ffprobe -v error -show_entries stream=codec_name,nb_frames,duration:chapter_tags=title -of compact build/Course/Silmarillion.mp4
unzip -tq build/Course/Practice.zip
python3 studio/build.py
```

Expect 11 chapters, 150 steps, 300 readings, 72,000 frames and two 3,000-second soundtracks. Check speech against gestures, especially letter names and shortcuts. The course release contains `Chapters/01.mp4` through `11.mp4`, `Silmarillion.mp4` and `Practice.zip`. The ZIP includes the transcript, master subtitles, editable sketches, a live take, stems and MIDI. Individual web captions are derived from the master subtitles.

Keep generated files out of Git. Publish a new release tag for a revised edition and update the [deployment workflow](../../.github/workflows/studio.yml), player download links and README together. Verify the remote assets and live player before discarding local outputs.
