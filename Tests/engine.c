#include "Engine.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int16_t reels[ReelCount*ReelFrames];

static void exercise(int instrument) {
    Synth *s=synthCreate(48000);
    assert(s && synthEnableMemory(s,1));
    synthSetReels(s,reels);
    float input[2*12345];
    for(int j=0;j<24690;j++) input[j]=.5f*sinf(j*.024f);
    for(int k=0;k<4;k++){
        if(instrument==Sample) assert(synthInstallSample(s,k,input,12345));
        RowSpec row={.instrument=instrument,.source=(k+1)%4,.bits=UINT64_MAX,.steps=64,
            .tune=k==0 ? 24:(k==1?-24:0),.colour=k%2,.tone=.5f,.gain=1.25f,.decay=1,
            .slices=k==1?16:1,.end=1,.reverse=k%2};
        if(instrument>=Piston) {
            row.articulation=(instrument+k)%5;
            row.voicing=3; row.response=.95f;
            row.grain=1;row.spread=1;row.drive=k%2;
            row.reel=(instrument+k)%ReelCount;
            row.layer=.17f+k*.24f;row.scan=k%2;row.window=k%2;
            row.input=(k+1)%4;row.coupling=k+1;row.amount=.87f;
            row.drift=1;row.depth=.95f;row.gate=22;
        }
        GridCell cells[GridSteps];
        for(int i=0;i<GridSteps;i++) cells[i]=(GridCell){.note=i%16,.decay=(i%8)/7.f,
            .tone=(i%4)/3.f,.chance=1,.rolls=5,.nudge=i%2?-.45f:.45f,
            .shade=.7f*(i%3-1),.shape=.6f*(i%3-1),.place=.8f*(i%3-1),
            .level=(i%4)/5.f,.notes=instrument>=Piston && i%2?0x481:0};
        synthSetRow(s,k,row,cells);
    }
    synthSend(s,(Command){.action=CmdTuning,.id=5,.midi=5});
    synthSend(s,(Command){.action=CmdGroove,.id=9871,.midi=4,.height=.43f});
    synthSend(s,(Command){.action=CmdTransport,.id=1,.midi=225,.height=.9f});
    synthSend(s,(Command){.action=CmdMix,.height=.9f,.force=.8f});
    float l[256], r[256], stems[256*10];
    double energy=0;
    for(int loop=0;loop<1000;loop++){
        if(instrument>=Piston) {
            if(loop%109==0) synthSend(s,(Command){.action=CmdTouch,.id=5,.pan=9,.force=.92f,.height=.8f});
            if(loop%109==88) synthSend(s,(Command){.action=CmdLift,.id=5});
            if(loop==311) synthSend(s,(Command){.action=CmdPanic});
        }
        synthRenderBuses(s,l,r,stems,256);
        for(int i=0;i<256;i++){
            assert(isfinite(l[i]) && isfinite(r[i]) && fabs(l[i])<1 && fabs(r[i])<1);
            energy+=l[i]*l[i]+r[i]*r[i];
        }
        for(int i=0;i<256*10;i++) assert(isfinite(stems[i]) && fabs(stems[i])<120);
        if(loop==102 && instrument==Sample) {
            assert(synthInstallSample(s,2,input,7));
            assert(synthInstallSample(s,0,NULL,0));
        }
    }
    assert(energy>1);
    assert(synthDrops(s)==0);
    uint64_t frame=synthFrame(s);
    assert(frame==256000);
    float out[512];
    assert(synthReadAudio(s,frame-256,256,out));
    for(int i=0;i<256;i++) assert(out[i*2]==l[i] && out[i*2+1]==r[i]);
    assert(!synthReadAudio(s,frame-48000,256,out));
    assert(!synthReadAudio(s,frame-255,256,out));
    printf("Voice %d RMS %.4f\n",instrument,sqrt(energy/512000));
    synthFree(s);
}

int main(void){
    for(int i=0;i<ReelCount*ReelFrames;i++)reels[i]=(int16_t)(32750*sinf(.114f*i));
    for(int i=0;i<SoundCount;i++) exercise(i);
    puts("DSP stress and memory wraparound passed.");
}
