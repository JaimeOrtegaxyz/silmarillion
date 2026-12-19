// One local pseudorandom stream per musical decision. Muting any row, changing
// voice complexity or changing render buffer sizes cannot reroll the others.
static inline uint32_t choice(Clock *c,int row,int step) {
    unsigned index=c->cycle ? (unsigned)step%(16*c->cycle):(unsigned)step;
    uint32_t seed=(uint32_t)c->seed+index*747796405u+row*2891336453u;
    for(int n=0;n<5;n++) noiseValue(&seed);
    seed^=seed>>16;
    for(int n=0;n<3;n++) noiseValue(&seed);
    return seed;
}
static int orderOf(Clock *c,int section) {
    for(int i=0;i<c->form.length;i++) if(c->form.order[i]==section) return i;
    return -1;
}
static int nextSection(Clock *c,int *index) {
    if(c->queued>=0) {
        *index=orderOf(c,c->queued);
        return c->queued;
    }
    if(c->chain && c->bar+1>=c->form.bars[c->section]) {
        *index=(c->order+1)%c->form.length;
        return c->form.order[*index];
    }
    *index=c->order;
    return -1;
}
static inline RowSpec pickSound(const Row *r,int degree) {
    if(!r->voice.kit) return r->voice;
    return r->kit[degree<0?0:degree&7];
}
static inline float cellTone(GridCell cell,RowSpec v) {
    if(cell.tone<0) return v.tone;
    return v.kit?unit(v.tone+cell.tone-.5f):cell.tone;
}
static inline unsigned extraSounds(GridCell cell,RowSpec v) {
    int root=cell.note<0?0:cell.note&7;
    return v.kit ? (cell.notes&255u)&~(1u<<root):0;
}
static void control(Synth *s,const Edit *edit) {
    Clock *c=&s->clock;
    Command a=edit->message;
    switch(a.action) {
    case 100: {
        c->rows[a.id]=edit->row;
        if(edit->row.voice.instrument>=Piston) s->studio.enabled=1;
        break;
    }
    case 101:
        c->form=edit->form;
        if(c->order<0 || c->order>=c->form.length || c->form.order[c->order]!=c->section)
            c->order=orderOf(c,c->section);
        break;
    case CmdDamp:
        for(int j=0;j<Players;j++) if(s->studio.voice[j].row==a.id)
            liftPlayer(s,&s->studio.voice[j],1);
        for(int j=0;j<Sequences;j++) if(s->studio.repeat[j].row==a.id)
            s->studio.repeat[j].count=0;
        for(int j=0;j<Pending;j++) if(c->pending[j].row==a.id) c->pending[j].count=0;
        for(int j=0;j<Polyphony;j++) if(c->drum[j].row==a.id) c->drum[j].decay=.994f;
        break;
    case CmdHush:
        releasePlayers(s,0,1);
        // A new document must not inherit a frozen fragment or wake up a
        // held note from the previous one. Reuse allocated audio memory.
        for(int i=0;i<Players;i++) s->studio.voice[i].active=0;
        for(int i=0;i<Rows;i++) {
            Strip *strip=&s->studio.strip[i];
            strip->follow=strip->stolen[0]=strip->stolen[1]=0;
            strip->dc[0]=strip->dc[1]=strip->split=0;
        }
        for(int i=0;i<Polyphony;i++)c->drum[i].env=0;
        for(int i=0;i<Voices;i++)s->voices[i]=(Voice){0};
        for(int i=0;i<Pending;i++)c->pending[i].count=0;
        s->studio.samples=0;
        s->studio.enabled=0;s->studio.initialized=0;
        c->duck=c->wet=c->repeat=c->duration=0;
        s->memory[0]=s->memory[1]=0;
        s->send=0;s->pos=0;
        memset(s->damp,0,sizeof s->damp);
        memset(s->studio.room.damp,0,sizeof s->studio.room.damp);
        memset(s->studio.room.hp,0,sizeof s->studio.room.hp);
        memset(s->studio.room.air,0,sizeof s->studio.room.air);
        memset(s->studio.room.input,0,sizeof s->studio.room.input);
        memset(s->studio.room.phase,0,sizeof s->studio.room.phase);
        break;
    case CmdBend: expression(s,a.id,a.height,a.force);break;
    case CmdLift: releasePlayers(s,a.id,0);break;
    case CmdCell: {
        Row *row=rowAt(c,c->section,a.id);
        GridCell b=row->cell[clampInt(a.midi,0,GridSteps-1)];
        noiseValue(&s->random);
        RowSpec v=pickSound(row,b.note);
        unsigned extra=extraSounds(b,v);
        int key=b.note;
        for(int slot=0;slot<4;slot++) {
            perform(s,a.id,v,key,cellTone(b,v),b.decay<0?v.decay:b.decay,
                (b.velocity>0?b.velocity:.82f)*(slot?.72f:1),s->random+slot*93251,
                0,a.height>0?a.height:b.gate,b.notes,0,0);
            if(!extra)break;
            key=__builtin_ctz(extra);
            extra&=extra-1;
            v=pickSound(row,key);
        }
        break;
    }
    case CmdTap:
    case CmdTouch:
    case CmdAudition: {
        int live=a.action==CmdTouch ? a.id:0;
        a.id&=3;
        Row *row=rowAt(c,c->section,a.id);
        int degree=(int)a.pan-1;
        RowSpec v=pickSound(row,degree);
        float decay=v.decay;
        if(v.kit) a.height=unit(v.tone+a.height-.5f);
        if(a.action==CmdAudition) decay=a.midi;
        noiseValue(&s->random);
        perform(s,a.id,v,degree,a.height,decay,a.force,s->random,0,0,0,live,0);
        if(a.action!=CmdAudition && (a.midi || c->step<0) && c->running) c->skip[a.id]=1;
        break;
    }
    case CmdCue:
        if(c->running && a.midi) c->queued=a.id;
        else {
            if(c->section!=a.id || !c->running) {
                c->bar=0; c->launchAt=c->running ? c->step-c->step%16:0;
                c->order=orderOf(c,a.id);
            }
            c->section=a.id;
            c->queued=-1;
        }
        break;
    case CmdChain: c->chain=a.id; break;
    case CmdTuning: c->scale=a.id; c->transpose=(int)a.midi; break;
    case CmdOverride: c->held[a.id]=(int)a.midi; break;
    case CmdGroove: c->seed=a.id; c->cycle=(int)a.midi; c->swing=a.height; break;
    case CmdMix: c->delay=a.height; c->feedback=a.force; break;
    case CmdSolo: c->solo=a.id; break;
    case CmdTransport:
        c->generation=(int)a.force;
        if(a.id!=c->running) {
            if(c->running) {
                for(int j=0;j<Players;j++) {
                    Player *p=&s->studio.voice[j];
                    if(p->manual || p->remaining>0) liftPlayer(s,p,0);
                }
                for(int j=0;j<Sequences;j++) s->studio.repeat[j].count=0;
                logEvent(s,(PlayedEvent){.kind=StopEvent});
            }
            c->step=-1; c->phase=1; c->arp=0;
            c->bar=0; c->launchAt=0; c->queued=-1;
            c->order=orderOf(c,c->section);
            for(int i=0;i<Rows;i++){ c->skip[i]=c->early[i]=0; c->glide[i]=0; }
            for(int i=0;i<Pending;i++) c->pending[i].count=0;
        }
        c->increment=(double)a.midi/(15*s->rate);
        if(c->running && a.id && c->bpm!=(int)a.midi) {
            c->bpm=(int)a.midi;
            logEvent(s,(PlayedEvent){.kind=TempoEvent});
        }
        c->bpm=(int)a.midi;
        c->running=a.id; c->scatter=a.height;
        break;
    case CmdChord: c->selected=a.id; c->root=(int)a.midi;break;
    case CmdRepeat:
        if(a.id && !c->repeat) {
            c->slice=(unsigned)(.5/c->increment);
            if(c->slice>32000) c->slice=32000;
            c->head=0;
            c->start=c->cursor-c->slice;
        }
        c->repeat=a.id; break;
    case CmdKey:
    case CmdRelease: {
        int n=clampInt(a.id-10,0,7);
        if(a.action==CmdKey) c->keyPitch[n]=(int)a.midi;
        logEvent(s,(PlayedEvent){.kind=a.action==CmdKey ? KeyDownEvent:KeyUpEvent,
                .row=VoiceBus,.degree=n,.midi=c->keyPitch[n],.velocity=a.force});
        noiseValue(&s->random);
        apply(s,a,VoiceBus,s->random);
        break;
    }
    case CmdPanic:
        releasePlayers(s,0,1);
        apply(s,a,VoiceBus,0);
        for(int i=0;i<Polyphony;i++) c->drum[i].decay=.99f;
        c->held[0]=c->held[1]=c->held[2]=c->held[3]=c->repeat=c->selected=0;
        break;
    }
}
static inline int stepIndex(int step,int origin,int length) {
    // Long phrases start on page one at launch. Short polymeters retain phase.
    int pos=length>16 ? step-origin:step;
    return (pos%length+length)%length;
}
static int schedule(Synth *s,int k,int step,int section,int origin,int lookahead) {
    Clock *c=&s->clock;
    Row *row=rowAt(c,section,k);
    RowSpec v=row->voice;
    if(!v.steps || !audible(c,v,k)) return 0;
    int i=stepIndex(step,origin,v.steps);
    GridCell cell=row->cell[i];
    if(v.kit) v=pickSound(row,cell.note);
    float swing=step%2 ? c->swing:0;
    float offset=fminf(.83f,fmaxf(-.45f,swing+cell.nudge));
    if(!step && offset<0) offset=0;
    if((offset<0)!=lookahead) return 0;
    if(c->skip[k]) return 0;
    RowSpec source=rowAt(c,section,v.source)->voice;
    int ref=source.steps ? stepIndex(step-v.delay,origin,source.steps):0;
    int trigger=(int)((source.bits>>ref)&1);
    int written=(int)((v.bits>>i)&1);
    if(!written && !(v.rule==1 && trigger)) return 0;
    if(v.rule==2 && trigger) return 0;
    int turn=(step-(v.steps>16?origin:0))/v.steps;
    if((cell.condition==1 && turn%2) || (cell.condition==2 && !(turn%2)) ||
       (cell.condition==3 && turn%4!=3)) return 0;
    uint32_t seed=choice(c,k,step);
    float chaos=v.protect?0:c->scatter;
    if(.5f+.5f*noiseValue(&seed)>=cell.chance && cell.chance<1) return 0;
    if(i && noiseValue(&seed)<chaos*.41f-1) return 0;
    float tone=cell.tone>=0 ? cellTone(cell,v):unit(v.tone+chaos*.48f*noiseValue(&seed));
    float velocity=i==0 ? 1:(step%4==0?.92f:.74f);
    if(cell.velocity>0) velocity=cell.velocity;
    if(!written) velocity=.54f;
    if(v.rule==3) velocity*=trigger ? 1.35f:.68f;
    int rolls=cell.rolls;
    int generated=rolls<=1 && v.instrument!=Kick && v.instrument!=Piston && !v.articulation && cell.gate<=0 && noiseValue(&seed)+1<chaos*.85f;
    if(generated) rolls=2+(int)(chaos*3);
    rolls=clampInt(rolls,1,8);
    // Odd steps swing later, but the group still finishes before the next grid point.
    float interval=(1+(step%2 ? 0:c->swing)-offset)/rolls;
    if(generated) interval=fminf(interval,.20f);
    unsigned extra=extraSounds(cell,v);
    int degree=cell.note,slot=0;
    for(int j=0;j<Pending;j++) {
        if(c->pending[j].count) continue;
        c->pending[j]=(Burst){.count=rolls,.total=rolls,.row=k,.degree=degree,
            .next=step+((double)offset),.interval=interval,.velocity=velocity*(slot?.72f:1),.tone=tone,
            .decay=cell.decay>=0 ? cell.decay:v.decay,.voice=v,.noise=seed,
            .gate=cell.gate,.notes=cell.notes};
        if(!extra || ++slot>=4) return 1;
        degree=__builtin_ctz(extra);
        extra&=extra-1;
        v=pickSound(row,degree);
        tone=cellTone(cell,v);
        noiseValue(&seed);
    }
    return slot>0;
}
static inline void tick(Synth *s){
    Clock *c=&s->clock;
    if(!c->running) return;
    if(c->phase>=1-1e-10) {
        c->phase=fmax(0,c->phase-1);
        c->step++;
        c->earlyChecked=0;
        if(c->step%16==0) {
            if(c->step) {
                int index;
                int next=nextSection(c,&index);
                if(next>=0) {
                    c->section=next;
                    c->queued=-1;
                    c->bar=0;
                    c->order=index;
                    c->launchAt=c->step;
                } else c->bar=(c->bar+1)%c->form.bars[c->section];
            }
            logEvent(s,(PlayedEvent){.kind=BarEvent});
        }
        for(int k=0;k<Rows;k++){
            if(!c->early[k]) schedule(s,k,c->step,c->section,c->launchAt,0);
            c->skip[k]=c->early[k]=0;
        }
    }
    if(c->phase>=.5 && !c->earlyChecked) {
        c->earlyChecked=1;
        int section=c->section, origin=c->launchAt;
        if(c->step%16==15) {
            int order;
            int next=nextSection(c,&order);
            if(next>=0) {section=next;origin=c->step+1;}
        }
        for(int k=0;k<Rows;k++)
            c->early[k]=schedule(s,k,c->step+1,section,origin,1);
    }
    int strikes=0;
    for(int j=0;j<Pending;j++) {
        Burst *b=&c->pending[j];
        if(!b->count || c->step+c->phase+1e-10<b->next) continue;
        float velocity=b->velocity*(b->count==b->total?1:.42f+.43f*b->count/b->total);
        if(audible(c,rowAt(c,c->section,b->row)->voice,b->row)) {
            perform(s,b->row,b->voice,b->degree,b->tone,b->decay,velocity,b->noise,b->total-b->count,
                b->gate,b->notes,0,0);
            strikes++;
        }
        noiseValue(&b->noise);
        b->count--;
        b->next+=b->interval;
    }
    // Recycle a short fragment only on a real collision.
    if(strikes>=2 && c->step>3) {
        uint32_t seed=choice(c,4,c->step);
        if(noiseValue(&seed)+1<1.86f*c->scatter) {
            c->rate=noiseValue(&seed)<0 ? -1.f:.5f;
            int back=noiseValue(&seed)<0 ? 2:3;
            c->origin=c->write-(unsigned)((back+(c->rate<0?-.6:0))/c->increment);
            c->age=0;
            c->duration=(unsigned)(.94/c->increment);
        }
    }
    c->phase+=c->increment;
}
static inline void fold(Synth *s,float *l,float *r) {
    Clock *c=&s->clock;
    unsigned j=c->write++&131071;
    c->history[0][j]=*l;
    c->history[1][j]=*r;
    if(c->age>=c->duration) return;
    float t=(float)c->age/c->duration;
    float u=c->rate*c->age;
    unsigned i=(c->origin+(int)floorf(u))&131071;
    float gain=sinf(M_PI*t)*c->scatter;
    float a=c->history[0][i], b=c->history[1][i];
    if(c->rate>0 && c->age%2) {
        a=.5f*(a+c->history[0][(i+1)&131071]);
        b=.5f*(b+c->history[1][(i+1)&131071]);
    }
    *l+=gain*(b-.6f * *l);
    *r+=gain*(a-.6f * *r);
    c->age++;
}
// Hold a slice of the last 32nd note without interrupting the running clock.
static inline void repeatSlice(Synth *s,float *l,float *r){
    Clock *c=&s->clock;
    c->wet+=(c->repeat-c->wet)*s->dt*620;
    if(c->wet>.0001f && c->slice) {
        unsigned i=(c->start+c->head)&65535;
        float a=fminf(1,fminf(c->head,c->slice-c->head)*s->dt*1250);
        *l+=(c->tape[0][i]*a-*l)*c->wet;
        *r+=(c->tape[1][i]*a-*r)*c->wet;
        c->head=(c->head+1)%c->slice;
    }else{
        c->tape[0][c->cursor&65535]=*l;
        c->tape[1][c->cursor++&65535]=*r;
    }
}
double synthPosition(Synth *s) {return atomic_load(&s->clock.position)/1000000.0;}
int synthGeneration(Synth *s){return atomic_load(&s->clock.publishedGeneration);}
int synthOrigin(Synth *s){return atomic_load(&s->clock.launch);}
int synthLastDegree(Synth *s,int lane){return atomic_load(&s->clock.lastDegree[lane]);}
int synthHit(Synth *s,int lane){return atomic_load(&s->clock.hit[lane]);}
int synthSection(Synth *s){return atomic_load(&s->clock.current);}
int synthPartBar(Synth *s){return atomic_load(&s->clock.partBar);}
int synthFormIndex(Synth *s){return atomic_load(&s->clock.formIndex);}
void synthScope(Synth *s,float *samples){
    Clock *c=&s->clock;
    unsigned n=atomic_load(&c->sample);
    for(unsigned j=0;j<256;j++) samples[j]=atomic_load(&c->scope[(n+j)&255]);
}
