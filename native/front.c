// Hex topology in compressed rows. A call owns its output and scratch queue.
// Both supply traversals may borrow the same immutable input concurrently.
#include "kernels.h"
#include <stdlib.h>
#include <string.h>
#include <limits.h>

static bool graph(const Arg *a) {
    size_t n=a[0].len;
    return n>0 && n<=INT32_MAX && a[1].len>n && a[1].len<=INT32_MAX;
}

// Replace sorted, distinct adjacency rows after a bridge or crater changes
// the terrain. The two reach jobs share this immutable packed copy. GDScript
// only needs to cross the engine boundary for the changed rows.
bool patch_links(const Arg *a,Result *r) {
    const int32_t *old=a[0].ids,*indices=a[1].ids,*rows=a[2].ids;
    size_t count=a[1].len;
    if (!a[0].len || a[0].len>INT32_MAX || count>=a[2].len || a[2].len>INT32_MAX ||
        old[0]<1 || (size_t)old[0]>a[0].len || (size_t)rows[0]!=count+1) return false;
    int n=old[0]-1;
    if ((size_t)old[n]!=a[0].len || (size_t)rows[count]!=a[2].len) return false;
    size_t capacity=a[0].len+(a[2].len-count-1);
    if (capacity>INT32_MAX) return false;
    int32_t *out=malloc(capacity*sizeof(*out));
    if (!out) return false;
    r->owned=out;
    size_t cursor=0,pos=(size_t)n+1;
    for (int i=0;i<n;i++) {
        if (old[i+1]<old[i] || (size_t)old[i+1]>a[0].len) return false;
        out[i]=(int32_t)pos;
        const int32_t *src=old+old[i];
        size_t length=(size_t)(old[i+1]-old[i]);
        if (cursor<count && indices[cursor]==i) {
            int lo=rows[cursor],hi=rows[cursor+1];
            if (hi<lo || (size_t)hi>a[2].len) return false;
            src=rows+lo;
            length=(size_t)(hi-lo);
            cursor++;
        }
        if (length>capacity-pos) return false;
        memcpy(out+pos,src,length*sizeof(*out));
        pos+=length;
    }
    if (cursor!=count) return false;
    out[n]=(int32_t)pos;
    r->value.len=pos;
    return true;
}

// A restored control layer has no inferred votes yet. A cell needs at
// least two coloured neighbours to flip, so a linear read-only sweep is
// equivalent to building the union of all coloured cells and their rings.
// Legal voting patterns are provided by the same rules as the sparse pass.
bool restore_gaps(const Arg *a,Result *r) {
    size_t n=a[0].len;
    if (!graph(a) || n>INT32_MAX/2 || a[2].len!=n || a[3].len!=n ||
        a[5].len!=729) return false;
    const uint8_t *zone=a[0].bytes,*edge=a[2].bytes,*dry=a[3].bytes,*votes=a[5].bytes;
    const int32_t *rows=a[1].ids;
    int32_t *edits=malloc(n*sizeof(*edits));
    if (!edits) return false;
    r->owned=edits;
    uint8_t *guard=calloc(n,1);
    if (!guard) return false;
    for (size_t j=0;j<a[4].len;j++) {
        int k=a[4].ids[j];
        if ((size_t)k>=n) goto invalid;
        guard[k]=1;
    }
    size_t count=0;
    for (size_t i=0;i<n;i++) {
        if (!dry[i] || edge[i] || guard[i]) continue;
        int first=rows[i],end=rows[i+1];
        if (first<0 || end<first || (size_t)end>a[1].len || end-first!=6) goto invalid;
        unsigned pattern=0;
        for (int j=end-1;j>=first;j--) {
            int k=rows[j];
            if ((size_t)k>=n || zone[k]>2) goto invalid;
            pattern=pattern*3+(dry[k]?zone[k]:0);
        }
        uint8_t side=votes[pattern];
        if (side && side!=zone[i]) edits[count++]=(int32_t)(2*i+side-1);
    }
    free(guard);
    r->value.len=count;
    return true;
invalid:
    free(guard);
    return false;
}

bool reach(const Arg *a,Result *r) {
    if (!graph(a) || (a[3].i!=0 && a[3].i!=1)) return false;
    const uint8_t *zones=a[0].bytes;
    const int32_t *rows=a[1].ids;
    int n=(int)a[0].len,blocked=2-(int)a[3].i;
    uint8_t *mask=calloc(n,1);
    r->owned=mask;
    r->value.len=n;
    if (!mask) return false;
    int32_t *queue=malloc(sizeof(int32_t)*n);
    if (!queue) return false;
    int tail=0;
    for (size_t i=0;i<a[2].len;i++) {
        int k=a[2].ids[i];
        if (k<0 || k>=n) goto invalid;
        if (!mask[k] && zones[k]!=blocked) {
            mask[k]=1;
            queue[tail++]=k;
        }
    }
    for (int at=0;at<tail;at++) {
        int v=queue[at];
        if (rows[v]<0 || (size_t)rows[v+1]>a[1].len) goto invalid;
        for (int j=rows[v];j<rows[v+1];j++) {
            int k=rows[j];
            if (k<0 || k>=n) goto invalid;
            if (!mask[k] && zones[k]!=blocked) {
                mask[k]=1;
                queue[tail++]=k;
            }
        }
    }
    free(queue);
    return true;
invalid:
    free(queue);
    return false;
}

bool pockets(const Arg *a,Result *r) {
    if (!graph(a) || a[2].len!=a[0].len) return false;
    int n=(int)a[0].len;
    const int32_t *rows=a[1].ids;
    uint8_t *zone=malloc((size_t)n*2);
    if (!zone) return false;
    r->owned=zone;
    r->value.len=n;
    memcpy(zone,a[0].bytes,n);
    // low bit marks a map edge or tie, high bit marks a visited cell
    uint8_t *flags=zone+n;
    memcpy(flags,a[2].bytes,n);
    for (size_t i=0;i<a[3].len;i++) {
        int k=a[3].ids[i];
        if (k<0 || k>=n) return false;
        flags[k]=1;
    }
    int32_t *queue=malloc(sizeof(int32_t)*n);
    if (!queue) return false;
    for (int seed=0;seed<n;seed++) {
        if (zone[seed] || (flags[seed]&2)) continue;
        flags[seed]|=2;
        queue[0]=seed;
        int tail=1,boundary=0;
        for (int at=0;at<tail;at++) {
            int v=queue[at];
            if (flags[v]&1) boundary=3;
            if (rows[v]<0 || (size_t)rows[v+1]>a[1].len) goto invalid;
            for (int j=rows[v];j<rows[v+1];j++) {
                int k=rows[j];
                if (k<0 || k>=n) goto invalid;
                if (zone[k]) boundary|=zone[k];
                else if (!(flags[k]&2)) {
                    flags[k]|=2;
                    queue[tail++]=k;
                }
            }
        }
        if (boundary==1 || boundary==2) {
            for (int i=0;i<tail;i++) zone[queue[i]]=(uint8_t)boundary;
        }
    }
    free(queue);
    return true;
invalid:
    free(queue);
    return false;
}
