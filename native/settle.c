// Settlement arithmetic only. Draws and commits remain ordered in Weapons.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>

static double unit(double x) { return fmin(1.,fmax(0.,x)); }
static Point sub(Point a,Point b) { return (Point){a.x-b.x,a.y-b.y}; }
static float len2(Point d) { return d.x*d.x+d.y*d.y; }
static Point direction(Point d) {
    float n=sqrtf(len2(d));
    return n?(Point){d.x/n,d.y/n}:(Point){0};
}
static int coordinate(float p,float pitch,int width) {
    return (int)fmax(0.,fmin(width-1,p/pitch));
}
static int tile(Point p,int w,float pitch) {
    return coordinate(p.x,pitch,w)+w*coordinate(p.y,pitch,w);
}
static double cover(int k,const Arg *tiles,const Arg *shelter) {
    if (shelter->single[k]>=0.f) return shelter->single[k];
    return tiles->bytes[k]==2 || tiles->bytes[k]==3;
}

// Solve the release threshold and use the same range falloff for accuracy,
// dispersion and terminal power. Match Vector2 rounding for relative motion.
bool solve_shot(const Arg *a,double out[5]) {
    enum { FROM,TO,POS,PREV,MEMBERS,HISTORY,STEP,RANGE,ACCURACY,GUIDED,HAND,AT,
        DIST,SPEED,STRAIN,WIDTH,PITCH,TILES,SHELTER,OBSCURITY,VISIBILITY,ALT,LOW,
        METRES,POWER_DROP,ACCURACY_DROP,SPREAD };
    int64_t width=a[WIDTH].i;
    if (width<1 || width>16384 || !(a[PITCH].f>0.) || !(a[RANGE].f>0.) ||
        a[MEMBERS].len!=a[HISTORY].len || a[TILES].len!=(size_t)(width*width) ||
        a[SHELTER].len!=a[TILES].len || a[OBSCURITY].len!=a[TILES].len) return false;
    Point end=a[TO].p,delta=sub(a[POS].p,a[PREV].p);
    for (size_t i=0;i<a[MEMBERS].len;i++) {
        Point p=a[MEMBERS].points[i];
        if (p.x==end.x && p.y==end.y) {
            delta=sub(end,a[HISTORY].points[i]);
            break;
        }
    }
    double motion=1.;
    if (len2(delta)>=.0001) {
        Point axis=direction(sub(end,a[FROM].p));
        double cross=fabs(axis.x*delta.y-axis.y*delta.x);
        motion-=fmin(.28,(.065*sqrtf(len2(delta))+.105*cross)/a[STEP].f);
    }
    double d=a[DIST].f,q=d/a[RANGE].f,speed=a[SPEED].f;
    double retained=1./(1.+a[STRAIN].f*(.62+.76*unit(q)));
    double edge=unit((q-.25)/.75);
    edge*=edge;
    double chance=fmin(.97,a[ACCURACY].f+.08)*(1.-a[ACCURACY_DROP].f*edge)*retained*motion*a[VISIBILITY].f;
    if (a[ALT].f<=3.) {
        int k=tile(end,(int)width,(float)a[PITCH].f);
        chance*=1.-.12*cover(k,a+TILES,a+SHELTER);
        if (a[TILES].bytes[k]==2 && a[OBSCURITY].bytes[k]<3) chance*=.64;
    }
    chance*=a[LOW].f;
    double far=fmax(0.,(d*a[METRES].f-600.)/3000.);
    chance-=edge*((a[GUIDED].b?.03:.067)+speed*(a[HAND].b?.14:.062));
    chance-=far*far*speed*(a[GUIDED].b?.32:.56);
    chance=fmin(chance,.97);
    out[0]=chance;
    out[1]=retained;
    out[2]=chance>.035+.055*edge+(a[AT].b?.09:0.);
    out[3]=1.-a[POWER_DROP].f*edge;
    out[4]=a[SPREAD].f*(.4+unit(q)*unit(q)*1.4)*(.7+.94*(1.-retained));
    return true;
}

