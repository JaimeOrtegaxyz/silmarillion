// The physical row determines timing and routing. Every instrument can play
// on every row. Instruments and pitch are frozen per hit so section changes
// do not retune or reshape a tail that is already ringing.
static inline int audible(Clock *c,RowSpec v,int k){
    return !v.muted && v.gain>0 && (!c->solo || (c->solo & (1<<k)));
}
static Drum *allocateDrum(Clock *c,int row,int type) {
    Drum *pick=&c->drum[0];
    float best=INFINITY;
    for(int i=0;i<Polyphony;i++){
        Drum *d=&c->drum[i];
        if(d->env>.0001f && d->row==row && d->type==type &&
           (type==Bass || type==Sample || type==Kick)) {
            // A new kick or slice chokes its predecessor over several ms.
            d->decay=fminf(d->decay,.9945f);
        }
        float weight=d->env*d->gain;
        if(weight<best) { pick=d; best=weight; }
    }
    *pick=(Drum){.row=row,.type=type,.env=1};
    return pick;
}
static int resolvePitch(Clock *c,RowSpec v,int note) {
    int pitch=synthPitch(c->scale,note)+c->transpose;
    if(v.instrument==Kick || v.instrument==Piston) {
        while(pitch>40) pitch-=12;
        while(pitch<29) pitch+=12;
    } else if(v.instrument==Sample) pitch=60;
    else if(v.instrument!=Bass && v.instrument!=Mass && v.instrument!=Rubber) pitch+=12;
    return clampInt(pitch+v.tune,16,107);
}

