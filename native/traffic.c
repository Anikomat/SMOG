// Collision geometry for traffic and fire control. Body geometry is
// frozen at Traffic.rebuild. Live state and actual impacts stay in script.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

static bool bounded(Point p) {
    return fabs(p.x)<1.e6 && fabs(p.y)<1.e6;
}

// One padded grid in body order for friendly fire, traffic, and actual
// projectile hits. Layout: width, nonempty count, cell offsets (including
// an end sentinel), body indices, then the list of nonempty cells.
bool traffic_index(const Arg *a,Result *r) {
    if (a[2].i<0 || a[2].i>1000000 || a[3].i<3 || a[3].i>2048 ||
        !(a[4].f>=12.) || !(a[5].f>=0. && a[5].f<4.)) return false;
    int n=(int)a[2].i,w=(int)a[3].i;
    double cell=a[4].f;
    if ((size_t)n>a[0].len || (size_t)n>a[1].len) return false;
    int end=3+w*w;
    // Max margin < half a cell. A point can cover at most four cells.
    int capacity=end+8*n, active=capacity;
    int32_t *grid=calloc(capacity,sizeof(*grid));
    r->owned=grid;
    if (!grid) return false;
    grid[0]=w;
    int32_t *offset=grid+2;
    for (int pass=0;pass<2;pass++) {
        if (pass) {
            for (int k=0;k<w*w;k++) {
                end+=offset[k];
                offset[k]=end;
            }
            offset[w*w]=end;
        }
        for (int i=n-1;i>=0;i--) {
            Point p=a[0].points[i];
            if (!bounded(p)) return false;
            float radius=a[1].single[i];
            double margin=(radius<.5f?.34:(radius>1.f?1.14:.89))+.13+a[5].f;
            int x0=1+(int)floor((p.x-margin)/cell),x1=1+(int)floor((p.x+margin)/cell);
            int y0=1+(int)floor((p.y-margin)/cell),y1=1+(int)floor((p.y+margin)/cell);
            if (x0<0 || y0<0 || x1>=w || y1>=w) return true; // use sparse grid
            for (int y=y0;y<=y1;y++) for (int x=x0;x<=x1;x++) {
                int key=y*w+x;
                if (pass) grid[--offset[key]]=i;
                else {
                    if (!offset[key]) grid[--active]=key;
                    offset[key]++;
                }
            }
        }
    }
    grid[1]=capacity-active;
    memmove(grid+end,grid+active,grid[1]*sizeof(*grid));
    r->value.len=end+grid[1];
    return true;
}

// Conservative minimum squared distance to another friendly body. Use
// the same float expressions as forward_bodies and keep all directions,
// including bodies that may have died or boarded since the last rebuild.
bool hull_clearance(const Arg *a,Result *r) {
    const int32_t *grid=a[0].ids,*owner=a[2].ids,*hulls=a[3].ids;
    double cell=a[5].f,reach=a[6].f;
    if (!a[0].len || a[4].i<=0 || a[4].i>1000000 || !(cell>=12.) ||
        !(reach>0. && reach<=4096.)) return false;
    int w=grid[0],n=(int)a[4].i;
    if (w<3 || w>2048 || a[0].len<3+(size_t)w*w ||
        (size_t)n>a[1].len || (size_t)n>a[2].len || a[3].len>(size_t)n) return false;
    const Point *pos=a[1].points;
    float *out=calloc(n,sizeof(*out));
    r->owned=out;
    if (!out) return false;
    float limit=(float)(reach*reach);
    if (limit>reach*reach) limit=nextafterf(limit,0.f);
    for (size_t k=0;k<a[3].len;k++) {
        int i=hulls[k];
        if ((unsigned)i>=(unsigned)n || !bounded(pos[i])) return false;
        Point p=pos[i];
        int x0=(int)floor((p.x-reach)/cell)+1,x1=(int)floor((p.x+reach)/cell)+1;
        int y0=(int)floor((p.y-reach)/cell)+1,y1=(int)floor((p.y+reach)/cell)+1;
        if (x0<0) x0=0;
        if (y0<0) y0=0;
        if (x1>=w) x1=w-1;
        if (y1>=w) y1=w-1;
        float best=limit;
        for (int y=y0;y<=y1 && x0<=x1;y++) {
            int start=grid[2+y*w+x0],end=grid[3+y*w+x1];
            if (start<3+w*w || end<start || (size_t)end>a[0].len) return false;
            for (int row=start;row<end;row++) {
                int j=grid[row];
                if ((unsigned)j>=(unsigned)n) return false;
                if (j==i || ((owner[j]^owner[i])&1)) continue;
                float dx=pos[j].x-p.x,dy=pos[j].y-p.y;
                float d2=dx*dx+dy*dy;
                if (d2<best) best=d2;
            }
        }
        out[i]=best;
    }
    r->value.len=n;
    return true;
}

