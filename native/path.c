// Weighted hex corridors for the two static movement graphs. The engine
// owns topology, point coordinates and neighbour order. Search storage is
// private to the call. No pointer to a map, unit, or temporary game array
// survives the call.
//
// Match Godot 4.5.1's default AStar2D costs and tie-breaking (see
// core/math/a_star.{cpp,h} and core/templates/sort_array.h). Godot's
// license is in third_party/godot/LICENSE.txt. The indexed min-heap here
// tracks each open node's slot directly, including after decrease-key.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>

typedef struct {
    float length, estimate;
    int32_t parent;
} RouteNode;

typedef struct {
    RouteNode *nodes;
    int32_t *slot; // 0 unseen, -1 closed, positive = one-based heap index
    int32_t *heap;
    int size;
} RouteQueue;

static inline float distance(Point a,Point b) {
    float x=b.x-a.x,y=b.y-a.y;
    return sqrtf(x*x+y*y);
}

static inline bool earlier(const RouteQueue *q,int a,int b) {
    RouteNode x=q->nodes[a],y=q->nodes[b];
    return x.estimate<y.estimate || (x.estimate==y.estimate && x.length>y.length);
}

static inline void put(RouteQueue *q,int where,int id) {
    q->slot[id]=where;
    q->heap[where]=id;
}

static void promote(RouteQueue *q,int index,int id) {
    while (index>1) {
        int parent=q->heap[index/2];
        if (!earlier(q,id,parent)) break;
        put(q,index,parent);
        index/=2;
    }
    put(q,index,id);
}

// Equal-cost children prefer the right branch. Fill the gap all the way
// to a leaf before inserting the last element, even on exact cost ties.
static void remove_root(RouteQueue *q) {
    int last=q->heap[q->size--];
    if (!q->size) return;
    int gap=1;
    while (gap*2<=q->size) {
        int child=gap*2;
        if (child<q->size && !earlier(q,q->heap[child],q->heap[child+1])) child++;
        put(q,gap,q->heap[child]);
        gap=child;
    }
    promote(q,gap,last);
}

static bool chain(const RouteQueue *q,Result *r,const Point *points,int first,int last) {
    int length=1;
    for (int i=last;i!=first;i=q->nodes[i].parent) length++;
    Point *path=malloc((size_t)length*sizeof(*path));
    if (!path) return false;
    r->owned=path;
    r->value.len=length;
    for (int i=last;;i=q->nodes[i].parent) {
        path[--length]=points[i];
        if (i==first) return true;
    }
}

static bool search(RouteQueue *q,const Arg *a,Result *r) {
    const Point *pos=a[0].points;
    const float *weight=a[1].single;
    const int32_t *edges=a[2].ids;
    int start=(int)a[3].i,goal=(int)a[4].i;
    if (weight[start]<=0 || weight[goal]<=0) return true;
    q->nodes[start]=(RouteNode){0,distance(pos[start],pos[goal]),-1};
    put(q,1,start);
    q->size=1;
    do {
        int u=q->heap[1];
        if (u==goal) return chain(q,r,pos,start,goal);
        remove_root(q);
        q->slot[u]=-1;
        for (int j=0;j<6;j++) {
            int v=edges[6*u+j];
            if (v==-1) break;
            if ((size_t)v>=a[0].len) return false;
            int rank=q->slot[v];
            if (rank<0 || !(weight[v]>0)) continue;
            float cost=q->nodes[u].length+distance(pos[u],pos[v])*weight[v];
            if (rank && cost>=q->nodes[v].length) continue;
            q->nodes[v]=(RouteNode){cost,cost+distance(pos[v],pos[goal]),u};
            promote(q,rank?rank:++q->size,v);
        }
    } while (q->size);
    return true;
}

bool hex_corridor(const Arg *a,Result *r) {
    size_t n=a[0].len;
    if (n==0 || n>1500000 || a[1].len!=n || a[2].len!=6*n ||
        (uint64_t)a[3].i>=n || (uint64_t)a[4].i>=n) return false;
    // Only visited scores need initialization. Short trips touch a small
    // fraction of a 100 km² map.
    RouteQueue q={0};
    q.slot=calloc(n,sizeof(*q.slot));
    q.nodes=malloc(n*sizeof(*q.nodes));
    q.heap=malloc((n+1)*sizeof(*q.heap));
    bool ok=q.slot && q.nodes && q.heap && search(&q,a,r);
    free(q.slot);
    free(q.nodes);
    free(q.heap);
    return ok;
}
