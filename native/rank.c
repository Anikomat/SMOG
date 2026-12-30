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

static bool valid_index(double x,size_t size) {
    return x>=0. && x<(double)size && x==(double)(size_t)x;
}

bool rank_contacts(const Arg *a,Result *r) {
    if (a[0].len%MODEL || a[1].len%TARGET || a[2].len!=QUERY) return false;
    size_t models=a[0].len/MODEL,count=a[1].len/TARGET;
    const double *catalog=a[0].real,*contacts=a[1].real,*q=a[2].real;
    if (count>1000000 || !valid_index(q[TYPE],models) || !valid_index(q[ARMOR],TYPES)
        || !valid_index(q[MASK],16) || !valid_index(q[CAP],13) || q[CAP]<2.) return false;
    const double *model=catalog+MODEL*(size_t)q[TYPE];
    int cap=(int)q[CAP],mask=(int)q[MASK],width=1+2*cap;
    size_t n=1+SLOTS*width;
    double *out=calloc(n,sizeof(double));
    r->owned=out;
    r->value.len=n;
    if (!out) return false;
    bool foot=q[PAD]>0.;
    for (int idx=0;idx<(int)count;idx++) {
        const double *v=contacts+TARGET*idx;
        if (v[LIFE]<=0.) continue;
        float dx=(float)(v[X]-q[OX]),dy=(float)(v[Y]-q[OY]);
        double d2=dx*dx+dy*dy;
        if (d2>q[RADIUS]*q[RADIUS]) continue;
        out[0]++;
        if (!valid_index(v[SKU],models) || !valid_index(v[PROTECTION],TYPES)) return false;
        const double *other=catalog+MODEL*(size_t)v[SKU];
        double d=sqrt(d2),bias=1.,threat=0.;
        bool source=v[ID]==q[SOURCE];
        if (q[AIM]==1.) bias=2.-v[LIFE]/other[HP];
        if (q[AIM]==2.) bias=(v[ROLE]==1. || v[ROLE]==2. || v[ROLE]==4.)?1.8:.85;
        if (source) bias*=q[AIM]==2.?3.:1.25;
        double access=0.;
        if (!foot) {
            double error=fabs(remainder(q[YAW]-atan2f(dy,dx),6.283185307179586));
            access=clamp01(error/(fmax(.01,q[TURN])*9.));
            if (q[URGENT] && d<q[CLOSE]) {
                double align=1.-smooth(.08,1.75,error);
                bias*=1.+(1.-smooth(10.,q[CLOSE],d))*(2.+3.5*align);
            }
        }
        for (int j=0;j<SLOTS && j<other[GUN_COUNT];j++) {
            const double *w=other+7+GUN*j;
            if (d>=w[MIN_D] && d<=w[RANGE])
                threat=fmax(threat,w[DAMAGE]*w[VS+(int)q[ARMOR]]);
        }
        double score=(1.+q[THREAT]*fmin(1.,threat/45.))*(1.+q[WOUND]*clamp01(1.-v[LIFE]/other[HP]));
        if (v[ID]==q[LOCK]) score*=1.+q[STICK];
        double pressure=v[COMMITTED]/fmax(1.,v[LIFE]);
        bias*=score/((1.+q[SLEW]*access)*(1.+q[ASSIST]*fmin(1.5,pressure)));
        for (int j=0;j<SLOTS;j++) {
            if (!(mask&(1<<j))) continue;
            const double *w=model+7+GUN*j;
            if (d>w[RANGE]+q[PAD] || d<w[MIN_D] || (v[ALT]>3. && !w[AIR])) continue;
            if (w[AT] && (v[PROTECTION]==5. || (v[ROLE]==3. && q[ROUNDS]<=1. && !source))) continue;
            double value=w[VS+(int)v[PROTECTION]]*(1.-.55*d/w[RANGE]);
            if (value<=0.) continue;
            double *list=out+1+j*width;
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