bool shot_solution(const Arg *a,Result *r) {
    r->owned=malloc(5*sizeof(double));
    r->value.len=5;
    return r->owned && solve_shot(a,r->owned);
}

// Return the pre-roll damage and the exact plate display/consumption event.
// A stopped shot still strikes the panel but consumes no damage RNG.
bool plate_impact(const Arg *a,Result *r) {
    enum { ORIGIN,POS,AXIS,ARMOUR,TOP,PEN,RANGE,EROSION,REACTIVE,FLOOR,FACTOR,
        DAMAGE,VS,ALT,WIDTH,TILES,SHELTER,PITCH };
    int64_t w=a[WIDTH].i;
    if (w<1 || w>16384 || a[TILES].len!=(size_t)(w*w) ||
        a[SHELTER].len!=a[TILES].len || a[ARMOUR].len<4 || !(a[PITCH].f>0.)) return false;
    Point delta=sub(a[ORIGIN].p,a[POS].p),dir=direction(delta),axis=a[AXIS].p;
    float dot=axis.x*dir.x+axis.y*dir.y;
    int sector=a[TOP].b?3:dot>.68?0:dot<-.72?2:1;
    double plate=a[ARMOUR].single[sector],pen=a[PEN].f;
    double bonus=sector<2?a[REACTIVE].f:0.;
    double factor=a[FACTOR].f;
    if (plate>=.01) {
        plate+=bonus;
        pen*=1.-a[EROSION].f*unit(sqrtf(len2(delta))/fmax(1.,a[RANGE].f));
        double ratio=pen/plate;
        if (sector==3) factor*=fmin(1.19,fmax(.38,.48+.67*ratio));
        else if (ratio<=.45) factor*=a[FLOOR].f;
        else if (ratio<.72) factor*=.035+(.23-.035)*((ratio-.45)/.27);
        else if (ratio<.90) factor*=.23+(.93-.23)*((ratio-.72)/.18);
        else if (ratio<1.) factor*=.93+(1.-.93)*((ratio-.90)*10.);
        else factor*=fmin(1.28,1.+(ratio-1.)*.21);
    } else sector=-1;
    double *out=malloc(6*sizeof(*out));
    if (!out) return false;
    out[0]=factor;
    out[1]=sector;
    out[2]=pen;
    out[3]=plate;
    out[4]=bonus>0.;
    double protection=a[ALT].f<=3.?1.-.22*cover(tile(a[POS].p,(int)w,(float)a[PITCH].f),a+TILES,a+SHELTER):1.;
    out[5]=a[DAMAGE].f*factor*a[VS].f*protection;
    r->owned=out;
    r->value.len=6;
    return true;
}

// Traffic stores live seats in living/seat order. Keep that order even
// when several soldiers of a single squad fall in the same blast.
bool blast_field(const Arg *a,Result *r) {
    double radius=a[1].f,scale=a[2].f;
    size_t n=(size_t)a[5].i;
    if (!(radius>0.) || n>4000000 || n>a[3].len || n>a[4].len) return false;
    double *out=NULL;
    size_t count=0,capacity=0;
    for (size_t i=0;i<n;i++) {
        double d2=len2(sub(a[0].p,a[3].points[i]));
        if (d2>=radius*radius) continue;
        if (count==capacity) {
            capacity=capacity?2*capacity:16;
            double *next=realloc(out,capacity*sizeof(*next));
            if (!next) { free(out); return false; }
            out=next;
        }
        double t=unit(1.-sqrt(d2)/radius);
        out[count++]=(double)i;
        out[count++]=(a[4].ids[i]<0?1.:scale)*(t*t*(2.-t));
    }
    r->owned=out;
    r->value.len=count;
    return true;
}
