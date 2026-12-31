// Choose weapon, target and aim point for the whole squad using the same
// immutable contact data as acquire_rows. Only the caller may spend ammo,
// advance the RNG, or charge a live safety veto.
#include "kernels.h"
#include <math.h>

enum { META=3, POINTS, HEALTH, START, FACE, RELOAD, ALIVE, WIDTH=16, PITCH,
       TILES=21, COVER, PREV=29, BEFORE, HISTORY, TRAITS, SHELTER, VISIBILITY, LOADOUT };
enum { TICK=21, METRES=30, KIT=63 };
enum { DAMAGE, REACH, ACCURACY, GUIDED, HAND, AT, DROP, TRANSLATION, BOUNCE, FIELDS };

static float distance(Point a,Point b) {
    float x=a.x-b.x,y=a.y-b.y;
    return sqrtf(x*x+y*y);
}

// Output per person: -2 live recheck, -1 hold, or 2*kit_index+alternative.
// A speculative veto always takes the live path: the blocker can have died
// between this calculation and the shooter's turn.
bool select_orders(const Arg *a,const double *rank,const int32_t *lines,double *out) {
    size_t n=a[START].len;
    if (a[PREV].len!=n || a[BEFORE].len!=n || a[HISTORY].len!=a[POINTS].len ||
        a[TRAITS].len!=2*(a[META].len/3) || a[LOADOUT].len!=1+4*FIELDS ||
        a[2].len!=KIT+2*n || !(a[LOADOUT].real[0]>0.)) return false;
    const double *q=a[2].real;
    double step=a[LOADOUT].real[0];
    for (size_t j=0;j<n;j++) {
        out[j]=-1;
        if (a[ALIVE].single[j]<=0.f) continue;
        Point start=a[START].points[j],prev=a[PREV].points[j];
        double speed=fmin(1.48,distance(start,prev)/step);
        double prior=fmin(1.48,distance(prev,a[BEFORE].points[j])/step);
        float bounce=(float)fmax(speed,.38*prior);
        double best=0.;
        for (int k=0;k<4;k++) {
            size_t at=2*j+k/2;
            double slot=q[KIT+at];
            if (slot<0 || a[RELOAD].ids[at]>q[TICK]) continue;
            if (!(slot<4.)) return false;
            const double *list=rank+1+(int)slot*5;
            int alt=k%2;
            if (list[0]<=alt) continue;
            const double *w=a[LOADOUT].real+1+(int)slot*FIELDS;
            double utility=list[2+2*alt]*w[DAMAGE];
            if (utility<=best) continue;
            int id=lines[4*j+k];
            if (id==-1) continue;
            if (id==-2 || id< -3) { out[j]=-2; break; }
            size_t target=(size_t)list[1+2*alt];
            if (target>=a[META].len/3) return false;
            const int32_t *row=a[META].ids+3*target;
            size_t offset=(size_t)row[1],count=id>=0?(size_t)row[2]:0;
            if (offset>=a[POINTS].len || count>=a[POINTS].len-offset ||
                (id>=0 && (size_t)id>=count)) return false;
            const Point *p=a[POINTS].points+offset,*history=a[HISTORY].points+offset;
            Point end=id<0?p[0]:p[id+1];
            double d=distance(start,end);
            utility*=1.-.32*d/w[REACH];
            if (utility<=best) continue;
            float strain=(float)speed*(float)w[TRANSLATION]+bounce*(float)w[BOUNCE];
            const double *traits=a[TRAITS].real+target*2;
            Arg input[]={{.p=start},{.p=end},{.p=p[0]},{.p=history[0]},
                {.points=p+1,.len=count},{.points=history+1,.len=count},
                {.f=traits[0]},{.f=w[REACH]},{.f=w[ACCURACY]},
                {.b=w[GUIDED]!=0.},{.b=w[HAND]!=0.},{.b=w[AT]!=0.},
                {.f=d},{.f=(float)speed},{.f=strain},a[WIDTH],a[PITCH],a[TILES],a[SHELTER],
                a[COVER],a[VISIBILITY],{.f=0.},{.f=traits[1]},{.f=q[METRES]},
                {.f=0.},{.f=w[DROP]},{.f=0.}};
            double shot[5];
            if (!solve_shot(input,shot)) return false;
            if (!shot[2]) continue;
            best=utility;
            out[j]=k;
        }
    }
    return true;
}