// Ordered, duplicate-free neighbours of each moving hull. The body grid
// includes border copies. Keep their first occurrence, since resolving a
// collision may stop a vehicle before its next contact. Damage, riders,
// yielding and casualty checks always remain with the simulation.
// A leading zero distinguishes a valid empty list from "use script".
bool hull_pairs(const Arg *a,Result *r) {
    const int32_t *grid=a[0].ids,*hulls=a[3].ids;
    if (!a[0].len || a[4].i<0 || a[4].i>1000000 || !(a[5].f>=12.)) return false;
    int w=grid[0],n=(int)a[4].i;
    if (w<3 || w>2048 || a[0].len<3+(size_t)w*w ||
        (size_t)n>a[1].len || (size_t)n>a[2].len || a[3].len>(size_t)n) return false;
    const Point *pos=a[1].points,*motion=a[2].points;
    double cell=a[5].f;
    size_t cap=1+16*(size_t)n,used=1;
    int32_t *out=malloc((cap+n)*sizeof(int32_t));
    r->owned=out;
    if (!out) return false;
    out[0]=0;
    int32_t *seen=out+cap;
    memset(seen,0,n*sizeof(*seen));
    for (size_t k=0;k<a[3].len;k++) {
        int i=hulls[k];
        if ((unsigned)i>=(unsigned)n || !bounded(pos[i]) || !bounded(motion[i])) return false;
        Point p=pos[i],d=motion[i];
        float sq=d.x*d.x+d.y*d.y;
        if (sq<.0001) continue;
        double reach=fmax(6.,sqrtf(sq)+3.);
        if (reach>4096.) return true;
        int x0=(int)floor((p.x-reach)/cell),x1=(int)floor((p.x+reach)/cell);
        int y0=(int)floor((p.y-reach)/cell),y1=(int)floor((p.y+reach)/cell);
        for (int y=y0;y<=y1;y++) for (int x=x0;x<=x1;x++) {
            if (x< -1 || x>w-2 || y< -1 || y>w-2) continue;
            int at=2+(y+1)*w+x+1;
            int start=grid[at],end=grid[at+1];
            if (start<3+w*w || end<start || (size_t)end>a[0].len) return false;
            for (int row=start;row<end;row++) {
                int j=grid[row];
                if ((unsigned)j>=(unsigned)n) return false;
                if (i==j || seen[j]==(int)k+1) continue;
                seen[j]=(int)k+1;
                float dx=p.x-pos[j].x,dy=p.y-pos[j].y;
                if (dx*dx+dy*dy>reach*reach) continue;
                if (used+2>cap) return true; // excessively dense pile-up
                out[used++]=i;
                out[used++]=j;
            }
        }
    }
    r->value.len=used;
    return true;
}

