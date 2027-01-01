// Rank reported contacts in their original iteration order. The simulation
// remains authoritative for contact memory, safety, line of fire and damage.
// See fire_table.gd for the catalogue, contact and query layouts.
#include "kernels.h"
#include <stdlib.h>
#include <math.h>
#include <string.h>

enum { TYPES=7, SLOTS=4, GUN=17, MODEL=7+SLOTS*GUN, TARGET=13, QUERY=21 };
enum { MIN_D, RANGE, DAMAGE, PEN, EROSION, REACTIVE, FLOOR_HIT, AT, AIR, VS, INDIRECT=VS+TYPES };
enum { HP, FRONT, SIDE, REAR, GUN_COUNT, HAS_PLATE, DIRECT };
enum { X,Y,ID,SKU,ROLE,PROTECTION,LIFE,PANELS,COMMITTED,ALT,DX,DY,AERIAL };
enum { OX,OY,TYPE,ARMOR,PAD,RADIUS,ROUNDS,AIM,SOURCE,URGENT,LOCK,YAW,TURN,MASK,CAP,
       CLOSE,THREAT,WOUND,SLEW,STICK,ASSIST };

static inline double clamp01(double x) { return x<0.?0.:(x>1.?1.:x); }
static inline double smooth(double a,double b,double x) {
    double t=clamp01((x-a)/(b-a));
    return t*t*(3.-2.*t);
}

static double armor_factor(const double *m,const double *w,const double *v,
                           float x,float y,double distance) {
    if (w[PEN]<0. || !m[HAS_PLATE]) return 1.;
    float len2=x*x+y*y;
    float len=sqrtf(len2);
    float direction=len2==0.f?0.f:(float)v[DX]*(-x/len)+(float)v[DY]*(-y/len);
    int face=direction>.68?FRONT:(direction<-.72?REAR:SIDE);
    double armor=m[face];
    if (armor<.01) return 1.;
    if (face!=REAR && v[PANELS]>0.) armor+=v[PANELS]*w[REACTIVE];
    double pen=w[PEN]*(1.-w[EROSION]*clamp01(distance/fmax(1.,w[RANGE])));
    double ratio=pen/armor;
    if (ratio<=.45) return w[FLOOR_HIT];
    if (ratio<.72) return .035+(.23-.035)*((ratio-.45)/.27);
    if (ratio<.90) return .23+(.93-.23)*((ratio-.72)/.18);
    if (ratio<1.) return .93+(1.-.93)*((ratio-.90)*10.);
    return fmin(1.28,1.+(ratio-1.)*.21);
}

// Each slot is count + (index, score) pairs, sorted stably. Match the
// original float32 threshold buffer and the double vehicle shortlist.
static void insert(double *list,int cap,bool foot,int index,double score) {
    int n=(int)list[0];
    if (n==cap && score<=(float)list[2*n]) return;
    int pos=n;
    while (pos>0 && list[2*pos]<score) pos--;
    if (pos>=cap) return;
    int tail=n<cap?n:cap-1;
    if (tail>pos) memmove(list+3+2*pos,list+1+2*pos,(size_t)(tail-pos)*2*sizeof(double));
    list[1+2*pos]=index;
    list[2+2*pos]=foot?(float)score:score;
    if (n<cap) list[0]++;
}

static inline double bearing_error(double yaw,float dx,float dy) {
    const double tau=6.283185307179586;
    double error=fabs(yaw-atan2f(dy,dx));
    return error<=tau*.5?error:(error<=tau?tau-error:fabs(remainder(error,tau)));
}

static bool valid_index(double x,size_t size) {
    // All model and slot indices are nonnegative signed game IDs.
    return x>=0. && x<(double)size && x<=INT32_MAX && x==(double)(int32_t)x;
}

enum { MAX_RANK=1+SLOTS*(1+2*12) };

