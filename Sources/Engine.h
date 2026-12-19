#pragma once
#include <stdint.h>

// Main thread → single audio render thread. All edits are applied on a buffer
// boundary. A row edit includes its notes, locks and voice in one transaction.
typedef struct Synth Synth;
typedef struct {
    int32_t id, action;
    float midi, height, force, pan;
} Command;

enum { ReelCount=6, ReelFrames=262144 };
enum { GridSteps=64, SoundCount=25, StemCount=5, EventCapacity=32768 };
enum { Kick, Snare, Metal, FM, Bass, StringBody, Cloud, Dust, Sample,
       Piston, Wire, Foil, Relay, Mass, Rubber, Arc, Felt,
       Veil, Choir, Bowed, Tides, Alloy, Vessel, Fault, Shards };
enum { OneShot, Sustained, Legato, Rebound, Cloudlet };
enum { StrikeEvent, KeyDownEvent, KeyUpEvent, BarEvent, StopEvent, TempoEvent, LiftEvent };
enum { CmdKey=0, CmdRelease=2, CmdPanic=3, CmdTap=4, CmdTransport=6,
       CmdChord=7, CmdRepeat=8, CmdCue=11, CmdChain=12, CmdTuning=13,
       CmdOverride=14, CmdGroove=15, CmdMix=16, CmdSolo=17, CmdAudition=18, CmdTouch=19, CmdBend=20, CmdLift=21, CmdCell=22, CmdHush=23, CmdDamp=24 };

typedef struct {
    // -1 = follow voice for note, tone and decay. Zero velocity = metrical accent.
    int16_t note, rolls, condition;
    float velocity, tone, decay, chance, nudge;
    uint16_t notes;
    float gate;
    // Offsets at every step, including silent ones. Interpolated continuously.
    float shade, shape, level, place;
} GridCell;

typedef struct {
    uint64_t bits;
    int32_t steps, instrument, rule, source, delay, muted, contour;
    int32_t tune, slices, fitBars, reverse, protect;
    float gain, tone, decay, pan, colour, start, end;
    int32_t articulation, voicing, coupling, input, reel, kit;
    float attack, grain, drift, spread, depth, drive, gate, response, amount, layer, scan, window;
} RowSpec;

typedef struct {
    uint64_t frame;
    int32_t kind, row, instrument, degree, midi, bpm, section;
    float velocity, tone, decay;
    int32_t chordA, chordB, sub, chordC;
    float gate;
    uint32_t token, noteMask, generated, kit;
} PlayedEvent;

Synth *synthCreate(double rate);
void synthFree(Synth *s);
// The application supplies a shared immutable bank before the first render.
void synthSetReels(Synth *s,const int16_t *reels);
void synthSend(Synth *s, Command cmd);
void synthSetRow(Synth *s, int index, RowSpec spec, const GridCell *cells);
void synthSetKit(Synth *s,int index,RowSpec spec,const GridCell *cells,const RowSpec *slots);
void synthSetForm(Synth *s, const int32_t *order, int length, const int32_t *bars, const int32_t *degrees);
void synthControls(Synth *s, float room, float volume);
void synthCollectSamples(Synth *s);
int synthInstallSample(Synth *s, int row, const float *stereo, uint32_t frames);
void synthRender(Synth *s, float *left, float *right, int frames);
// Optional interleaved pre-master stereo stems in Q W E R Keys order.
void synthRenderBuses(Synth *s, float *left, float *right, float *stems, int frames);
double synthPosition(Synth *s);
int synthSection(Synth *s);
int synthGeneration(Synth *s);
int synthOrigin(Synth *s);
int synthPartBar(Synth *s);
int synthFormIndex(Synth *s);
int synthHit(Synth *s, int lane);
int synthLastDegree(Synth *s, int lane);
int synthDrops(Synth *s);
void synthScope(Synth *s, float *samples);
int synthPitch(int scale, int degree);

// Optional retrospective buffer. Allocate before rendering. Pass zero seconds
// for the event list alone (offline). No input device is opened.
int synthEnableMemory(Synth *s, int seconds);
uint64_t synthFrame(Synth *s);
uint64_t synthOldestFrame(Synth *s);
int synthReadAudio(Synth *s, uint64_t start, uint32_t frames, float *stereo);
int synthReadEvents(Synth *s, PlayedEvent *events, int capacity);
