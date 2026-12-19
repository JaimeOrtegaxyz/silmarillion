// v4 voices and their shared room. Storage is reserved with the engine.
// The sound generator, manner of playing, and pad-to-pad routing are separate.
enum { Players=32, Sequences=12, ModesPerBody=10, Reservoir=65536, Lines=8, Diffusers=4 };
typedef struct { float ic1,ic2; } Filter;
typedef struct {
    float old[ModesPerBody], last[ModesPerBody], a[ModesPerBody], b[ModesPerBody], g[ModesPerBody];
} Body;
typedef struct {
    int type, row, midi, slot, section, live, active, releasing, manual, locked;
    uint32_t token, noise, counter;
    double remaining;
    float age, env, peak, release, tail, rise, attack;
    float hz, target, glide, force, gain, pan, tone, aim, colour, texture, drift, spread;
    float colourBase, baseTone, touch;
    float p[12], step[12], sweep[4], fall[4];
    float slow, cycle, lfo, jitter, value, pump, tint;
    float z[5], cut[4], mod, detune;
    float prevL, prevR;
    int reel;
    uint32_t dust;
    float mix, scan, window, focus, tiltL, tiltR;
    struct { float cursor, speed, phase, step, pan; } grains[3];
    Filter f[6];
    Body body;
} Player;
typedef struct {
    int count, index, row, degree, sub, live;
    float interval, remaining, velocity, tone, tail;
    unsigned seed, notes;
    RowSpec spec;
} Sequence;
typedef struct {
    float shade, shape, level, place;
    float volume, drive, send, width;
    float follow, dc[2], stolen[2], split, spread[2][512];
    float pan, phase, blend;
    int effect, from;
    float reservoir[2][Reservoir];
} Strip;
typedef struct {
    float line[Lines][8192], phase[Lines], damp[Lines], hp[Lines];
    float pre[2][Diffusers][2048], input[2], air[2];
} Room;
typedef struct {
    Player voice[Players];
    Sequence repeat[Sequences];
    Strip strip[Rows];
    Room room;
    uint32_t samples, token;
    int enabled, initialized;
    const int16_t *reels;
} Studio;
