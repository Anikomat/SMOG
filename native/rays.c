// Same sampled rays and closed footprint intervals as terrain.gd and
// structures.gd. Vector math uses floats like Vector2; scalar math is double.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>

static inline double low(double a,double b) { return a<b?a:b; }
static inline double high(double a,double b) { return a>b?a:b; }
static inline int cell(float v,int w) { return (int)high(0,low(w-1,v)); }
static inline int index_at(Point p,float pitch,int width) {
    return cell(p.x/pitch,width)+width*cell(p.y/pitch,width);
}
static inline Point sub(Point b,Point a) { return (Point){b.x-a.x,b.y-a.y}; }
static inline Point sample(Point a,Point d,float t) { return (Point){a.x+t*d.x,a.y+t*d.y}; }
static inline double z_at(double start,double end,double t,double arc) {
    return start+(end-start)*t+4.*arc*t*(1.-t);
}
static bool valid(Point a,Point b,int64_t width,double pitch) {
    return width>0 && width<=16384 && pitch>=0.01 && pitch<=10000.
        && fabs(a.x)<1.e6 && fabs(a.y)<1.e6 && fabs(b.x)<1.e6 && fabs(b.y)<1.e6;
}

static double elevation(Point p,float pitch,int w,const Plane *planes) {
    double x=high(0.,low(w-1,p.x/pitch-.5f));
    double y=high(0.,low(w-1,p.y/pitch-.5f));
    Plane c=planes[(int)x+(int)y*w];
    x-=(int)x;
    y-=(int)y;
    return c.x+x*(c.y+c.w*y)+c.z*y;
}

// Sample the current ground plane for every live collision body together.
// The unused tail matches the capacity of Traffic.points for ray queries.
bool body_heights(const Arg *a,Result *r) {
    size_t capacity=a[0].len;
    if (!capacity || capacity>4000000 || (uint64_t)a[1].i>capacity ||
        !valid((Point){0},(Point){0},a[2].i,a[3].f)) return false;
    int w=(int)a[2].i;
    if (a[4].len!=(size_t)w*w || a[6].len!=a[4].len) return false;
    float *out=calloc(capacity,sizeof(*out));
    r->owned=out;
    if (!out) return false;
    for (int i=0;i<a[1].i;i++) {
        Point p=a[0].points[i];
        if (!valid(p,p,w,a[3].f)) return false;
        out[i]=a[5].b ? (float)elevation(p,(float)a[3].f,w,a[4].planes)
                      : (float)(3.*a[6].ids[index_at(p,(float)a[3].f,w)]);
    }
    r->value.len=capacity;
    return true;
}

bool terrain_hit(const Arg *a,Result *r) {
    Point start=a[0].p, d=sub(a[1].p,start);
    if (!valid(start,a[1].p,a[6].i,a[7].f)) return false;
    int w=(int)a[6].i;
    float pitch=(float)a[7].f;
    if (a[8].len!=(size_t)w*w) return false;
    int steps=(int)high(2.,ceil(sqrtf(d.x*d.x+d.y*d.y)/(a[7].f*.36)));
    r->value.f=a[5].f;
    for (int i=1;i<steps;i++) {
        double t=(double)i/steps;
        if (t>=r->value.f) break;
        Point p=sample(start,d,(float)t);
        if (elevation(p,pitch,w,a[8].planes)+.08>z_at(a[2].f,a[3].f,t,a[4].f)) {
            r->value.f=t;
            break;
        }
    }
    return true;
}

bool foliage_clear(const Arg *a,Result *r) {
    Point start=a[0].p,d=sub(a[1].p,start);
    if (!valid(start,a[1].p,a[3].i,a[4].f) || a[2].i<1 || a[2].i>1000000) return false;
    int n=(int)a[2].i,w=(int)a[3].i;
    size_t area=(size_t)w*w;
    if (a[6].len!=area || a[7].len!=area || (a[8].len && a[8].len!=area)) return false;
    const uint8_t *tiles=a[6].bytes,*opacity=a[7].bytes,*smoke=a[8].bytes;
    int cover=0;
    for (int i=1;i<n;i++) {
        Point p=sample(start,d,(float)i/n);
        int k=(int)high(0,low(w-1,p.x/a[4].f))+w*(int)high(0,low(w-1,p.y/a[4].f));
        int tile=tiles[k];
        if (tile==4 && !a[5].b && i>1 && i<n-1) return true;
        if (tile==2 || tile==3) cover+=4-opacity[k];
        if (tile==2 && opacity[k]<3) cover+=2;
        if (smoke) cover+=smoke[k];
        if (cover>=16) return true;
    }
    r->value.b=1;
    return true;
}

