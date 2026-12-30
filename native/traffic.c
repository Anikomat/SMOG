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