// Caller owns the zeroed shortlist. Acquisition keeps it on the stack
// until both the ranking and ray passes have consumed it.
static inline __attribute__((always_inline)) bool rank_loop(
        const Arg *a,double *restrict out,size_t *length,bool foot) {
    if (a[0].len%MODEL || a[1].len%TARGET) return false;
    size_t models=a[0].len/MODEL,count=a[1].len/TARGET;
    const double *catalog=a[0].real,*contacts=a[1].real,*q=a[2].real;
    if (count>1000000 || !valid_index(q[TYPE],models) || !valid_index(q[ARMOR],TYPES)
        || !valid_index(q[MASK],16) || !valid_index(q[CAP],13) || q[CAP]<2.) return false;
    const double *model=catalog+MODEL*(size_t)q[TYPE];
    int cap=(int)q[CAP],mask=(int)q[MASK],width=1+2*cap,armor=(int)q[ARMOR];
    *length=1+SLOTS*width;
    double radius2=q[RADIUS]*q[RADIUS],turn=fmax(.01,q[TURN])*9.;
    int slots[SLOTS],active=0;
    for (int j=0;j<SLOTS;j++) if (mask&(1<<j)) slots[active++]=j;
    for (int idx=0;idx<(int)count;idx++) {
        const double *v=contacts+TARGET*idx;
        if (v[LIFE]<=0.) continue;
        float dx=(float)(v[X]-q[OX]),dy=(float)(v[Y]-q[OY]);
        double d2=dx*dx+dy*dy;
        if (d2>radius2) continue;
        out[0]++;
        if (!valid_index(v[SKU],models) || !valid_index(v[PROTECTION],TYPES)) return false;
        const double *other=catalog+MODEL*(size_t)(int32_t)v[SKU];
        double d=sqrt(d2),bias=1.,threat=0.;
        bool source=v[ID]==q[SOURCE];
        if (q[AIM]==1.) bias=2.-v[LIFE]/other[HP];
        if (q[AIM]==2.) bias=(v[ROLE]==1. || v[ROLE]==2. || v[ROLE]==4.)?1.8:.85;
        if (source) bias*=q[AIM]==2.?3.:1.25;
        bool urgent=!foot && q[URGENT] && d<q[CLOSE];
        for (int j=0;j<SLOTS && j<other[GUN_COUNT];j++) {
            const double *w=other+7+GUN*j;
            if (d>=w[MIN_D] && d<=w[RANGE]) {
                double damage=w[DAMAGE]*w[VS+armor];
                if (damage>threat) threat=damage;
            }
        }
        double score=(1.+q[THREAT]*fmin(1.,threat/45.))*(1.+q[WOUND]*clamp01(1.-v[LIFE]/other[HP]));
        if (v[ID]==q[LOCK]) score*=1.+q[STICK];
        double pressure=v[COMMITTED]/fmax(1.,v[LIFE]);
        double load=1.+q[ASSIST]*fmin(1.5,pressure);
        // A nonnegative traverse cost can only lower this score. Check
        // the slot cutoff first; share the exact bearing across survivors.
        bool pending=!foot && !urgent && q[SLEW]>=0.;
        double upper=bias*(score/load);
        if (foot) bias=upper;
        else if (!pending) {
            double error=bearing_error(q[YAW],dx,dy);
            if (urgent) {
                double align=1.-smooth(.08,1.75,error);
                bias*=1.+(1.-smooth(10.,q[CLOSE],d))*(2.+3.5*align);
            }
            double access=clamp01(error/turn);
            bias*=score/((1.+q[SLEW]*access)*load);
        }
        for (int k=0;k<active;k++) {
            int j=slots[k];
            const double *w=model+7+GUN*j;
            // Pad both sides of the squad envelope. The seat pass checks
            // the actual muzzle against the unpadded arming distance.
            if (d>w[RANGE]+q[PAD] || d<w[MIN_D]-q[PAD] || (v[ALT]>3. && !w[AIR])) continue;
            if (w[AT] && (v[PROTECTION]==5. || (v[ROLE]==3. && q[ROUNDS]<=1. && !source))) continue;
            double value=w[VS+(int)v[PROTECTION]]*(1.-.55*d/w[RANGE]);
            if (value<=0.) continue;
            double *list=out+1+j*width;
            if (pending) {
                if (list[0]==cap && value*(v[ROLE]!=0.?1.2801:1.)*upper<=(float)list[2*cap]) continue;
                double access=clamp01(bearing_error(q[YAW],dx,dy)/turn);
                bias*=score/((1.+q[SLEW]*access)*load);
                pending=false;
            }
            if (v[ROLE]!=0.) {
                if (list[0]==cap && value*1.2801*bias<=(float)list[2*cap]) continue;
                value*=armor_factor(other,w,v,dx,dy,d);
                if (value<=0.) continue;
            }
            insert(list,cap,foot,idx,value*bias);
        }
    }
    return true;
}