bool air_clear(const Arg *a,Result *r) {
    Point start=a[0].p,d=sub(a[1].p,start);
    if (!valid(start,a[1].p,a[5].i,a[6].f) || a[4].i<0 || a[4].i>1000000) return false;
    int n=(int)a[4].i,w=(int)a[5].i;
    float pitch=(float)a[6].f;
    size_t area=(size_t)w*w;
    if (a[8].len!=area || a[9].len!=area || a[10].len!=area || (a[11].len && a[11].len!=area)) return false;
    const int32_t *heights=a[8].ids;
    const uint8_t *tiles=a[9].bytes,*opacity=a[10].bytes,*smoke=a[11].bytes;
    int source=index_at(start,pitch,w),target=index_at(a[1].p,pitch,w);
    for (int i=1;i<n;i++) {
        double t=(double)i/n;
        int k=index_at(sample(start,d,(float)t),pitch,w);
        if (k==source || k==target) continue;
        double barrier=0.;
        switch (tiles[k]) {
            case 2: barrier=18.-4.*opacity[k]; break;
            case 3: if (a[7].i&1) barrier=19.-4.*opacity[k]; break;
            case 4: if (!(a[7].i&2)) barrier=24.; break;
        }
        if (smoke && smoke[k]>=5) barrier=high(barrier,2.*smoke[k]);
        if (a[2].f+(a[3].f-a[2].f)*t<heights[k]*3.+barrier) return true;
    }
    r->value.b=1;
    return true;
}

static bool slab(double a,double d,double lo,double hi,double *enter,double *leave) {
    if (fabs(d)<.00001) return a>=lo && a<=hi;
    double t=(lo-a)/d, t1=(hi-a)/d;
    *enter=high(*enter,low(t,t1));
    *leave=low(*leave,high(t,t1));
    return true;
}

bool structure_hit(const Arg *a,Result *r) {
    Point start=a[0].p,end=a[1].p,d=sub(end,start);
    if (!valid(start,end,a[8].i,a[9].f)) return false;
    int w=(int)a[8].i;
    double bin=a[9].f, za=a[3].f, zb=a[4].f, arc=a[7].f;
    const int32_t *links=a[10].ids;
    if (a[10].len<=(size_t)w*w || a[11].len!=7*a[12].len) return false;
    int begin=index_at(start,(float)bin,w),finish=index_at(end,(float)bin,w);
    int x=begin%w,y=begin/w,ex=finish%w,ey=finish/w;
    double tx=d.x?((x+(d.x>0))*bin-start.x)/d.x:INFINITY;
    double ty=d.y?((y+(d.y>0))*bin-start.y)/d.y:INFINITY;
    double sx=d.x?bin/fabs(d.x):INFINITY,sy=d.y?bin/fabs(d.y):INFINITY;
    Point best={1.f,-1.f};
    float pad=(float)a[2].f;
    for (;;) {
        int k=x+y*w;
        if (links[k]<0 || links[k+1]<links[k] || (size_t)links[k+1]>a[10].len) return false;
        for (int j=links[k];j<links[k+1];j++) {
            int id=links[j];
            if ((size_t)id>=a[12].len) return false;
            if (id==a[5].i || id==a[6].i || !a[12].bytes[id]) continue;
            const double *box=a[11].real+7*id;
            // Bin membership uses the enclosing AABB. Transform only the
            // candidate ray into the local frame; distance fractions, roof
            // height and the grid traversal remain in the world frame.
            Point p=start, ray=d;
            if (box[6]!=0.) {
                float c=(float)box[5], s=(float)box[6];
                float cx=(float)box[0]+.5f*(float)box[2], cy=(float)box[1]+.5f*(float)box[3];
                float x=start.x-cx, y=start.y-cy;
                p=(Point){cx+(c*x+s*y),cy+(c*y-s*x)};
                ray=(Point){c*d.x+s*d.y,c*d.y-s*d.x};
            }
            float left=(float)box[0]-pad, top=(float)box[1]-pad;
            float right=left+((float)box[2]+2.f*pad),bottom=top+((float)box[3]+2.f*pad);
            double enter=0.,leave=1.;
            if (!slab(p.x,ray.x,left,right,&enter,&leave) || enter>leave ||
                !slab(p.y,ray.y,top,bottom,&enter,&leave)) continue;
            enter=(float)enter;
            leave=(float)leave;
            if (enter>leave || enter>best.x) continue;
            if (za!=-INFINITY && z_at(za,zb,enter,arc)>box[4]) {
                if (z_at(za,zb,leave,arc)>box[4]) continue;
                double rise=zb-za+4.*arc;
                enter=(float)(arc>0.?(rise+sqrt(high(0.,rise*rise+16.*arc*(za-box[4]))))/(8.*arc):(box[4]-za)/(zb-za));
                if (enter>=best.x) continue;
            }
            best=(Point){(float)enter,(float)id};
        }
        if ((x==ex && y==ey) || (best.y>=0.f && best.x<=low(tx,ty))) break;
        if (y==ey || (x!=ex && tx<ty)) {
            x+=ex>x?1:-1;
            tx+=sx;
        } else {
            y+=ey>y?1:-1;
            ty+=sy;
        }
    }
    r->value.p=best;
    return true;
}

