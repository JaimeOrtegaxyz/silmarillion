// A shared room with independent pad sends. Four short allpasses per side
// diffuse early reflections. The late field uses an orthogonal, slowly
// modulated eight-line network. LF and HF energy decay faster than the mids.
static inline void hall(Synth *s,float *send,float *l,float *r) {
    Room *v=&s->studio.room;
    Clock *c=&s->clock;
    unsigned position=s->pos++;
    unsigned read=(position-(unsigned)(3/c->increment))&(EchoSize-1);
    glideTo(&s->send,c->delay,s->dt*46);
    for(int k=0;k<2;k++) glideTo(s->memory+k,position<(unsigned)(3/c->increment)?0:s->echo[k][read],.23f);
    int h=position&(EchoSize-1);
    s->echo[0][h]=*l*s->send+s->memory[1]*c->feedback;
    s->echo[1][h]=*r*s->send+s->memory[0]*c->feedback;
    *l+=s->memory[1]; *r+=s->memory[0];
    float excite[2];
    static const int taps[][Diffusers]={{229,383,613,1061},{271,349,743,997}};
    for(int k=0;k<2;k++) {
        float x=send[k]+s->memory[1-k]*.41f;
        x-=glideTo(&v->input[k],x,.016f);
        x=glideTo(&v->air[k],x,.63f);
        for(int j=0;j<Diffusers;j++) {
            float delayed=position<(unsigned)taps[k][j]?0:v->pre[k][j][(position-taps[k][j])&2047];
            float y=delayed-x*.63f;
            v->pre[k][j][position&2047]=x+y*.63f;
            x=y;
        }
        excite[k]=x;
    }
    static const int lag[]={1439,1789,2099,2383,2687,2939,3491,3881};
    static const float speeds[]={.1511f,.1881f,.1013f,.1339f,.1133f,.1633f,.0831f,.1439f};
    float wet[Lines],sum=0;
    for(int k=0;k<Lines;k++){
        float shift=6.f+5.7f*wave(s,advance(&v->phase[k],speeds[k]*s->dt));
        int t=(int)shift;
        unsigned j=position-lag[k]-t;
        float x=position<=(unsigned)(lag[k]+t)?0:mixf(v->line[k][j&8191],v->line[k][(j-1)&8191],shift-t);
        x=glideTo(&v->damp[k],x,.46f);
        wet[k]=x-.23f*glideTo(&v->hp[k],x,.012f);
        sum+=wet[k];
    }
    float decay=.686f+.259f*s->room;
    for(int k=0;k<Lines;k++) {
        float src=excite[k&1]*((k&2)?.32f:-.32f);
        v->line[k][position&8191]=src+decay*(sum*.25f-wet[k]);
    }
    float gain=s->room*(.86f+.39f*s->room);
    *l+=gain*(wet[0]+wet[3]-wet[4]-wet[7]+excite[0]*.24f);
    *r+=gain*(wet[1]-wet[2]-wet[5]+wet[6]+excite[1]*.24f);
}
static inline float master(float x) {
    // Leave transients below the knee linear. This matters on quiet pads
    // where a per-sample saturation can add intermodulation to long chords.
    float over=fabsf(x)-.64f;
    return over<=0 ? x:copysignf(.64f+.34f*sat(over/.34f),x);
}