static bool rank_rows(const Arg *a,double *out,size_t *length) {
    if (a[2].len!=QUERY) return false;
    // Foot fire never pays a traverse cost. Specialize outside the contact
    // loop so the infantry path has no branches for traverse or urgency.
    return a[2].real[PAD]>0.?rank_loop(a,out,length,true):rank_loop(a,out,length,false);
}

bool rank_contacts(const Arg *a,Result *r) {
    r->owned=calloc(MAX_RANK,sizeof(double));
    return r->owned && rank_rows(a,r->owned,&r->value.len);
}

// One shooter, one call. Never rank subsequent shooters against stale HP,
// cover or reservations. Existing ray kernels retain their original layouts.
// The query begins with rank's 21 fields, then the state and loadout below.
static bool acquire_rows(const Arg *a,Result *r,bool orders) {
    enum { TICK=QUERY, SHOOTER, TEAM, MOVING, HEIGHT, ROOM, LATE, FAN, CELL, SCALE,
           FOOT_HEIGHT, HULL_STEP, AMMO, CLOSE_SQ, COST, GUN_ROWS=COST+SLOTS, GUN_FIELDS=6,
           KIT=GUN_ROWS+SLOTS*GUN_FIELDS, MAX_PEOPLE=32 };
    if (a[0].len%MODEL || a[1].len%TARGET || a[2].len<KIT ||
        a[3].len!=3*(a[1].len/TARGET)) return false;
    const double *q=a[2].real;
    if (!valid_index(q[TYPE],a[0].len/MODEL)) return false;
    const double *model=a[0].real+MODEL*(size_t)q[TYPE];
    bool foot=q[PAD]>0.;
    size_t people=foot?a[6].len:0;
    if (orders && !foot) return false;
    if (people>MAX_PEOPLE || a[2].len!=KIT+2*people ||
        (foot && (!people || q[CAP]!=2. || a[7].len!=people ||
                  a[8].len!=2*people || a[9].len!=people))) return false;

    // A common magazine is sampled only here. Personnel.fire checks it
    // again after each earlier shot. Duplicate loadout slots share a bit.
    int ready=0,mask=0;
    if (foot) {
        for (size_t k=0;k<2*people;k++) {
            if (a[9].single[k/2]<=0. || a[8].ids[k]>q[TICK]) continue;
            double slot=q[KIT+k];
            if (slot==-1.) continue;
            if (!valid_index(slot,SLOTS)) return false;
            ready|=1<<(int)slot;
        }
    }
    double reach=0.;
    for (int j=0;j<SLOTS && j<model[GUN_COUNT];j++) {
        const double *w=model+7+GUN*j;
        if ((foot && !(ready&(1<<j))) || q[COST+j]<0.) continue;
        if (w[AT]?q[ROUNDS]<=0.:q[AMMO]<q[COST+j]) continue;
        mask|=1<<j;
        reach=fmax(reach,w[RANGE]+q[PAD]);
    }
    double query[QUERY],rank[MAX_RANK]={0};
    memcpy(query,q,sizeof(query));
    query[MASK]=mask;
    query[RADIUS]=fmin(reach,q[RADIUS]);
    Arg rows[]={a[0],a[1],{.real=query,.len=QUERY}};
    if (!valid_index(q[CAP],13) || q[CAP]<2.) return false;
    int cap=(int)q[CAP],width=1+2*cap,probes=0;
    size_t count=1+SLOTS*width;
    if (mask && !rank_rows(rows,rank,&count)) return false;
    bool needs_members=false;
    for (int j=0;j<SLOTS;j++) {
        const double *list=rank+1+j*width;
        probes+=(int)list[0];
        if (foot) for (int k=0;k<(int)list[0];k++) {
            size_t index=(size_t)list[1+2*k];
            if (a[1].real[index*TARGET+ROLE]==0.) needs_members=true;
        }
    }
    Result seats={0};
    if (foot?(needs_members || (orders && probes)):probes>=4) {
        Arg rays[28]={{.real=rank,.len=count},[2]=a[3],a[4],a[5]};
        double params[11+SLOTS*GUN_FIELDS+2*MAX_PEOPLE];
        size_t size;
        if (foot) {
            const double header[]={q[TICK],q[SHOOTER],q[TEAM],q[MOVING],q[HEIGHT],
                q[ROOM],q[FAN],q[CELL],q[SCALE],q[FOOT_HEIGHT],q[HULL_STEP]};
            memcpy(params,header,sizeof(header));
            size=sizeof(header)/sizeof(double);
            memcpy(rays+5,a+6,23*sizeof(Arg));
        } else {
            const double header[]={q[OX],q[OY],q[CAP],q[SHOOTER],q[TEAM],q[YAW],
                fmax(.001,q[TURN]),q[LATE],q[CLOSE_SQ],q[MOVING],
                q[HEIGHT],q[ROOM],q[FAN],q[CELL],q[SCALE],mask,q[FOOT_HEIGHT]};
            memcpy(params,header,sizeof(header));
            size=sizeof(header)/sizeof(double);
            memcpy(rays+5,a+10,19*sizeof(Arg));
        }
        memcpy(params+size,q+GUN_ROWS,(a[2].len-GUN_ROWS)*sizeof(double));
        rays[1]=(Arg){.real=params,.len=size+a[2].len-GUN_ROWS};
        if (!(foot?volley_lines(rays,&seats,orders):ranked_sight(rays,&seats))) {
            free(seats.owned);
            return false;
        }
    }
    // The unchanged rank prefix is followed by the slot mask and optional
    // seat tape. Veto offsets are relative to that tape, as in the old API.
    size_t extra=orders && probes?people:0;
    size_t size=count+1+seats.value.len+extra;
    double *out=malloc(size*sizeof(double));
    if (!out) { free(seats.owned); return false; }
    memcpy(out,rank,count*sizeof(double));
    out[count]=mask;
    const int32_t *codes=seats.owned;
    for (size_t i=0;i<seats.value.len;i++) out[count+1+i]=codes[i];
    if (extra && !select_orders(a,rank,codes,out+size-extra)) {
        free(seats.owned);
        free(out);
        return false;
    }
    free(seats.owned);
    r->owned=out;
    r->value.len=size;
    return true;
}

