#include "Engine.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

enum { Voices=40, Queue=256, Modes=7, Size=8192, EchoSize=131072 };
typedef struct {
    int id, down, bus;
    float phase[Modes], env[Modes], decay[Modes], gain[Modes];
    float hz, target, y, toY, pl, pr, ring, air, strength, age;
    uint32_t noise;
} Voice;
#include "Rhythm.inc"
#include "Studio.inc"
typedef struct Tape Tape;
struct Synth {
    Clock clock;
    Studio studio;
    Edit commands[Queue];
    _Atomic unsigned write, read;
    _Atomic int drops;
    _Atomic float space, level;
    ClipSlot clips[4];
    Tape *tape;
    Voice voices[Voices];
    double rate;
    float dt, room, volume, table[Size+1];
    float line[4][Size], damp[4];
    float echo[2][EchoSize], memory[2], send;
    unsigned pos, length[4];
    uint32_t random;
};
#include "Memory.inc"

Synth *synthCreate(double rate) {
    Synth *s=calloc(1,sizeof *s);
    if (!s) return NULL;
    s->rate=rate;
    s->dt=1/rate;
    s->random=239;
    Clock *c=&s->clock;
    c->queued=-1;
    c->step=-1;
    c->bpm=112;
    c->increment=112.0/(15*rate);
    c->seed=239;
    c->form=(Form){{0,1,2,3},{1,1,1,1},4,{0}};
    atomic_init(&c->position,-1);
    for(int i=0;i<=Size;i++) s->table[i]=sin(2*M_PI*i/Size);
    double lengths[]={.0353,.0427,.0531,.0617};
    for(int i=0;i<4;i++) s->length[i]=(int)(rate*lengths[i])|1;
    synthControls(s,.38,.7);
    return s;
}
void synthFree(Synth *s) {
    if(!s) return;
    if(s->tape) {free(s->tape->audio);free(s->tape);}
    for(int i=0;i<Rows;i++){
        free(s->clips[i].playing);
        free(atomic_load(&s->clips[i].retired));
        free(atomic_load(&s->clips[i].pending));
    }
    free(s);
}
void synthSetReels(Synth *s,const int16_t *reels) { s->studio.reels=reels; }
void synthControls(Synth *s,float room,float volume) {
    atomic_store(&s->space,room);
    atomic_store(&s->level,volume);
}
// One main-thread producer and one render-thread consumer. Queue payloads
// are written completely before the producer releases its index.
static Edit *reserve(Synth *s){
    unsigned w=atomic_load_explicit(&s->write,memory_order_relaxed);
    if(w-atomic_load_explicit(&s->read,memory_order_acquire)>=Queue){
        atomic_fetch_add(&s->drops,1);
        return NULL;
    }
    return &s->commands[w%Queue];
}
static void commit(Synth *s) {atomic_fetch_add_explicit(&s->write,1,memory_order_release);}
void synthSend(Synth *s,Command cmd) {
    Edit *p=reserve(s);
    if(!p) return;
    p->message=cmd;
    commit(s);
}
void synthSetKit(Synth *s,int index,RowSpec spec,const GridCell *cells,const RowSpec *slots) {
    if(index<0 || index>=SlotCount || spec.steps<1 || spec.steps>GridSteps) return;
    Edit *p=reserve(s);
    if(!p) return;
    p->message=(Command){.id=index,.action=100};
    p->row.voice=spec;
    p->row.voice.kit=slots!=NULL;
    if(slots) memcpy(p->row.kit,slots,sizeof p->row.kit);
    if(cells) memcpy(p->row.cell,cells,sizeof p->row.cell);
    else memset(p->row.cell,0,sizeof p->row.cell);
    commit(s);
}
void synthSetRow(Synth *s,int index,RowSpec spec,const GridCell *cells) {
    synthSetKit(s,index,spec,cells,NULL);
}
void synthSetForm(Synth *s,const int32_t *order,int length,const int32_t *bars,const int32_t *degrees) {
    if(length<1 || length>PartLimit) return;
    Edit *p=reserve(s);
    if(!p) return;
    p->message=(Command){.action=101};
    p->form.length=length;
    for(int i=0;i<length;i++) p->form.order[i]=clampInt(order[i],0,3);
    for(int i=0;i<Sections;i++) {
        p->form.bars[i]=clampInt(bars[i],1,16);
        p->form.degrees[i]=clampInt(degrees[i],-7,7);
    }
    commit(s);
}
int synthDrops(Synth *s){return atomic_load(&s->drops);}

