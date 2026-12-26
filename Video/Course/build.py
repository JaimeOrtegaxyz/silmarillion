"""Build individual lessons and the continuous course from local media only."""
import argparse
import json
import os
import re
import shutil
import subprocess as sp
import tempfile
import textwrap
import wave
import zipfile
import numpy as np
from voice import ROOT, OUT, SOURCE, LENGTHS, script, destination

STUDIO = OUT/'Studio'
CHAPTERS = OUT/'Chapters'
FF = ['ffmpeg','-nostdin','-v','error','-n']
MASTER = OUT/'Silmarillion.mp4'
FREQ = 48000


def build(work):
    inputs = [s for s in sorted((ROOT/'Sources').glob('*.swift')) if s.name!='main.swift']
    sp.run(['clang','-O3','-c','Sources/Engine.c','-o',work/'engine.o'],cwd=ROOT,check=True)
    sp.run(['swiftc','-O','-j','4','-module-cache-path','build/swift-cache','-import-objc-header',
            'Sources/Engine.h',*inputs,*sorted(SOURCE.glob('*.swift')),work/'engine.o','-o',work/'lesson'],cwd=ROOT,check=True)
    return work/'lesson'


def capture(chapter, exe):
    tag=f'{chapter:02}'
    files=[STUDIO/(tag+suffix) for suffix in ('.mp4','.wav','.json')]
    if all(p.is_file() for p in files):
        check_media(files[0],LENGTHS[chapter-1]*60,0)
        return
    with tempfile.TemporaryDirectory(dir=STUDIO) as td:
        work=STUDIO/td
        # A chapter opens the previous sketch, never a user's current session.
        for src in STUDIO.glob('[0-9][0-9].json'):
            if src.stem!=tag: (work/src.name).hardlink_to(src)
        with sp.Popen([exe,str(chapter),work],stdout=sp.PIPE,cwd=ROOT) as scene:
            sp.run(FF+['-f','rawvideo','-pixel_format','rgba','-video_size','1920x1080','-framerate','24',
                   '-i','pipe:0','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
                   '-c:v','libx264','-threads','5','-preset','veryfast','-crf','16','-colorspace','bt709',
                   '-color_trc','bt709','-color_primaries','bt709','-an',work/files[0].name],stdin=scene.stdout,check=True)
            if scene.wait(): raise RuntimeError('Capture failed at chapter '+tag)
        check_media(work/files[0].name,LENGTHS[chapter-1]*60,0)
        for f in list(work.iterdir()):
            dest=STUDIO/f.name
            if dest.exists() and f.samefile(dest): continue
            if dest.exists(): raise FileExistsError(dest)
            f.rename(dest)


def check_media(movie,seconds,tracks):
    data=json.loads(sp.check_output(['ffprobe','-v','error','-of','json','-show_streams',movie]))
    video, = [s for s in data['streams'] if s['codec_type']=='video']
    sound=[s for s in data['streams'] if s['codec_type']=='audio']
    assert (video['width'],video['height'],int(video['nb_frames']))==(1920,1080,24*seconds)
    assert len(sound)==tracks and all(abs(float(s['duration'])-seconds)<0.04 for s in sound)


def stamps(secs):
    n=round(secs*1000)
    return f'{n//3600000:02}:{n//60000%60:02}:{n//1000%60:02},{n%1000:03}'


def info(chapters, meta, srt, transcript):
    offset=0
    contents=[';FFMETADATA1','title=Silmarillion / From a beat to a finished piece']
    lines=[];guide=['# Silmarillion: from a beat to a finished piece','',
        'Each numbered sketch is the state at the end of that chapter. Open the preceding sketch to follow along. Start chapter 3 with 02.json.',
        'Break-Study.json is the playable sample detour. Arrangement.json is the finished form. Export contains audio, MIDI and the sketch. Live cut is the captured performance.',
        'Voice: local Kokoro v1.0, British English Fable and Lewis blend. Instrument audio: Silmarillion.','']
    for n in chapters:
        heading,items=script(n)
        guide.append(f'## {n:02}   {heading}   /   {offset//60}:00\n')
        for name,key,a,b,_ in items:
            if len(chapters)==1:
                contents+=['[CHAPTER]','TIMEBASE=1/1',f'START={offset}',f'END={offset+20}',f'title={name}']
            elif name==items[0][0]:
                contents+=['[CHAPTER]','TIMEBASE=1/1',f'START={offset}',f'END={offset+len(items)*20}',f'title={n:02} / {heading}']
            guide.append(f'**{offset//60:02}:{offset%60:02}   {name}   /   {key}**\n\n{a} {b}\n')
            for i,line in enumerate((a,b)):
                with wave.open(str(destination(line))) as clip: dur=clip.getnframes()/clip.getframerate()
                t=offset+0.32+i*10
                lines.append(f'{len(lines)+1}\n{stamps(t)} --> {stamps(t+dur+0.25)}\n'+textwrap.fill(line,47,break_on_hyphens=False)+'\n\n')
            offset+=20
    meta.write_text('\n'.join(contents)+'\n')
    srt.write_text(''.join(lines));transcript.write_text('\n'.join(guide))


