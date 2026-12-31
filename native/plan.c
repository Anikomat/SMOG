// Batch the terrain queries for one squad's ordered alternatives. Keep the
// actual movement and sight tests in rays.c, including all structure checks.
#include "kernels.h"
#include <math.h>
#include <string.h>

enum { START, GOAL, OPTIONS, REPORTS, SPEED, EDGE, STEEP, SHELTER, PAD,
       WIDTH, PITCH, RELIEF, PLANES, ROUGH, TILES, OBSCURITY, SMOKE,
       STRIDE, BIN, ROWS, BOUNDS, STANDING };

static int traversable(const Arg *a, Point p, Point q) {
    Result result = {0};
    if (a[ROWS].len) {
        Arg segment[] = {{.p=p}, {.p=q}, {.b=false}, a[PAD], a[WIDTH], a[PITCH],
                         a[RELIEF], a[TILES], a[STEEP], a[STRIDE], a[BIN],
                         a[ROWS], a[BOUNDS], a[STANDING]};
        if (!passable(segment, &result)) return -1;
    } else {
        Arg segment[] = {{.p=p}, {.p=q}, {.b=false}, a[WIDTH], a[PITCH],
                         a[RELIEF], a[TILES], a[STEEP]};
        if (!ground_segment(segment, &result)) return -1;
    }
    return result.value.b;
}

static int clear(const Arg *a, Point p, Point q) {
    Arg ray[20] = {{.p=p}, {.p=q}, {.f=1.85}, {.f=1.85}, {.i=-1}, {.i=-1}, {.b=false}};
    memcpy(ray+7, a+WIDTH, 13*sizeof(Arg));
    Result result = {0};
    return sight(ray, &result) ? result.value.b : -1;
}

static float distance2(Point p, Point q) {
    float x=p.x-q.x, y=p.y-q.y;
    return x*x+y*y;
}

// Match Approach.exposure exactly. All Vector2 operations and each cost
// write round to float, but time and weighted sums are evaluated in double.
static bool exposure(const Arg *a, Point p, float cost[3]) {
    Point start=a[START].p;
    int width=(int)a[WIDTH].i;
    float pitch=(float)a[PITCH].f;
    int count=(int)a[REPORTS].len/5;
    double total=0.;
    for (int step=1; step<=4; step++) {
        float t=step*.25f;
        Point q={start.x+(p.x-start.x)*t, start.y+(p.y-start.y)*t};
        int x=(int)fmin(width-1, fmax(0., q.x/pitch));
        int y=(int)fmin(width-1, fmax(0., q.y/pitch));
        int index=x+y*width;
        uint8_t tile=a[TILES].bytes[index];
        if (tile>=a[SPEED].len) return false;
        double dt=1./fmax(.3, a[SPEED].single[tile]);
        total+=dt;
        double cover=a[SHELTER].single[index];
        bool sheltered=cover>=0. ? cover>=.34 : tile==2 || tile==3;
        bool spotted=false;
        int incoming=0;
        for (int j=0; j<count; j++) {
            const double *r=a[REPORTS].real+5*j;
            Point target={(float)r[0], (float)r[1]};
            double d=sqrtf(distance2(q,target));
            bool watch=!sheltered && d<=r[2], gun=d>=r[3] && d<=r[4];
            if (!watch && !gun) continue;
            int seen=clear(a,q,target);
            if (seen<0) return false;
            if (!seen) continue;
            spotted|=watch;
            incoming+=gun;
        }
        if (spotted) cost[0]+=dt;
        cost[1]+=dt*incoming/count;
        if (sheltered) cost[2]+=dt;
    }
    for (int k=0; k<3; k++) cost[k]/=total;
    return true;
}

// Low byte: traversable alternatives. Next byte: clear lanes for Doctrine
// (zero or one focus point), or alternatives passing Approach's exposure
// filter (one or two 5-value reports). Negative asks script to retry.
bool plan_routes(const Arg *a, Result *result) {
    size_t n=a[OPTIONS].len, reports=a[REPORTS].len;
    result->value.i=-1;
    if (!n || n>5 || (reports!=0 && reports!=2 && reports!=5 && reports!=10)) return true;
    if (a[WIDTH].i<1 || a[WIDTH].i>16384 || a[PITCH].f<.01 || a[PITCH].f>10000.) return true;
    if (a[SHELTER].len!=(size_t)a[WIDTH].i*a[WIDTH].i) return true;
    const Point *points=a[OPTIONS].points;
    int mask=0;
    for (size_t i=0; i<n; i++) {
        Point p=points[i];
        if (reports>=5 && mask && distance2(p,points[0])<5.f) continue;
        if (p.x<1 || p.y<1 || p.x>a[EDGE].f || p.y>a[EDGE].f) continue;
        int ok=traversable(a,a[START].p,p);
        if (ok>0) ok=traversable(a,p,a[GOAL].p);
        if (ok<0) return true;
        if (ok) mask|=1<<i;
    }
    if (reports==2) {
        Point focus={(float)a[REPORTS].real[0], (float)a[REPORTS].real[1]};
        for (size_t i=0; i<n; i++) {
            if (!(mask & (1<<i))) continue;
            int seen=clear(a,points[i],focus);
            if (seen<0) return true;
            if (seen) mask|=256<<i;
        }
    } else if (reports>=5 && (mask&1) && mask>1) {
        float base[3]={0};
        if (!exposure(a,points[0],base)) return true;
        mask|=256;
        for (size_t i=1; i<n; i++) {
            if (!(mask & (1<<i))) continue;
            float risk[3]={0};
            if (!exposure(a,points[i],risk)) return true;
            if (risk[0]>base[0]+.05 || risk[1]>base[1]+.05 ||
                (risk[0]>=base[0] && risk[1]>=base[1] && risk[2]<=base[2])) continue;
            mask|=256<<i;
        }
    }
    result->value.i=mask;
    return true;
}