// The tail of a sight or formation request holds borrowed map buffers.
// Do all tests on one side of the ABI. A single ray can encounter woods,
// ruin footprints and a ridge. None of these may short-circuit to clear.
enum { WIDTH,PITCH,RELIEF,PLANES,ROUGH,TILES,OBSCURITY,SMOKE,STRIDE,BIN,ROWS,BOUNDS,STANDING };
static bool rough(const Arg *map,Point a,Point b) {
    if (!map[RELIEF].b) return false;
    int w=(int)map[WIDTH].i;
    double pitch=map[PITCH].f;
    int l=(int)high(0,low(w-1,(int)(low(a.x,b.x)/pitch)-1));
    int r=(int)high(1,low(w,(int)(high(a.x,b.x)/pitch)+3));
    int t=(int)high(0,low(w-1,(int)(low(a.y,b.y)/pitch)-1))*(w+1);
    int z=(int)high(1,low(w,(int)(high(a.y,b.y)/pitch)+3))*(w+1);
    const int32_t *v=map[ROUGH].ids;
    return (int64_t)v[z+r]-v[z+l]!=(int64_t)v[t+r]-v[t+l];
}

static bool ground_sight(const Arg *map,Point a,Point b,double start,double end,
                         int64_t origin,int64_t target,bool absolute,Result *out) {
    if (!valid(a,b,map[WIDTH].i,map[PITCH].f)) return false;
    int w=(int)map[WIDTH].i;
    float pitch=(float)map[PITCH].f;
    if (map[PLANES].len!=(size_t)w*w || map[ROUGH].len!=(size_t)(w+1)*(w+1)) return false;
    out->value.b=0;
    Point delta=sub(b,a);
    int count=(int)ceil(sqrtf(delta.x*delta.x+delta.y*delta.y)/5.);
    if (count>3) {
        Arg foliage[]={{.p=a},{.p=b},{.i=count},map[WIDTH],map[PITCH],map[RELIEF],map[TILES],map[OBSCURITY],map[SMOKE]};
        Result pass={0};
        if (!foliage_clear(foliage,&pass)) return false;
        if (!pass.value.b) return true;
    }
    bool ridge=rough(map,a,b);
    if (!absolute && (ridge || map[ROWS].len)) {
        start+=elevation(a,pitch,w,map[PLANES].planes);
        end+=elevation(b,pitch,w,map[PLANES].planes);
    }
    if (map[ROWS].len) {
        Arg wall[]={{.p=a},{.p=b},{.f=0.},{.f=start},{.f=end},{.i=origin},{.i=target},{.f=0.},
                    map[STRIDE],map[BIN],map[ROWS],map[BOUNDS],map[STANDING]};
        Result hit={0};
        if (!structure_hit(wall,&hit)) return false;
        if (hit.value.p.x<1.f) return true;
    }
    if (ridge) {
        Arg crest[]={{.p=a},{.p=b},{.f=start},{.f=end},{.f=0.},{.f=1.},map[WIDTH],map[PITCH],map[PLANES]};
        Result hit={0};
        if (!terrain_hit(crest,&hit)) return false;
        if (hit.value.f<1.) return true;
    }
    out->value.b=1;
    return true;
}

bool sight(const Arg *a,Result *r) {
    return ground_sight(a+7,a[0].p,a[1].p,a[2].f,a[3].f,a[4].i,a[5].i,a[6].b,r);
}

