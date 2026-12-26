"""Offline speech generation. Requires only local Kokoro weights and CPU inference."""
from pathlib import Path
import argparse
import hashlib
import json
import re
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT/'build/Course'
MODELS = ROOT/'build/CourseModels'
SOURCE = Path(__file__).resolve().parent
LENGTHS = (2, 4, 5, 6, 6, 6, 5, 4, 5, 4, 3)
RATE = 24000


def script(chapter):
    title, *rows = (SOURCE/f'{chapter:02}.txt').read_text().splitlines()
    rows = [row.split('|') for row in rows if row.strip()]
    assert len(rows)==LENGTHS[chapter-1]*3 and all(len(r)==5 for r in rows)
    return title[2:], rows


def spoken(text):
    text = re.sub(r'\bWAV\b', 'wave', text)
    # British eSpeak reads “ay” as /aɪ/. Preserve the article in ordinary prose.
    text = re.sub(r'\b(Try|section|on|to|with|Copy|choose|Set|change|first|bars,) A\b',r'\1 eigh',text)
    text = re.sub(r'\bA (?=is the version|with B|again,)', 'eigh ',text)
    return text.replace('Q,','cue,').replace('Command N','Command en').replace('Command S','Command ess').replace('Command O','Command oh').replace('Command Z','Command zed')


def destination(text):
    digest = hashlib.sha256(('Fable68-Lewis32-en-gb-r1:'+spoken(text)).encode()).hexdigest()[:20]
    return OUT/'Audio'/f'{digest}.wav'


def render(numbers):
    from kokoro_onnx import Kokoro
    (OUT/'Audio').mkdir(parents=True,exist_ok=True)
    model = Kokoro(str(MODELS/'kokoro-v1.0.onnx'),str(MODELS/'voices-v1.0.bin'))
    voice = (0.68*model.get_voice_style('bm_fable') + 0.32*model.get_voice_style('bm_lewis')).astype('f4')
    for chapter in numbers:
        title,rows = script(chapter)
        times=[]
        for row in rows:
            for i,text in enumerate(row[2:4]):
                path=destination(text)
                if not path.exists():
                    speed = 1.02 if len(text)>102 else (0.965 if '?' in text else 0.985+0.015*i)
                    for _ in range(3):
                        samples,rate = model.create(spoken(text),voice=voice,lang='en-gb',speed=speed,
                                                    sentence_pause=0.19,clause_pause=0.075)
                        assert rate==RATE and np.isfinite(samples).all() and np.max(abs(samples))>0.03
                        audible=np.flatnonzero(np.abs(samples)>0.003)
                        samples=samples[max(0,audible[0]-1200):audible[-1]+2400].copy()
                        if len(samples)<=RATE*9.42: break
                        speed*=len(samples)/(8.94*RATE)
                    if not 1.5<len(samples)/RATE<9.5:
                        raise ValueError((chapter,text,len(samples)/RATE))
                    samples[:120]*=np.linspace(0,1,120);samples[-360:]*=np.linspace(1,0,360)
                    samples*=0.91/max(0.75,np.max(abs(samples)))
                    with path.open('xb') as file, wave.open(file,'wb') as w:
                        w.setparams((1,2,rate,len(samples),'NONE','not compressed'))
                        w.writeframes((samples*32767).astype('<i2').tobytes())
                with wave.open(str(path),'rb') as w:
                    assert w.getframerate()==RATE and w.getnchannels()==1
                    times.append(w.getnframes()/RATE)
        print(f'{chapter:02} {title}: {len(times)} readings, {sum(times):.1f}s voiced, longest {max(times):.2f}s',flush=True)


if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('chapters',type=int,nargs='*')
    render(ap.parse_args().chapters or range(1,12))
