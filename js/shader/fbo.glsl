uniform float time;
uniform float progress;
uniform sampler2D tDiffuse;
uniform sampler2D tPrev;
uniform sampler2D tRepelMap;  // Repellent/attraction map: black=repel, grey=neutral, white=attract
uniform float repelStrength;   // How strong the repel/attract force is
uniform float edgeStrength;    // How strong the edge darkening effect is (0-2, default 1)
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

// Two-tone ink color palette
// Dense: Black → Saturated green (hue 120) → Moderate mint (hue 155) → White
vec3 inkBlack = vec3(0.01, 0.01, 0.01);       // Near black
vec3 inkGreen = vec3(0.08, 0.32, 0.13);       // 50% saturation green (hue 130)
vec3 inkMint = vec3(0.25, 0.50, 0.40);        // Moderate mint (hue ~155)
vec3 inkLightMint = vec3(0.55, 0.75, 0.65);   // Light mint
vec3 inkWhite = vec3(1.0, 1.0, 1.0);          // white - disappear

// Map intensity to two-tone ink color gradient
vec3 getInkColor(float intensity) {
    // intensity: 1.0 = dense, 0.0 = white/gone
    if (intensity > 0.92) {
        // Black to saturated green (very close to dense)
        float t = (intensity - 0.92) / 0.08;
        return mix(inkGreen, inkBlack, t);
    } else if (intensity > 0.85) {
        // Green to mint (very short saturated band ~0.07)
        float t = (intensity - 0.85) / 0.07;
        return mix(inkMint, inkGreen, t);
    } else if (intensity > 0.3) {
        // Mint to light mint (longer spread)
        float t = (intensity - 0.3) / 0.55;
        return mix(inkLightMint, inkMint, t);
    } else {
        // Light mint to white
        float t = intensity / 0.3;
        return mix(inkWhite, inkLightMint, t);
    }
}