// Match Terrain.ground_segment, including the two edge checks at an exact
// corner. The formation loop needs this for each prospective foot position.
static bool walk(const Arg *map,const uint8_t *steep,Point start,Point end,bool swim) {
    if (swim && !map[RELIEF].b) return true;
    const uint8_t *tiles=map[TILES].bytes;
    int w=(int)map[WIDTH].i;
    double pitch=map[PITCH].f;
    int first=index_at(start,(float)pitch,w),last=index_at(end,(float)pitch,w);
    int x=first%w,y=first/w,ex=last%w,ey=last/w;
    if (first==last) return swim || tiles[first]!=5;
    if (!map[RELIEF].b && abs(x-ex)+abs(y-ey)==1) return tiles[first]!=5 && tiles[last]!=5;
    Point d=sub(end,start);
    int dx=ex>x?1:-1,dy=ey>y?1:-1;
    double tx=d.x?((x+(d.x>0))*pitch-start.x)/d.x:INFINITY;
    double ty=d.y?((y+(d.y>0))*pitch-start.y)/d.y:INFINITY;
    double sx=d.x?pitch/fabs(d.x):INFINITY,sy=d.y?pitch/fabs(d.y):INFINITY;
    for (;;) {
        int k=x+y*w;
        if (!swim && tiles[k]==5) return false;
        if (x==ex && y==ey) return true;
        if (x!=ex && y!=ey && fabs(tx-ty)<.000001) {
            if (!swim && (tiles[k+dx]==5 || tiles[k+dy*w]==5)) return false;
            if (steep[k]&(dx<0?1:2)) return false;
        }
        if (y==ey || (x!=ex && tx<ty)) {
            if (steep[k]&(dx<0?1:2)) return false;
            x+=dx;
            tx+=sx;
        } else {
            if (steep[k]&(dy<0?4:8)) return false;
            y+=dy;
            ty+=sy;
        }
    }
}

// Collapse a cached hex corridor onto the individual unit's start and
// sub-hex destination. Test each retained chord against the same raster
// walker used by the script path. Never append to the cached array.
bool trim_corridor(const Arg *a,Result *r) {
    size_t n=a[2].len;
    Point start=a[0].p,goal=a[1].p;
    if (!valid(start,goal,a[5].i,a[6].f) || n>1500000 || !(a[4].f>0)) return false;
    if (!n) return true;
    int width=(int)a[5].i;
    if (a[8].len!=(size_t)width*width || a[9].len!=a[8].len) return false;
    Arg map[]={[WIDTH]=a[5],[PITCH]=a[6],[RELIEF]=a[7],[TILES]=a[8]};
    const Point *path=a[2].points;
    const uint8_t *steep=a[9].bytes;
    bool swim=a[3].b,water=false;
    for (size_t j=0;j<n;j++) {
        if (!valid(start,path[j],width,a[6].f)) return false;
        if (swim && a[8].bytes[index_at(path[j],(float)a[6].f,width)]==5) water=true;
    }
    Point *out=malloc((n+1)*sizeof(*out));
    if (!out) return false;
    r->owned=out;
    size_t used=0;
    Point from=start;
    for (size_t i=0;i<=n;) {
        size_t stop=n;
        Point dest=goal;
        while (stop>i) {
            if (!walk(map,steep,from,dest,water)) {
                stop=i+(stop-i)/2;
                dest=path[stop];
                continue;
            }
            Point axis=sub(dest,from);
            float len=sqrtf(axis.x*axis.x+axis.y*axis.y);
            if (len>0.f) { axis.x/=len; axis.y/=len; }
            else axis=(Point){0};
            double worst=a[4].f;
            size_t selected=stop;
            for (size_t j=i;j<stop;j++) {
                Point delta=sub(path[j],from);
                float bend=fabsf(delta.x*axis.y-delta.y*axis.x);
                if (bend>worst) {
                    worst=bend;
                    selected=j;
                }
            }
            if (selected==stop) break;
            stop=selected;
            dest=path[stop];
        }
        if (!walk(map,steep,from,dest,swim)) return true;
        if (stop || !walk(map,steep,start,n==1?goal:path[1],swim)) {
            out[used++]=dest;
            from=dest;
        }
        i=stop+1;
    }
    r->value.len=used;
    return true;
}

static float squared(Point a,Point b) {
    Point d=sub(a,b);
    return d.x*d.x+d.y*d.y;
}

