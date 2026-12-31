// One synchronous decision at a time. Inputs describe the current squad
// and already visible targets. Only the caller commits orders and timers.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

static float distance_sq(Point a,Point b) {
    float x=a.x-b.x,y=a.y-b.y;
    return x*x+y*y;
}

static int cell(float x,int w) { return x<=0.f ? 0 : x>=w-1 ? w-1 : (int)x; }
static int index_at(Point p,int w,float pitch) {
    return cell(p.x/pitch,w)+w*cell(p.y/pitch,w);
}
static bool inside(Point p) { return fabsf(p.x)<1.e6f && fabsf(p.y)<1.e6f; }
static bool sheltered(const Arg *cover,const Arg *tiles,int index) {
    float c=cover->single[index];
    unsigned t=tiles->bytes[index];
    return c>=0.f ? c>=.34 : t==2 || t==3;
}

// Same cyclic ten-check limit as member_target with no shooter: no arc,
// safety or discipline effects. Vehicle targets use their centre instead.
static int can_cover(const Arg *a,Point p,int seed,const double *gun) {
    const double *q=a[9].real;
    int n=q[6] ? (int)a[6].len : 1;
    int checks=10;
    for (int i=0;i<n;i++) {
        int j=(seed+i)%n;
        if (q[6] && a[7].single[j]<=0.f) continue;
        Point target=q[6]?a[6].points[j]:a[1].p;
        double d=distance_sq(p,target);
        if (d<gun[0] || d>gun[1]) continue;
        if (!checks--) break;
        Arg ray[20]={{.p=p},{.p=target},{.f=1.85},{.f=1.85},{.i=-1},{.i=q[6]?(int)q[7]:-1},{.b=false}};
        memcpy(ray+7,a+11,13*sizeof(*ray));
        Result hit={0};
        if (!sight(ray,&hit)) return -1;
        if (hit.value.b) return 1;
    }
    return 0;
}

bool relay_watch(const Arg *a,Result *r) {
    enum { TICK,OLD,PREVIOUS,CHANGE,LIMIT,EXCLUDED,FOOT,ROOM,BASE };
    r->value.i=-1;
    size_t n=a[2].len;
    if (!n || n>31 || a[3].len!=n || a[4].len!=2*n || a[5].len!=n || a[8].len!=2*n ||
        a[9].len<BASE || (a[9].len-BASE)%3 || a[11].i<1 || a[11].i>16384 ||
        !(a[12].f>=.01 && a[12].f<=10000.) || a[6].len>1024) return true;
    int w=(int)a[11].i;
    const double *q=a[9].real;
    if (a[10].len!=(size_t)w*w || a[16].len!=a[10].len ||
        (q[FOOT] && a[6].len!=a[7].len) || !(q[TICK]>=0 && q[TICK]<1.e9) ||
        !(fabs(q[ROOM])<1.e9) || !(q[OLD]>=0 && q[OLD]<2147483648.) ||
        !(q[PREVIOUS]>=0 && q[PREVIOUS]<2147483648.)) return true;
    int tick=(int)q[TICK],old=(int)q[OLD],previous=(int)q[PREVIOUS],count=0,watch=0;
    float scores[31];
    for (size_t j=0;j<n;j++) scores[j]=-1.f;
    for (int pass=0;pass<(q[CHANGE]?1:2);pass++) {
        for (size_t j=0;j<n;j++) {
            bool held=old&(1<<j);
            if (!q[CHANGE] && held!=(pass==0)) continue;
            Point p=a[2].points[j];
            if (a[3].single[j]<=0 || distance_sq(p,a[0].p)>289.f || j==q[EXCLUDED]) continue;
            if (!inside(p)) return true;
            bool recent=held && (int64_t)tick-a[5].ids[j]<=2;
            double best=-1.;
            for (int k=0;k<2;k++) {
                int slot=a[8].ids[2*j+k];
                if (slot<0) continue;
                if ((size_t)slot>=(a[9].len-BASE)/3) return true;
                const double *gun=q+BASE+3*slot;
                int64_t wait=(int64_t)a[4].ids[2*j+k]-tick;
                if (!gun[2] || (wait>2 && !recent)) continue;
                int ok=can_cover(a,p,tick+(int)j,gun);
                if (ok<0) return true;
                if (ok) best=fmax(best,wait<=2 ? gun[2]-.15*fmax(0.,wait) : .5);
            }
            if (best<0.) continue;
            if (held && !q[CHANGE]) best+=3.;
            if (q[CHANGE] && !(previous&(1<<j))) best+=2.;
            if (sheltered(a+10,a+16,index_at(p,w,(float)a[12].f))) best+=.35;
            scores[j]=(float)best;
            count++;
        }
        if (count>=q[LIMIT]) break;
    }
    for (int i=0;i<count && i<q[LIMIT];i++) {
        size_t pick=0;
        for (size_t j=1;j<n;j++) if (scores[j]>scores[pick]) pick=j;
        watch|=1<<pick;
        scores[pick]=-1.f;
    }
    r->value.i=watch;
    return true;
}

