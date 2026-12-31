// First leg of Drive.advance. Preserve Godot's float Vector2 arithmetic
// interleaved with double script scalars and use the engine's input bearings.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>

static const double pi=3.14159265358979323846;

static double difference(double from,double to) {
    double d=fmod(to-from,2.*pi);
    return fmod(d+d,2.*pi)-d;
}

static bool finish(Result *r,Point next,double bearing,double unused,double yaw,double step,double seconds) {
    double *s=malloc(7*sizeof(double));
    if (!s) return true; // empty result requests the script path
    s[0]=next.x; s[1]=next.y; s[2]=bearing; s[3]=unused;
    // Squad.steer on the first leg starts with the entire yaw budget.
    double limit=fmin(step,step*seconds/.2);
    double turn=fmin(limit,fmax(-limit,difference(yaw,bearing)));
    s[4]=yaw+turn; s[5]=step; s[6]=step-fabs(turn);
    r->owned=s; r->value.len=7;
    return true;
}

bool drive_step(const Arg *a,Result *r) {
    // The first 14 arguments are shared with passable().
    enum { TRAVEL=14,FORCE,YAW,WHEEL,HULL_STEP,SPEED,TIME,RATIO,STOP,
           ACCEL,BRAKE,RETRY,EXTENT,DELAY };
    const double dt=.2;
    Point pos=a[0].p,dest=a[1].p,t=a[TRAVEL].p,f=a[FORCE].p;
    float x=dest.x-pos.x,y=dest.y-pos.y;
    double distance=sqrtf(x*x+y*y),yaw=a[YAW].f,heading=drive_angle((Point){x,y});
    double wheel=a[WHEEL].f,rate=a[HULL_STEP].f/(dt*a[DELAY].f),speed=a[SPEED].f,seconds=a[TIME].f;
    if (distance<.0001 || rate<=0.) return true;
    double error=difference(yaw,heading),radius=wheel>0.?wheel:1.65;
    bool reverse=fabs(error)>pi*.56 && wheel>0. && distance<radius*3.;
    if (reverse) error=difference(yaw+pi,heading);
    if (distance<.04 && fabs(error)<.12 && fabs(drive_sine(error)*distance)<.0002) error=0.;
    if (wheel==0. && (fabs(error)>((t.x || t.y)?.63:.39) || 2.*radius*fabs(drive_sine(error))>distance))
        return finish(r,pos,yaw+error,0.,yaw,a[HULL_STEP].f/a[DELAY].f,seconds);

    double bias=0.;
    if (f.x || f.y) {
        float dx=x/(float)distance,dy=y/(float)distance;
        double w=fmin(1.,fmax(0.,(distance-4.)/11.));
        w=w*w*(3.-2.*w);
        bias=(dx*f.y-dy*f.x)*.31*w;
        speed*=1.-.28*fmax(0.,-(dx*f.x+dy*f.y))*w;
    }
    double aim=fmin(pi,fmax(-pi,error+bias)),sine=drive_sine(aim);
    double approach=fmax(2.*radius,.80*speed/rate),curve,limit=INFINITY;
    if (fabs(aim)>=pi*.5) curve=copysign(1.,aim)/radius;
    else {
        curve=2.*sine/fmin(distance,approach);
        if (distance<=approach && fabs(bias)<.00001)
            limit=distance*(fabs(aim)>.0001?aim/sine:1.);
    }
    if (fabs(curve)>1./radius+.00001) {
        reverse=!reverse;
        curve=error==0.?0.:copysign(.5,error)/radius;
        limit=INFINITY;
    }
    if (fabs(aim)<.00001 && fabs(error)<.00001) { curve=0.; limit=distance; }

    // GroundPace.accelerate: previous displacement is signed by the
    // hull bearing. A reverse manoeuvre starts from rest after a gear change.
    double cap=speed*(reverse?.52:1.),demand=cap*a[RATIO].f,brake=a[BRAKE].f;
    Point axis=drive_axis(yaw);
    bool backward=t.x*axis.x+t.y*axis.y<0.;
    double measured=reverse==backward?sqrtf(t.x*t.x+t.y*t.y)/dt:0.;
    double delta=dt*(demand>measured?a[ACCEL].f:brake);
    double target=fabs(demand-measured)<=delta?demand:measured+copysign(delta,demand-measured);
    if (isfinite(a[STOP].f)) {
        double step=brake*dt;
        cap=fmin(cap,fmax(step,sqrt(step*step*.25+2.*brake*a[STOP].f)-.5*step));
    }
    double cruise=fmin(target,cap),arc=fmin(limit,cruise*seconds);
    if (fabs(curve)>.000001) arc=fmin(arc,rate*seconds/fabs(curve));
    double turn=arc*curve;
    Point next=dest;
    if (arc<limit) {
        double half=.5*turn,signed_arc=reverse?-arc:arc;
        float len=(float)(fabs(turn)<.0001?signed_arc:signed_arc*drive_sine(half)/half);
        Point chord=drive_axis(yaw+half);
        next=(Point){pos.x+chord.x*len,pos.y+chord.y*len};
    }
    bool arrived=next.x==dest.x && next.y==dest.y;
    if (a[RETRY].b && distance<34. && !arrived && fabs(error)>.002) return true;
    double edge=(double)a[EXTENT].i-1.;
    if (next.x<1. || next.y<1. || next.x>edge || next.y>edge) return true;
    Arg path[]={a[0],{.p=next},a[2],a[3],a[4],a[5],a[6],a[7],a[8],a[9],a[10],a[11],a[12],a[13]};
    Result clear={0};
    if (a[11].len) {
        if (!passable(path,&clear) || !clear.value.b) return true;
    } else {
        Arg ground[]={a[0],{.p=next},a[2],a[4],a[5],a[6],a[7],a[8]};
        if (!ground_segment(ground,&clear) || !clear.value.b) return true;
    }
    return finish(r,next,yaw+turn,arrived?fmax(0.,seconds-arc/cruise):0.,yaw,a[HULL_STEP].f/a[DELAY].f,seconds);
}
