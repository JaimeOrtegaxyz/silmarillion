static inline int stepIndex(int step,int origin,int length);
static inline void liftPlayer(Synth *s,Player *p,int fast) {
    if(!p->active) return;
    if(!p->releasing && p->token) {
        logEvent(s,(PlayedEvent){.kind=LiftEvent,.row=p->row,.instrument=p->type,
            .midi=p->midi,.token=p->token});
        p->token=0;
    }
    p->remaining=0; p->manual=0;
    p->releasing=1;
    if(fast) p->release=fminf(.994f,p->release);
}
static void releasePlayers(Synth *s,int id,int fast) {
    Studio *a=&s->studio;
    for(int i=0;i<Players;i++) {
        Player *p=&a->voice[i];
        if(p->active && (!id || p->live==id)) liftPlayer(s,p,fast);
    }
    for(int i=0;i<Sequences;i++) {
        Sequence *b=&a->repeat[i];
        if(!id || b->live==id) b->count=0;
    }
}
static void expression(Synth *s,int id,float tone,float force) {
    for(int i=0;i<Players;i++) {
        Player *p=&s->studio.voice[i];
        if(p->active && p->manual && p->live==id) {
            p->aim=tone;
            p->touch=force;
        }
    }
}
static Player *choosePlayer(Synth *s,int k,int type) {
    Studio *a=&s->studio;
    Player *p=a->voice;
    float score=INFINITY;
    for(int i=0;i<Players;i++) {
        Player *u=&a->voice[i];
        if(!u->active) {p=u;break;}
        // Leave held fingers and the first 12 ms of transients alone if possible.
        float weight=(.2f+u->peak)*u->gain*u->env+u->manual*5+(u->age<.012f?2:0)+
            (u->releasing?0:.18f)+(u->row!=k?.12f:0);
        if(weight<score){ score=weight; p=u; }
    }
    if(p->active) {
        liftPlayer(s,p,1);
        a->strip[p->row].stolen[0]+=p->prevL;
        a->strip[p->row].stolen[1]+=p->prevR;
    }
    *p=(Player){.row=k,.type=type,.active=1,.env=1};
    return p;
}
// A written stack replaces the automatic voicing. Unspecified intervals are
// degrees of the selected scale. Open voicings can reach beyond the piano grid.
static int harmony(Clock *c,RowSpec v,int degree,unsigned mask,int *pitches) {
    int steps=scales[c->scale][0],offset=c->form.degrees[c->section];
    int notes[4]={degree};
    int n=1;
    int third=steps==12?3:(steps+1)/3, fifth=steps==12?7:(steps*4+3)/7;
    if(steps==4) {third=1;fifth=2;}
    if(mask) {
        for(int i=0;i<16 && n<4;i++) if((mask&(1u<<i)) && i!=degree) notes[n++]=i;
    } else {
        switch(v.voicing){
        case 1:notes[n++]=degree+fifth;break;
        case 2:notes[n++]=degree+third;notes[n++]=degree+fifth;break;
        case 3:notes[n++]=degree+third;notes[n++]=degree+steps-(steps==12?2:1);
               notes[n++]=degree+steps+(steps==12?2:1);break;
        case 4:notes[n++]=degree+fifth;notes[n++]=degree+steps+third;break;
        case 5:notes[n++]=degree+1;notes[n++]=degree+fifth;break;
        case 6:notes[n++]=degree+steps;break;
        }
    }
    int count=0;
    for(int i=0;i<n;i++){
        int pitch=resolvePitch(c,v,notes[i]+offset);
        int found=0;
        for(int j=0;j<count;j++) if(pitches[j]==pitch) found=1;
        if(!found) pitches[count++]=pitch;
    }
    return count;
}
static void perform(Synth *s,int k,RowSpec v,int degree,float tone,float tail,
                    float force,uint32_t seed,int sub,float gate,unsigned notes,int live,int repeat) {
    Clock *c=&s->clock;
    if(!audible(c,v,k) || force<=0) return;
    int type=v.instrument;
    if(type<Piston) {classicStrike(s,k,v,degree,tone,tail,force,seed,sub);return;}
    if(type>=SoundCount) return;
    if(v.kit) {degree=degree<0?0:degree&7;notes=0;gate=0;}
    Studio *a=&s->studio;
    a->enabled=1;
    int style=v.articulation;
    if(degree<0 && type>=Mass && c->selected) {
        for(int i=0;i<8;i++) {
            int n=(c->arp++)%8;
            if(c->selected&(1<<n)){degree=n;break;}
        }
    }
    if(degree<0) {
        int n=c->root+contours[v.contour][(c->step<0?0:c->step)%8];
        degree=n<8?n:14-n;
    }
    if(!repeat && (style==Rebound || style==Cloudlet)) {
        int j=0;
        for(int i=0;i<Sequences;i++){
            if(!a->repeat[i].count) {j=i;break;}
            if(a->repeat[i].count<a->repeat[j].count) j=i;
        }
        float gap=style==Rebound ? .044f+.285f*v.response*v.response:.012f+.077f*(1-v.response);
        gap*=.89f+.19f*force;
        a->repeat[j]=(Sequence){.count=style==Rebound?12:4+(int)(v.response*11),
            .row=k,.degree=degree,.sub=sub,.interval=gap,.remaining=gap,.velocity=force,
            .tone=tone,.tail=tail,.seed=seed,.notes=notes,.spec=v};
    }
    int pitch[4]={0};
    int n=harmony(c,v,v.kit?0:degree,notes,pitch);
    int held=style==Sustained || style==Legato || gate>0;
    float span=held ? (gate>0?gate:fmaxf(.25f,v.gate)):0;
    if(style==Rebound) tail=unit(tail-.09f);
    if(style==Cloudlet) tail=unit(tail-.25f);
    int manual=held && live>0;
    uint32_t token=0;
    float vol=force/sqrtf((float)n);
    for(int j=0;j<n;j++) {
        Player *p=NULL;
        int slide=style==Legato && (type==Mass || type==Rubber || type==Arc ||
            (type>=Veil && type<=Tides) || type==Fault || type==Shards);
        if(!repeat && (style==Legato || type==Piston || type==Rubber || type==Mass)) {
            for(int i=0;i<Players;i++) {
                Player *u=&a->voice[i];
                if(!u->active || u->row!=k || u->type!=type || u->slot!=j || u->releasing) continue;
                if(slide && u->age>0 && (u->remaining>0 || u->manual)) {
                    liftPlayer(s,u,0); p=u;break;
                }
                liftPlayer(s,u,1);
            }
        }
        int keep=p!=NULL;
        if(!p) p=choosePlayer(s,k,type);
        p->midi=pitch[j];p->slot=j;
        p->target=fminf(6700,hz(pitch[j]));
        p->glide=1-expf(-s->dt/(.00083f+.38f*v.response*v.response));
        p->manual=manual; p->live=live;
        p->section=c->section;
        p->remaining=span;
        p->releasing=0;
        p->noise=seed+j*1735871u;
        p->force=force; p->touch=force;
        p->locked=v.kit || fabsf(tone-v.tone)>.0001f;
        p->baseTone=v.tone;p->colourBase=v.colour;
        p->aim=tone; p->texture=v.grain;p->drift=v.drift;p->spread=v.spread;
        p->mix=v.layer;p->scan=v.scan;p->window=v.window;p->reel=clampInt(v.reel,0,ReelCount-1);
        p->gain=vol*(j==0?1.08f:.88f);
        if(type==Mass || type==Rubber) p->gain*=.73f;
        if(type==Felt) p->gain*=.94f;
        if(type==Tides && v.grain<.3f) p->gain*=.83f;
        if(type==Relay || type==Vessel) p->gain*=1.19f;
        if(type==Wire && v.colour>.62f) p->gain*=.88f;
        if(v.kit) p->gain*=v.gain;
        p->pan=(v.kit?v.pan:0)+v.spread*((j==0?0:(j&1?.36f:-.36f))+.12f*v.drift*noiseValue(&p->noise));
        if(repeat) p->pan+=.63f*v.spread*noiseValue(&p->noise);
        if(!keep) {
            p->hz=p->target;
            p->tone=unit(tone+.18f*(force-.79f));p->colour=v.colour;
            p->pump=1;p->dust=(seed^0x712C938u)+j*20179994u;
            p->focus=wrap(v.scan+v.drift*.019f*noiseValue(&p->dust));
            excite(s,p,tail,v.attack);
        }
        if(held && !j) {
            if(!++a->token) ++a->token;
            token=p->token=a->token;
        }
    }
    if(type==Piston)c->duck=1;
    logEvent(s,(PlayedEvent){.kind=StrikeEvent,.row=k,.instrument=type,.degree=degree,.midi=pitch[0],
        .velocity=force,.tone=tone,.decay=tail,.chordA=pitch[1],.chordB=pitch[2],
        .chordC=pitch[3],.sub=sub,.gate=span,.token=token,
        .noteMask=notes,.generated=repeat,.kit=v.kit});
    atomic_store(&c->lastDegree[k],degree);
    atomic_fetch_add(&c->hit[k],1);
}
static inline void collisions(Synth *s) {
    for(int j=0;j<Sequences;j++){
        Sequence *b=&s->studio.repeat[j];
        if(!b->count) continue;
        b->remaining-=s->dt;
        if(b->remaining>0)continue;
        float elastic=b->spec.response;
        float noise=noiseValue(&b->seed);
        int degree=b->degree;
        float force=b->velocity;
        if(b->spec.articulation==Rebound) {
            float ratio=.58f+.265f*elastic;
            b->interval*=ratio*(1+noise*.072f);
            b->velocity*=.62f+.30f*elastic;
            b->tone=unit(b->tone-.038f+noise*.073f);
            force=b->velocity;
        } else {
            b->interval=(.012f+.079f*(1-elastic))*(1+noise*.81f);
            b->velocity*=.89f;
            b->tone=unit(b->tone+noise*.28f);
            force=b->velocity*(.82f+noise*.44f);
            if(b->spec.instrument>=Mass)
                degree=clampInt(degree+(int)(noise*(1+5*b->spec.drift)),0,15);
        }
        b->index++;
        if(audible(&s->clock,rowAt(&s->clock,s->clock.section,b->row)->voice,b->row))
            perform(s,b->row,b->spec,degree,b->tone,b->tail,force,b->seed,
                b->sub+b->index,0,b->notes,0,1);
        b->count--;
        b->remaining+=b->interval;
        if(b->interval<.006f || b->velocity<.049f)b->count=0;
    }
}