// personnel.deploy computes the doctrinal offsets and bonuses. Rank all
// probes of a squad together so the winner for seat j reserves its space
// before seat j+1. The caller alone changes the squad and its watch state.
bool formation(const Arg *a,Result *r) {
    const Arg *map=a+11;
    Point anchor=a[0].p,focus=a[1].p;
    bool swim=a[2].i&1,contact=a[2].i&2,seek=a[2].i&4;
    double edge=a[3].f,gap=a[4].f,pad=a[5].f;
    if (!valid(anchor,focus,map[WIDTH].i,map[PITCH].f) || !(edge>=1. && edge<1.e6)) return false;
    int w=(int)map[WIDTH].i;
    size_t area=(size_t)w*w;
    if (a[6].len%7 || a[6].len>7*128 || a[7].len>128 || a[8].len>4096 ||
        a[9].len!=area || a[10].len!=area || map[TILES].len!=area) return false;
    size_t n=a[6].len/7;
    if (!n) return true;
    Point *taken=malloc(n*sizeof(Point));
    r->owned=taken;
    r->value.len=n;
    if (!taken) return false;
    for (size_t j=0;j<n;j++) {
        const double *row=a[6].real+j*7;
        Point base={(float)row[0],(float)row[1]},pos={(float)row[2],(float)row[3]},best=anchor;
        double rating=-INFINITY;
        for (size_t i=0;i<a[7].len;i++) {
            Point d=a[7].points[i];
            Point p={(float)high(1.,low(edge,base.x+d.x)),(float)high(1.,low(edge,base.y+d.y))};
            if (!walk(map,a[9].bytes,anchor,p,swim)) continue;
            if (map[ROWS].len) {
                Arg wall[]={{.p=anchor},{.p=p},{.f=pad},{.f=-INFINITY},{.f=-INFINITY},{.i=-1},{.i=-1},{.f=0.},
                            map[STRIDE],map[BIN],map[ROWS],map[BOUNDS],map[STANDING]};
                Result hit={0};
                if (!structure_hit(wall,&hit)) return false;
                if (hit.value.p.y>=0.) continue;
            }
            double score=-.018*squared(p,base)-.025*sqrtf(squared(p,pos));
            int k=index_at(p,(float)map[PITCH].f,w);
            int t=map[TILES].bytes[k];
            float cover=a[10].single[k];
            if (cover>=0.f?cover>=.34:t==2 || t==3) {
                score+=row[6];
                if (seek) score+=.95;
            }
            if (contact) {
                double bonus=squared(p,focus)<=row[4]?.65:0.;
                if (score+row[5]+bonus<=rating) continue;
                Result clear={0};
                if (!ground_sight(map,p,focus,1.85,1.85,-1,-1,false,&clear)) return false;
                if (clear.value.b) score+=row[5];
                score+=bonus;
            }
            if (score<=rating) continue;
            for (size_t k2=0;k2<a[8].len;k2++) {
                double separation=squared(a[8].points[k2],p);
                if (separation<100.) score-=(100.-separation)*.045;
            }
            for (size_t k2=0;k2<j;k2++) {
                double separation=squared(taken[k2],p);
                if (separation<gap*gap) score-=5.+(gap-sqrt(separation))*.7;
            }
            if (score>rating) {
                best=p;
                rating=score;
            }
        }
        taken[j]=best;
    }
    return true;
}

// One target, all observers of the other side in battle order. A positive
// result is a sighting, the magnitude is the number of LOS tests performed.
bool observe(const Arg *a,Result *r) {
    const Arg *map=a+5;
    Point target=a[0].p;
    if (!valid(target,target,map[WIDTH].i,map[PITCH].f) || a[3].len%5) return false;
    int w=(int)map[WIDTH].i;
    float pitch=(float)map[PITCH].f;
    if (map[PLANES].len!=(size_t)w*w) return false;
    int64_t tested=0;
    for (size_t i=0;i<a[3].len;i+=5) {
        const double *sensor=a[3].real+i;
        Point eye={(float)sensor[0],(float)sensor[1]};
        float d2=squared(target,eye);
        if (d2>sensor[4]) continue;
        if (!valid(eye,target,w,pitch) || !(fabs(sensor[3])<1.e9)) return false;
        int64_t origin=(int64_t)sensor[3];
        tested++;
        Result pass={0};
        if (sensor[2]>4. || a[1].f>4.) {
            double start=elevation(eye,pitch,w,map[PLANES].planes)+sensor[2];
            double end=elevation(target,pitch,w,map[PLANES].planes)+a[1].f;
            if (map[ROWS].len) {
                Arg wall[]={{.p=eye},{.p=target},{.f=0.},{.f=start},{.f=end},{.i=origin},a[2],{.f=0.},
                            map[STRIDE],map[BIN],map[ROWS],map[BOUNDS],map[STANDING]};
                Result hit={0};
                if (!structure_hit(wall,&hit)) return false;
                if (hit.value.p.y>=0.) continue;
            }
            int flags=(!map[ROWS].len)+2*map[RELIEF].b;
            Arg air[]={{.p=eye},{.p=target},{.f=start},{.f=end},{.i=(int)ceil(sqrtf(d2)/5.)},
                       map[WIDTH],map[PITCH],{.i=flags},a[4],map[TILES],map[OBSCURITY],map[SMOKE]};
            if (!air_clear(air,&pass)) return false;
        } else if (!ground_sight(map,eye,target,sensor[2],a[1].f,origin,a[2].i,false,&pass)) return false;
        if (pass.value.b) {
            r->value.i=tested;
            return true;
        }
    }
    r->value.i=-tested;
    return true;
}

