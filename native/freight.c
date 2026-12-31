// Fixed-order sampling for the non-neural part of FieldSupply.score.
// Godot vectors round to float at each operation. Scalar sums use double.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>

enum { ORIGIN, ROAD, CONTACTS, WIDTH, PITCH, TILES, DEBRIS,
       COLUMNS, PERIOD, LINKED, SPEED, WEATHER, PENALTY };

static float squared(Point d) { return d.x*d.x+d.y*d.y; }
static Point sub(Point a,Point b) { return (Point){a.x-b.x,a.y-b.y}; }
static Point along(Point a,Point d,float t) { return (Point){a.x+d.x*t,a.y+d.y*t}; }
static int limit(int x,int n) { return x<0?0:(x<n?x:n-1); }

// Same two staggered lattices and tie break as Hex.at.
static int supply_cell(Point q,Point period,int width,int rows) {
    float x=q.x/period.x,y=q.y/period.y;
    Point a={floorf(x+.5f),floorf(y+.5f)},b={floorf(x)+.5f,floorf(y)+.5f};
    Point da={q.x-a.x*period.x,q.y-a.y*period.y};
    Point db={q.x-b.x*period.x,q.y-b.y*period.y};
    Point c=squared(da)<=squared(db)?a:b;
    return limit((int)floorf(c.x),width)+width*limit((int)(2*c.y),rows);
}

static bool inside(Point p) { return fabsf(p.x)<100000.f && fabsf(p.y)<100000.f; }

// Only used after both the search budget and the deferred queue are full.
// Direct segments (-2) need no graph lookup. Keep every matching endpoint
// in its original order, even when two stops share an anchor.
bool retry_exits(const Arg *a,Result *r) {
    size_t count=a[0].len;
    if (count!=a[1].len || count>100000 || a[3].len>1024) return false;
    int32_t *out=malloc((count+1)*sizeof(*out));
    if (!out) return false;
    r->owned=out;
    size_t used=1;
    for (size_t j=0;j<count;j++) {
        int cell=a[0].ids[j],anchor=a[1].ids[j];
        if (cell<0 || (size_t)cell>=a[2].len || !a[2].bytes[cell]) continue;
        if (anchor==-2) out[used++]=(int32_t)j;
        else for (size_t k=0;k<a[3].len;k++) {
            if (anchor!=a[3].ids[k]) continue;
            out[used++]=(int32_t)j;
            break;
        }
    }
    out[0]=(int32_t)used-1;
    r->value.len=used;
    return true;
}

bool freight_cost(const Arg *a,Result *r) {
    if (a[WIDTH].i<1 || a[WIDTH].i>8192 || !(a[PITCH].f>=1.) ||
        a[COLUMNS].i<1 || a[COLUMNS].i>8192 || !(a[PERIOD].p.x>1.f && a[PERIOD].p.y>1.f) ||
        !inside(a[PERIOD].p) || !inside(a[ORIGIN].p)) return false;
    int w=(int)a[WIDTH].i,cols=(int)a[COLUMNS].i;
    if (!a[LINKED].len || a[LINKED].len%cols || a[LINKED].len>(size_t)cols*8192 ||
        a[TILES].len!=(size_t)w*w || a[DEBRIS].len!=a[TILES].len) return false;
    int rows=(int)(a[LINKED].len/cols);
    float pitch=(float)a[PITCH].f;
    Point start=a[ORIGIN].p;
    double seconds=0.,risk=0.;
    for (size_t j=0;j<a[ROAD].len;j++) {
        Point end=a[ROAD].points[j],d=sub(end,start);
        if (!inside(end)) return false;
        float d2=squared(d);
        double length=sqrtf(d2);
        int steps=(int)fmax(1.,ceil(length/14.));
        for (int i=0;i<steps;i++) {
            Point q=along(start,d,(float)((i+.5)/steps));
            int cell=limit((int)(q.x/pitch),w)+w*limit((int)(q.y/pitch),w);
            unsigned tile=a[TILES].bytes[cell];
            if (tile>=a[SPEED].len || tile>=a[WEATHER].len) return false;
            double terrain=a[WEATHER].real[tile]*(1.-a[DEBRIS].single[cell]*a[PENALTY].f);
            double dt=length/steps/fmax(.1,a[SPEED].real[tile]*terrain);
            seconds+=dt;
            if (!a[LINKED].bytes[supply_cell(q,a[PERIOD].p,cols,rows)]) risk+=dt*4.;
        }
        // A contact outside the expanded segment box cannot affect this
        // leg. Keep the exact distance and accumulation order inside.
        double lo_x=fmin(start.x,end.x)-106.,hi_x=fmax(start.x,end.x)+106.;
        double lo_y=fmin(start.y,end.y)-106.,hi_y=fmax(start.y,end.y)+106.;
        for (size_t k=0;k<a[CONTACTS].len;k++) {
            Point p=a[CONTACTS].points[k];
            if (p.x<lo_x || p.x>hi_x || p.y<lo_y || p.y>hi_y) continue;
            Point delta=sub(p,start);
            float t=d2<1.e-20f?0.f:(delta.x*d.x+delta.y*d.y)/d2;
            Point nearest=t<=0.f?start:(t>=1.f?end:along(start,d,t));
            double gap=sqrtf(squared(sub(p,nearest)));
            if (gap<105.) {
                double weight=1.-gap/105.;
                risk+=fmin(12.,length/7.)*(weight*weight)*12.;
            }
        }
        start=end;
    }
    double *out=malloc(2*sizeof(*out));
    if (!out) return false;
    out[0]=seconds;
    out[1]=risk;
    r->owned=out;
    r->value.len=2;
    return true;
}
