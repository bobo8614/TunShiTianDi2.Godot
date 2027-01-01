// 与 HdProjection 共用同一投影。坐标是可见画布内的原图像素，不含地图偏移。
uniform vec4 lens = vec4(1.0, 1.0, 0.0, 1.0);
uniform vec2 view_size = vec2(256.0, 240.0);

float depth_scale(float y) {
	return 1.0 / (1.0 - lens.z * (y / view_size.y - 0.5));
}

vec2 view_center() {
	return view_size * vec2(0.5, 0.5 - 0.25 * lens.z);
}

vec2 projected_point(vec2 point) {
	return view_center() + (point - 0.5 * view_size) * lens.xy * depth_scale(point.y);
}

vec2 ground_at(vec2 pixel) {
	vec2 q = (pixel - view_center()) / view_size;
	float y = q.y / (lens.y + lens.z * q.y);
	return view_size * (0.5 + vec2(q.x * (1.0 - lens.z * y) / lens.x, y));
}

// 地面与景深按同一坐标查询房间边界，不以画面的黑色描边判断室内外。
uniform sampler2D grid : filter_nearest, repeat_disable;
uniform bool finite_map=false;
uniform sampler2D map_rim : filter_nearest, repeat_disable;
uniform bool show_rim=false;
uniform bool repeat_rim_edges=false;
uniform float pixel_scale;
uniform vec2 pixel_origin;
uniform vec2 focus;

vec2 view_delta(vec2 uv,vec2 pixel){
 if(pixel_scale>0.)return (pixel-pixel_origin)/pixel_scale;
 return (uv-vec2(.5,.57))*view_size;
}

vec2 map_floor(vec2 r){
 if(lens.z==0.)return focus+r;
 return focus+ground_at(r+view_center())-view_size*.5;
}

ivec3 cell(vec2 p){
 ivec2 k=ivec2(floor(p/16.));
 ivec2 size=textureSize(grid,0);
 if(show_rim && repeat_rim_edges){
  // 兵粮洞窟北面是 $18E1，南面是 $18CF。宽屏两侧只延续本侧的原卡外页。
  if(k.x<0)k.x=k.x&15;
  else if(k.x>=size.x)k.x=size.x-16+((k.x-size.x)&15);
  if(k.y>=size.y)k.y=size.y+(k.y-size.y)%15;
 }else if(show_rim && !finite_map && k.y>=size.y){
  // 露天山道南侧邻屏属于另一段路。沿用末两行，避免在崖底画出天空和梯子。
  k.y=size.y-2+((k.y-size.y)&1);
 }
 if(any(lessThan(k,ivec2(0)))||any(greaterThanEqual(k,size))){
  if(!show_rim)return ivec3(-1,15,0);
  // 一屏 16×15 格。超宽画面延续最外两行/列的交错纹理，避免复制整屏入口。
  ivec2 limit=textureSize(map_rim,0)-1;
  ivec2 q=k+ivec2(16,15);
  ivec2 edge=clamp(q,ivec2(0),limit);
  ivec2 uv=edge+sign(limit-2*edge)*(abs(q-edge)&ivec2(1));
  ivec3 rim=ivec3(round(texelFetch(map_rim,uv,0).rgb*255.));
  return rim.x==8?ivec3(-1,15,0):rim;
 }
 return ivec3(round(texelFetch(grid,k,0).rgb*255.));
}