bool ground_segment(const Arg *a,Result *r) {
    if (!valid(a[0].p,a[1].p,a[3].i,a[4].f)) return false;
    int w=(int)a[3].i;
    if (a[6].len!=(size_t)w*w || a[7].len!=a[6].len) return false;
    Arg map[]={[WIDTH]=a[3],[PITCH]=a[4],[RELIEF]=a[5],[TILES]=a[6]};
    r->value.b=walk(map,a[7].bytes,a[0].p,a[1].p,a[2].b);
    return true;
}

bool passable(const Arg *a,Result *r) {
    Point start=a[0].p,end=a[1].p;
    if (!valid(start,end,a[4].i,a[5].f)) return false;
    int w=(int)a[4].i;
    if (a[7].len!=(size_t)w*w || a[8].len!=a[7].len) return false;
    Arg map[]={[WIDTH]=a[4],[PITCH]=a[5],[RELIEF]=a[6],[TILES]=a[7]};
    if (!walk(map,a[8].bytes,start,end,a[2].b)) return true;
    Arg wall[]={a[0],a[1],a[3],{.f=-INFINITY},{.f=-INFINITY},{.i=-1},{.i=-1},{.f=0.},a[9],a[10],a[11],a[12],a[13]};
    Result hit={0};
    if (!structure_hit(wall,&hit)) return false;
    r->value.b=hit.value.p.y<0.;
    return true;
}

// Test individual infantry in the same cyclic order as Weapons.member_target.
// Result: selected seat (-1 for none), then the friendly bodies vetoing shots.
// An empty result asks script to perform the original search, without effects.
enum { MAX_SEATS=1024 };
// A ranked batch reuses stack space for its temporary veto indices. The
// public single-contact call instead returns an owned copy to the bridge.
static bool sample_aim(const Arg *a,Result *r,int32_t *scratch,bool hull) {
    enum { SEED,BEARING,TURN,CONE,MIN_D,MAX_D,CHECKS,HA,HB,ORIGIN,TARGET,OWNER,
           SEAT,LOWER,UPPER,HEAVY,MOVING,FAN,METRES,CELL,PARAM_COUNT };
    const Arg *map=a+10;
    size_t n=a[1].len;
    Point start=a[0].p;
    if (a[3].len!=PARAM_COUNT || !n || n>MAX_SEATS || n!=a[2].len ||
        !valid(start,start,map[WIDTH].i,map[PITCH].f)) return false;
    int w=(int)map[WIDTH].i;
    float pitch=(float)map[PITCH].f;
    if (map[PLANES].len!=(size_t)w*w) return false;
    const double *p=a[3].real;
    if (!(p[SEED]>=0. && p[SEED]<2147483648.) || !(fabs(p[CHECKS])<1.e9) ||
        !(fabs(p[ORIGIN])<1.e10) || !(fabs(p[TARGET])<1.e10) ||
        !(fabs(p[OWNER])<1.e10) || !(fabs(p[SEAT])<1.e9)) return false;
    int32_t *hits=scratch;
    if (!hits) {
        hits=malloc((n+1)*sizeof(*hits));
        r->owned=hits;
        if (!hits) return false;
    }
    hits[0]=-1;
    int checks=(int)p[CHECKS],used=1;
    double za=elevation(start,pitch,w,map[PLANES].planes)+p[HA];
    for (size_t i=0; i<n; i++) {
        int j=(int)(((size_t)p[SEED]+i)%n);
        if (a[2].single[j]<=0) continue;
        Point end=a[1].points[j],d=sub(end,start);
        if (!valid(start,end,w,pitch)) return true;
        bool reachable=true;
        if (!hull && isfinite(p[BEARING])) {
            const double tau=6.28318530717958647692;
            double angle=fabs(remainder((double)atan2f(d.y,d.x)-p[BEARING],tau));
            double margin=angle-(p[CONE]+p[TURN]);
            // libm can round the final bit of atan2f differently to Godot.
            if (fabs(margin)<.000002) return true;
            reachable=margin<=0.;
        }
        if (!reachable && (p[TURN]==0. || hits[0]>=0)) continue;
        double d2=d.x*d.x+d.y*d.y;
        // Only member_target prefilters squared distances. A hull uses the
        // same float distance as Geometry.can_reach at either range limit.
        if (!hull && (d2>p[MAX_D]*p[MAX_D] || d2<p[MIN_D]*p[MIN_D])) continue;
        if (checks--<=0) break;
        double dist=sqrtf((float)d2);
        if (dist<p[MIN_D] || dist>p[MAX_D]) continue;
        double zb=elevation(end,pitch,w,map[PLANES].planes)+p[HB];
        double slope=(zb-za)/high(.5,dist*p[METRES]);
        if (fabs(zb-za)>=.01 && (slope<p[LOWER] || slope>p[UPPER])) continue;
        Result clear={0};
        if (!ground_sight(map,start,end,za,zb,(int64_t)p[ORIGIN],(int64_t)p[TARGET],true,&clear)) return false;
        if (!clear.value.b) continue;
        double factor=low(1.,dist/high(.1,p[MAX_D]));
        double fan=low(p[FAN],(.35+1.75*factor*factor+(p[MOVING]?.32:0.))*(p[HEAVY]?1.:.47));
        int hit=blocker(a+4,start,end,za,zb,(int64_t)p[OWNER],(int64_t)p[SEAT],fan,p[CELL]);
        if (hit==-2) return true;
        if (hit>=0) {
            hits[used++]=hit;
            continue;
        }
        hits[0]=j;
        if (reachable) break;
    }
    r->value.len=used;
    return true;
}

