// Three-layer tactical policies. GDScript multiplies and sums in double,
// rounds on assignment to a PackedFloat32Array and applies tanh only to
// hidden layers. Keep that order and disable fused multiply-add at build.
#include "kernels.h"
#include <stdlib.h>
#include <math.h>

bool network(const Arg *a,Result *r) {
    if (!a[0].len || a[0].len>256) return false;
    float scratch[2][64];
    const float *in=a[0].single;
    size_t n=a[0].len;
    for (int i=0;i<3;i++) {
        const Arg *w=a+1+i*2,*bias=w+1;
        size_t m=bias->len;
        if (!m || m>64 || w->len!=m*n) return false;
        float *out;
        if (i==2) {
            out=malloc(m*sizeof(float));
            if (!out) return false;
            r->owned=out;
            r->value.len=m;
        } else out=scratch[i];
        const float *p=w->single;
        for (size_t j=0;j<m;j++) {
            double v=bias->single[j];
            for (size_t k=0;k<n;k++) v+=(double)in[k]*(*p++);
            out[j]=(float)(i==2?v:tanh(v));
        }
        in=out;
        n=m;
    }
    return true;
}
