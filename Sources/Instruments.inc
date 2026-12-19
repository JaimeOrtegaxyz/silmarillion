// The native bank. All models run from phase, filters, modal recurrences and
// seeded excitation. A control tick updates the slow modulators every 16 samples.
static inline float mixf(float a,float b,float t) { return a+(b-a)*t; }
static inline float sat(float x) {
    x=fminf(3.f,fmaxf(-3.f,x));
    return x*(27+x*x)/(27+9*x*x);
}
static inline float glideTo(float *x,float y,float a) { return *x+=a*(y-*x); }
static inline float advance(float *p,float f) { return *p=wrap(*p+f); }
static inline float phaseSin(Synth *s,Player *v,int n,float f) { return wave(s,advance(v->p+n,f)); }
static inline float bandSaw(float *p,float f) {
    f=fminf(.438f,f);
    return saw(advance(p,f),f);
}
static inline float cutoff(float hz,float dt) {
    float x=fminf(1.13f,(float)M_PI*hz*dt);
    return x*(1-.1111f*x*x)/(1-.4444f*x*x);
}
// Trapezoidal state variable filter. Retuning the two integrators does not
// change their histories, including when a finger jumps across the pad.
static inline float svf(Filter *s,float x,float g,float damping,float bp,float lp) {
    float b=(s->ic1+g*(x-s->ic2))/(1+g*(damping+g));
    float a=s->ic2+g*b;
    s->ic1=2*b-s->ic1;
    s->ic2=2*a-s->ic2;
    return a*lp+b*bp;
}
static inline float lowPass(Filter *s,float x,float g,float damping) {
    return svf(s,x,g,damping,0,1);
}
static inline float bandPass(Filter *s,float x,float g,float damping) {
    return svf(s,x,g,damping,1,0);
}
static inline float highPass(Filter *s,float x,float g,float damping) {
    return x-svf(s,x,g,damping,damping,1);
}
static inline float modal(Body *m,float input,float *stereo) {
    float sum=0,side=0;
    for(int n=0;n<ModesPerBody;n++) {
        float y=m->a[n]*m->last[n]-m->b[n]*m->old[n]+m->g[n]*input;
        m->old[n]=m->last[n]; m->last[n]=y;
        sum+=y;
        side+=(n&1)?-y:y;
    }
    *stereo=side;
    return sum;
}
static void tuneBody(Synth *s,Player *v) {
    static const float ratios[][ModesPerBody]={
        {1,1.49,2.05,2.38,2.93,3.75,4.21,4.62,6.11,8.23},   // shell
        {1,1.21,1.78,2.62,3.16,3.72,4.54,5.57,6.2,7.1},       // foil
        {1,1.61,2.34,2.69,3.41,4.43,5.21,6.48,7.91,10.58},    // bent plate
        {1,2.79,5.43,8.93,13.34,18.66,24.86,31.9,39.91,48.72}, // bar
        {1,1.001,2.01,2.007,3.081,4.01,5.13,6.25,7.21,8.3}     // tine
    };
    float f=v->hz, c=v->colour, x=v->tone, grit=v->texture;
    int family=0;
    float ring=.068f, stretch=.003f;
    switch(v->type) {
    case Wire: f=fminf(630,f*.77f+80);ring=.047f+.046f*grit;break;
    case Foil: f=1190+f*1.77f+830*x;family=1;ring=.046f+.12f*c;stretch=.055f;break;
    case Relay: f=560+f*1.2f+1440*c;family=3;ring=.003f+.017f*grit;break;
    case Felt: family=4;ring=.42f+1.6f*c;stretch=.0009f;break;
    case Alloy: family=2;ring=.115f+.68f*grit;stretch=.019f*grit;break;
    case Vessel: family=3;ring=.043f+.28f*grit;break;
    default:return;
    }
    Body *m=&v->body;
    for(int j=0;j<ModesPerBody;j++) {
        float ratio=ratios[family][j];
        if(v->type==Alloy) ratio=mixf(j+1,ratio*sqrtf(ratio),c);
        if(v->type==Vessel) ratio=mixf(j*2+1,ratio,c);
        float frequency=f*ratio*(1+stretch*noiseValue(&v->noise));
        if(frequency*s->dt>.44f) continue;
        float theta=(float)(2*M_PI)*frequency*s->dt;
        float r=expf(-s->dt*(1+j*(1.5f-.95f*grit))/ring);
        m->a[j]=2*r*cosf(theta);
        m->b[j]=r*r;
        float energy=(.91f+noiseValue(&v->noise)*.18f)/(1+j*(1.1f-.99f*x));
        if(family==4 && j==1) energy*=.55f;
        m->g[j]=sinf(theta)*energy;
    }
}
static void excite(Synth *s,Player *v,float tail,float onset) {
    // Base decay constants in seconds. Hits and gated releases share the
    // decay knob but never the transient. No relative-time stretch of attacks.
    static const float natural[]={
        .145f,.123f,.064f,.029f, .28f,.24f,.30f,.56f,
        .89f,.85f,.91f,1.1f, .32f,.18f,.16f,.19f
    };
    float x=v->tone,c=v->colour,dt=s->dt;
    float length=natural[v->type-Piston]*exp2f((tail-.5f)*4.9f);
    float ms=.00022f;
    float tau[]={.0018f,.011f,.064f,.23f};
    switch(v->type){
    case Piston:
        ms=.00009f;
        tau[0]=.00065f+.002f*x; tau[1]=.009f+.023f*c; tau[2]=.052f;
        v->p[0]=.009f; break;
    case Wire:
        tau[0]=.0011f+.004f*c; tau[1]=.014f+.043f*v->texture; tau[2]=.043f+.095f*c;
        break;
    case Foil: tau[0]=.003f;tau[1]=.022f+.08f*c;break;
    case Relay: ms=.00006f;tau[0]=.00041f+.0011f*x; tau[1]=.004f+.012f*c;break;
    case Rubber: tau[1]=.013f+.19f*c; tau[2]=.056f+.26f*v->texture; ms=.001f;break;
    case Mass: case Arc: tau[2]=.075f+.48f*c; ms=.002f;break;
    case Felt: ms=.00095f;tau[0]=.006f;tau[1]=.068f;tau[2]=.45f;break;
    case Choir: case Veil: case Bowed: case Tides: ms=.012f;break;
    case Alloy: case Vessel: tau[0]=.0003f+.0037f*(1-x);tau[1]=.02f+.071f*v->texture; break;
    case Fault: tau[0]=.0005f+.01f*x; tau[2]=.016f+.18f*c; break;
    case Shards: tau[2]=.061f+.26f*x; break;
    }
    v->attack=ms+onset*onset*onset*3.7f;
    v->rise=dt/v->attack;
    v->tail=expf(-dt/length);
    v->release=expf(-dt/(.012f+length*.63f));
    for(int j=0;j<4;j++) {
        v->fall[j]=expf(-dt/tau[j]);
        v->sweep[j]=1;
    }
    for(int j=0;j<12;j++) {
        v->step[j]=noiseValue(&v->noise);
        if(v->type>=Mass && v->type<=Tides && v->type!=Rubber && j!=0)
            v->p[j]=wrap(noiseValue(&v->noise));
    }
    v->cycle=wrap(noiseValue(&v->noise));
    v->slow=wrap(noiseValue(&v->noise));
    tuneBody(s,v);
}
static inline void modelTick(Synth *s,Player *v) {
    float dt=s->dt,x=v->tone,c=v->colour,f=v->hz;
    float motion=v->drift;
    v->lfo=wave(s,advance(&v->cycle,16*dt*(.082f+motion*motion*2.7f)*(.97f+.14f*v->step[2])));
    v->jitter=wave(s,advance(&v->slow,16*dt*(.037f+.32f*motion)));
    v->value=motion*(.63f*v->lfo+.37f*v->jitter);
    v->tint=unit(x+.20f*v->value);
    v->mod=1+(.0002f+.0048f*motion)*v->value;
    switch(v->type) {
    case Piston:
        v->cut[0]=cutoff(630+11400*x*x,dt);
        v->cut[1]=cutoff(315+370*c,dt);break;
    case Wire:
        v->cut[0]=cutoff(590+1600*x,dt);
        v->cut[1]=cutoff(1500+13800*x*x,dt);
        v->cut[2]=cutoff(120+fminf(f,700),dt);
        v->cut[3]=cutoff(1630+4620*c,dt);break;
    case Foil:
        v->cut[0]=cutoff(1230+6610*x*x,dt);
        v->cut[1]=cutoff(5100+8900*x,dt);break;
    case Relay:
        v->cut[0]=cutoff(480+10200*x*x,dt);
        v->cut[1]=cutoff(178+602*c,dt);break;
    case Mass: case Rubber: case Arc: {
        float live=v->manual || v->remaining>0;
        float sweep=.23f+.39f*live+.52f*v->sweep[2];
        float bright=unit(v->tint*sweep+.19f*x);
        v->cut[0]=cutoff(f*(1.23f+bright*bright*(v->type==Arc?25:44)),dt);
        v->cut[1]=cutoff(fminf(14400,f*41),dt);
        v->cut[2]=cutoff(83.f,dt);
        v->detune=.00055f+.024f*c*c+motion*.0016f*v->jitter;
        break;
    }
    case Felt: v->cut[0]=cutoff(1210+6550*x,dt); v->cut[1]=cutoff(f*(2+11*x*x),dt);break;
    case Veil: case Bowed:
        v->cut[0]=cutoff(f*(1.23f+(v->type==Bowed?27:13)*v->tint*v->tint)+125,dt);
        v->cut[1]=cutoff(860+2300*c+1340*v->tint,dt);
        v->detune=.0015f+.0105f*c*c;break;
    case Choir: {
        float vowel=unit(c+.23f*v->value);
        v->cut[0]=cutoff(mixf(290,807,vowel),dt);
        v->cut[1]=cutoff(790+1770*(1-vowel)*(1-vowel)+463*x,dt);
        v->cut[2]=cutoff(2380+1170*vowel,dt);
        v->cut[3]=cutoff(750+6200*v->tint*v->tint,dt);break;
    }
    case Tides:
        v->cut[0]=cutoff(42+330*v->tint,dt);
        v->cut[1]=cutoff(180+14700*v->tint*v->tint,dt);
        v->cut[2]=cutoff(f*(1.4f+c*.06f*v->jitter),dt);
        v->cut[3]=cutoff(f*(3.f+2.01f*c),dt);break;
    case Alloy: case Vessel:
        v->cut[0]=cutoff(370+13000*x*x,dt);v->cut[1]=cutoff(f*(1+3*c),dt);break;
    case Fault: case Shards:
        v->cut[0]=cutoff(540+14300*x*x,dt);
        v->cut[1]=cutoff(170+690*c,dt);
        v->cut[2]=cutoff(80+4750*v->tint*v->tint,dt);break;
    }
}