def narration(n):
    _,rows=script(n)
    data=np.zeros(24000*len(rows)*20,dtype='f4');spans=[]
    for j,line in enumerate(text for row in rows for text in row[2:4]):
        with wave.open(str(destination(line))) as clip:
            assert clip.getframerate()==24000 and clip.getnchannels()==1
            samples=np.frombuffer(clip.readframes(clip.getnframes()),dtype='<i2').astype('f4')/32768
        start=j*240000+7680;end=start+len(samples)
        rms=float(np.sqrt(np.mean(samples*samples)))
        assert 0.02<rms<0.25 and end<(j+1)*240000
        data[start:end]=samples*(0.101/rms)
        spans.append((2*start,2*end))
    return data,spans


def soundtrack(n):
    tag=f'{n:02}'
    mix=STUDIO/f'{tag}-narrated.wav'
    if mix.exists(): return
    data,spans=narration(n)
    res=sp.run(FF+['-f','f32le','-ar','24000','-ac','1','-i','pipe:0','-af','highpass=f=60',
           '-ar','48000','-f','f32le','pipe:1'],input=data.tobytes(),stdout=sp.PIPE,check=True)
    voice=np.frombuffer(res.stdout,dtype='<f4')
    music=np.memmap(STUDIO/f'{tag}.wav',dtype='<f4',mode='r',offset=56).reshape(-1,2)
    assert len(music)==len(voice) and np.max(abs(music))>0.001
    # Derive a single gain from the active half-seconds, preserving contrasts
    # such as solo versus ensemble and before/after level comparisons.
    power=np.sqrt(np.mean(music.reshape(-1,FREQ)**2,axis=1))
    active=power[power>0.006]
    gain=min(1.1,0.128/np.percentile(active,65))
    fade=np.full(len(music),gain,dtype='f4')
    for a,b in spans:
        lower=max(0,a-14400);upper=min(len(music),b+23520)
        fade[lower:a]*=np.linspace(1,0.31,a-lower)
        fade[a:b]*=0.31
        fade[b:upper]*=np.linspace(0.31,1,upper-b)
    fade[:7200]*=np.linspace(0,1,7200);fade[-23040:]*=np.linspace(1,0,23040)
    total=music*fade[:,None]+voice[:,None]
    assert np.isfinite(total).all()
    with tempfile.TemporaryDirectory(dir=STUDIO) as td:
        path=STUDIO/td/'audio.wav'
        sp.run(FF+['-f','f32le','-ar','48000','-ac','2','-i','pipe:0','-af',
                   'alimiter=limit=0.81:attack=5:release=76:level=false:latency=true','-c:a','pcm_s24le',path],
               input=total.tobytes(),check=True)
        mix.hardlink_to(path)


def assemble(numbers,output):
    duration=sum(LENGTHS[i-1] for i in numbers)*60
    if output.exists():
        check_media(output,duration,2);return
    with tempfile.TemporaryDirectory(dir=OUT) as td:
        work=OUT/td
        info(numbers,work/'meta.txt',work/'script.srt',work/'Guide.md')
        inputs=[]
        for index,suffix in enumerate(('.mp4','-narrated.wav','.wav')):
            listing=work/f'{index}.txt'
            listing.write_text(''.join(f"file '{STUDIO}/{i:02}{suffix}'\nduration {60*LENGTHS[i-1]}\n" for i in numbers))
            inputs+=['-f','concat','-safe','0','-i',listing]
        # Concat PCM, not chapter AAC, to avoid adding priming delay on every cut.
        sp.run(FF+inputs+['-i',work/'meta.txt','-map','0:v:0','-map','1:a:0','-map','2:a:0','-map_chapters','3',
                '-map_metadata','3','-metadata:s:a:0','language=eng','-metadata:s:a:0','handler_name=English · Local narration',
                '-metadata:s:a:1','language=zxx','-metadata:s:a:1','handler_name=Instrument only','-disposition:a:0','default',
                '-disposition:a:1','0','-c:v','copy','-c:a','aac','-b:a','256k','-filter:a:1','volume=0.86',
                '-movflags','+faststart',work/'out.mp4'],check=True)
        check_media(work/'out.mp4',duration,2)
        output.hardlink_to(work/'out.mp4')
        output.with_suffix('.srt').hardlink_to(work/'script.srt')
        if len(numbers)>1: (OUT/'Guide.md').hardlink_to(work/'Guide.md')
        print(output.name, duration,'s',flush=True)


def pack():
    zipname=OUT/'Practice.zip'
    if zipname.exists():return
    with zipfile.ZipFile(zipname,'x',zipfile.ZIP_DEFLATED,compresslevel=3) as zipout:
        for src in sorted(STUDIO.glob('*.json')):zipout.write(src,src.name)
        for folder in ['Export','Live cut']:
            for src in sorted((STUDIO/folder).glob('*')):
                if src.is_file():zipout.write(src,src.relative_to(STUDIO))
        for name in ('Guide.md','Silmarillion.srt'):zipout.write(OUT/name,name)
    with zipfile.ZipFile(zipname) as finished: assert finished.testzip() is None


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--executable',type=lambda p: (ROOT/p).resolve())
    parser.add_argument('--start',type=int,default=1)
    parser.add_argument('--end',type=int,default=11)
    parser.add_argument('--join',action='store_true')
    args=parser.parse_args()
    for d in (STUDIO, CHAPTERS):d.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=OUT) as td:
        exe=args.executable or build(OUT/td)
        for chapter in range(args.start,args.end+1):
            capture(chapter,exe);soundtrack(chapter)
            assemble([chapter],CHAPTERS/f'{chapter:02}.mp4')
    if args.join or (args.start==1 and args.end==11):
        assemble(list(range(1,12)),MASTER);pack()