static void classicStrike(Synth *s,int k,RowSpec v,int degree,float tone,float tail,
                   float force,uint32_t seed,int sub) {
    Clock *c=&s->clock;
    if(!audible(c,v,k) || force<=0) return;
    int type=v.instrument;
    const Clip *clip=s->clips[k].playing;
    if(type==Sample && (!clip || clip->frames<2)) return;
    if(degree<0 && (type==FM || type==Bass || type==StringBody || type==Cloud) && c->selected) {
        for(int i=0;i<8;i++){
            int p=(c->arp++)%8;
            if(c->selected&(1<<p)) {degree=p;break;}
        }
    }
    if(degree<0 && type==Sample && v.contour==0) degree=0;
    if(degree<0) {
        int n=c->root+contours[v.contour][(c->step<0?0:c->step)%8];
        degree=n<8?n:14-n;
    }
    int note=(type==Sample ? degree:degree+c->form.degrees[c->section]);
    int pitch=resolvePitch(c,v,note);
    float f=hz(pitch), x=unit(tone), colour=v.colour;
    float duration=exp2f(4*tail-2);
    Drum *d=allocateDrum(c,k,type);
    d->gain=force*v.gain;
    d->hz=f;
    d->x=x;
    d->sweep=1;
    d->noise=seed;
    d->colour=colour;
    d->pan=fminf(1,fmaxf(-1,v.pan+(type==Metal || type==Dust ? .38f*noiseValue(&d->noise):0)));
    d->attack=.001f;
    float time=.16f, bend=.009f+x*.025f;
    int played=pitch, chordA=0, chordB=0;
    switch(type){
    case Kick:
        time=.16f+.12f*x;
        c->duck=1;
        break;
    case Snare:
        time=.054f+.09f*x;
        d->hz=(146+108*x)*exp2f(v.tune/12.f);
        break;
    case Metal:
        time=.022f+.088f*x;
        d->hz=fminf(5000,f*1.515f+230+730*x);
        break;
    case FM:
        time=.07f+.18f*x;
        d->hz=fminf(f,2600);
        break;
    case Bass:
        time=.22f+.1f*x;
        d->gain*=.92f;
        d->hz=fminf(2800,d->hz);
        d->z1=c->glide[k]>0 ? c->glide[k]:d->hz;
        c->glide[k]=d->hz;
        d->modPhase=1.f-expf(-s->dt/(.001f+.105f*colour*colour));
        bend=.04f+.18f*tail;
        break;
    case StringBody: {
        // Six damped modes. Colour moves the partials away from integer
        // relationships, from string to ceramic and then a struck plate.
        static const float glass[]={1,2.71f,4.16f,6.79f,8.21f,11.53f};
        time=.24f+.32f*colour;
        d->attack=.0013f;
        bend=.08f+.21f*tail;
        for(int j=0;j<6;j++){
            float ratio=j+1+(glass[j]-j-1)*colour;
            d->pitch[j]=s->dt*f*ratio;
        }
        break;
    }
    case Cloud: {
        // A diatonic cluster in two detuned choirs. Raise colour to open
        // the voicing. Note degrees follow the same tuning as the keyboard.
        time=.57f+.22f*tail;
        d->attack=.012f+.24f*colour;
        int steps=scales[c->scale][0];
        int chord[]={0,(steps+2)/3,colour>.6f ? steps:2*steps/3};
        if(steps==12) { chord[1]=3; chord[2]=7; }
        for(int j=0;j<3;j++){
            int semis=synthPitch(c->scale,note+chord[j])-synthPitch(c->scale,note);
            if(j==1) chordA=clampInt(played+semis,0,127);
            if(j==2) chordB=clampInt(played+semis,0,127);
            float vHz=fminf(4800,f*exp2f(semis/12.f));
            float detune=.0012f+colour*.005f;
            d->pitch[j*2]=s->dt*vHz*(1-detune);
            d->pitch[j*2+1]=s->dt*vHz*(1+detune);
            d->partial[j*2+1]=.07f*j;
        }
        bend=.24f;
        d->gain*=.68f;
        break;
    }
    case Dust:
        time=.14f+.46f*colour;
        d->attack=.0015f+.06f*colour;
        d->modPhase=s->dt*(2+colour*27);
        d->hz=fminf(4200,f*(1+4*x));
        bend=.08f+.4f*tail;
        break;
    case Sample: {
        int slices=clampInt(v.slices,1,16), index=degree%slices;
        int a=clampInt((int)(v.start*clip->frames),0,(int)clip->frames-2);
        int b=clampInt((int)(v.end*clip->frames),a+2,(int)clip->frames);
        int width=b-a;
        d->start=a+index*width/slices;
        d->end=a+(index+1)*width/slices;
        if(d->end-d->start<2){d->env=0;return;}
        int interval=slices==1 ? synthPitch(c->scale,degree)-38:0;
        played=clampInt(60+v.tune+(slices==1 ? interval:index),0,127);
        d->speed=exp2((v.tune+interval)/12.0)*(v.reverse ? -1:1);
        // Varispeed, not time stretching. The whole trimmed range spans
        // fitBars at the current tempo when Tune is zero.
        if(v.fitBars>0) d->speed*=width*c->increment/(16*v.fitBars);
        d->cursor=v.reverse ? d->end-1:d->start;
        d->z1=1-expf(-6.283185f*(220.f+20600.f*x*x)*s->dt);
        d->attack=.00035f+.045f*colour*colour*colour;
        d->gain*=1.6f;
        time=tail>.985f ? 3600:.055f*exp2f(tail*6);
        break;
    }
    }
    d->decay=expf(-s->dt/(time*duration));
    d->bend=expf(-s->dt/bend);
    d->life=1/d->attack;
    // The original percussion models share a sympathetic resonating body.
    if(type<=FM) {
        float excite[]={.14f,.18f,.13f,.34f};
        int id=200+k;
        int body=clampInt(synthPitch(c->scale,note)+c->transpose+v.tune+(type==Metal?24:12),22,100);
        apply(s,(Command){id,0,body,.38f+.5f*x,d->gain*excite[type],d->pan},k,seed);
        apply(s,(Command){.id=id,.action=CmdRelease},k,seed);
    }
    logEvent(s,(PlayedEvent){.kind=StrikeEvent,.row=k,.instrument=type,.degree=degree,.midi=played,
                              .velocity=force,.tone=x,.decay=tail,.chordA=chordA,.chordB=chordB,.sub=sub});
    atomic_store(&c->lastDegree[k],degree);
    atomic_fetch_add(&c->hit[k],1);
}