// The two staggered grids and <= tie break mirror Hex.at.
static int front_cell(Point p,Point period,int width,int rows) {
    float x=p.x/period.x,y=p.y/period.y;
    Point a={floorf(x+.5f),floorf(y+.5f)},b={floorf(x)+.5f,floorf(y)+.5f};
    Point pa={a.x*period.x,a.y*period.y},pb={b.x*period.x,b.y*period.y};
    Point c=distance_sq(p,pa)<=distance_sq(p,pb)?a:b;
    return cell(c.x,width)+width*cell(2.f*c.y,rows);
}

// plan_routes already checks both segments and traces the firing lane.
// Score all five alternatives in order. Index 0 is also the no-bend default.
bool lane_choice(const Arg *a,Result *r) {
    enum { PREFERRED,PACE,SHAPE,ROLE,TEAM,FOOT,COLUMNS,BASE };
    r->value.i=-1;
    const double *q=a[22].real;
    const float *v=a[23].single;
    Point leader=a[25].p,period=a[27].p;
    if (a[2].len!=5 || (a[3].len && a[3].len!=2) || a[22].len!=BASE+5 ||
        a[23].len!=11 || !(q[COLUMNS]>=1 && q[COLUMNS]<=16384) || !inside(period) ||
        period.x<1 || period.y<1 || a[28].len!=a[14].len) return true;
    int cols=(int)q[COLUMNS];
    if (!a[26].len || a[26].len%cols || a[26].len/cols>16384) return true;
    for (int i=0;i<5;i++) if (!inside(a[2].points[i])) return true;
    Result lanes={0};
    if (!plan_routes(a,&lanes) || lanes.value.i<0) return true;
    int mask=(int)lanes.value.i;
    int best=0;
    double top=-INFINITY;
    Point base=a[2].points[0];
    double gap=q[SHAPE]==2?25.:q[SHAPE]==0?13.:18.;
    for (int i=0;i<5;i++) {
        if (!(mask&(1<<i))) continue;
        Point p=a[2].points[i];
        int k=index_at(p,(int)a[9].i,(float)a[10].f);
        int t=a[14].bytes[k];
        double side=q[BASE+i],score=-fabs(side)*.26-.16*fabs(side-q[PREFERRED]);
        if (q[PACE]==2) score-=fabs(side)*.35;
        if (q[SHAPE]==0) score-=fabs(side)*.32;
        if (sheltered(a+7,a+14,k)) score+=v[1]-.25;
        score-=a[28].single[k]*(q[FOOT]?.15:1.05);
        if (t==1 || t==6) score+=v[2]*.63;
        if (t==4) score-=.65;
        if (a[26].bytes[front_cell(p,period,cols,(int)(a[26].len/cols))]==2-q[TEAM]) score-=v[4]*1.4;
        if (isfinite(leader.x) && isfinite(leader.y) && (q[ROLE]==1 || q[ROLE]==2))
            score-=fabs(sqrtf(distance_sq(leader,p))-26.)*.032*v[3];
        for (size_t j=0;j<a[24].len;j++) score-=fmax(0.,1.-sqrtf(distance_sq(p,a[24].points[j]))/gap)*(1.+v[0]);
        if (a[3].len) {
            if (mask&(256<<i)) score+=q[ROLE]<4?v[10]:-v[4];
            if (q[ROLE]>=4) {
                Point focus={(float)a[3].real[0],(float)a[3].real[1]};
                double d=sqrtf(distance_sq(p,focus));
                score+=fmin(1.,fmax(-1.,(d-sqrtf(distance_sq(base,focus)))*.08))*v[5];
            }
        }
        if (score>top) {top=score; best=i;}
    }
    r->value.i=best;
    return true;
}