// Return mid and side. Low fundamentals stay central. Detuned and reflected
// components have their own phase histories rather than static pan offsets.
static inline float playModel(Synth *s,Player *v,float *side) {
    float x=v->tint,c=v->colour,t=v->texture,m=v->value;
    float a=v->sweep[0],b=v->sweep[1],z=v->sweep[2],u=v->sweep[3];
    float f=fminf(.27f,v->hz*v->mod*s->dt),dt=s->dt;
    float n=noiseValue(&v->noise);
    float hit=v->counter==0,hold=v->manual || v->remaining>0;
    Filter *q=v->f;
    float *k=v->cut;
    switch(v->type) {
    case Piston: {
        float p=advance(v->p,f*(1+(1.18f+2.72f*c)*b+(3+21*x)*a+.19f*z));
        float body=wave(s,p)+(.065f+.31f*t)*z*wave(s,2*p+.09f);
        float skin=bandPass(q,n,k[0],.63f);
        float air=bandPass(q+1,n,k[1],.45f);
        float knock=phaseSin(s,v,2,dt*(690+1470*x+340*b));
        float feet=(.075f+.52f*x*x)*a*(n*1.2f+skin*2.3f+1.5f*knock)+b*air*t*.76f;
        float clip=sat(body*(1.35f+.95f*t+1.3f*z)+feet);
        return 1.56f*clip+.19f*body+(.22f+.74f*t)*feet;
    }
    case Wire: {
        // Two heads share the first blow. Three differently placed attacks
        // excite the wires. One path is narrower and lags the other slightly.
        float age=v->age;
        float flam=0;
        for(int i=0;i<3;i++) {
            float when=age-(.0032f+.009f*t)*(i+1+.21f*v->step[i]);
            if(when>=0) {float w=unit(1-when/(.006f+.015f*t));flam+=w*w*(.45f+.16f*i);}
        }
        float upper=highPass(q,n,k[0],1.1f);
        float buzz=lowPass(q+1,upper,k[1],1.0f);
        float ring=modal(&v->body,hit+.075f*n*(a+.18f*z+.055f*hold),side);
        float f0=fminf(.07f,f*.66f+94*dt)*(1+.54f*b+.96f*a);
        float head=phaseSin(s,v,0,f0)+.44f*phaseSin(s,v,1,f0*1.56f);
        float snap=bandPass(q+2,n,k[3],.45f);
        float tail=hold?.6f+.4f*m:.44f+.56f*z;
        float wires=(.74f*buzz+.38f*snap)*(.45f+1.46f*c)*(tail+.89f*t*flam);
        float thump=phaseSin(s,v,2,f0*.69f)*z;
        float shell=(head*.88f*b+.43f*ring+.27f*thump)*(1.27f-.7f*c);
        *side=.16f*(*side)+.39f*flam*bandPass(q+3,noiseValue(&v->noise),k[3],.61f);
        return 1.18f*sat(1.09f*shell+wires+.76f*a*n)+.36f*(wires+shell);
    }
    case Foil: {
        float metal=0;
        static const float steps[]={1,1.311f,1.613f,1.934f,2.371f,3.174f};
        float speed=fminf(.091f,(1030+2110*c)*dt+f*.82f);
        for(int j=0;j<6;j++) {
            float p=advance(&v->p[j],speed*steps[j]*(1+v->step[j]*.027f));
            metal+=wave(s,p+.28f*wave(s,p*2))*.28f;
        }
        float scratch=a+.24f*b+.095f*hold;
        float modes=modal(&v->body,.42f*hit+.23f*scratch*n,side);
        float air=highPass(q,n*.73f+metal*t+.24f*modes,k[0],1.22f);
        float top=lowPass(q+1,air,k[1],1.39f);
        *side=(*side)*.053f+.17f*c*highPass(q+2,noiseValue(&v->noise),k[0],1.37f);
        return .95f*sat((1.11f+.62f*x)*top*(.63f+.96f*a+.29f*b))+.11f*air;
    }
    case Relay: {
        float second=v->age-(.004f+.019f*c);
        float click=second>0 && second<dt ? 1:0;
        float lock=second>0?unit(1-second/.0034f):0;
        float shell=modal(&v->body,hit-.8f*click+.38f*n*(a+.4f*lock),side);
        float chip=bandPass(q,n,k[0],.31f+.56f*t);
        float contact=bandPass(q+1,n,k[1],.11f);
        *side*=.13f;
        return sat(.7f*shell+(.45f+1.4f*t)*chip*(a+lock+.15f*hold)+2*contact*b+.22f*n*u);
    }
    case Mass: {
        float det=v->detune;
        float sub=phaseSin(s,v,0,f);
        float r=bandSaw(&v->p[1],f*(1+det));
        float l=bandSaw(&v->p[2],f*(1-det*.91f));
        float nasal=bandSaw(&v->p[3],f*(2.0003f+det*.45f));
        float input=sat((l+r+.38f*nasal+sub*.23f)*(1.13f+2.6f*t));
        float voice=lowPass(q,input,k[0],1.44f-.95f*t);
        float grit=highPass(q+4,input,k[2],1.5f);
        voice=lowPass(q+1,sat(1.9f*voice),k[0],1.45f);
        *side=highPass(q+3,lowPass(q+2,l-r,k[0],1.45f),k[2],1.5f)*.63f;
        return 1.12f*sat(voice+.77f*sub)+.44f*sub+.46f*grit*x*t;
    }
    case Rubber: {
        float pitch=f*(1+.31f*b*b+.036f*a);
        float p=advance(&v->p[0],pitch);
        float mod=phaseSin(s,v,1,pitch*(1+.016f*t*m));
        float growl=phaseSin(s,v,2,pitch*2.998f);
        float flex=.015f+.51f*x*x*(.47f+.63f*z+.35f*c*m);
        float raw=wave(s,p+flex*(mod+.42f*t*growl)+.19f*t*v->z[3]);
        glideTo(&v->z[3],raw,.37f);
        float grit=lowPass(q,sat(raw*(1.1f+t*4)),k[0],.76f);
        float bass=wave(s,p);
        return 1.23f*sat(grit+.41f*bass)+.39f*bass;
    }
    case Arc: {
        float p=advance(&v->p[0],f);
        float pw=.13f+.57f*c+.117f*m;
        float coil=saw(p,f)-saw(wrap(p+pw),f);
        float left=bandSaw(&v->p[1],f*(1+v->detune*.53f));
        float right=bandSaw(&v->p[2],f*(1-v->detune*.53f));
        float raw=(left+right)*.42f+.69f*coil+.23f*wave(s,p);
        float peak=lowPass(q,sat(raw*1.34f),k[0],1.41f-.99f*t);
        *side=lowPass(q+1,left-right,k[0],1.33f)*.41f;
        return .95f*sat(lowPass(q+2,peak,k[0],1.62f)*1.63f)+.18f*wave(s,p);
    }
    case Felt: {
        float p=advance(&v->p[0],f);
        float wood=modal(&v->body,hit+.068f*a*n,side);
        float noise=bandPass(q,n,k[0],.31f);
        float tine=phaseSin(s,v,1,f*2.0018f);
        float pickup=wave(s,p+(.018f+.19f*x*t)*(z+.08f)*tine);
        float drift=phaseSin(s,v,2,f*.9984f);
        // The tine strikes at a different point on each key. A strong
        // stroke brings the stiff, out-of-tune upper modes to the front.
        float hard=unit((v->force-.23f)*1.29f);
        float vibrato=1+.0023f*v->jitter*v->drift;
        float partial=phaseSin(s,v,3,f*vibrato*(4.021f+.006f*v->step[4]));
        float chime=phaseSin(s,v,4,f*(6.81f+.28f*t));
        float bark=(partial*.46f+.34f*chime+.81f*tine)*(.23f+x+.29f*t)*hard*(.5f*z+.64f*b);
        float core=lowPass(q+1,wood*.36f+pickup*.67f+.19f*drift+bark,k[1],1.25f);
        *side=(*side)*.106f+.23f*(drift-pickup)+.11f*bark;
        float hammer=noise*(.087f+.54f*t)*(.76f*a+.18f*b)*(.35f+hard);
        return (.95f*sat(core*(1.02f+.73f*c))+.27f*core)*(.64f+.36f*z)+hammer;
    }
    case Veil: {
        // Four pairs on a common fundamental, with independent beating rates
        // and slow reweighting of the middle and upper partials.
        float l=0,r=0;
        for(int i=0;i<4;i++) {
            float ratio=i==0?1:i==1?1.998f:i==2?3.004f:4.004f;
            float amount=i==0?.62f:i==1?.31f+.27f*m:i==2?x*.39f: .18f*x*(1-m);
            float det=v->detune*(1.0f+.21f*v->step[i]);
            float fa=f*ratio*(1+det),fb=f*ratio*(1-det*.84f);
            if(fa>.43f) continue;
            float pa=advance(&v->p[i],fa),pb=advance(&v->p[i+4],fb);
            l+=amount*mixf(wave(s,pa),-saw(pa,fa),t);
            r+=amount*mixf(wave(s,pb),-saw(pb,fb),t);
        }
        float middle=phaseSin(s,v,9,f);
        l=lowPass(q,l,k[0],1.48f); r=lowPass(q+1,r,k[0],1.48f);
        *side=(l-r)*.46f;
        return (l+r)*.49f+.39f*middle;
    }
    case Choir: {
        // A moving formant bank fed by a soft glottal pulse and aspiration.
        float exc=0;
        for(int j=0;j<3;j++) {
            float freq=f*(.996f+j*.0043f);
            float p=advance(&v->p[j],freq);
            exc+=(-saw(p,freq)+.33f*wave(s,p))*.32f;
        }
        exc+=n*(.013f+.27f*t);
        float vowel=bandPass(q,exc,k[0],.31f);
        float nasal=bandPass(q+1,exc,k[1],.18f);
        float upper=bandPass(q+2,exc,k[2],.14f);
        float breath=lowPass(q+3,vowel*.68f+x*(nasal*.48f+.29f*upper),k[3],1.32f);
        *side=.32f*bandPass(q+4,exc,k[1]*1.04f,.32f)-.21f*nasal;
        return sat(breath*.92f+.34f*exc)+.23f*exc;
    }
    case Bowed: {
        float vib=phaseSin(s,v,6,dt*(4.1f+.85f*v->step[2]));
        float rasp=bandPass(q,n,k[1],.29f);
        float pitch=f*(1+.0062f*vib*v->drift+.0006f*t*rasp);
        float l=bandSaw(&v->p[0],pitch);
        float r=bandSaw(&v->p[1],pitch*(1+v->detune));
        float sub=phaseSin(s,v,2,pitch*.9987f);
        float edge=bandSaw(&v->p[3],pitch*(2.001f+.0051f*m));
        float pressure=.68f+.21f*vib*v->drift+.24f*m;
        float string=(l+r)*.53f+edge*c*.42f+t*rasp*.14f;
        float wood=lowPass(q+1,string,k[0],1.08f);
        *side=lowPass(q+2,r-l,k[0],1.17f)*.31f;
        return sat((wood*(1.26f+pressure*t)-.37f*sub)*pressure);
    }
    case Tides: {
        float air=noiseValue(&v->noise);
        float swell=.74f+.31f*m;
        float deep=lowPass(q,n,k[0],.79f);
        float wind=bandPass(q+1,n,k[2],.014f+.29f*(1-c));
        float far=bandPass(q+2,air,k[3],.026f+.08f*(1-c));
        float wash=lowPass(q+3,n+.44f*air,k[1],1.32f);
        float dust=0;
        if(n>1-.002f*t) v->z[0]=.56f+.35f*air;
        v->z[0]*=.982f;
        dust=v->z[0]*air;
        *side=swell*(.29f*far*c+.61f*lowPass(q+4,air,k[1]*.82f,1.29f));
        return sat((1.92f*deep+.63f*wash+.47f*wind*c+far*c*.24f+2*dust*t)*swell);
    }
    case Alloy: case Vessel: {
        float excitation=hit+.31f*n*a+.027f*t*n*b;
        if(hold) excitation+=n*(.003f+.023f*t*t)*(.79f+.49f*m);
        float object=modal(&v->body,excitation,side);
        float contact=bandPass(q,n,k[1],.33f);
        float impulse=.63f*n*a+.38f*contact*b;
        float mid=lowPass(q+1,object*.39f+impulse,k[0],1.22f);
        *side=lowPass(q+2,*side,k[0],1.27f)*.13f;
        return sat(mid*(1.2f+.65f*t))+.14f*impulse;
    }
    case Fault: {
        float pitch=fminf(.09f,f*(1+.78f*b+z*.11f*m));
        float p=advance(&v->p[0],pitch);
        float mod=phaseSin(s,v,1,pitch*(.5f+floorf(6*c)*.5f+.028f*m));
        float impact=phaseSin(s,v,2,pitch*(1.43f+2.09f*t));
        float amp=(.093f+.58f*x)*(.47f+z+.28f*m);
        float src=wave(s,p+amp*mod+.22f*t*impact+v->z[2]*(.139f+.29f*t));
        glideTo(&v->z[2],src,.46f);
        float hole=bandPass(q,src,k[1],.42f);
        float crunch=sat(src*(1.3f+5*t)-hole*.78f);
        *side=bandPass(q+2,src,k[2],.44f)*.29f;
        return lowPass(q+1,crunch+.28f*src+.32f*a*n,k[0],1.25f);
    }
    case Shards: {
        // Windowed packets. Each boundary chooses the next time dilation
        // and orientation. The oscillator phases inside a packet stay causal.
        if(v->z[0]<=0) {
            v->z[1]=dt*(14+132*c*c)*(1+.71f*n);
            v->z[2]=noiseValue(&v->noise);
            v->z[3]=noiseValue(&v->noise);
            v->z[4]=(.54f+.45f*noiseValue(&v->noise));
            v->z[0]=1;
        }
        float window=wave(s,.5f*v->z[0]);
        v->z[0]-=v->z[1];
        float mult=1+v->z[2]*t*.97f;
        float pitch=fminf(.103f,f*mult*(1+t*3.1f));
        float p=advance(&v->p[0],pitch*(1+v->z[3]*c*window));
        float mod=phaseSin(s,v,1,pitch*1.917f);
        float shard=wave(s,p+mod*(.23f+.42f*t)+.41f*n*x*t)*window*v->z[4];
        float chips=bandPass(q,n,k[2],.33f+.42f*t);
        float mid=lowPass(q+1,shard*2.4f+chips*window*.37f,k[0],1.14f);
        *side=mid*v->z[3]*.93f;
        return sat(mid)+.27f*phaseSin(s,v,2,f)*z;
    }
    default:return 0;
    }
}