static inline float saw(float t,float dt) {
    float y=2*t-1;
    if(t<dt) {float z=t/dt; y-=(z+z-z*z-1);}
    else if(t>1-dt) {float z=(t-1)/dt; y+=z*z+z+z+1;}
    return y;
}
static inline void percussion(Synth *s,float *bus) {
    Clock *c=&s->clock;
    c->duck*=1-s->dt*14;
    for(int i=0;i<Polyphony;i++){
        Drum *d=&c->drum[i];
        if(d->env<.0001f)continue;
        float x=d->x, p=d->carrier, m=d->mod, z=d->sweep, colour=d->colour;
        float f=d->hz*s->dt, ratio=1, amp=0, side=0;
        float noise=noiseValue(&d->noise);
        switch(d->type){
        case Kick:
            f*=1+z*(2.3f+5*x);
            amp=1.38f*soft(wave(s,p)*(1.2f+colour+2*x))+.6f*colour*z*z*noise+.26f*wave(s,m);
            ratio=2; break;
        case Snare:
            d->filter+=(noise-d->filter)*(.18f+.56f*x);
            d->low+=(d->filter-d->low)*.13f;
            f*=1+.62f*z;
            ratio=1.63f;
            amp=(.66f-.36f*colour)*z*(wave(s,p)+wave(s,m))+
              (d->filter-d->low)*(.63f+1.82f*colour)*(.85f+.36f*wave(s,m));break;
        case Metal:
            d->filter+=(noise-d->filter)*(.18f+.56f*x);
            ratio=1.409f+2.51f*x;
            amp=.32f*wave(s,p)*wave(s,m)+.58f*colour*(noise-d->filter)
               +.16f*(wave(s,p)>.4f?1:-1)*(wave(s,m)>0?1:-1);break;
        case FM: {
            ratio=1.5f+floorf(x*6)*.5f;
            f*=1+z*.12f;
            float a=p+wave(s,m)*(.016f+.06f*colour+x*z*2.86f*colour);
            amp=.67f*wave(s,wrap(a));break;
        }
        case Bass: {
            d->z1+=(d->hz-d->z1)*d->modPhase;
            f=s->dt*d->z1;
            ratio=.5f;
            float raw=saw(p,f)*.8f+.45f*wave(s,p)+.25f*wave(s,m);
            float cut=fminf(.75f,6.28318f*f*(1.6f+x*(4+20*z)));
            float hp=raw-d->low-(1.23f-.94f*colour)*d->filter;
            d->filter+=cut*hp;
            d->low+=cut*d->filter;
            amp=1.15f*soft(d->low*2.4f)+.38f*wave(s,p);
            break;
        }
        case StringBody: {
            float brightness=1;
            for(int j=0;j<6;j++){
                d->partial[j]=wrap(d->partial[j]+d->pitch[j]);
                if(d->pitch[j]<.45f) amp+=wave(s,d->partial[j])*brightness/(1+j*.5f);
                brightness*= (.3f+.67f*x)*(.37f+.62f*z);
            }
            amp=.64f*amp+.11f*noise*z*z*z*x;
            break;
        }
        case Cloud: {
            for(int j=0;j<6;j++){
                float phase=d->partial[j];
                float val=wave(s,phase)+.45f*x*wave(s,wrap(phase*2))
                    +x*x*.19f*wave(s,wrap(phase*3));
                float partial=val*(j<2 ? .21f:.145f);
                amp+=partial;
                side+=(j%2==0 ? .53f:-.53f)*partial;
                d->partial[j]=wrap(phase+d->pitch[j]*(1+.0025f*wave(s,m)));
            }
            m=wrap(m+3.7f*s->dt); ratio=0;
            break;
        }
        case Dust: {
            float cf=fminf(.68f,6.28318f*f*(1+.34f*z));
            float hp=noise-d->low-(.32f-.25f*colour)*d->filter;
            d->filter+=cf*hp;
            d->low+=cf*d->filter;
            float flutter=wave(s,m);
            amp=.86f*soft(d->filter)*(.74f+colour*.58f*flutter)+.18f*wave(s,p);
            side=amp*.47f*flutter;
            m=wrap(m+d->modPhase); ratio=0;
            break;
        }
        case Sample: {
            const Clip *clip=s->clips[d->row].playing;
            if(!clip || d->cursor<d->start || d->cursor>=d->end){d->env=0;continue;}
            int a=(int)d->cursor, b=a<d->end-1?a+1:a;
            float frac=(float)(d->cursor-a);
            float left=clip->audio[2*a]*(1-frac)+clip->audio[2*b]*frac;
            float right=clip->audio[2*a+1]*(1-frac)+clip->audio[2*b+1]*frac;
            d->filter+=(left-d->filter)*d->z1;
            d->low+=(right-d->low)*d->z1;
            float remain=(float)((d->speed>0?d->end-d->cursor:d->cursor-d->start)/fabs(d->speed));
            float fade=fminf(1,remain/64);
            amp=(d->filter+d->low)*.5f*fade;
            side=(d->filter-d->low)*.5f*fade;
            d->cursor+=d->speed;
            break;
        }
        }
        d->carrier=wrap(p+f); d->mod=wrap(m+f*ratio);
        d->age+=s->dt;
        float g=d->env*d->gain*fminf(1,d->age*d->life);
        if(d->type!=Kick) g*=1-.36f*c->duck;
        bus[2*d->row]+=(amp+side)*g*(1-d->pan);
        bus[2*d->row+1]+=(amp-side)*g*(1+d->pan);
        d->env*=d->decay; d->sweep*=d->bend;
    }
}