// A candidate hit must still be verified against the live owner. If the
// body has disappeared this tick, script repeats the exact ordered trace.
enum { GRID, POS, RADIUS, FLOOR_Z, OWNER, SEAT };
int blocker(const Arg *b,Point start,Point end,double za,double zb,
                   int64_t owner,int64_t seat,double fan,double cell) {
    if (!bounded(start) || !bounded(end) || !(cell>=12.) || !b[GRID].len) return -2;
    const int32_t *grid=b[GRID].ids;
    int w=grid[0];
    size_t n=b[POS].len;
    if (w<3 || w>2048 || b[GRID].len<3+(size_t)w*w ||
        b[RADIUS].len!=n || b[FLOOR_Z].len!=n || b[OWNER].len!=n || b[SEAT].len!=n) return -2;
    Point d={end.x-start.x,end.y-start.y};
    double length2=d.x*d.x+d.y*d.y;
    if (length2<=.0001) return -1;
    int x=(int)floorf(start.x/(float)cell),y=(int)floorf(start.y/(float)cell);
    int ex=(int)floorf(end.x/(float)cell),ey=(int)floorf(end.y/(float)cell);
    double tx=d.x?((x+(d.x>0))*cell-start.x)/d.x:INFINITY;
    double ty=d.y?((y+(d.y>0))*cell-start.y)/d.y:INFINITY;
    double sx=d.x?cell/fabs(d.x):INFINITY,sy=d.y?cell/fabs(d.y):INFINITY;
    for (;;) {
        if (x>=-1 && x<w-1 && y>=-1 && y<w-1) {
            int k=2+(y+1)*w+x+1;
            int left=grid[k],right=grid[k+1];
            if (left<3+w*w || right<left || (size_t)right>b[GRID].len) return -2;
            for (int j=right-1;j>=left;j--) {
                int i=grid[j];
                if ((size_t)i>=n) return -2;
                int id=b[OWNER].ids[i],other_seat=b[SEAT].ids[i];
                if ((id&1)!=(owner&1) || (id==owner && (other_seat==seat || seat<0))) continue;
                Point p=b[POS].points[i];
                float dx=p.x-start.x,dy=p.y-start.y;
                double t=(d.x*dx+d.y*dy)/length2;
                if (t<=.00001 || t>=1.) continue;
                double radius=b[RADIUS].single[i]+(.13+t*fan);
                double cross=dx*d.y-dy*d.x;
                if (cross*cross/length2>radius*radius) continue;
                double z=za+(zb-za)*t-b[FLOOR_Z].single[i];
                if (z>=-.25 && z<=(other_seat>=0?1.89:3.2)) return i;
            }
        }
        if (x==ex && y==ey) break;
        if (y==ey || (x!=ex && tx<ty)) {
            x+=ex>x?1:-1;
            tx+=sx;
        } else {
            y+=ey>y?1:-1;
            ty+=sy;
        }
    }
    return -1;
}

bool safety(const Arg *a,Result *r) {
    r->value.i=blocker(a+8,a[0].p,a[1].p,a[2].f,a[3].f,a[4].i,a[5].i,a[6].f,a[7].f);
    return true;
}

// A pedestrian cannot arbitrate a junction or select a passing waypoint.
// Test only the swept gap here. Match Vector2 operations (single precision)
// and the script's scalar projection (double precision) at tangencies.
static bool pedestrian_clear(Point rel,Point step,Point other,double gap) {
    Point d={step.x-other.x,step.y-other.y};
    double t=rel.x*d.x+rel.y*d.y;
    if (t<0.) return true;
    float k=(float)fmin(2.3,t/fmax(.0001,d.x*d.x+d.y*d.y));
    float x=rel.x-d.x*k,y=rel.y-d.y*k;
    return x*x+y*y>gap*gap;
}

static bool forward_query(const Arg *a,Result *r,bool driving) {
    Point p=a[0].p,axis=a[1].p;
    double reach=a[2].f,cell=a[3].f;
    int64_t self=a[4].i;
    const int32_t *grid=a[5].ids;
    size_t n=a[6].len;
    if (!bounded(p)||!bounded(axis)||!(reach>=0.&&reach<=4096.)||!(cell>=12.)
        ||!a[5].len||a[7].len!=n||n>1000000) return false;
    Point step={0};
    if (driving) {
        if (a[8].len!=n || a[9].len!=n || a[10].len!=n) return false;
        step=(Point){axis.x*(float)a[12].f,axis.y*(float)a[12].f};
    }
    int w=grid[0];
    if (w<3||w>2048||a[5].len<3+(size_t)w*w) return false;
    int x0=(int)floor((p.x-reach)/cell)+1,x1=(int)floor((p.x+reach)/cell)+1;
    int y0=(int)floor((p.y-reach)/cell)+1,y1=(int)floor((p.y+reach)/cell)+1;
    if (x0<0) x0=0;
    if (y0<0) y0=0;
    if (x1>=w) x1=w-1;
    if (y1>=w) y1=w-1;
    int32_t *out=NULL;
    size_t capacity=0,count=0;
    for (int y=y0;y<=y1;y++) {
        int first=2+y*w+x0,last=2+y*w+x1+1;
        if (x0>x1) break;
        int begin=grid[first],end=grid[last];
        if (begin<3+w*w||end<begin||(size_t)end>a[5].len) return false;
        for (int k=begin;k<end;k++) {
            int i=grid[k];
            if ((size_t)i>=n) return false;
            int id=a[7].ids[i];
            if (id==self||((id^self)&1)) continue;
            float x=a[6].points[i].x-p.x,y=a[6].points[i].y-p.y;
            if (x*x+y*y>reach*reach||x*axis.x+y*axis.y<.01) continue;
            if (driving) {
                if (a[8].ids[i]>=0 && pedestrian_clear((Point){x,y},step,a[9].points[i],
                    a[11].f+a[10].single[i]+.38)) continue;
                // A repeated border copy cannot reduce a minimum twice.
                // Preserve first occurrence. Bound work in a large pile-up.
                size_t j=0;
                while (j<count && j<64 && out[j]!=i) ++j;
                if (j<count && j<64) continue;
            }
            if (count==capacity) {
                if (capacity>=4194304) return false;
                capacity=capacity?2*capacity:16;
                out=realloc(r->owned,capacity*sizeof(*out));
                if (!out) return false;
                r->owned=out;
            }
            out[count++]=i;
        }
    }
    r->value.len=count;
    return true;
}