bool members(const Arg *a,Result *r) {
    return sample_aim(a,r,NULL,false);
}

// Every candidate has one fixed entry and at most ten vetoes plus two
// fields in the variable tail. The bridge copies only the used prefix.
enum { AIM_CHECKS=10 };
static bool begin_aim(Result *r,size_t count) {
    int32_t *seats=malloc(count*(AIM_CHECKS+3)*sizeof(*seats));
    if (!seats) return false;
    r->owned=seats;
    r->value.len=count;
    for (size_t i=0;i<count;i++) seats[i]=-2;
    return true;
}

// The fixed entries are -3 (clear hull), -2 (live check), -1 (occluded)
// or a seat. A smaller value points into the tail: [seat, count, bodies...].
// Only the caller knows which candidate is actually reached, and whether
// any friendly body in the traffic snapshot has died or moved indoors.
static void save_aim(Result *r,size_t index,int32_t *hits,size_t total,bool hull) {
    int32_t *seats=r->owned;
    int seat=hull && hits[0]>=0 ? -3 : hits[0];
    if (total==1) {
        seats[index]=seat;
        return;
    }
    size_t at=r->value.len;
    seats[index]=-4-(int32_t)at;
    seats[at++]=seat;
    seats[at++]=(int32_t)total-1;
    for (size_t i=1;i<total;i++) seats[at++]=hits[i];
    r->value.len=at;
}

bool ranked_sight(const Arg *a,Result *r) {
    enum { SX,SY,CAP,ID,TEAM,YAW,SLEW,LATE,CLOSE_SQ,DRIVING,MUZZLE,GARRISON,
           FAN_MAX,CELL_SIZE,SCALE,SLOTS,FOOT_HEIGHT,BASE };
    enum { NEAR_D,FAR_D,ARC,LOW,HIGH,BIG,GUN };
    const double *rank=a[0].real,*q=a[1].real;
    if (a[1].len!=BASE+4*GUN || a[2].len%3 || a[3].len!=a[4].len ||
        !(q[CAP]>=2 && q[CAP]<=12) || !(q[SLOTS]>=0 && q[SLOTS]<16)) return false;
    int cap=(int)q[CAP],mask=(int)q[SLOTS],width=1+2*cap;
    if (a[0].len!=1+4*(size_t)width) return false;
    if (!begin_aim(r,4*(size_t)cap)) return false;
    Arg args[23]={0};
    Point start={(float)q[SX],(float)q[SY]};
    args[0].p=start;
    for (int i=0;i<19;i++) args[i+4]=a[i+5];
    const int32_t *meta=a[2].ids;
    int32_t hits[MAX_SEATS+1];
    for (int slot=0;slot<4;slot++) {
        if (!(mask&(1<<slot))) continue;
        const double *list=rank+1+slot*width,*w=q+BASE+GUN*slot;
        if (!(list[0]>=0. && list[0]<=cap)) return false;
        double params[]={0.,q[YAW],q[SLEW],w[ARC],w[NEAR_D],w[FAR_D],10.,q[MUZZLE],q[FOOT_HEIGHT],
            q[GARRISON],-1.,q[ID]*2+q[TEAM],-1.,w[LOW],w[HIGH],w[BIG],q[DRIVING],
            q[FAN_MAX],q[SCALE],q[CELL_SIZE]};
        args[3]=(Arg){.real=params,.len=sizeof(params)/sizeof(*params)};
        for (int j=0;j<(int)list[0];j++) {
            double index=list[1+2*j];
            if (!(index>=0. && index<(double)(a[2].len/3))) return false;
            const int32_t *row=meta+3*(size_t)index;
            bool hull=row[2]<0;
            if (!hull && row[2]<3) continue;
            size_t n=hull?1:(size_t)row[2],offset=(size_t)row[1];
            if (offset>=a[3].len || (!hull && n>=a[3].len-offset)) return false;
            Point centre=a[3].points[offset],d=sub(centre,start);
            bool limited=q[LATE]>=0. && d.x*d.x+d.y*d.y>q[CLOSE_SQ];
            params[0]=q[ID]+row[0]+(limited?q[LATE]:0.);
            params[6]=limited?2.:AIM_CHECKS;
            // A negative record encodes hull sight height in centimetres.
            // A foot record starts with the squad centre, then one entry
            // per seat. A hull only needs its centre, with no turret seed.
            params[8]=hull?-(double)row[2]/100.:q[FOOT_HEIGHT];
            if (!hull) offset++;
            args[1]=(Arg){.points=a[3].points+offset,.len=n};
            args[2]=(Arg){.single=a[4].single+offset,.len=n};
            Result sampled={0};
            if (!sample_aim(args,&sampled,hits,hull)) return false;
            if (!sampled.value.len) continue;
            save_aim(r,cap*slot+j,hits,sampled.value.len,hull);
            if (hits[0]>=0) break;
        }
    }
    return true;
}