// Local cover search after house and friendly hull tests. Directions are
// generated by Godot to keep its exact Vector2 rotation, including ties.
bool cover_choice(const Arg *a,Result *r) {
    enum { RADIUS,VALUE,EDGE,SWIM,PAD,START,LOW,ROOM,AIR,TRUCK,RANGE,ANGLES };
    enum { WALL=3,WOODS=4,FOLD=5,BREAK=7 };
    r->value.p=(Point){-1.f,0.f};
    const double *q=a[3].real;
    const Arg *map=a+7;
    if (a[2].len!=9 || a[3].len!=ANGLES+9 || !(q[RADIUS]>0. && q[RADIUS]<1000.) ||
        !(fabs(q[ROOM])<1.e9) || map[0].i<1 || map[0].i>16384 ||
        !(map[1].f>=.01 && map[1].f<=10000.) || !inside(a[0].p) || !inside(a[1].p)) return true;
    int w=(int)map[0].i;
    size_t area=(size_t)w*w;
    if (a[4].len!=area || a[5].len!=area || a[6].len!=area || map[3].len!=area ||
        map[4].len!=(size_t)(w+1)*(w+1) || map[5].len!=area) return true;
    double value=q[VALUE],radii[]={0.,q[RADIUS]*.46,q[RADIUS]};
    Point origin=a[0].p,enemy=a[1].p,choice={-2.f,0.f};
    for (int ring=0;ring<3;ring++) {
        double reach=radii[ring];
        for (int i=0;i<(ring?9:1);i++) {
            double angle=fabs(q[ANGLES+i]);
            if (2.65-.036*reach-.08*angle<=value) break;
            Point d=a[2].points[i],p={origin.x+d.x*(float)reach,origin.y+d.y*(float)reach};
            if (!inside(p) || p.x<1. || p.y<1. || p.x>q[EDGE] || p.y>q[EDGE]) continue;
            if (!q[AIR]) {
                Arg path[]={{.p=origin},{.p=p},{.b=q[SWIM]!=0.},{.f=q[PAD]},map[0],map[1],map[2],map[5],a[4],
                            map[8],map[9],map[10],map[11],map[12]};
                Result ok={0};
                if (map[10].len) {
                    if (!passable(path,&ok)) return true;
                } else {
                    Arg ground[]={path[0],path[1],path[2],map[0],map[1],map[2],map[5],a[4]};
                    if (!ground_segment(ground,&ok)) return true;
                }
                if (!ok.value.b) continue;
            }
            int hit=cover_obstruction(map,a[6].ids,enemy,p,q[START],q[LOW],(int64_t)q[ROOM]);
            if (hit<0) return true;
            int kind=hit==1?WALL:hit==2?FOLD:0;
            int k=index_at(p,w,(float)map[1].f);
            double cover=a[5].single[k];
            if (cover<0.) cover=map[5].bytes[k]==2 || map[5].bytes[k]==3;
            double dist=sqrtf(distance_sq(enemy,p));
            if (!kind && !q[AIR]) {
                if (cover>=.32) kind=WOODS;
                else if (dist>15.) {
                    Arg trees[]={{.p=enemy},{.p=p},{.i=(int)ceil(dist/5.)},map[0],map[1],map[2],
                                 map[5],map[6],map[7],{.b=map[10].len!=0}};
                    Result clear={0};
                    if (!foliage_clear(trees,&clear)) return true;
                    if (!clear.value.b) kind=WOODS;
                }
            }
            if (!kind && (q[AIR] || q[TRUCK]) && q[RANGE]>0. && dist>q[RANGE]+1.) kind=BREAK;
            if (!kind) continue;
            double score=(hit?2.65:kind==BREAK?1.34:.88+cover*.36)-.036*reach-.08*angle;
            if (score>value) {
                value=score;
                choice=(Point){(float)(ring*9+i),(float)kind};
            }
        }
        if (value>2.) break;
    }
    r->value.p=choice;
    return true;
}

// Deterministic inference only. Training keeps the script RNG and log scores.
bool tactical_policy(const Arg *a,Result *r) {
    static const int widths[3][4]={{3,3,3,2},{3,4},{3,3}};
    if (a[7].i<0 || a[7].i>2 || a[8].i<1 || a[8].i>(a[7].i?2:4)) return false;
    int mode=(int)a[7].i,count=(int)a[8].i;
    Result output={0};
    if (!network(a,&output)) return false;
    int32_t *actions=malloc(count*sizeof(*actions));
    r->owned=actions;
    if (!actions) {free(output.owned);return false;}
    const float *logits=output.owned;
    int first=0;
    for (int i=0;i<count;i++) {
        int end=first+widths[mode][i];
        if ((size_t)end>output.value.len) {free(output.owned);return false;}
        int pick=first+(mode==2);
        for (int j=first;j<end;j++) if (logits[j]>logits[pick]) pick=j;
        actions[i]=pick-first;
        first=end;
    }
    free(output.owned);
    r->value.len=count;
    return true;
}