bool acquire(const Arg *a,Result *r) { return acquire_rows(a,r,false); }
bool squad_orders(const Arg *a,Result *r) { return acquire_rows(a,r,true); }

// Cover search for a ground unit, using *reported* models only. Ignore the
// opponent's ammo, gunner state, cooldowns and orders. Return possible threats
// in Chebyshev ring / cell / encounter order. Actual LOS remains in GD.
static double effect(const double *m,const double *w,const double *target,
                     float dx,float dy,double distance) {
    if (w[INDIRECT] || !w[DAMAGE]) return 0.;
    double weight=w[VS+(int)target[PROTECTION]];
    if (weight<=0.) return 0.;
    if (target[PROTECTION]>0.) {
        double factor=armor_factor(m,w,target,dx,dy,distance);
        if (factor<.09) return 0.;
        weight*=factor;
    }
    return weight*w[DAMAGE];
}

bool threats(const Arg *a,Result *r) {
    enum { LIMIT=22, READY=TARGET, CELL, REACH, SIZE };
    if (a[0].len%MODEL || a[1].len%TARGET || a[2].len!=SIZE) return false;
    size_t models=a[0].len/MODEL,count=a[1].len/TARGET;
    const double *catalog=a[0].real,*contacts=a[1].real,*u=a[2].real;
    if (count>1000000 || !valid_index(u[SKU],models) || !valid_index(u[PROTECTION],TYPES)
        || !valid_index(u[READY],16) || !(u[CELL]>=1.) || !(u[REACH]>=0.)
        || fabs(u[X])>=1.e6 || fabs(u[Y])>=1.e6) return false;
    const double *model=catalog+MODEL*(size_t)u[SKU];
    int mask=(int)u[READY],n=0;
    struct Candidate { size_t idx; double ring; } first[LIMIT];
    double x=floor(u[X]/u[CELL]),y=floor(u[Y]/u[CELL]),reach=ceil(u[REACH]/u[CELL]);
    double left=floor((u[X]-u[REACH])/u[CELL]),right=floor((u[X]+u[REACH])/u[CELL]);
    for (size_t idx=0;idx<count;idx++) {
        const double *v=contacts+TARGET*idx;
        if (v[LIFE]<=0.) continue;
        double cx=floor(v[X]/u[CELL]),cy=floor(v[Y]/u[CELL]);
        if (cx<left || cx>right) continue;
        double ring=fmax(fabs(cx-x),fabs(cy-y));
        if (ring>reach || (n==LIMIT && ring>=first[n-1].ring)) continue;
        if (!valid_index(v[SKU],models) || !valid_index(v[PROTECTION],TYPES)) return false;
        const double *other=catalog+MODEL*(size_t)v[SKU];
        float dx=(float)(v[X]-u[X]),dy=(float)(v[Y]-u[Y]);
        if (sqrtf(dx*dx+dy*dy)>other[DIRECT]) continue;
        int pos=n<LIMIT?n++:LIMIT-1;
        while (pos>0 && first[pos-1].ring>ring) {
            first[pos]=first[pos-1];
            pos--;
        }
        first[pos]=(struct Candidate){idx,ring};
    }
    if (!n) return true;
    double *out=malloc((size_t)n*3*sizeof(double));
    r->owned=out;
    if (!out) return false;
    for (int i=0;i<n;i++) {
        const double *v=contacts+TARGET*first[i].idx;
        const double *other=catalog+MODEL*(size_t)v[SKU];
        float dx=(float)(v[X]-u[X]),dy=(float)(v[Y]-u[Y]);
        double d=sqrtf(dx*dx+dy*dy),strength=-1.;
        // Defer helicopter and MANPADS rules to the original path.
        if (!v[AERIAL] && v[ALT]<=3.) {
            bool can_answer=false;
            for (int j=0;j<SLOTS;j++) {
                if (!(mask&(1<<j))) continue;
                const double *w=model+7+GUN*j;
                if (d>=w[MIN_D] && effect(other,w,v,dx,dy,fmin(d,w[RANGE]))>=.36) {
                    can_answer=true;
                    break;
                }
            }
            if (can_answer) continue;
            for (int j=0;j<SLOTS && j<other[GUN_COUNT];j++) {
                const double *w=other+7+GUN*j;
                if (d>=w[MIN_D] && d<=w[RANGE])
                    strength=fmax(strength,effect(model,w,u,-dx,-dy,d));
            }
            if (strength<=.1) continue;
            strength/=1.+d*.012;
        }
        *out++=(double)first[i].idx;
        *out++=first[i].ring;
        *out++=strength;
        r->value.len+=3;
    }
    return true;
}