// Clips are immutable. Only the producer allocates and frees sample storage.
// Publication and retirement each have a single atomic hand-off.
void synthCollectSamples(Synth *s) {
    // Consumer hands spent clips back to the main thread. Polling also covers
    // a replacement that arrived during an earlier block's hand-off.
    for(int i=0;i<Rows;i++) {
        ClipSlot *slot=&s->clips[i];
        if(atomic_load(&slot->retired)) free(atomic_exchange(&slot->retired,NULL));
    }
}
int synthInstallSample(Synth *s,int row,const float *stereo,uint32_t frames) {
    if(row<0 || row>=Rows || frames>30*s->rate || (!stereo && frames)) return 0;
    ClipSlot *slot=&s->clips[row];
    Clip *clip=malloc(sizeof(Clip)+frames*2*sizeof(float));
    if(!clip) return 0;
    clip->frames=frames;
    if(frames) memcpy(clip->audio,stereo,frames*2*sizeof(float));
    free(atomic_exchange(&slot->retired,NULL));
    free(atomic_exchange(&slot->pending,clip));
    return 1;
}
static void consumeSamples(Synth *s) {
    for(int i=0;i<Rows;i++){
        ClipSlot *slot=&s->clips[i];
        if(!atomic_load(&slot->pending) || atomic_load(&slot->retired)) continue;
        Clip *clip=atomic_exchange(&slot->pending,NULL);
        if(!clip) continue;
        for(int n=0;n<Polyphony;n++){
            Drum *d=&s->clock.drum[n];
            if(d->row==i && d->type==Sample) d->env=0;
        }
        atomic_store(&slot->retired,slot->playing);
        slot->playing=clip;
    }
}
static void apply(Synth *s,Command c,int bus,uint32_t noise) {
    Voice *v=NULL;
    float lowest=INFINITY;
    for(int i=0;i<Voices;i++) {
        Voice *a=&s->voices[i];
        if(c.action==CmdPanic) {a->down=0;a->id=0;a->ring=0; continue;}
        if(a->id==c.id && a->down) {
            if(c.action==CmdRelease) {a->down=0;continue;}
            a->down=0;
        }
        float score=a->down*2+a->env[0]+a->air;
        if(score<lowest) {v=a;lowest=score;}
    }
    if(c.action!=CmdKey) return;
    *v=(Voice){.id=c.id,.down=1,.bus=bus,.y=c.height,.toY=c.height,.strength=c.force,.noise=noise};
    v->hz=v->target=440*exp2f((c.midi-69)/12);
    v->pl=sqrtf(0.5f-.32f*c.pan);
    v->pr=sqrtf(0.5f+.32f*c.pan);
    v->ring=expf(-s->dt/(.065f+.62f*c.height*c.height));
    float gains[]={1,.46,.27,.19,.13,.1,.07};
    float times[]={1.6,1.1,.63,.42,.28,.22,.13};
    for(int i=0;i<Modes;i++) {
        v->gain[i]=gains[i]*c.force;
        v->env[i]=1;
        v->decay[i]=expf(-s->dt/(times[i]*(.14f+1.25f*c.height)*sqrtf(220/v->hz)));
    }
}
static inline float wave(Synth *s,float x) {
    if (x >= 1 || x < 0) x -= floorf(x);
    float p=x*Size;
    int i=(int)p & (Size-1);
    return s->table[i]+(p-floorf(p))*(s->table[i+1]-s->table[i]);
}
static inline float wrap(float p){return p-floorf(p);}
static inline float soft(float x){return x/(1+.98f*fabsf(x));}
static inline float hz(int midi){return 440.f*exp2f((midi-69)/12.f);}

#include "Voices.inc"
#include "Instruments.inc"
#include "Ensemble.inc"
#include "Space.inc"
#include "RhythmDSP.inc"

