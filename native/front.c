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