void main()	{
	vec4 color = texture2D(tDiffuse, vUv); // mouse movement
	vec4 prev = texture2D(tPrev, vUv); // prev frame

	vec2 aspect = vec2(resolution.y/resolution.x, 1.);

	// Animated turbulent noise for organic ink bleeding
	float baseDisp = 0.008;  // Reduced for slower per-frame spread
	float secondDisp = 0.005;
	
	// Primary displacement with noise - slower time multipliers for gentler spread
	vec2 disp = fbm(vUv * 18.0 + time * 0.012, 4) * aspect * baseDisp;
	disp += vec2(
		fbm(vUv * 28.0 + vec2(time * 0.018, 0.0), 3),
		fbm(vUv * 28.0 + vec2(0.0, time * 0.018), 3)
	) * aspect * secondDisp;
	
	// === REPELLENT/ATTRACTION MAP ===
	// Sample the repel map: 0 = black (repel), 0.5 = grey (neutral), 1 = white (attract)
	float repelHere = texture2D(tRepelMap, vUv).r;
	
	// Calculate gradient of repel map (points from black toward white = toward attraction)
	float repelGradStep = 0.01;
	float repelLeft = texture2D(tRepelMap, vUv - vec2(repelGradStep, 0.0)).r;
	float repelRight = texture2D(tRepelMap, vUv + vec2(repelGradStep, 0.0)).r;
	float repelDown = texture2D(tRepelMap, vUv - vec2(0.0, repelGradStep)).r;
	float repelUp = texture2D(tRepelMap, vUv + vec2(0.0, repelGradStep)).r;
	
	// Gradient points toward white (attraction), away from black (repulsion)
	vec2 repelGradient = vec2(repelRight - repelLeft, repelUp - repelDown);
	
	// === EDGE DETECTION ===
	// The magnitude of the gradient tells us how sharp the transition is
	// High gradient = edge zone where watercolor hard edges form
	float edgeGradientMag = length(repelGradient);
	
	// Normalize to 0-1 range (gradient typically 0-0.5 for sharp edges)
	// Sharp transitions in the map create values close to 1
	float edgeFactor = clamp(edgeGradientMag * 5.0, 0.0, 1.0);
	
	// Smooth the edge factor with a curve for more natural falloff
	edgeFactor = smoothstep(0.1, 0.8, edgeFactor);
	
	// Convert map value to force multiplier: 
	// black (0) = -1 (repel), grey (0.5) = 0 (neutral), white (1) = +1 (attract)
	float repelForce = (repelHere - 0.5) * 2.0;
	
	// Add gradient-based force to displacement
	// Positive repelStrength: ink flows toward white areas
	// The gradient naturally points toward higher values (white/attraction)
	vec2 repelDisp = repelGradient * repelStrength * aspect * 0.02;
	disp += repelDisp;
	
	// Scale down displacement in repellent (black) areas - creates harder barrier
	// repelHere: 0=black, 0.5=grey, 1=white
	// We want: black=reduced spread, grey=normal, white=enhanced spread
	float spreadMultiplier = 0.3 + repelHere * 1.4; // Range: 0.3 (black) to 1.7 (white)
	
	// === EDGE BARRIER ===
	// At edges, dramatically reduce spread - ink accumulates instead of passing through
	// This creates the hard line effect
	float edgeBarrier = 1.0 - edgeFactor * 0.95; // At full edge: only 5% spread
	spreadMultiplier *= edgeBarrier;
	
	disp *= spreadMultiplier;
	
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

	// Helper function to get intensity from color
	#define GET_INTENSITY(c) (1.0 - (c.r + c.g + c.b) / 3.0)
	
	// Sample neighbor intensities directly for spreading
	float i0 = GET_INTENSITY(texture2D(tPrev, vUv));
	float i1 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(dispR.x, 0.0)));
	float i2 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(-dispL.x, 0.0)));
	float i3 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(0.0, dispU.y)));
	float i4 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(0.0, -dispD.y)));
	
	// Diagonal samples
	float diagScale = 0.707;
	vec2 dispDiag1 = disp * diagScale * (0.7 + n1 * 0.6);
	vec2 dispDiag2 = disp * diagScale * (0.7 + n2 * 0.6);
	vec2 dispDiag3 = disp * diagScale * (0.7 + n3 * 0.6);
	vec2 dispDiag4 = disp * diagScale * (0.7 + n4 * 0.6);
	
	float i5 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(dispDiag1.x, dispDiag1.y)));
	float i6 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(-dispDiag2.x, dispDiag2.y)));
	float i7 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(dispDiag3.x, -dispDiag3.y)));
	float i8 = GET_INTENSITY(texture2D(tPrev, vUv + vec2(-dispDiag4.x, -dispDiag4.y)));
	
	// Spread: take maximum intensity from neighbors (darker spreads)
	float floodIntensity = max(max(max(i0, i1), max(i2, i3)), max(max(i4, i5), max(max(i6, i7), i8)));
	
	// Previous frame intensity
	float prevIntensity = GET_INTENSITY(prev);
	
	// Spread using max intensity with slight reduction
	float spreadIntensity = floodIntensity * (1.0 - 0.007);
	
	// Blend spread with previous
	float waterIntensity = mix(prevIntensity, spreadIntensity, 0.75);
	
	// Add new ink where brush is drawing
	float newIntensity = max(waterIntensity, color.r);
	
	// === EDGE DARKENING (Cauliflower Edge Effect) ===
	// At edges where ink has accumulated, darken the intensity
	// This simulates pigment migration to the boundary as water evaporates
	
	// Only apply edge darkening when ink is ARRIVING at the edge (new flow)
	// Not when ink is just sitting there - otherwise it accumulates forever
	float incomingInk = max(0.0, spreadIntensity - prevIntensity);
	
	// Check if ink is approaching from the "wet" side (white side of the map)
	// We want darkening on the wet side of the boundary, not the dry side
	float isWetSide = smoothstep(0.3, 0.7, repelHere); // 1 on white side, 0 on black side
	
	// Edge darkening only happens when new ink arrives at an edge
	float edgeArrival = incomingInk * edgeFactor * isWetSide;
	
	// Boost intensity at edges (darken the ink) - only for arriving ink
	float edgeDarkening = edgeArrival * edgeStrength * 1.5;
	newIntensity = min(1.0, newIntensity + edgeDarkening);
	
	// Output grayscale base to preserve intensity in feedback loop
	float grayValue = 1.0 - newIntensity;
	vec3 finalColor = vec3(grayValue);
	
	// Apply color tint more strongly where there's ink
	// Use ink color but adjust to match target intensity
	vec3 tintColor = getInkColor(newIntensity);
	
	// Calculate what the tint color's intensity is
	float tintIntensity = 1.0 - (tintColor.r + tintColor.g + tintColor.b) / 3.0;
	
	// Normalize the tint color to match the target grayscale intensity
	// This preserves spreading while showing saturated color
	vec3 normalizedTint = tintColor * (grayValue / max(1.0 - tintIntensity, 0.01));
	normalizedTint = clamp(normalizedTint, vec3(0.0), vec3(1.0));
	
	// Blend toward the normalized tint color
	float tintAmount = 0.7; // Strong tint for visible color
	finalColor = mix(finalColor, normalizedTint, tintAmount * newIntensity);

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
	// Boost contrast to make pattern more noticeable
	inkNoise = clamp((inkNoise - 0.5) * 1.8 + 0.5, 0.0, 1.0);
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