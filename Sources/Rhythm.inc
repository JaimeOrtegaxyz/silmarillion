enum { Rows=4, Sections=4, LiveBase=Rows*Sections, SlotCount=LiveBase+Rows,
       PartLimit=16, Polyphony=48, Pending=36, VoiceBus=4 };

typedef struct {
    uint32_t frames;
    float audio[];
} Clip;
typedef struct {
    _Atomic(Clip *) pending, retired;
    Clip *playing;
} ClipSlot;
typedef struct {
    RowSpec voice;
    GridCell cell[GridSteps];
    RowSpec kit[8];
} Row;
typedef struct {
    int32_t order[PartLimit], bars[Sections], length, degrees[Sections];
} Form;
typedef struct {
    Command message;
    union { Row row; Form form; };
} Edit;

typedef struct {
    int row, type, note;
    float age, env, decay, hz, x, gain, carrier, mod, sweep, bend, filter, low, pan;
    float partial[6], pitch[6], accent, colour, attack, z1, z2;
    float modPhase, slow, life;
    double cursor, speed;
    int start, end;
    uint32_t noise;
} Drum;

typedef struct {
    int count, total, row, degree;
    double next, interval;
    float velocity, tone, decay, gate;
    unsigned notes;
    RowSpec voice;
    uint32_t noise;
} Burst;

typedef struct {
    Row rows[SlotCount];
    Form form;
    int section, queued, chain, scale, held[Rows], transpose, solo;
    int generation;
    _Atomic int publishedGeneration;
    int launchAt, bar, order, seed, cycle, bpm, earlyChecked, skip[Rows], early[Rows];
    float swing, delay, feedback;
    unsigned arp;
    int keyPitch[8];
    int running, step, selected, root;
    double phase, increment;
    float scatter, duck, repeat, wet, tape[2][65536];
    float history[2][131072], rate;
    unsigned write, origin, age, duration;
    unsigned cursor, start, slice, head;
    _Atomic int current, partBar, formIndex, launch;
    _Atomic float scope[256];
    _Atomic unsigned sample;
    unsigned stride;
    Drum drum[Polyphony];
    Burst pending[Pending];
    float glide[Rows];
    _Atomic int64_t position;
    _Atomic int hit[Rows], lastDegree[Rows];
} Clock;

// Intervals in semitones from D. The first four tunings retain v1 note names.
static const int scales[][13] = {
    {4,0,3,7,10}, {6,0,1,3,7,8,10}, {5,0,2,5,7,9}, {6,0,1,5,6,7,11},
    {7,0,2,3,5,7,8,10}, {7,0,2,4,5,7,9,11}, {7,0,2,3,5,7,9,10},
    {6,0,2,4,6,8,10}, {12,0,1,2,3,4,5,6,7,8,9,10,11}
};
static const int contours[][8] = {
    {0,0,0,0,0,0,0,0}, {0,1,2,3,4,3,2,1},
    {0,3,1,4,0,2,1,3}, {0,0,4,1,0,4,2,0}
};

int synthPitch(int scale,int degree) {
    if(scale<0 || scale>=(int)(sizeof scales/sizeof *scales)) scale=0;
    const int *mode=scales[scale];
    int width=mode[0], positive=(degree%width+width)%width;
    return 38+mode[1+positive]+12*((degree-positive)/width);
}
static inline int clampInt(int x,int a,int b){return x<a ? a:x>b ? b:x;}
static inline float unit(float x){return fminf(1,fmaxf(0,x));}
static inline float noiseValue(uint32_t *state){
    *state=*state*1664525u+1013904223u;
    return (float)*state/2147483648.f-1;
}
static inline Row *rowAt(Clock *c,int section,int k){
    return &c->rows[c->held[k] ? LiveBase+k:section*Rows+k];
}
