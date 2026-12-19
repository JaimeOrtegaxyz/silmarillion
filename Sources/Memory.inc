// The writer publishes interleaved float pairs as a single atomic word. The UI
// checks for overwrite after copying. A slow file dialog never stalls the DSP.
typedef union { float channel[2]; uint64_t word; } StereoPair;
enum { EventWords = (sizeof(PlayedEvent)+7)/8 };
typedef union { PlayedEvent value; uint64_t words[EventWords]; } EventPacket;
typedef struct {
    _Atomic uint64_t tag, payload[EventWords];
} EventEntry;
struct Tape {
    uint64_t capacity;
    _Atomic uint64_t *audio;
    EventEntry log[EventCapacity];
    _Atomic uint64_t published, entries;
    uint64_t head, remaining;
};

int synthEnableMemory(Synth *s, int seconds) {
    if(s->tape || seconds<0 || seconds>180) return 0;
    Tape *t=calloc(1,sizeof *t);
    if(!t) return 0;
    t->capacity=(uint64_t)(seconds*s->rate);
    if(t->capacity) {
        t->audio=calloc(t->capacity,sizeof *t->audio);
        if(!t->audio){free(t);return 0;}
    }
    s->tape=t;
    return 1;
}
static void logEvent(Synth *s, PlayedEvent value) {
    Tape *t=s->tape;
    if(!t) return;
    value.frame=t->head;
    value.bpm=s->clock.bpm;
    value.section=s->clock.section;
    EventPacket packet={.value=value};
    uint64_t n=atomic_load_explicit(&t->entries,memory_order_relaxed);
    EventEntry *slot=&t->log[n%EventCapacity];
    atomic_store(&slot->tag,0);
    for(int i=0;i<EventWords;i++) atomic_store(&slot->payload[i],packet.words[i]);
    atomic_store(&slot->tag,n+1);
    atomic_store_explicit(&t->entries,n+1,memory_order_release);
    if(value.kind<=KeyUpEvent) t->remaining=(uint64_t)(s->rate*3);
}
static inline void writePair(Tape *t,float l,float r,int running) {
    if(!t) return;
    if(!t->capacity){t->head++;return;}
    if(!running && !t->remaining && fabsf(l)+fabsf(r)<.00002f) return;
    if(t->remaining) t->remaining--;
    StereoPair pair={.channel={l,r}};
    atomic_store_explicit(&t->audio[t->head%t->capacity],pair.word,memory_order_relaxed);
    t->head++;
}
uint64_t synthFrame(Synth *s){
    return s->tape ? atomic_load_explicit(&s->tape->published,memory_order_acquire) : 0;
}
uint64_t synthOldestFrame(Synth *s) {
    Tape *t=s->tape;
    if(!t || !t->capacity) return 0;
    uint64_t end=synthFrame(s);
    // Reserve more than one render quantum for the current writer.
    uint64_t safe=t->capacity>16384 ? t->capacity-16384:0;
    return end>safe ? end-safe:0;
}
int synthReadAudio(Synth *s,uint64_t start,uint32_t frames,float *stereo) {
    Tape *t=s->tape;
    uint64_t end=synthFrame(s);
    if(!t || !t->audio || !stereo || start<synthOldestFrame(s) || start>end || frames>end-start) return 0;
    for(uint32_t j=0;j<frames;j++) {
        StereoPair pair={.word=atomic_load_explicit(&t->audio[(start+j)%t->capacity],memory_order_relaxed)};
        stereo[j*2]=pair.channel[0];
        stereo[j*2+1]=pair.channel[1];
    }
    return start>=synthOldestFrame(s);
}
int synthReadEvents(Synth *s,PlayedEvent *events,int capacity) {
    Tape *t=s->tape;
    if(!t || !events || capacity<=0) return 0;
    uint64_t end=atomic_load_explicit(&t->entries,memory_order_acquire);
    uint64_t count=capacity>EventCapacity ? EventCapacity:(uint64_t)capacity;
    uint64_t oldest=synthOldestFrame(s);
    int out=0;
    for(uint64_t j=end>count ? end-count:0;j<end;j++) {
        EventEntry *slot=&t->log[j%EventCapacity];
        if(atomic_load(&slot->tag)!=j+1) continue;
        EventPacket packet;
        for(int i=0;i<EventWords;i++) packet.words[i]=atomic_load(&slot->payload[i]);
        if(atomic_load(&slot->tag)==j+1 && packet.value.frame>=oldest) events[out++]=packet.value;
    }
    return out;
}