// Expose the original traversal (including border copies) to grid users.
bool forward_bodies(const Arg *a,Result *r) { return forward_query(a,r,false); }
bool driving_bodies(const Arg *a,Result *r) { return forward_query(a,r,true); }

// First physical intercept (both teams). An inactive body from this step's
// frozen grid is resolved in script, which also handles small encounters.
bool intercept(const Arg *a,Result *r) {
    Point p=a[0].p,end=a[1].p,d={end.x-p.x,end.y-p.y};
    double za=a[2].f,zb=a[3].f,cell=a[7].f;
    int64_t self=a[4].i,target=a[5].i,seat=a[6].i;
    const Arg *b=a+8;
    if (!bounded(p)||!bounded(end)||!(cell>=12.)||!b[GRID].len) return false;
    const int32_t *grid=b[GRID].ids;
    int w=grid[0];
    size_t n=b[POS].len;
    if (w<3||w>2048||b[GRID].len<3+(size_t)w*w||b[RADIUS].len!=n||
        b[FLOOR_Z].len!=n||b[OWNER].len!=n||b[SEAT].len!=n) return false;
    Point best={1.f,-1.f};
    double length2=d.x*d.x+d.y*d.y;
    if (length2<=.0001) { r->value.p=best; return true; }
    int x=(int)floorf(p.x/(float)cell),y=(int)floorf(p.y/(float)cell);
    int ex=(int)floorf(end.x/(float)cell),ey=(int)floorf(end.y/(float)cell);
    double tx=d.x?((x+(d.x>0))*cell-p.x)/d.x:INFINITY;
    double ty=d.y?((y+(d.y>0))*cell-p.y)/d.y:INFINITY;
    double sx=d.x?cell/fabs(d.x):INFINITY,sy=d.y?cell/fabs(d.y):INFINITY;
    for (;;) {
        if (x>=-1&&x<w-1&&y>=-1&&y<w-1) {
            int k=2+(y+1)*w+x+1,begin=grid[k],last=grid[k+1];
            if (begin<3+w*w||last<begin||(size_t)last>b[GRID].len) return false;
            for (int j=begin;j<last;j++) {
                int i=grid[j];
                if ((size_t)i>=n) return false;
                int id=b[OWNER].ids[i],other=b[SEAT].ids[i];
                if (id==target||(id==self&&(seat<0||seat==other))) continue;
                float dx=b[POS].points[i].x-p.x,dy=b[POS].points[i].y-p.y;
                double t=(d.x*dx+d.y*dy)/length2;
                if (t<=.00001||t>=1.) continue;
                double radius=b[RADIUS].single[i],cross=dx*d.y-dy*d.x;
                double dist=cross*cross/length2;
                if (dist>radius*radius) continue;
                double entry=fmax(.00001,t-sqrt((radius*radius-dist)/length2));
                if (entry>=best.x) continue;
                double height=za+(zb-za)*t-b[FLOOR_Z].single[i];
                if (height<-.25||height>(other>=0?1.89:3.2)) continue;
                best=(Point){(float)entry,(float)i};
            }
        }
        if ((x==ex&&y==ey)||(best.y>=0.f&&best.x<=fmin(tx,ty))) break;
        if (y==ey||(x!=ex&&tx<ty)) { x+=ex>x?1:-1;tx+=sx; }
        else { y+=ey>y?1:-1;ty+=sy; }
    }
    r->value.p=best;
    return true;
}
