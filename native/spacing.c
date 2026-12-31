// Friendly spacing, in the exact bucket and neighbour order of spacing.gd.
// A vehicle only receives a steering hint. A foot squad may be displaced
// if both the step and its correction are clear. All later neighbours see
// the corrected centre. Each output row has a centre/force and up to four
// observed foot centres, with a negative X ending a short list.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

enum { ACTIVE=1, MOVING=2, FOOT=4, AIR=8, RED=16, SWIM=32, WIDE=64, AT_END=128 };
enum { EXTENT, PITCH, PERIOD_X, PERIOD_Y, HEX_WIDTH, HEX_HEIGHT, PAD, PARAMS };
enum { ROW=5 };
static inline Point minus(Point a,Point b) { return (Point){a.x-b.x,a.y-b.y}; }
static inline Point plus(Point a,Point b) { return (Point){a.x+b.x,a.y+b.y}; }
static inline Point scale(Point a,float s) { return (Point){a.x*s,a.y*s}; }
static inline float dot(Point a,Point b) { return a.x*b.x+a.y*b.y; }
static inline float norm2(Point a) { return dot(a,a); }
static inline Point limit(Point v,float cap) {
    float length=sqrtf(norm2(v));
    if (length>cap && length>0.f) {
        v.x/=length;
        v.y/=length;
        v=scale(v,cap);
    }
    return v;
}

// Match HexGrid.at for a squad which has already reached its final hex.
static int hex(Point p,const double *cfg) {
    float px=(float)cfg[PERIOD_X],py=(float)cfg[PERIOD_Y];
    float u=p.x/px,v=p.y/py;
    float ex=floorf(u+.5f),ey=floorf(v+.5f),ox=floorf(u)+.5f,oy=floorf(v)+.5f;
    Point a={ex*px,ey*py},b={ox*px,oy*py};
    bool even=norm2(minus(p,a))<=norm2(minus(p,b));
    int w=(int)cfg[HEX_WIDTH],h=(int)cfg[HEX_HEIGHT];
    int x=(int)(even?ex:ox),y=(int)(2*(even?ey:oy));
    return (x<w?x:w-1)+(y<h?y:h-1)*w;
}

static bool shift(const Arg *a,int i,Point force,Point *center) {
    const double *cfg=a[4].real;
    Point origin=a[1].points[i],travel=minus(*center,origin);
    float along=dot(force,travel);
    if (along<0 && norm2(travel)>.00001)
        force=minus(force,scale(scale(travel,along/norm2(travel)),.75f));
    float stride=sqrtf(norm2(travel));
    float correction=(float)fmin(.72,stride*.32);
    Point target=plus(origin,limit(plus(travel,limit(force,correction)),stride));
    target.x=fminf((float)cfg[EXTENT]-1.f,fmaxf(1.f,target.x));
    target.y=fminf((float)cfg[EXTENT]-1.f,fmaxf(1.f,target.y));
    unsigned flags=a[3].bytes[i];
    if ((flags&AT_END) && hex(target,cfg)!=hex(a[2].points[i],cfg)) return true;
    Arg test[14]={{.p=*center},{.p=target},{.b=!!(flags&SWIM)},{.f=cfg[PAD]}};
    memcpy(test+4,a+5,10*sizeof(*a));
    Result open={0};
    if (!passable(test,&open)) return false;
    if (!open.value.b) return true;
    test[0].p=origin;
    open.value.b=0;
    if (!passable(test,&open)) return false;
    if (open.value.b) *center=target;
    return true;
}

static int key(Point p,uint8_t flags,int w,double pitch) {
    int x=1+(int)(p.x/pitch),y=1+(int)(p.y/pitch);
    return x+w*y+((flags&RED)?w*w:0);
}
static bool in_field(Point p,double extent) {
    return p.x>=0 && p.y>=0 && p.x<=extent && p.y<=extent;
}

bool friendly_spacing(const Arg *a,Result *r) {
    if (a[4].len!=PARAMS || a[0].len>1000000 || a[0].len!=a[1].len ||
        a[0].len!=a[2].len || a[0].len!=a[3].len) return false;
    const double *cfg=a[4].real;
    double extent=cfg[EXTENT],pitch=cfg[PITCH];
    if (!(extent>=2. && extent<8192. && pitch>=16. && pitch<=64.) ||
        !(cfg[PERIOD_X]>=1. && cfg[PERIOD_Y]>=1.) ||
        !(cfg[HEX_WIDTH]>=1. && cfg[HEX_WIDTH]<10000.) ||
        !(cfg[HEX_HEIGHT]>=1. && cfg[HEX_HEIGHT]<10000.)) return false;
    int n=(int)a[0].len,w=(int)(extent/pitch)+3;
    const uint8_t *flags=a[3].bytes;
    const Point *pos=a[0].points;
    // Temporary bin heads and links share a single allocation with the
    // output. Index zero means empty. Inserting in reverse keeps roster order.
    size_t bytes=(size_t)n*ROW*sizeof(Point);
    Point *out=calloc(1,bytes+(2*w*w+n)*sizeof(int32_t));
    r->owned=out;
    if (!out) return false;
    int32_t *head=(int32_t *)(out+ROW*n),*link=head+2*w*w;
    for (int i=n-1;i>=0;i--) {
        unsigned f=flags[i];
        if (!(f&ACTIVE)) continue;
        if (!in_field(pos[i],extent) || ((f&FOOT) && !in_field(a[1].points[i],extent)) ||
            ((f&AT_END) && !in_field(a[2].points[i],extent))) return true;
        int k=key(pos[i],f,w,pitch);
        link[i]=head[k];
        head[k]=i+1;
        if (f&FOOT) out[ROW*i]=pos[i];
    }
    const int offsets[]={-w-1,-w,-w+1,-1,0,1,w-1,w,w+1};
    for (int first=0;first<n;first++) {
        if (!(flags[first]&ACTIVE)) continue;
        int k=key(pos[first],flags[first],w,pitch);
        if (head[k]!=first+1) continue;
        for (int i=first;i>=0;i=link[i]-1) {
            unsigned f=flags[i];
            if (!(f&(MOVING|FOOT))) continue;
            Point force={0},*row=out+ROW*i;
            int nearby=0;
            for (int o=0;o<9;o++) {
                for (int j=head[k+offsets[o]]-1;j>=0;j=link[j]-1) {
                    if (i==j || ((f^flags[j])&AIR)) continue;
                    Point other=(flags[j]&FOOT)?out[ROW*j]:pos[j];
                    Point d=minus(pos[i],other);
                    float sq=norm2(d);
                    if ((f&flags[j]&FOOT) && sq<400.f && nearby<4) row[++nearby]=other;
                    double gap=((f|flags[j])&WIDE)?15.:13.;
                    if (!(f&MOVING) || sq>=gap*gap) continue;
                    // Exact overlap uses the script's ID-based rotated vector,
                    // which can differ across platform trig libraries. Replay
                    // the entire phase before publishing anything in this case.
                    if (sq<.001) return true;
                    float length=sqrtf(sq);
                    Point axis={d.x/length,d.y/length};
                    force=plus(force,scale(scale(axis,(float)(gap-sqrt(sq))),.22f));
                }
            }
            if (nearby<4) row[nearby+1].x=-1.f;
            if (norm2(force)<.0001) continue;
            if (!(f&FOOT)) row[0]=limit(force,1.f);
            else if (!shift(a,i,force,row)) return false;
        }
    }
    r->value.len=(size_t)n*ROW;
    return true;
}
