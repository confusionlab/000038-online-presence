uniform float time;
uniform float progress;
uniform sampler2D tDiffuse;
uniform sampler2D tPrev;
uniform vec4 resolution;
varying vec2 vUv;
varying vec3 vPosition;
float PI = 3.141592653589793238;

// Fractal noise from https://github.com/yiwenl/glsl-fbm
// Modified signature to accept num octaves as an optional 2nd parameter



float rand(vec2 n) {
    return fract(sin(dot(n, vec2(12.9898, 4.1414))) * 43758.5453);
}
float noise(vec2 p) {
    vec2 ip = floor(p);
    vec2 u = fract(p);
    u = u*u*(3.0-2.0*u);
    float res = mix(
    mix(rand(ip), rand(ip+vec2(1.0, 0.0)), u.x), mix(rand(ip+vec2(0.0, 1.0)), rand(ip+vec2(1.0, 1.0)), u.x), u.y);
    return res*res;
}
float fbm(vec2 x, int numOctaves) {
    float v = 0.0;
    float a = 0.5;
    vec2 shift = vec2(100);
    // Rotate to reduce axial bias
    
    mat2 rot = mat2(cos(0.5), sin(0.5), -sin(0.5), cos(0.50));
    for (int i = 0; i < numOctaves; ++i) {
        v += a * noise(x);
        x = rot * x * 2.0 + shift;
        a *= 0.5;
    }
    return v;
}

float blendDarken(float base, float blend) {
    return min(blend, base);
}
vec3 blendDarken(vec3 base, vec3 blend) {
    return vec3(blendDarken(base.r, blend.r), blendDarken(base.g, blend.g), blendDarken(base.b, blend.b));
}
vec3 blendDarken(vec3 base, vec3 blend, float opacity) {
    return (blendDarken(base, blend) * opacity + base * (1.0 - opacity));
}

float hue2rgb(float f1, float f2, float hue) {
    if (hue < 0.0)
    hue += 1.0;
    else if (hue > 1.0)
    hue -= 1.0;
    float res;
    if ((6.0 * hue) < 1.0)
    res = f1 + (f2 - f1) * 6.0 * hue;
    else if ((2.0 * hue) < 1.0)
    res = f2;
    else if ((3.0 * hue) < 2.0)
    res = f1 + (f2 - f1) * ((2.0 / 3.0) - hue) * 6.0;
    else
    res = f1;
    return res;
}
vec3 hsl2rgb(vec3 hsl) {
    vec3 rgb;
    if (hsl.y == 0.0) {
        rgb = vec3(hsl.z); // Luminance
    }
    else {
        float f2;
        if (hsl.z < 0.5)
        f2 = hsl.z * (1.0 + hsl.y);
        else
        f2 = hsl.z + hsl.y - hsl.y * hsl.z;
        float f1 = 2.0 * hsl.z - f2;
        rgb.r = hue2rgb(f1, f2, hsl.x + (1.0/3.0));
        rgb.g = hue2rgb(f1, f2, hsl.x);
        rgb.b = hue2rgb(f1, f2, hsl.x - (1.0/3.0));
    }
    return rgb;
}
vec3 hsl2rgb(float h, float s, float l) {
    return hsl2rgb(vec3(h, s, l));
}


vec3 bgColor = vec3(1.,1.,1.);

// Ink color palette - from dense to thin
vec3 inkDense = vec3(0.02, 0.027, 0.012);    // darker to compensate for blending
vec3 inkMedium = vec3(0.361, 0.404, 0.388);  // #5C6763 - bleeding
vec3 inkThin = vec3(0.694, 0.733, 0.749);    // #B1BBBF - thin ink
vec3 inkWhite = vec3(1.0, 1.0, 1.0);         // white - disappear

// Map intensity to ink color gradient
vec3 getInkColor(float intensity) {
    // intensity: 1.0 = dense, 0.0 = white/gone
    if (intensity > 0.66) {
        // Dense to medium
        float t = (intensity - 0.66) / 0.34;
        return mix(inkMedium, inkDense, t);
    } else if (intensity > 0.33) {
        // Medium to thin
        float t = (intensity - 0.33) / 0.33;
        return mix(inkThin, inkMedium, t);
    } else {
        // Thin to white
        float t = intensity / 0.33;
        return mix(inkWhite, inkThin, t);
    }
}

void main()	{
	// vec2 newUV = (vUv - vec2(0.5))*resolution.zw + vec2(0.5);
	vec4 color = texture2D(tDiffuse, vUv); // mouse movement
	vec4 prev = texture2D(tPrev, vUv); // prev frame

	vec2 aspect = vec2(1., resolution.y/resolution.x);

	// Animated turbulent noise for organic ink bleeding
	float turbulence = fbm(vUv * 30.0 + time * 0.1, 5);
	vec2 disp = fbm(vUv * 22.0 + time * 0.05, 4) * aspect * 0.012;
	disp += vec2(
		fbm(vUv * 35.0 + vec2(time * 0.08, 0.0), 3),
		fbm(vUv * 35.0 + vec2(0.0, time * 0.08), 3)
	) * aspect * 0.006;

	vec4 texel = texture2D(tPrev, vUv);
	vec4 texel2 = texture2D(tPrev, vec2(vUv.x + disp.x, vUv.y));
	vec4 texel3 = texture2D(tPrev, vec2(vUv.x - disp.x, vUv.y));
	vec4 texel4 = texture2D(tPrev, vec2(vUv.x, vUv.y + disp.y));
	vec4 texel5 = texture2D(tPrev, vec2(vUv.x, vUv.y - disp.y));
	// Extra diagonal samples for more organic bleeding
	vec4 texel6 = texture2D(tPrev, vUv + disp * 0.7);
	vec4 texel7 = texture2D(tPrev, vUv - disp * 0.7);
	vec3 floodcolor = texel.rgb;
	floodcolor = blendDarken(floodcolor, texel2.rgb);
	floodcolor = blendDarken(floodcolor, texel3.rgb);
	floodcolor = blendDarken(floodcolor, texel4.rgb);
	floodcolor = blendDarken(floodcolor, texel5.rgb);
	floodcolor = blendDarken(floodcolor, texel6.rgb);
	floodcolor = blendDarken(floodcolor, texel7.rgb);


	// Use ink color based on input intensity
	vec3 inkColor = getInkColor(color.r);
	vec3 lcolor = mix(vec3(1.), inkColor, color.r);






	vec3 waterColor = blendDarken(prev.rgb, floodcolor*(1.+0.02), 0.7);

	vec3 finalColor = blendDarken(waterColor, lcolor, 1.);


	gl_FragColor = texel3;
	// gl_FragColor = vec4(disp,0.,1.);
	gl_FragColor = vec4(waterColor,1.);
	gl_FragColor = vec4(color.rgb,1.);
	gl_FragColor = vec4(inkColor.rgb,1.);
	gl_FragColor = vec4(lcolor.rgb,1.);
	gl_FragColor = vec4(finalColor.rgb,1.);



	gl_FragColor = vec4(
		
			min(bgColor, finalColor*(1. + 0.015) + 0.002)
		,1.);
}