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
	vec4 color = texture2D(tDiffuse, vUv); // mouse movement
	vec4 prev = texture2D(tPrev, vUv); // prev frame

	vec2 aspect = vec2(1., resolution.y/resolution.x);

	// Animated turbulent noise for organic ink bleeding
	float baseDisp = 0.008;  // Reduced for slower per-frame spread
	float secondDisp = 0.005;
	
	// Primary displacement with noise - slower time multipliers for gentler spread
	vec2 disp = fbm(vUv * 18.0 + time * 0.012, 4) * aspect * baseDisp;
	disp += vec2(
		fbm(vUv * 28.0 + vec2(time * 0.018, 0.0), 3),
		fbm(vUv * 28.0 + vec2(0.0, time * 0.018), 3)
	) * aspect * secondDisp;
	
	// Per-sample noise variation to break up banding - slower animation
	float n1 = fbm(vUv * 45.0 + time * 0.035, 2);
	float n2 = fbm(vUv * 52.0 - time * 0.028, 2);
	float n3 = fbm(vUv * 38.0 + time * 0.042, 2);
	float n4 = fbm(vUv * 61.0 - time * 0.032, 2);
	
	// Varied displacement per direction to prevent stripe artifacts
	vec2 dispR = disp * (0.8 + n1 * 0.5);
	vec2 dispL = disp * (0.8 + n2 * 0.5);
	vec2 dispU = disp * (0.8 + n3 * 0.5);
	vec2 dispD = disp * (0.8 + n4 * 0.5);

	// Cardinal direction samples
	vec4 texel = texture2D(tPrev, vUv);
	vec4 texel2 = texture2D(tPrev, vUv + vec2(dispR.x, 0.0));
	vec4 texel3 = texture2D(tPrev, vUv + vec2(-dispL.x, 0.0));
	vec4 texel4 = texture2D(tPrev, vUv + vec2(0.0, dispU.y));
	vec4 texel5 = texture2D(tPrev, vUv + vec2(0.0, -dispD.y));
	
	// Diagonal samples to break up banding and spread more organically
	float diagScale = 0.707; // 1/sqrt(2)
	vec2 dispDiag1 = disp * diagScale * (0.7 + n1 * 0.6);
	vec2 dispDiag2 = disp * diagScale * (0.7 + n2 * 0.6);
	vec2 dispDiag3 = disp * diagScale * (0.7 + n3 * 0.6);
	vec2 dispDiag4 = disp * diagScale * (0.7 + n4 * 0.6);
	
	vec4 texel6 = texture2D(tPrev, vUv + vec2(dispDiag1.x, dispDiag1.y));
	vec4 texel7 = texture2D(tPrev, vUv + vec2(-dispDiag2.x, dispDiag2.y));
	vec4 texel8 = texture2D(tPrev, vUv + vec2(dispDiag3.x, -dispDiag3.y));
	vec4 texel9 = texture2D(tPrev, vUv + vec2(-dispDiag4.x, -dispDiag4.y));
	
	// Blend all samples with darken
	vec3 floodcolor = texel.rgb;
	floodcolor = blendDarken(floodcolor, texel2.rgb);
	floodcolor = blendDarken(floodcolor, texel3.rgb);
	floodcolor = blendDarken(floodcolor, texel4.rgb);
	floodcolor = blendDarken(floodcolor, texel5.rgb);
	floodcolor = blendDarken(floodcolor, texel6.rgb);
	floodcolor = blendDarken(floodcolor, texel7.rgb);
	floodcolor = blendDarken(floodcolor, texel8.rgb);
	floodcolor = blendDarken(floodcolor, texel9.rgb);

	// Use ink color based on input intensity
	vec3 inkColor = getInkColor(color.r);
	vec3 lcolor = mix(vec3(1.), inkColor, color.r);

	// Blend with previous - lower opacity = faster ink dissipation
	vec3 waterColor = blendDarken(prev.rgb, floodcolor * (1.0 + 0.007), 0.75);

	vec3 finalColor = blendDarken(waterColor, lcolor, 1.);

	// Calculate ink gradient for pushing noise - sample neighboring darkness
	float inkHere = 1.0 - (prev.r + prev.g + prev.b) / 3.0;
	vec2 gradStep = aspect * 0.008;
	float inkLeft = 1.0 - (texture2D(tPrev, vUv - vec2(gradStep.x, 0.0)).r + texture2D(tPrev, vUv - vec2(gradStep.x, 0.0)).g + texture2D(tPrev, vUv - vec2(gradStep.x, 0.0)).b) / 3.0;
	float inkRight = 1.0 - (texture2D(tPrev, vUv + vec2(gradStep.x, 0.0)).r + texture2D(tPrev, vUv + vec2(gradStep.x, 0.0)).g + texture2D(tPrev, vUv + vec2(gradStep.x, 0.0)).b) / 3.0;
	float inkDown = 1.0 - (texture2D(tPrev, vUv - vec2(0.0, gradStep.y)).r + texture2D(tPrev, vUv - vec2(0.0, gradStep.y)).g + texture2D(tPrev, vUv - vec2(0.0, gradStep.y)).b) / 3.0;
	float inkUp = 1.0 - (texture2D(tPrev, vUv + vec2(0.0, gradStep.y)).r + texture2D(tPrev, vUv + vec2(0.0, gradStep.y)).g + texture2D(tPrev, vUv + vec2(0.0, gradStep.y)).b) / 3.0;
	
	// Gradient points from low ink to high ink - we push noise in this direction
	vec2 inkGradient = vec2(inkRight - inkLeft, inkUp - inkDown);
	
	// Also add distortion where new ink is being drawn (cursor position)
	vec2 noiseDistort = inkGradient * 2.5 + color.r * 0.3 * normalize(inkGradient + vec2(0.001));
	
	// Turbulent noise - coordinates are pushed by ink presence and cursor
	// Time-based evolution creates slowly morphing pattern
	vec2 noiseUV = vUv * 40.0 + noiseDistort;
	noiseUV += vec2(time * 0.015, time * 0.012); // Slow drift
	float inkNoise = fbm(noiseUV + sin(time * 0.02) * 0.5, 5);
	// Blend two noise patterns at different phases for smoother evolution
	float inkNoise2 = fbm(noiseUV * 1.1 + cos(time * 0.018) * 0.4 + vec2(50.0), 4);
	inkNoise = mix(inkNoise, inkNoise2, 0.5 + 0.5 * sin(time * 0.025));
	float inkPresence = 1.0 - (finalColor.r + finalColor.g + finalColor.b) / 3.0;
	// Add slight random lightening based on noise and ink presence
	vec3 noisyFinal = finalColor + inkNoise * inkPresence * 0.06;
	
	// Fade to white - this is what actually removes the ink over time
	// Using noise-based dithering to prevent banding
	float ditherNoise = rand(vUv * 1000.0 + time) * 0.001;
	float fadeRate = 0.005 + ditherNoise; // ~3x slower than original 0.015
	float fadeAdd = 0.0007 + ditherNoise * 0.3; // ~3x slower than original 0.002

	gl_FragColor = vec4(
			min(bgColor, noisyFinal * (1.0 + fadeRate) + fadeAdd)
		,1.);
}