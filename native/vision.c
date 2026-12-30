// Paint only the player-visible snapshot, in odd-row hex coordinates.
// Combat visibility and contact expiry are decided earlier in simulation.
#include "kernels.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

static bool outside(int x,int y,int parity,double dx,double dy,double radius2) {
    // Same Vector2 subtraction and float32 length_squared as Hex.center.
    float u=(float)((x+.5*((y+parity)&1))*dx)-(float)(.5*parity*dx);
    float v=(float)((y+parity)*dy)-(float)(parity*dy);
    return u*u+v*v>radius2;
}

bool vision(const Arg *a,Result *r) {
    int64_t width=a[1].i,height=a[2].i;
    double dx=a[3].f,dy=a[4].f;
    if (width<1 || width>4096 || height<1 || height>4096 ||
        !(dx>1. && dx<=100.) || !(dy>1. && dy<=100.) || a[0].len%3) return false;
    size_t size=(size_t)width*height*4;
    uint8_t *image=calloc(size,1);
    if (!image) return false;
    r->owned=image;
    r->value.len=size;
    for (size_t i=0;i<a[0].len;i+=3) {
        int cx=a[0].ids[i],cy=a[0].ids[i+1],radius=a[0].ids[i+2];
        if (radius<0 || radius>100000 || cx< -100000 || cx>100000 || cy< -100000 || cy>100000) return false;
        int extent=(int)ceil(radius/dy),parity=cy&1;
        int begin=cy<extent?0:cy-extent;
        int end=cy+extent>=height?(int)height-1:cy+extent;
        double radius2=(double)radius*radius;
        for (int row=begin;row<=end;row++) {
            int y=row-cy;
            double v=y*dy;
            if (v*v>radius2) continue;
            double half=sqrt(radius2-v*v)/dx,shift=.5*((row&1)-parity);
            int l=(int)ceil(-shift-half)-1,h=(int)floor(-shift+half)+1;
            if (l< -extent) l= -extent;
            if (h>extent) h=extent;
            while (l<=h && outside(l,y,parity,dx,dy,radius2)) l++;
            while (h>=l && outside(h,y,parity,dx,dy,radius2)) h--;
            int left=cx+l,right=cx+h;
            if (left<0) left=0;
            if (right>=width) right=(int)width-1;
            if (right>=left) memset(image+4*(row*width+left),255,(size_t)(right-left+1)*4);
        }
    }
    return true;
}
