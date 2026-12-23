#version 450 core
// Takes the place of the declarations at the top of umum.glsl, which are for a web page. The other files
// are copies of the prototype, byte for byte: what this app does differently stands here, in foot.glsl or in art.rs.
layout(set=0,binding=0,std140) uniform Work { vec4 kView, kGround, kMain, kLight, uWords; vec4 uCells[4]; vec4 kSet[3]; };
layout(set=0,binding=1) uniform sampler kSmooth;
layout(set=0,binding=2) uniform sampler kPoint;
layout(set=0,binding=3) uniform texture2D kSim;
layout(set=0,binding=4) uniform texture2D kArt;
layout(set=0,binding=5) uniform texture2D kFar;
layout(set=0,binding=6) uniform texture2D kGrain;
layout(location=0) out vec4 o;
#define uRes kView.xy
#define uT kView.z
#define uHasWords kView.w
#define uA kGround.xyz
#define uSeed kGround.w
#define uB kMain.xyz
#define uC kLight.xyz
#define uSim sampler2D(kSim,kSmooth)
#define uArt sampler2D(kArt,kSmooth)
#define uFar sampler2D(kFar,kSmooth)
#define uGrain sampler2D(kGrain,kPoint)
float uP[10];
// A web page counts from the bottom up, wgpu from the top down.
vec4 kAt;
#define gl_FragCoord kAt
#define main work