// One infantry shortlist, two weapons per shooter, two contacts per weapon.
// Precompute rays only. Personnel.fire still owns every decision in order,
// including whether to visit a contact and whether to expend ammunition.
bool volley_aim(const Arg *a,Result *r) {
    enum { TICK,ID,TEAM,DRIVING,MUZZLE,GARRISON,FAN,CELL,SCALE,HEIGHT,SLEW,BASE };
    enum { NEAR_D,FAR_D,ARC,LOW,HIGH,BIG,GUN };
    const double *rank=a[0].real,*q=a[1].real;
    size_t n=a[5].len;
    if (!n || n>MAX_SEATS || a[6].len!=n || a[7].len!=2*n || a[8].len!=n ||
        a[0].len!=21 || a[1].len!=BASE+4*GUN+2*n || a[2].len%3 || a[3].len!=a[4].len) return false;
    if (!begin_aim(r,4*n)) return false;
    int32_t hits[MAX_SEATS+1];
    Arg args[23]={0};
    for (int i=0;i<19;i++) args[i+4]=a[i+9];
    for (size_t k=0;k<2*n;k++) {
        size_t seat=k/2;
        double slot=q[BASE+4*GUN+k];
        if (slot<0. || a[8].single[seat]<=0.f || a[7].ids[k]>q[TICK]) continue;
        if (!(slot<4.)) return false;
        const double *list=rank+1+(int)slot*5,*w=q+BASE+GUN*(int)slot;
        if (!(list[0]>=0. && list[0]<=2)) return false;
        args[0].p=a[5].points[seat];
        double params[]={q[ID]+seat+high(1.,a[7].ids[k]),a[6].single[seat],q[SLEW],w[ARC],w[NEAR_D],
            w[FAR_D],AIM_CHECKS,q[MUZZLE],q[HEIGHT],q[GARRISON],-1.,q[ID]*2+q[TEAM],seat,w[LOW],w[HIGH],
            w[BIG],q[DRIVING],q[FAN],q[SCALE],q[CELL]};
        args[3]=(Arg){.real=params,.len=sizeof(params)/sizeof(*params)};
        for (int j=0;j<(int)list[0];j++) {
            double index=list[1+2*j];
            if (!(index>=0. && index<(double)(a[2].len/3))) return false;
            const int32_t *row=a[2].ids+3*(size_t)index;
            if (row[2]<3) continue;
            size_t count=(size_t)row[2],offset=(size_t)row[1];
            if (offset>=a[3].len || count>=a[3].len-offset) return false;
            args[1]=(Arg){.points=a[3].points+offset+1,.len=count};
            args[2]=(Arg){.single=a[4].single+offset+1,.len=count};
            Result sampled={0};
            if (!sample_aim(args,&sampled,hits,false)) return false;
            if (sampled.value.len) save_aim(r,2*k+j,hits,sampled.value.len,false);
        }
    }
    return true;
}
