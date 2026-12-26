"""Build a static /studio/ from the finished course. No app, TTS or network needed."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BUILD = ROOT / 'build'
FF = ['ffmpeg', '-nostdin', '-v', 'error', '-n']


def probe(path):
    return json.loads(subprocess.check_output([
        'ffprobe', '-v', 'error', '-show_chapters', '-show_streams', '-of', 'json', path]))


def stamp(ms):
    return f'{ms//3600000:02}:{ms//60000%60:02}:{ms//1000%60:02}.{ms%1000:03}'


def cues(srt):
    for entry in srt.strip().split('\n\n'):
        _, times, *text = entry.splitlines()
        start, end = times.split(' --> ')
        def millis(t):
            h, m, s, ms = map(int, re.split('[:,]', t))
            return ((h * 60 + m) * 60 + s) * 1000 + ms
        yield millis(start), millis(end), ' '.join(text)


def encode(movie, dest, number):
    # Browsers disagree on multi-track MP4 audio selection. Encode the picture
    # once and remux it with each soundtrack. Only the selected file is loaded.
    speech = dest / f'{number}.mp4'
    music = dest / f'{number}-instrument.mp4'
    poster = dest / f'{number}.jpg'
    if all(p.exists() and p.stat().st_mtime >= movie.stat().st_mtime for p in (speech, music, poster)):
        return
    with tempfile.TemporaryDirectory(dir=dest) as temp:
        tmp = Path(temp)
        options = ['-map_chapters', '-1', '-map_metadata', '-1', '-c:a', 'aac', '-b:a', '160k',
                   '-movflags', '+faststart']
        subprocess.run(FF + ['-i', movie, '-map', '0:v:0', '-map', '0:a:0', '-c:v', 'libx264',
                             '-crf', '22', '-preset', 'medium', '-g', '96', '-pix_fmt', 'yuv420p',
                             *options, tmp / speech.name], check=True)
        subprocess.run(FF + ['-i', tmp / speech.name, '-i', movie, '-map', '0:v:0', '-map', '1:a:1',
                             '-c:v', 'copy', *options, tmp / music.name], check=True)
        subprocess.run(FF + ['-ss', '1', '-i', movie, '-frames:v', '1', '-q:v', '2',
                             tmp / poster.name], check=True)
        for file in (speech, music, poster):
            (tmp / file.name).replace(file)


def build(course, output):
    site = output / 'studio'
    media = site / 'media'
    media.mkdir(parents=True, exist_ok=True)
    chapters = []
    offset = 0
    with ZipFile(course / 'Practice.zip') as pack:
        guide = pack.read('Guide.md').decode()
        titles = re.findall(r'^## (\d\d) +(.+?) +/ +\d+:\d\d$', guide, re.M)
        subtitles = list(cues(pack.read('Silmarillion.srt').decode()))
        if [key for key, _ in titles] != [f'{n:02}' for n in range(1, 12)]:
            raise ValueError('Expected eleven numbered chapters in Guide.md')
        for number, title in titles:
            movie = course / 'Chapters' / f'{number}.mp4'
            info = probe(movie)
            steps = info['chapters']
            seconds = len(steps) * 20
            end = offset + seconds * 1000
            lines = [(a-offset, b-offset, text) for a, b, text in subtitles if offset <= a < end]
            audio = [s for s in info['streams'] if s['codec_type'] == 'audio']
            if (not steps or len(audio) != 2 or len(lines) != 2 * len(steps) or
                    any(abs(float(s['duration']) - seconds) > .05 for s in audio) or
                    any(float(s['start_time']) != 20*i for i, s in enumerate(steps)) or
                    any(not i*10000 <= a < b <= (i+1)*10000 for i, (a,b,_) in enumerate(lines))):
                raise ValueError(f'Course timing mismatch: {movie}')
            chapters.append({'id': number, 'title': title, 'steps': [
                {'title': step['tags']['title'], 'text': ' '.join(row[2] for row in lines[2*i:2*i+2])}
                for i, step in enumerate(steps)]})
            vtt = 'WEBVTT\n\n' + ''.join(f'{stamp(a)} --> {stamp(b)}\n{text}\n\n' for a,b,text in lines)
            (media / f'{number}.vtt').write_text(vtt)
            (media / f'{number}.json').write_bytes(pack.read(f'{number}.json'))
            offset = end
            print(number, title, f'{seconds}s', flush=True)
            encode(movie, media, number)
        (media / 'Break-Study.json').write_bytes(pack.read('Break-Study.json'))
    if offset != 3_000_000 or len(subtitles) != 300:
        raise ValueError('Expected the 50-minute course')
    (site / 'course.js').write_text('const course = ' + json.dumps(chapters, ensure_ascii=False, indent=2) + ';\n')
    for name in ('index.html', 'studio.css', 'studio.js'):
        shutil.copyfile(HERE / name, site / name)
    shutil.copyfile(ROOT / 'docs/logo.svg', site / 'logo.svg')
    size = sum(p.stat().st_size for p in output.rglob('*') if p.is_file())
    print(f'{site} • {size/1e6:.1f} MB')
    if size >= 1_000_000_000:
        raise ValueError('Site exceeds the GitHub Pages size limit')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--course', type=Path, default=BUILD / 'Course')
    parser.add_argument('--output', type=Path, default=BUILD / 'pages')
    args = parser.parse_args()
    build(args.course, args.output)