static void moveStrips(Synth *s) {
    Studio *a=&s->studio;
    Clock *c=&s->clock;
    for(int k=0;k<Rows;k++) {
        Row *r=rowAt(c,c->section,k);
        Strip *strip=&a->strip[k];
        RowSpec v=r->voice;
        int current=v.instrument>=Piston;
        float level=audible(c,v,k)?v.gain:0;
        float fade=!a->initialized?1:.064f;
        float x=0,y=0,g=0,p=0;
        if(c->running && v.steps>0) {
            int i=stepIndex(c->step,c->launchAt,v.steps);
            const GridCell *m=r->cell+i,*next=r->cell+(i+1)%v.steps;
            float t=unit(c->phase);
            x=mixf(m->shade,next->shade,t);
            y=mixf(m->shape,next->shape,t);
            g=mixf(m->level,next->level,t);
            p=mixf(m->place,next->place,t);
        }
        glideTo(&strip->shade,x,fade);glideTo(&strip->shape,y,fade);
        glideTo(&strip->level,g,fade);glideTo(&strip->place,p,fade);
        glideTo(&strip->volume,level,fade);glideTo(&strip->pan,v.pan,fade);
        glideTo(&strip->width,current?v.spread:.7f,fade);
        glideTo(&strip->drive,current?v.drive:0,fade);
        glideTo(&strip->send,current?v.depth:.42f,fade);
        strip->effect=v.coupling;
        strip->from=clampInt(v.input,0,3);
        glideTo(&strip->blend,v.coupling?v.amount:0,fade);
    }
    a->initialized=1;
}
static inline void ensemble(Synth *s,float *bus) {
    Studio *a=&s->studio;
    Clock *c=&s->clock;
    collisions(s);
    if(!(a->samples&15)) moveStrips(s);
    for(int i=0;i<Players;i++) {
        Player *p=&a->voice[i];
        if(!p->active) continue;
        Strip *strip=&a->strip[p->row];
        if(!(p->counter&15)) {
            RowSpec *v=&rowAt(c,c->section,p->row)->voice;
            float live=p->manual;
            int same=!v->kit && v->instrument==p->type && c->section==p->section;
            float tone=p->manual || p->locked || !same?p->aim:v->tone;
            float colour=same?v->colour:p->colourBase;
            float pressure=live?p->touch:p->force;
            glideTo(&p->pump,live?fminf(2,p->touch/fmaxf(.32f,p->force)):1,.074f);
            glideTo(&p->tone,unit(tone+strip->shade+.18f*(pressure-.79f)),.07f);
            glideTo(&p->colour,unit(colour+strip->shape),.065f);
            if(same) {
                glideTo(&p->texture,v->grain,.053f);
                glideTo(&p->drift,v->drift,.053f);
                glideTo(&p->mix,v->layer,.09f);
                p->reel=clampInt(v->reel,0,ReelCount-1);
                p->focus=wrap(p->focus+v->scan-p->scan);
                p->scan=v->scan;p->window=v->window;
            }
            modelTick(s,p);
        }
        glideTo(&p->hz,p->target,p->glide);
        float side=0,mid=playModel(s,p,&side);
        if(p->mix>.0002f && a->reels) material(s,p,&mid,&side);
        float rise=fminf(1,p->age*p->rise*s->rate);
        float gain=p->gain*p->env*rise*p->pump;
        if(p->type!=Piston) gain*=1-.19f*c->duck;
        side*=strip->width*1.45f;
        float pan=fminf(1,fmaxf(-1,p->pan+strip->pan+strip->place));
        p->prevL=(mid+side)*gain*(1-.74f*pan-.26f*pan*pan);
        p->prevR=(mid-side)*gain*(1+.74f*pan-.26f*pan*pan);
        bus[2*p->row]+=p->prevL;
        bus[2*p->row+1]+=p->prevR;
        p->peak=fmaxf(fabsf(mid),p->peak*.998f);
        for(int j=0;j<4;j++)p->sweep[j]*=p->fall[j];
        p->age+=s->dt;
        p->counter++;
        if(p->releasing) p->env*=p->release;
        else if(!p->manual) {
            if(p->remaining>0) {
                p->remaining-=c->increment;
                if(p->remaining<1e-9) liftPlayer(s,p,0);
            } else if(rise>=1) p->env*=p->tail;
        }
        if(p->env<.00023f) p->active=0;
    }
    // Read every input from the previous frame or the raw pad history, never
    // from processed outputs. Reciprocal routes cannot create a feedback loop.
    for(int k=0;k<Rows;k++) {
        Strip *strip=&a->strip[k];
        for(int ch=0;ch<2;ch++) {
            float x=(bus[2*k+ch]+strip->stolen[ch])*strip->volume;
            strip->stolen[ch]*=.978f;
            x-=glideTo(&strip->dc[ch],x,.00136f);
            if(strip->drive>.001f) {
                float d=strip->drive;
                x=mixf(x,sat(x*(1+6*d*d))*1.14f,d);
            }
            bus[2*k+ch]=x;
        }
        // A quiet lateral reflection on the high band adds width to a narrow
        // source. Its opposite polarity cancels exactly in a mono downmix.
        float middle=.5f*(bus[2*k]+bus[2*k+1]);
        float high=middle-glideTo(&strip->split,middle,.065f);
        unsigned n=a->samples;
        float shortTap=n<173?0:strip->spread[0][(n-173)&511];
        float longTap=n<431?0:strip->spread[1][(n-431)&511];
        strip->spread[0][n&511]=high-.34f*shortTap;
        strip->spread[1][n&511]=high+.52f*longTap;
        float side=(shortTap-.77f*longTap)*strip->width*.26f;
        bus[2*k]+=side;bus[2*k+1]-=side;
    }
}
static inline void linkStrips(Synth *s,float *bus,float *send) {
    Studio *a=&s->studio;
    int head=a->samples&(Reservoir-1);
    for(int k=0;k<Rows;k++) {
        Strip *v=&a->strip[k];
        float l=bus[2*k],r=bus[2*k+1];
        v->reservoir[0][head]=l;
        v->reservoir[1][head]=r;
        float energy=fminf(1,1.12f*(fabsf(l)+fabsf(r)));
        glideTo(&v->follow,energy,energy>v->follow?.031f:.00029f);
    }
    for(int k=0;k<Rows;k++) {
        Strip *v=&a->strip[k],*src=&a->strip[v->from];
        float mix=v->blend;
        float l=bus[k*2],r=bus[k*2+1],amp=1-v->level;
        switch(v->effect) {
        case 1:amp*=1-mix*src->follow;break; // duck
        case 2:amp*=mixf(1,src->follow*1.42f,mix);break; // follow
        case 3: { // four-quadrant amplitude modulation
            float mod=(src->reservoir[0][head]+src->reservoir[1][head])*.5f;
            amp*=mixf(1,sat(mod*2.7f),mix);break;
        }
        case 4: { // read a pair of reversed, Hann-windowed fragments
            float period=(.027f+.27f*mix*mix)*s->rate;
            float p=advance(&v->phase,1/period);
            float q=wrap(p+.5f);
            float w=.5f-.5f*wave(s,p+.25f);
            int n=(head-(int)(2*p*period))&(Reservoir-1);
            int j=(head-(int)(2*q*period))&(Reservoir-1);
            if(a->samples<(unsigned)(2*p*period))w=0;
            float env=a->samples<(unsigned)(2*q*period)?0:v->follow*1.35f;
            l=mixf(l,mixf(src->reservoir[0][j],src->reservoir[0][n],w)*env,mix);
            r=mixf(r,mixf(src->reservoir[1][j],src->reservoir[1][n],w)*env,mix);
            break;
        }
        }
        bus[2*k]=l*amp;bus[2*k+1]=r*amp;
        send[0]+=bus[2*k]*v->send;send[1]+=bus[2*k+1]*v->send;
    }
    send[0]+=bus[8]*.53f;send[1]+=bus[9]*.53f;
    a->samples++;
}