// Three staggered grains read a small, authored source reel. Pitch runs
// independently of the scan head. A separate random stream keeps attacks
// identical when the layer is brought in and out.
static inline void material(Synth *s,Player *v,float *mid,float *side) {
    const int16_t *tape=s->studio.reels+v->reel*ReelFrames;
    float center=0,wide=0;
    float pitch=fminf(3.65f,fmaxf(.16f,v->hz/146.83238f));
    float motion=v->drift;
    float tilt=v->manual?.31f*(v->aim-v->baseTone):.048f*(v->colour-v->colourBase);
    v->focus=wrap(v->focus+(motion*.72f+.19f*v->value)/ReelFrames);
    for(int j=0;j<3;j++) {
        if(v->grains[j].step==0 || v->grains[j].phase>=1) {
            float a=noiseValue(&v->dust),b=noiseValue(&v->dust);
            v->grains[j].phase=v->grains[j].step==0 ? j/3.f:v->grains[j].phase-1;
            float size=.018f+(v->reel<2?.82f:.37f)*v->window*v->window;
            v->grains[j].step=s->dt/(size*(1+.24f*a));
            v->grains[j].cursor=wrap(v->focus+tilt+.063f*b*motion)*ReelFrames;
            v->grains[j].speed=(1+.013f*motion*a)*(v->reel>=2 && b<-.74f ? -1:1);
            v->grains[j].pan=.73f*noiseValue(&v->dust);
        }
        float pos=v->grains[j].cursor;
        int i=(int)pos;
        float x=mixf(tape[i&(ReelFrames-1)],tape[(i+1)&(ReelFrames-1)],pos-i)/32768.f;
        float win=.5f-.5f*wave(s,.25f+v->grains[j].phase);
        center+=x*win;
        wide+=x*win*v->grains[j].pan;
        float next=pos+pitch*v->grains[j].speed;
        if(next<0) next+=ReelFrames;
        if(next>=ReelFrames) next-=ReelFrames;
        v->grains[j].cursor=next;
        v->grains[j].phase+=v->grains[j].step;
    }
    float bright=.034f+.93f*v->tone*v->tone;
    float l=glideTo(&v->tiltL,center,bright);
    float r=glideTo(&v->tiltR,wide,bright);
    float blend=v->mix;
    float wet=(v->reel<2?1.75f:2.02f)*blend*(1.35f-.35f*blend);
    float dry=(1-blend)*(1+.42f*blend);
    *mid=*mid*dry+l*wet;
    *side=*side*dry+r*wet;
}
