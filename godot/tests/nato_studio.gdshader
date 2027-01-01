shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
uniform vec3 drive;
uniform vec3 tint;
uniform float travel;
varying flat float material;
varying vec3 part;
mat2 rot(float a){
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}
void vertex(){
	float code=round(COLOR.a*255.);
	material=mod(code,8.);
	part=VERTEX;
	if(code>=88.){
		VERTEX.xy=rot(-travel*UV2.x)*(VERTEX.xy-UV)+UV;
	}else if(code>=64.){
		vec2 bearing=code>=80.?vec2(-.076,1.016):(code>=72.?vec2(1.129,.49):vec2(1.446,.586));
		VERTEX.x-=drive.y;
		VERTEX.xy=rot(drive.z)*(VERTEX.xy-bearing)+bearing;
	}else if(code>=56.){
		VERTEX.x-=drive.y;
	}else if(code>=32.){
		float x=code>=48.?-1.57:(code>=40.?0.:-1.27);
		VERTEX.xz=rot(drive.x*1.12)*(VERTEX.xz-vec2(x,0.))+vec2(x,0.);
	}else if(code>=24.){
		VERTEX.xy=rot(-drive.x*14.)*(VERTEX.xy-vec2(-10.19,3.12))+vec2(-10.19,3.12);
	}else if(code>=16.){
		VERTEX.xz=rot(-drive.x*4.86)*VERTEX.xz;
	}else if(code>=8.){
		VERTEX.x-=drive.y;
	}
}
void fragment(){
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(n,VIEW)<0.)n=-n;
	NORMAL=n;
	vec3 world_n=mat3(INV_VIEW_MATRIX)*n;
	vec3 c=COLOR.rgb;
	float glass=material==4.?1.:0.;
	if(material==1.||material==5.){
		float brush=sin(part.x*2.4+part.z*.7+2.)+.7*sin(part.z*4.3+part.y*5.5+sin(part.x*5.))+sin(part.y*2.3-part.x*.6);
		c*=tint*(brush>1.18?.85:(brush<-.85?1.09:1.));
	}
	if(material==2.)c=vec3(.23,.763,.849);
	float rim=pow(1.-max(dot(VIEW,n),0.),3.);
	c+=vec3(.038,.109,.155)*glass;
	c=mix(c,vec3(.60,.8,.86),glass*(.09+.22*smoothstep(.1,.78,world_n.y)));
	c+=rim*(.055+glass*.31)*vec3(.57,.88,1.);
	c+=max(0.,world_n.y)*vec3(.05,.053,.056);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
	EMISSION=ALBEDO*(vec3(.47,.5,.55)+world_n.y*.095);
}
void light(){
	float warm=clamp(dot(NORMAL,LIGHT),0.,1.);
	float glint=pow(max(0.,dot(NORMAL,normalize(VIEW+LIGHT))),material==4.?35.:17.);
	DIFFUSE_LIGHT+=ALBEDO*vec3(.86,.81,.708)*warm*ATTENUATION;
	SPECULAR_LIGHT+=vec3(.85,.96,.99)*glint*(material==4.?.43:.052)*ATTENUATION;
}
