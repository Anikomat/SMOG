'use strict';
// Orthographic software renderer for the in-game sprite baker. Supersample
// visibility, then return to a stepped material palette on the final pixel grid.
const {cos,sin}=require('./mesh.cjs');
const min=Math.min,max=Math.max,abs=Math.abs,sqrt=Math.sqrt,floor=Math.floor;
const DARK=-1e5, LX=.84, LY=.61, L=1/sqrt(1+LX*LX+LY*LY);
function drawFace(a,b,c,w,h,depth,ink,light,mat,lit){
 const ax=a[0],ay=a[1],az=a[2],dx=b[0]-ax,dy=b[1]-ay,ex=c[0]-ax,ey=c[1]-ay;
 const det=dx*ey-dy*ex;if(abs(det)<.00001)return;
 const low=max(0,Math.ceil(min(ax,b[0],c[0]))),high=min(w-1,floor(max(ax,b[0],c[0])));
 const y0=max(0,Math.ceil(min(ay,b[1],c[1]))),y1=min(h-1,floor(max(ay,b[1],c[1])));
 const du=ey/det,dv=-dy/det,bu=-ex/det,bv=dx/det,dz=b[2]-az,ez=c[2]-az;
 for(let y=y0;y<=y1;y++){
  let u=du*(low-ax)+bu*(y-ay),v=dv*(low-ax)+bv*(y-ay),j=w*y+low;
  for(let x=low;x<=high;x++,j++,u+=du,v+=dv){
   if(u<-.000001||v<-.000001||u+v>1.000001)continue;
   const z=az+u*dz+v*ez;
   if(z<depth[j]-.000001)continue;
   depth[j]=z;
   if(ink){ink[j]=mat;light[j]=lit}
  }
 }
}
function shade(a,b,c,pitchZ,pitchY,m){
 const x=b[0]-a[0],y=b[1]-a[1],z=b[2]-a[2],p=c[0]-a[0],q=c[1]-a[1],r=c[2]-a[2];
 let nx=y*r-z*q,ny=z*p-x*r,nz=x*q-y*p;
 const k=(nz<0?-1:1)/(sqrt(nx*nx+ny*ny+nz*nz)||1);
 nx*=k;ny*=k;nz*=k;
 // Reconstruct the world normal in the screen-aligned basis.
 const up=-ny*pitchZ+nz*pitchY,fwd=ny*pitchY+nz*pitchZ;
 const lambert=max(0,L*(up-nx*LX-fwd*LY));
 const reflected=max(0,2*lambert*nz-L*(pitchY-LY*pitchZ));
 const metallic=m>>>24;
 if(metallic===6)return 1;
 if(metallic===2)return .87+.15*lambert;
 let value=.56+.23*up+.63*lambert-.13*nx+.07*nz;
 if(metallic===3||metallic===4)value+=.66*reflected**10+(metallic===4?.36:.03);
 if(metallic===4)value+=.33*up;
 return value
}
function hash(x,y,z){
 let i=Math.imul(x,3128401)^Math.imul(y,19349663)^Math.imul(z,83492791);
 i=Math.imul(i^(i>>>15),1597334677);
 return ((i^(i>>>13))&1023)/1023-.5
}
function palette(v){return max(5,min(255,Math.round(v/5)*5))}
function render(mesh,{width:W,height:H,cx=W*.5,cy=H*.60,scale,yaw,pitch=.5,ss=3,ground=true,camouflage=0,man=false,card=false}){
 const w=W*ss,h=H*ss,ox=cx*ss-.5,oy=cy*ss-.5,S=scale*ss,co=cos(yaw),sn=sin(yaw);
 const zc=sqrt(1-pitch*pitch);
 const R=Math.ceil(max(W,H)*.5*ss+S*3.8),D=2*R;
 const depth=new Float32Array(w*h).fill(DARK),ink=new Uint32Array(w*h),light=new Float32Array(w*h);
 const sun=new Float32Array(D*D).fill(DARK);
 const shadow=[],v=[];
 for(const [x,y,z] of mesh.v){
  const u=co*x-sn*y,t=sn*x+co*y;
  v.push([ox+u*S,oy+(pitch*t-zc*z)*S,(zc*t+pitch*z)*S]);
  shadow.push([R+S*(u+LX*z),R+S*(t+LY*z),z])
 }
 for(const [i,j,k,m] of mesh.tri){
  const a=v[i],b=v[j],c=v[k];
  drawFace(a,b,c,w,h,depth,ink,light,m,shade(a,b,c,zc,pitch,m));
  drawFace(shadow[i],shadow[j],shadow[k],D,D,sun,null,null,0,0);
 }
 const len=W*H, rgb=new Uint8Array(4*len),sz=new Float32Array(len).fill(DARK),kind=new Uint8Array(len);
 const samples=ss*ss,groundLevel=man?.06:.24;
 const offsets=[-1,1,-w,w],radius=man?.045:.085;
 for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  const p=x+y*W,O=4*p;
  let count=0,red=0,green=0,blue=0,team=0,hot=0,top=DARK,sky=0;
  for(let yy=0;yy<ss;yy++)for(let xx=0;xx<ss;xx++){
   const r=x*ss+xx,l=y*ss+yy,idx=l*w+r;
   if(!ink[idx])continue;
   let c=ink[idx],m=c>>>24,z=depth[idx];
   const u=(r-ox)/S,t=((l-oy)*pitch+zc*z)/S,elev=(z*pitch-(l-oy)*zc)/S;
   const sx=Math.round(R+S*(u+elev*LX)),sy=Math.round(R+S*(t+LY*elev));
   const cast=sun[sy*D+sx]>elev+max(.85/S,man?.015:.038);
   let br=light[idx];
   const a=co*u+sn*t,b=-sn*u+co*t;
   if(m!==2 && m!==6){
    if(cast)br*=.71;
    if(ground && elev<groundLevel*2)br*=.74+.26*max(0,elev/(2*groundLevel));
    let occ=0,lip=0;
    for(let j=0;j<4;j++){
     const d=depth[idx+offsets[j]]-z;
     if(d>max(1.9,radius*S))occ++;
     if(d<-max(1.85,radius*S)&&j%2===0)lip++;
    }
    br*=1.-occ*.128;
    if(lip>0&&!cast)br+=min(.43,lip*.26);
    if(m===1||m===5){
     let k=man?2.6:1.;
     const grain=hash(floor(a*11*k),floor(b*11*k),floor(elev*11*k));
     br+=grain*(card?.17:.13);
     if(camouflage){
      // Position-locked markings, evaluated on the mesh rather than in screen space.
      const patch=sin(a*2.4+b*.7+camouflage)+.7*sin(b*4.3+elev*5.5+sin(a*5))+sin(elev*2.3-a*.6);
      if(patch>1.2)br*=.76;
      if(patch<-.85)br*=1.11;
     }
    }
   }
   if(m===2)team++;
   if(m===6)hot++;
   const cool=max(0,1-br),warm=max(0,br-1);
   red+=min(255,((c>>16)&255)*br+warm*30);
   green+=min(255,((c>>8)&255)*br+cool*4+warm*13);
   blue+=min(255,(c&255)*br+cool*18);
   top=max(top,z/S);count++;
  }
  // A hard coverage threshold gives stable, single-pixel aerials and barrels.
  if(count>=ceilThreshold(samples,man,card)||hot>=samples*.18){
   let r=red/count,g=green/count,b=blue/count;
   if(team>=count*.22){
    r=24;g=190;b=250;kind[p]=1;
   }else if(hot>0){
    const f=hot/count;
    r+=38*f;g+=30*f;b+=18*f;
   }
   if(count<samples*.6){r*=.85;g*=.88;b*=.9}
   rgb[O]=palette(r);rgb[O+1]=palette(g);rgb[O+2]=palette(b);rgb[O+3]=255;
   sz[p]=top;
  }else if(ground){
   // Shadow of the geometry projected onto the ground, contact darkening at the wheels.
   const gx=Math.round(R+(x+.5-cx)*ss*(man?1.5:1.095)),gy=Math.round(R+(y+.5-cy)*ss*(man?1.5:1.095)/pitch);
   if(gy<1||gy>=D-1||gx<1||gx>=D-1)continue;
   const index=gx+gy*D;
   const cast=sun[index];
   if(cast>DARK){
    rgb[O]=23;rgb[O+1]=24;rgb[O+2]=20;
    rgb[O+3]=cast<(man?.38:1.22)?134:91;
   }
  }
 }
 // Signed depth discontinuities give thin dark seams and warm chamfers without
 // painting black borders around every polygon. Preserve full-bright markings.
 const neighbors=[-1,-W,1,W];
 for(let p=0;p<len;p++){
  const O=p*4;
  if(sz[p]<=DARK){
   if(p<W||p>=(H-1)*W||p%W===0||p%W===W-1)continue;
   let sides=0;
   for(const off of neighbors)if(sz[p+off]>DARK)sides++;
   if(sides){
    rgb[O]=16;rgb[O+1]=23;rgb[O+2]=26;
    rgb[O+3]=max(rgb[O+3],(card?136:(man?115:119))+min(2,sides-1)*32)
   }
   continue;
  }
  if(kind[p])continue;
  let dark=0,light=0;
  for(let j=0;j<4;j++){
   const d=sz[p+neighbors[j]]-sz[p];
   if(d>(man?.11:.21))dark+=.135;
   else if(d<-(man?.09:.18)&&j<2)light+=.103;
   else if(d<-.14 && j>=2)dark+=.055;
  }
  let c=1-min(.34,dark)+light;
  const shine=light>0&&dark<.135?(card?16:11)*light/.103:0;
  rgb[O]=palette(rgb[O]*c+shine);rgb[O+1]=palette(rgb[O+1]*c+shine);rgb[O+2]=palette(rgb[O+2]*c+shine*.85);
 }
 return {width:W,height:H,data:rgb}
}
function ceilThreshold(samples,man,card){return Math.ceil(samples*(card?.31:(man?.24:.29)))}
module.exports={render}
