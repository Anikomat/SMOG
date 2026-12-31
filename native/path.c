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
    int32_t parent, slot, id; // slot 0 unseen, -1 closed, positive heap index
} RouteNode;

// Allocate visited parts of a hex row in pages. A block owns several
// pages so the allocator stays out of the usual neighbour loop. Pages
// never move, including when the open heap grows. Keep pointers in the
// heap to avoid a second lookup on every comparison and decrease-key.
enum { PAGE_SIZE=32, BLOCK_SIZE=16 };
typedef struct Block {
    struct Block *previous;
    RouteNode pages[BLOCK_SIZE][PAGE_SIZE];
} Block;

typedef struct {
    RouteNode **pages;
    Block *blocks;
    int allocated;
    RouteNode **heap;
    int size, capacity;
} RouteQueue;

static inline RouteNode *node(const RouteQueue *q,int id) {
    return &q->pages[id/PAGE_SIZE][id%PAGE_SIZE];
}

static inline RouteNode *touch(RouteQueue *q,int id) {
    int page=id/PAGE_SIZE;
    if (!q->pages[page]) {
        if (q->allocated%BLOCK_SIZE==0) {
            Block *next=calloc(1,sizeof(*next));
            if (!next) return NULL;
            next->previous=q->blocks;
            q->blocks=next;
        }
        q->pages[page]=q->blocks->pages[q->allocated++%BLOCK_SIZE];
    }
    return node(q,id);
}

static inline float distance(Point a,Point b) {
    float x=b.x-a.x,y=b.y-a.y;
    return sqrtf(x*x+y*y);
}

static inline bool earlier(const RouteNode *x,const RouteNode *y) {
    return x->estimate<y->estimate || (x->estimate==y->estimate && x->length>y->length);
}

static inline void put(RouteQueue *q,int where,RouteNode *p) {
    p->slot=where;
    q->heap[where]=p;
}

static void promote(RouteQueue *q,int index,RouteNode *p) {
    while (index>1) {
        RouteNode *parent=q->heap[index/2];
        if (!earlier(p,parent)) break;
        put(q,index,parent);
        index/=2;
    }
    put(q,index,p);
}

// Equal-cost children prefer the right branch. Fill the gap all the way
// to a leaf before inserting the last element, even on exact cost ties.
static void remove_root(RouteQueue *q) {
    RouteNode *last=q->heap[q->size--];
    if (!q->size) return;
    int gap=1;
    while (gap*2<=q->size) {
        int child=gap*2;
        if (child<q->size && !earlier(q->heap[child],q->heap[child+1])) child++;
        put(q,gap,q->heap[child]);
        gap=child;
    }
    promote(q,gap,last);
}

static bool chain(const RouteQueue *q,Result *r,const Point *points,int first,int last) {
    int length=1;
    for (int i=last;i!=first;i=node(q,i)->parent) length++;
    Point *path=malloc((size_t)length*sizeof(*path));
    if (!path) return false;
    r->owned=path;
    r->value.len=length;
    for (int i=last;;i=node(q,i)->parent) {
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
    RouteNode *first=touch(q,start);
    if (!first) return false;
    *first=(RouteNode){0,distance(pos[start],pos[goal]),-1,0,start};
    put(q,1,first);
    q->size=1;
    do {
        RouteNode *current=q->heap[1];
        int u=current->id;
        if (u==goal) return chain(q,r,pos,start,goal);
        remove_root(q);
        current->slot=-1;
        for (int j=0;j<6;j++) {
            int v=edges[6*u+j];
            if (v==-1) break;
            if ((size_t)v>=a[0].len) return false;
            RouteNode *next=touch(q,v);
            if (!next) return false;
            int rank=next->slot;
            if (rank<0 || !(weight[v]>0)) continue;
            float cost=current->length+distance(pos[u],pos[v])*weight[v];
            if (rank && cost>=next->length) continue;
            *next=(RouteNode){cost,cost+distance(pos[v],pos[goal]),u,0,v};
            if (!rank && q->size+1==q->capacity) {
                q->capacity*=2;
                RouteNode **heap=realloc(q->heap,q->capacity*sizeof(*heap));
                if (!heap) return false;
                q->heap=heap;
            }
            promote(q,rank?rank:++q->size,next);
        }
    } while (q->size);
    return true;
}

bool hex_corridor(const Arg *a,Result *r) {
    size_t n=a[0].len;
    if (n==0 || n>1500000 || a[1].len!=n || a[2].len!=6*n ||
        (uint64_t)a[3].i>=n || (uint64_t)a[4].i>=n) return false;
    // The page directory is the only per-query allocation proportional
    // to the full map. Initialise only a small frontier for nearby turns.
    RouteQueue q={0};
    size_t pages=(n+PAGE_SIZE-1)/PAGE_SIZE;
    q.pages=calloc(pages,sizeof(*q.pages));
    q.capacity=128;
    q.heap=malloc(q.capacity*sizeof(*q.heap));
    bool ok=q.pages && q.heap && search(&q,a,r);
    while (q.blocks) {
        Block *previous=q.blocks->previous;
        free(q.blocks);
        q.blocks=previous;
    }
    free(q.pages);
    free(q.heap);
    return ok;
}
