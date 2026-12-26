# Silmarillion Studio

[Open Studio](https://jaimeortegaxyz.github.io/silmarillion/studio/) or [download the course](https://github.com/JaimeOrtegaxyz/silmarillion/releases/tag/studio-v1). For changes to the lessons or voice, see [how to regenerate the course](../Video/Course/README.md).

The site lives at `/silmarillion/studio/` on GitHub project Pages. All player paths are relative so it can also run at `/studio/` on a custom domain. `#04/10` opens chapter 4 at step 10. The site needs no server-side code, fonts, analytics or third-party player.

## Preview

From the project root, use Python 3.10+ and FFmpeg with libx264. If the local course is already rendered, skip the two downloads.

```sh
gh release download studio-v1 -p '??.mp4' -D build/Course/Chapters
gh release download studio-v1 -p Practice.zip -p Silmarillion.mp4 -D build/Course
python3 studio/build.py
open build/pages/studio/index.html
```

The generator reads the chapter markers in the eleven movies and the transcript, subtitles and sketches in the practice pack. It encodes the picture once per chapter and pairs it with each soundtrack separately for browsers without audio track selection. Existing web videos are reused unless their source movie is newer. For a fresh encode use `--output build/pages-clean`.

For HTTP testing serve `build/pages/` and visit `/studio/`. Local file previews resolve both large downloads from the default build tree. HTTP previews and production link to the corresponding release assets. Some browsers restrict local WebVTT files. The step transcript works offline.

For seeking and switching soundtracks, use a server that supports byte ranges. A matching `If-Range` validator must return 206 with the requested bytes, not an empty 304. To refresh the README screenshot, open chapter 3 near 1:27 at 1120 CSS pixels wide. Capture the page from the header through the sketch links at 2× resolution, trimming the outer margins. Save it as `docs/studio.png`.

## Publish

Keep the app repository small. Attach `build/Course/Chapters/01.mp4` through `11.mp4`, `build/Course/Practice.zip` and `build/Course/Silmarillion.mp4` to a public `studio-v1` GitHub release. Mark it as **not latest** so it does not take over the app release link.

In repository Settings → Pages, select GitHub Actions. Manually run **Publish Studio** on `main`. It builds from the release, checks the Pages size limit and publishes only `build/pages/`. This deployment owns the entire project Pages site. Include any future sibling sites in that same artifact.

The [Pages limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits) are 1 GB per site and a soft 100 GB of monthly bandwidth. Move the video files to a dedicated host if viewing grows beyond that budget.
