// Select a connected formation in encounter order. Match the reference's
// swap-removal and float32 centroid so symmetric splits have a stable pin.
#include "kernels.h"
#include <stdlib.h>
#include <string.h>

static float gap(Point p,Point q) {
    float x=p.x-q.x,y=p.y-q.y;
    return x*x+y*y;
}

bool main_body(const Arg *a,Result *r) {
    size_t n=a[0].len;
    if (!n || n>4096 || n!=a[1].len || !(a[3].f>0.) || !(a[4].f>=a[3].f)) return false;
    const Point *pos=a[0].points;
    const uint8_t *flags=a[1].bytes;
    int32_t *best=malloc(3*n*sizeof(*best));
    if (!best) return false;
    r->owned=best;
    int32_t *todo=best+n,*part=todo+n;
    int left=(int)n,best_n=0,best_old=0,best_joined=0;
    float best_distance=0;
    for (int j=0;j<left;j++) todo[j]=j;
    while (left && left>=best_n) {
        int size=1,old=0,joined=0;
        Point sum={0};
        part[0]=todo[--left];
        for (int k=0;k<size;k++) {
            int u=part[k];
            sum.x+=pos[u].x;
            sum.y+=pos[u].y;
            old+=(flags[u]&1)!=0;
            joined+=(flags[u]&2)!=0;
            for (int j=left-1;j>=0;j--) {
                int v=todo[j];
                double limit=(flags[u]&flags[v]&1)?a[4].f:a[3].f;
                if (gap(pos[u],pos[v])>limit) continue;
                part[size++]=v;
                todo[j]=todo[--left];
            }
        }
        float distance=gap((Point){sum.x/size,sum.y/size},a[2].p);
        if (size!=best_n ? size<best_n : old!=best_old ? old<best_old :
            joined!=best_joined ? joined<best_joined : distance>=best_distance) continue;
        best_n=size;
        best_old=old;
        best_joined=joined;
        best_distance=distance;
        memcpy(best,part,(size_t)size*sizeof(*part));
    }
    r->value.len=best_n;
    return true;
}