static inline void resonators(Synth *s,float *bus){
    static const float ratios[]={1,2.002,3.006,4.018,5.045,6.09,8.17};
    float dt=s->dt;
    for(int j=0;j<Voices;j++) {
        Voice *v=&s->voices[j];
        if(!v->down && v->env[0]+v->air<.00005f) continue;
        v->age+=dt;
        float y=v->y, bow=y*y*v->down;
        v->air+=(bow-v->air)*dt*(v->down?5:10);
        float step=dt*v->hz*(1+.0018f*v->air*wave(s,wrap(v->age*4.7f)));
        float sample=0, bright=1;
        for(int k=0;k<Modes;k++) {
            float p=wrap(v->phase[k]+step*ratios[k]);
            v->phase[k]=p;
            float sustain=v->air*(k<3?.54f:.22f);
            sample+=wave(s,p)*v->gain[k]*bright*(v->env[k]+sustain);
            v->env[k]*=v->decay[k]*(v->down?1:v->ring);
            bright*=.48f+.54f*y;
        }
        if(v->age<.016f) {
            sample+=noiseValue(&v->noise)*.078f*v->strength*(1-v->age/.016f);
            sample*=fminf(1,v->age*850);
        }
        bus[2*v->bus]+=sample*v->pl;
        bus[2*v->bus+1]+=sample*v->pr;
    }
}
static inline void roomAndDelay(Synth *s,float *l,float *r) {
    Clock *c=&s->clock;
    s->send+=(c->delay-s->send)*s->dt*46;
    // Dotted eighth, with channel exchange and low-passed repeats.
    unsigned lag=(unsigned)(3/c->increment);
    unsigned read=(s->pos-lag)%EchoSize;
    for(int k=0;k<2;k++) s->memory[k]+=.19f*((s->pos<lag?0:s->echo[k][read])-s->memory[k]);
    s->echo[0][s->pos%EchoSize]=*l*s->send+s->memory[1]*c->feedback;
    s->echo[1][s->pos%EchoSize]=*r*s->send+s->memory[0]*c->feedback;
    *l+=s->memory[1];
    *r+=s->memory[0];
    float sum=0;
    for(int k=0;k<4;k++) {
        float tap=s->pos<s->length[k]?0:s->line[k][(s->pos-s->length[k])%Size];
        s->damp[k]+=.41f*(tap-s->damp[k]);
        sum+=s->damp[k]*.5f;
    }
    for(int k=0;k<4;k++) s->line[k][s->pos%Size]=
        (k%2 ? *l:*r)*(k<2?.5f:-.5f)+(sum-s->damp[k])*(.62f+.29f*s->room);
    s->pos++;
    *l+=s->room*(s->damp[0]-s->damp[2]);
    *r+=s->room*(s->damp[1]-s->damp[3]);
}
void synthRenderBuses(Synth *s,float *left,float *right,float *stems,int frames) {
    consumeSamples(s);
    unsigned r=atomic_load_explicit(&s->read,memory_order_relaxed);
    unsigned w=atomic_load_explicit(&s->write,memory_order_acquire);
    if(r!=w) {
        while(r!=w) control(s,&s->commands[r++%Queue]);
        // In particular, cancelling a sound preview on an older sketch
        // restores its original return and master circuit.
        int studio=0;
        for(int i=0;i<LiveBase;i++) if(s->clock.rows[i].voice.instrument>=Piston) studio=1;
        for(int i=0;i<Rows;i++) if(s->clock.held[i] &&
             s->clock.rows[LiveBase+i].voice.instrument>=Piston) studio=1;
        s->studio.enabled=studio;
    }
    atomic_store_explicit(&s->read,r,memory_order_release);
    float room=atomic_load(&s->space),volume=atomic_load(&s->level);
    Clock *c=&s->clock;
    for(int n=0;n<frames;n++) {
        tick(s);
        float bus[2*StemCount]={0};
        resonators(s,bus);
        percussion(s,bus);
        float sends[2]={0};
        if(s->studio.enabled) {
            float music[2*Rows]={0};
            ensemble(s,music);
            for(int k=0;k<2*Rows;k++) bus[k]+=music[k];
            linkStrips(s,bus,sends);
        }
        s->room+=(room-s->room)*s->dt*30;
        s->volume+=(volume-s->volume)*s->dt*80;
        float g=.39f*s->volume;
        float l=0,b=0;
        for(int k=0;k<StemCount;k++){
            l+=bus[2*k]; b+=bus[2*k+1];
            if(stems) {
                stems[(n*StemCount+k)*2]=bus[2*k]*g;
                stems[(n*StemCount+k)*2+1]=bus[2*k+1]*g;
            }
        }
        fold(s,&l,&b);
        repeatSlice(s,&l,&b);
        if(s->studio.enabled) {
            hall(s,sends,&l,&b);
            left[n]=master(l*g);
            right[n]=master(b*g);
        } else {
            roomAndDelay(s,&l,&b);
            left[n]=soft(l*g);
            right[n]=soft(b*g);
        }
        writePair(s->tape,left[n],right[n],c->running);
        if((++c->stride&15)==0){
            unsigned index=atomic_load(&c->sample);
            atomic_store(&c->scope[index&255],.5f*(left[n]+right[n]));
            atomic_store(&c->sample,index+1);
        }
    }
    if(s->tape) atomic_store_explicit(&s->tape->published,s->tape->head,memory_order_release);
    atomic_store(&c->current,c->section);
    atomic_store(&c->partBar,c->bar);
    atomic_store(&c->launch,c->launchAt);
    atomic_store(&c->formIndex,c->order);
    atomic_store(&c->position,c->running?(int64_t)((c->step+c->phase)*1000000.0):-1);
    atomic_store(&c->publishedGeneration,c->generation);
}
void synthRender(Synth *s,float *left,float *right,int frames) {
    synthRenderBuses(s,left,right,NULL,frames);
}
