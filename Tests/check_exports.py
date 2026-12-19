"""Independent WAV and SMF readers for the musical examples exported by Tests/render.sh."""
import array
import json
import math
import pathlib
import struct
import sys

def midi_events(data):
    assert data[:4] == b'MThd'
    size, form, tracks, ppq = struct.unpack_from('>IHHH',data,4)
    assert (size,form,tracks,ppq) == (6,1,6,960)
    at=14
    def delta():
        nonlocal at
        value=0
        while True:
            b=data[at]
            at+=1
            value=value*128+(b&127)
            if b<128: return value
    stamps=[]
    count=0
    for index in range(tracks):
        assert data[at:at+4] == b'MTrk'
        size=struct.unpack_from('>I',data,at+4)[0]
        at+=8
        end=at+size
        t=0
        active=set()
        while at<end:
            t+=delta()
            status=data[at]
            at+=1
            if status==255:
                typ=data[at]
                at+=1
                size=delta()
                at+=size
                if typ==47:
                    assert at==end
                    stamps.append(t)
                continue
            assert 128<=status<160
            note,vel=data[at:at+2]
            at+=2
            assert note<128 and vel<128
            key=status%16,note
            if status>=144 and vel:
                assert key not in active, (index,'overlapping',key,t)
                count+=1
                active.add(key)
            else:
                assert key in active,(index,'extra off',key,t)
                active.remove(key)
        assert not active and at==end
    assert at==len(data) and len(stamps)==tracks and max(stamps)==min(stamps)
    return count,stamps[0]/ppq

def wav(path):
    data=path.read_bytes()
    assert data[:4]==b'RIFF' and data[8:12]==b'WAVE'
    assert struct.unpack_from('<I',data,4)[0]==len(data)-8
    at=12
    samples=None
    while at<len(data):
        tag=data[at:at+4]
        size=struct.unpack_from('<I',data,at+4)[0]
        at+=8
        if tag==b'fmt ':
            assert struct.unpack_from('<HHIIHH',data,at)==(3,2,48000,384000,8,32)
        if tag==b'data':
            samples=array.array('f',data[at:at+size])
            if sys.byteorder!='little': samples.byteswap()
        at+=size+(size&1)
    assert samples and at==len(data)
    return samples

def check(folder):
    bpm=json.loads((folder/'Sketch.json').read_text())['bpm']
    count,beats=midi_events((folder/'Notes.mid').read_bytes())
    tracks=[wav(folder/f'{name}.wav') for name in ('Mix','01 Q','02 W','03 E','04 R','05 Return')]
    n=len(tracks[0])
    assert all(len(t)==n for t in tracks)
    assert abs(beats*60*48000/bpm-n//2)<=1
    peak=0
    null=0
    energy=0
    for mix,q,w,e,r,fx in zip(*tracks):
        assert math.isfinite(mix+q+w+e+r+fx)
        null=max(null,abs(mix-q-w-e-r-fx))
        peak=max(peak,abs(mix))
        energy+=mix*mix
    rms=math.sqrt(energy/n)
    print(f'{folder.name:16} {beats:>5} beats {count:4} hits  peak {peak:.3f}  RMS {rms:.3f}  null {null:.3g}',flush=True)
    assert null<0.000002 and peak<=1 and rms>.01

if __name__=='__main__':
    base=pathlib.Path(__file__).resolve().parent.parent/'build'/'Studies'
    files=[pathlib.Path(name) for name in sys.argv[1:]] or sorted(base.iterdir())
    assert files
    for f in files:
        if f.is_dir(): check(f)
