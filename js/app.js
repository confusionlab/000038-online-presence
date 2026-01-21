import * as THREE from "three";
import {REVISION} from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { DRACOLoader } from 'three/examples/jsm/loaders/DRACOLoader.js'
import fragment from "./shader/fragment.glsl";
import fragmentFBO from "./shader/fbo.glsl";
import vertex from "./shader/vertex.glsl";
import GUI from 'lil-gui'; 
import gsap from "gsap";

import t from '../ball.png?url'
import stampImage from '../public/stamp.png?url'
import introVideo from '../public/intro.webm?url'
import mapImage from '../public/map.png?url'
import paperTexture from '../public/PaperTextureSeamless.jpeg?url'
export default class Sketch {
  constructor(options) {
    this.scene = new THREE.Scene();

    this.container = options.dom;
    this.width = this.container.offsetWidth;
    this.height = this.container.offsetHeight;
    this.renderer = new THREE.WebGLRenderer({
      antialias: true,
      alpha: false
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2))
    this.renderer.setSize(this.width, this.height);
    // this.renderer.setClearColor(0xeeeeee, 1); 

    this.container.appendChild(this.renderer.domElement);

    this.camera = new THREE.PerspectiveCamera(
      70,
      this.width / this.height,
      0.01,
      1000
    );

    // let frustumSize = 10;
    // let aspect = this.width / this.height;
    // this.camera = new THREE.OrthographicCamera( frustumSize * aspect / - 2, frustumSize * aspect / 2, frustumSize / 2, frustumSize / - 2, -1000, 1000 );
    this.camera.position.set(0, 0, 2);
    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.time = 0;

    const THREE_PATH = `https://unpkg.com/three@0.${REVISION}.x`
    this.dracoLoader = new DRACOLoader( new THREE.LoadingManager() ).setDecoderPath( `${THREE_PATH}/examples/jsm/libs/draco/gltf/` );
    this.gltfLoader = new GLTFLoader();
    this.gltfLoader.setDRACOLoader(this.dracoLoader);

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();
    this.pointerPos = new THREE.Vector3();

    this.whiteTarget = new THREE.WebGLRenderTarget(this.width, this.height);
    this.whiteScene = new THREE.Scene();
    this.whitebg = new THREE.Mesh(
      new THREE.PlaneGeometry(100, 100), 
      new THREE.MeshBasicMaterial({color: 0xffffff})
    )
    this.whiteScene.add(this.whitebg)
    this.whitebg.position.z = -1;

    this.box = new THREE.Mesh(
      new THREE.BoxGeometry(0.3, 0.3, 0.3),
      new THREE.MeshBasicMaterial({color: 0x00ff00})
    )
    // this.whiteScene.add(this.box)

    // Stamp system
    this.stamps = [];
    this.stampTexture = null;
    this.stampSize = 1.5; // Size of the stamp in world units (2.5x of original 0.4)

    // Ink is disabled until logo is clicked
    this.inkEnabled = false;
    this.logoElement = null;

    // Repellent/Attraction map system
    // Black = repel ink, Grey = neutral, White = attract ink
    this.repelMapTexture = null;
    this.repelStrength = 1.0; // How strong the repel/attract effect is
    this.edgeStrength = 1.0;  // How strong the edge darkening effect is (cauliflower edges)
    this.mapInfluence = 0.0;  // Animated influence of the map (0-1)

    this.isPlaying = true;
    this.setupPipeline()
    this.loadStamp(); // Load the stamp texture
    this.loadRepelMap(mapImage); // Load the repellent/attraction map
    this.loadLogo(); // Load and display the logo
    this.mouseEvents()
    this.addObjects();
    this.resize();
    this.render();
    this.setupResize();
    // this.setUpSettings();
  }

  // Load and display the intro video at center as HTML overlay
  loadLogo() {
    // Calculate the screen size to match the stamp's world size
    // Camera FOV is 70 degrees, positioned at z=2, stamp at z=0
    const fov = 70 * Math.PI / 180;
    const distance = 2; // Camera z position
    const visibleHeight = 2 * Math.tan(fov / 2) * distance;
    
    // Convert world units to pixels - 2x size
    const logoScreenHeight = (this.stampSize / visibleHeight) * this.height * 1.1;
    const logoScreenWidth = (this.stampSize / visibleHeight) * this.height * 1.1; // Keep square like stamp
    
    // Create HTML video element for the intro
    this.logoElement = document.createElement('video');
    this.logoElement.src = introVideo;
    this.logoElement.muted = true; // Muted to allow autoplay
    this.logoElement.playsInline = true;
    this.logoElement.loop = false; // Play once only
    this.logoElement.style.cssText = `
      position: absolute;
      top: 50%;
      left: 50%;
      transform: translate(-50%, -50%);
      width: ${logoScreenWidth}px;
      height: ${logoScreenHeight}px;
      object-fit: contain;
      cursor: none;
      pointer-events: auto;
      z-index: 100;
      mix-blend-mode: multiply;
    `;
    
    // Play video once loaded, pause at end
    this.logoElement.addEventListener('loadeddata', () => {
      this.logoElement.play();
    });
    
    // Track when video has finished
    this.videoFinished = false;
    
    // Pause when video ends (stays on last frame) and enable clicking
    this.logoElement.addEventListener('ended', () => {
      this.logoElement.pause();
      this.videoFinished = true;
      // Enable click handler after video finishes
      this.setupLogoClickHandler();
      console.log('Video finished - click enabled');
      
      // Create "click" hint text at bottom right of video after 1 second
      setTimeout(() => {
        this.clickHint = document.createElement('div');
        this.clickHint.textContent = 'click';
        this.clickHint.style.cssText = `
          position: absolute;
          top: 50%;
          left: 50%;
          transform: translate(calc(-50% + ${logoScreenWidth * (0.66 - 0.5)}px), calc(-50% + ${logoScreenHeight * (0.88 - 0.5)}px));
          font-family: 'SpaceMono', monospace;
          font-size: 10px;
          color: #2a2a2a;
          pointer-events: none;
          z-index: 101;
          opacity: 0;
          transition: opacity 1.0s ease;
        `;
        this.container.appendChild(this.clickHint);
        
        // Trigger fade in after browser computes initial styles
        requestAnimationFrame(() => {
          requestAnimationFrame(() => {
            if (this.clickHint) {
              this.clickHint.style.opacity = '1';
            }
          });
        });
      }, 1000);
    });
    
    this.container.appendChild(this.logoElement);
    console.log('Intro video loaded and displayed');
    
    // Add paper texture overlay on top of everything
    this.addPaperOverlay();
  }
  
  // Add paper texture overlay on top of everything
  addPaperOverlay() {
    this.paperOverlay = document.createElement('div');
    this.paperOverlay.style.cssText = `
      position: absolute;
      top: 0;
      left: 0;
      width: 100%;
      height: 100%;
      background-image: url(${paperTexture});
      background-repeat: repeat;
      background-size: contain;
      pointer-events: none;
      z-index: 1000;
      mix-blend-mode: multiply;
      opacity: 0.5;
    `;
    this.container.appendChild(this.paperOverlay);
  }

  // Load a stamp from PNG or SVG
  // The image should have WHITE areas where you want ink, and BLACK/transparent where you don't
  loadStamp(url) {
    const textureLoader = new THREE.TextureLoader();
    
    // Default to stamp.png
    const stampUrl = url || stampImage;
    
    textureLoader.load(stampUrl, (texture) => {
      this.stampTexture = texture;
      this.stampTexture.minFilter = THREE.LinearFilter;
      this.stampTexture.magFilter = THREE.LinearFilter;
      console.log('Stamp loaded:', stampUrl);
    });
  }

  // Create a neutral grey repellent map (no effect)
  createNeutralRepelMap() {
    const size = 64;
    const data = new Uint8Array(size * size * 4);
    // Fill with grey (128 = 0.5 normalized = neutral)
    for (let i = 0; i < size * size; i++) {
      data[i * 4 + 0] = 128; // R
      data[i * 4 + 1] = 128; // G
      data[i * 4 + 2] = 128; // B
      data[i * 4 + 3] = 255; // A
    }
    const texture = new THREE.DataTexture(data, size, size, THREE.RGBAFormat);
    texture.needsUpdate = true;
    return texture;
  }

  // Load a repellent/attraction map from an image
  // Black (0) = repel ink, Grey (128) = neutral, White (255) = attract ink
  loadRepelMap(url) {
    const textureLoader = new THREE.TextureLoader();
    
    textureLoader.load(url, (texture) => {
      this.repelMapTexture = texture;
      this.repelMapTexture.minFilter = THREE.LinearFilter;
      this.repelMapTexture.magFilter = THREE.LinearFilter;
      this.repelMapTexture.wrapS = THREE.ClampToEdgeWrapping;
      this.repelMapTexture.wrapT = THREE.ClampToEdgeWrapping;
      
      // Calculate aspect ratio for cover/crop
      const mapAspectRatio = texture.image ? texture.image.width / texture.image.height : 1.0;
      
      // Update the shader uniform
      if (this.fboMaterial) {
        this.fboMaterial.uniforms.tRepelMap.value = this.repelMapTexture;
        this.fboMaterial.uniforms.mapTextureAspectRatio.value = mapAspectRatio;
      }
      console.log('Repel map loaded:', url);
    });
  }

  // Set the repel/attract strength (0 = no effect, 1 = normal, higher = stronger)
  setRepelStrength(strength) {
    this.repelStrength = strength;
    if (this.fboMaterial) {
      this.fboMaterial.uniforms.repelStrength.value = strength;
    }
  }

  // Set the edge darkening strength (0 = no edge darkening, 1 = normal, 2+ = very dark edges)
  // This controls the "cauliflower edge" effect where pigment accumulates at boundaries
  setEdgeStrength(strength) {
    this.edgeStrength = strength;
    if (this.fboMaterial) {
      this.fboMaterial.uniforms.edgeStrength.value = strength;
    }
  }

  // Place a stamp at the given position (in world coordinates)
  placeStamp(position, size, rotation = 0) {
    if (!this.stampTexture) {
      console.warn('Stamp texture not loaded yet');
      return;
    }

    const stampSize = size || this.stampSize;
    
    // Create stamp material - uses the texture with white = ink
    const stampMaterial = new THREE.MeshBasicMaterial({
      map: this.stampTexture,
      transparent: true,
      // For images where white = ink (dark background), use this:
      // blending: THREE.AdditiveBlending,
    });

    const stampGeometry = new THREE.PlaneGeometry(stampSize, stampSize);
    const stamp = new THREE.Mesh(stampGeometry, stampMaterial);
    
    stamp.position.copy(position);
    stamp.rotation.z = rotation;
    
    // Track stamps for cleanup
    this.stamps.push({
      mesh: stamp,
      createdAt: this.time,
      duration: 0.5 // How many frames to show the stamp
    });
    
    this.scene.add(stamp);
    return stamp;
  }

  // Place stamp at screen coordinates (e.g., from mouse click)
  placeStampAtScreen(screenX, screenY, size, rotation) {
    const pointer = new THREE.Vector2(
      (screenX / this.width) * 2 - 1,
      -(screenY / this.height) * 2 + 1
    );
    
    this.raycaster.setFromCamera(pointer, this.camera);
    const intersects = this.raycaster.intersectObjects([this.raycastPlane]);
    
    if (intersects.length > 0) {
      // Compensate for perspective
      const dist = this.camera.position.distanceTo(intersects[0].point);
      const scaledSize = (size || this.stampSize) * (dist / 2.0);
      return this.placeStamp(intersects[0].point, scaledSize, rotation);
    }
  }

  // Create a rounded rectangle shape
  createRoundedRectShape(width, height, radius) {
    const shape = new THREE.Shape();
    const x = -width / 2;
    const y = -height / 2;
    const r = Math.min(radius, width / 2, height / 2);
    
    shape.moveTo(x + r, y);
    shape.lineTo(x + width - r, y);
    shape.quadraticCurveTo(x + width, y, x + width, y + r);
    shape.lineTo(x + width, y + height - r);
    shape.quadraticCurveTo(x + width, y + height, x + width - r, y + height);
    shape.lineTo(x + r, y + height);
    shape.quadraticCurveTo(x, y + height, x, y + height - r);
    shape.lineTo(x, y + r);
    shape.quadraticCurveTo(x, y, x + r, y);
    
    return shape;
  }

  // Place a rounded rectangle stamp at screen coordinates with specific pixel dimensions
  // Useful for matching UI element positions exactly
  // If persistent=true, the stamp won't auto-cleanup (call removeRect to remove it)
  placeRectAtScreenBounds(left, top, width, height, persistent = false, borderRadius = 0) {
    // Calculate the camera's visible area at z=0
    const fov = 70 * Math.PI / 180;
    const distance = 2; // Camera z position
    const visibleHeight = 2 * Math.tan(fov / 2) * distance;
    const visibleWidth = visibleHeight * (this.width / this.height);
    
    // Convert screen pixels to world units
    const worldWidth = (width / this.width) * visibleWidth;
    const worldHeight = (height / this.height) * visibleHeight;
    const worldRadius = (borderRadius / this.height) * visibleHeight;
    
    // Convert screen position to world position (center of rect)
    const centerX = left + width / 2;
    const centerY = top + height / 2;
    const worldX = ((centerX / this.width) - 0.5) * visibleWidth;
    const worldY = -((centerY / this.height) - 0.5) * visibleHeight;
    
    // Create a lighter rectangle material (85% of white = light gray)
    const rectMaterial = new THREE.MeshBasicMaterial({
      color: 0xd9d9d9,
      transparent: false,
      side: THREE.DoubleSide,
    });

    let rectGeometry;
    if (borderRadius > 0) {
      // Create rounded rectangle
      const shape = this.createRoundedRectShape(worldWidth, worldHeight, worldRadius);
      rectGeometry = new THREE.ShapeGeometry(shape);
    } else {
      rectGeometry = new THREE.PlaneGeometry(worldWidth, worldHeight);
    }
    
    const rect = new THREE.Mesh(rectGeometry, rectMaterial);
    
    rect.position.set(worldX, worldY, 0);
    
    this.scene.add(rect);
    
    // Only track for auto-cleanup if not persistent
    if (!persistent) {
      this.stamps.push({
        mesh: rect,
        createdAt: this.time,
        duration: 0.5
      });
    }
    
    return rect;
  }

  // Remove a rectangle stamp from the scene
  removeRect(rect) {
    if (rect) {
      this.scene.remove(rect);
      rect.geometry.dispose();
      rect.material.dispose();
    }
  }

  // Create a temporary trail sphere for stroke interpolation
  createTrailSphere(position, scale) {
    const trailSphere = new THREE.Mesh(
      new THREE.SphereGeometry(0.04, 16, 16),
      this.dummyMaterial
    );
    trailSphere.position.copy(position);
    trailSphere.scale.setScalar(scale);
    this.scene.add(trailSphere);
    
    this.trailSpheres.push({
      mesh: trailSphere,
      createdAt: this.time
    });
  }

  mouseEvents(){
    this.raycastPlane = new THREE.Mesh(
      new THREE.PlaneGeometry(100, 100), 
      new THREE.MeshBasicMaterial({color: 0xff0000, side: THREE.DoubleSide})
    );

    // Ink brush with noise distortion
    const inkBrushVertex = `
      uniform float time;
      
      float rand(vec2 n) {
        return fract(sin(dot(n, vec2(12.9898, 4.1414))) * 43758.5453);
      }
      float noise(vec2 p) {
        vec2 ip = floor(p);
        vec2 u = fract(p);
        u = u*u*(3.0-2.0*u);
        float res = mix(
          mix(rand(ip), rand(ip+vec2(1.0, 0.0)), u.x),
          mix(rand(ip+vec2(0.0, 1.0)), rand(ip+vec2(1.0, 1.0)), u.x), u.y);
        return res;
      }
      
      void main() {
        vec3 pos = position;
        float noiseVal = noise(pos.xy * 8.0 + time * 0.5) * 0.4;
        noiseVal += noise(pos.yz * 12.0 + time * 0.3) * 0.3;
        pos += normal * noiseVal * 0.15;
        gl_Position = projectionMatrix * modelViewMatrix * vec4(pos, 1.0);
      }
    `;
    const inkBrushFragment = `
      void main() {
        gl_FragColor = vec4(1.0, 1.0, 1.0, 1.0);
      }
    `;
    
    this.dummyMaterial = new THREE.ShaderMaterial({
      uniforms: {
        time: { value: 0 }
      },
      vertexShader: inkBrushVertex,
      fragmentShader: inkBrushFragment
    });
    
    this.dummy = new THREE.Mesh(
      new THREE.SphereGeometry(0.04, 32, 32),
      this.dummyMaterial
    )
    this.scene.add(this.dummy)
    
    // Speed tracking with hysteresis and smoothing
    this.prevPointer = new THREE.Vector2();
    this.mouseSpeed = 0;
    this.smoothedSpeed = 0;
    this.speedSmoothing = 0.3; // Lower = more smoothing (0-1)
    this.speedThresholdHigh = 0.008; // Speed to turn ON ink
    this.speedThresholdLow = 0.002;  // Speed to turn OFF ink
    this.isInking = false;
    
    // Scale animation
    this.currentScale = 0;
    this.targetScale = 0;
    this.scaleSpeed = 0.12; // How fast scale animates (0-1)
    
    // Trail interpolation for continuous strokes
    this.prevDummyPos = new THREE.Vector3();
    this.dummyPosInitialized = false;
    this.trailSpheres = [];
    
    window.addEventListener('mousemove', (e)=>{
      this.pointer.x = (e.clientX / this.width) * 2 - 1;
      this.pointer.y = -(e.clientY / this.height) * 2 + 1;

      // Only track mouse ink if ink is enabled
      if (!this.inkEnabled) {
        this.prevPointer.copy(this.pointer);
        return;
      }

      // Calculate mouse speed
      const dx = this.pointer.x - this.prevPointer.x;
      const dy = this.pointer.y - this.prevPointer.y;
      this.mouseSpeed = Math.sqrt(dx * dx + dy * dy);
      
      // Smooth the speed with exponential moving average
      this.smoothedSpeed = this.smoothedSpeed * (1 - this.speedSmoothing) + this.mouseSpeed * this.speedSmoothing;
      
      this.prevPointer.copy(this.pointer);

      // Hysteresis logic with smoothed speed
      if (this.isInking) {
        if (this.smoothedSpeed < this.speedThresholdLow) {
          this.isInking = false;
        }
      } else {
        if (this.smoothedSpeed > this.speedThresholdHigh) {
          this.isInking = true;
        }
      }

      this.raycaster.setFromCamera( this.pointer, this.camera );
      const intersects = this.raycaster.intersectObjects( [this.raycastPlane] );
      if ( intersects.length > 0 ) {
        const currentPos = intersects[0].point;
        
        // Compensate for perspective - scale based on distance from camera
        const dist = this.camera.position.distanceTo(currentPos);
        const baseScale = dist / 2.0; // 2.0 is camera z position
        
        // Set target scale based on inking state
        if (this.isInking) {
          this.targetScale = baseScale * 0.2;
          this.dummy.visible = true;
          
          // Interpolate trail spheres to fill gaps when moving fast
          if (this.dummyPosInitialized) {
            const moveDistance = this.prevDummyPos.distanceTo(currentPos);
            // Step size is based on the sphere's visual size (geometry radius * scale)
            const sphereRadius = 0.04 * this.currentScale;
            const stepSize = sphereRadius * 0.5; // Overlap spheres for smooth stroke
            
            if (moveDistance > stepSize && stepSize > 0) {
              const steps = Math.ceil(moveDistance / stepSize);
              for (let i = 1; i < steps; i++) {
                const t = i / steps;
                const interpPos = this.prevDummyPos.clone().lerp(currentPos, t);
                this.createTrailSphere(interpPos, this.currentScale);
              }
            }
          }
        } else {
          this.targetScale = 0;
        }
        
        this.dummy.position.copy(currentPos);
        this.prevDummyPos.copy(currentPos);
        this.dummyPosInitialized = true;
      }

    })

    // Setup click handler - only called after video finishes
    this.setupLogoClickHandler = () => {
      if (this.logoElement && this.videoFinished) {
        this.logoElement.addEventListener('click', (e) => {
          e.stopPropagation();
          
          // Hide the logo
          this.logoElement.remove();
          this.logoElement = null;
          
          // Fade out the click hint over 0.4s
          if (this.clickHint) {
            this.clickHint.style.transition = 'opacity 0.4s ease';
            this.clickHint.style.opacity = '0';
            const hint = this.clickHint;
            this.clickHint = null;
            setTimeout(() => {
              hint.remove();
            }, 400);
          }
          
          // Place stamp at center
          this.placeStamp(new THREE.Vector3(0, 0, 0), this.stampSize, 0);
          
          // Enable ink for mouse hover
          this.inkEnabled = true;
          
          // Animate map influence from 0 to 1 over 2 seconds, after 2 second delay
          gsap.to(this, {
            mapInfluence: 1.0,
            duration: 2.0,
            delay: 0.4,
            ease: "power2.inOut"
          });
          
          console.log('Logo clicked - ink enabled!');
        });
      }
    };
  }

  setUpSettings() {
    this.settings = {
      progress: 0,
    };
    this.gui = new GUI();
    this.gui.add(this.settings, "progress", 0, 1, 0.01).onChange((val)=>{})
  }

  setupResize() {
    window.addEventListener("resize", this.resize.bind(this));
  }

  resize() {
    this.width = this.container.offsetWidth;
    this.height = this.container.offsetHeight;
    this.renderer.setSize(this.width, this.height);
    this.camera.aspect = this.width / this.height;
    this.camera.updateProjectionMatrix();

    // Update render targets
    this.sourceTarget.setSize(this.width, this.height);
    this.targetA.setSize(this.width, this.height);
    this.targetB.setSize(this.width, this.height);
    this.whiteTarget.setSize(this.width, this.height);

    // Update FBO resolution uniform
    if (this.fboMaterial) {
      this.fboMaterial.uniforms.resolution.value.set(this.width, this.height, 1, 1);
    }

    // Re-render white background to all targets to reset simulation
    this.renderer.setRenderTarget(this.whiteTarget);
    this.renderer.render(this.whiteScene, this.camera);
    this.renderer.setRenderTarget(this.targetA);
    this.renderer.render(this.whiteScene, this.camera);
    this.renderer.setRenderTarget(this.targetB);
    this.renderer.render(this.whiteScene, this.camera);
    this.renderer.setRenderTarget(null);
  }

  addObjects() {
    this.material = new THREE.ShaderMaterial({
      extensions: {
        derivatives: "#extension GL_OES_standard_derivatives : enable"
      },
      side: THREE.DoubleSide,
      uniforms: {
        time: { value: 0 },
        resolution: { value: new THREE.Vector4() },
      },
      // wireframe: true,
      // transparent: true,
      vertexShader: vertex,
      fragmentShader: fragment
    });

    this.geometry = new THREE.PlaneGeometry(1, 1, 1, 1);

    this.plane = new THREE.Mesh(this.geometry, this.material);
    // this.scene.add(this.plane);
  }

  addLights() {
    const light1 = new THREE.AmbientLight(0xffffff, 0.5);
    this.scene.add(light1);

    const light2 = new THREE.DirectionalLight(0xffffff, 0.5);
    light2.position.set(0.5, 0, 0.866); // ~60º
    this.scene.add(light2);
  }

  stop() {
    this.isPlaying = false;
  }

  play() {
    if(!this.isPlaying){
      this.isPlaying = true;
      this.render()
    }
  }

  setupPipeline() {
    this.sourceTarget = new THREE.WebGLRenderTarget(this.width, this.height);


    this.targetA = new THREE.WebGLRenderTarget(this.width, this.height);
    this.targetB = new THREE.WebGLRenderTarget(this.width, this.height);

    this.renderer.setRenderTarget(this.whiteTarget);
    this.renderer.render(this.whiteScene, this.camera);

    // Create default neutral repel map if none loaded
    if (!this.repelMapTexture) {
      this.repelMapTexture = this.createNeutralRepelMap();
    }
    

    this.fboScene = new THREE.Scene();
    this.fboCamera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
    this.fboMaterial = new THREE.ShaderMaterial({
      uniforms: {
        time: { value: 0 },
        tDiffuse: { value: null },
        tPrev: { value: this.whiteTarget.texture },
        tRepelMap: { value: this.repelMapTexture },
        repelStrength: { value: this.repelStrength },
        edgeStrength: { value: this.edgeStrength },
        mapInfluence: { value: this.mapInfluence },
        mapTextureAspectRatio: { value: 1.0 },
        resolution: { value: new THREE.Vector4(this.width,this.height,1,1) },
      },
      vertexShader: vertex,
      fragmentShader: fragmentFBO
    });

    this.fboQuad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), this.fboMaterial);
    this.fboScene.add(this.fboQuad);




    this.finalScene = new THREE.Scene();
    this.finalQuad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({map: this.targetA.texture}));
    this.finalScene.add(this.finalQuad);

  }

  render() {
    if (!this.isPlaying) return;
    this.time += 0.05;
    this.material.uniforms.time.value = this.time;
    this.dummyMaterial.uniforms.time.value = this.time;
    
    // Animate scale smoothly
    this.currentScale += (this.targetScale - this.currentScale) * this.scaleSpeed;
    if (this.currentScale < 0.001) {
      this.currentScale = 0;
      this.dummy.visible = false;
    }
    this.dummy.scale.setScalar(this.currentScale);

    // Cleanup stamps after they've been rendered for their duration
    // We keep them visible for a few frames so the FBO shader can pick them up
    this.stamps = this.stamps.filter(stamp => {
      const age = this.time - stamp.createdAt;
      if (age > stamp.duration) {
        this.scene.remove(stamp.mesh);
        stamp.mesh.geometry.dispose();
        stamp.mesh.material.dispose();
        return false;
      }
      return true;
    });
    
    // Cleanup trail spheres after one frame (they just need to be rendered to FBO once)
    this.trailSpheres = this.trailSpheres.filter(trail => {
      const age = this.time - trail.createdAt;
      if (age > 0.1) { // Remove after ~2 frames
        this.scene.remove(trail.mesh);
        trail.mesh.geometry.dispose();
        return false;
      }
      return true;
    });
    
    requestAnimationFrame(this.render.bind(this));


    // RENDERING THE SOURCE
    this.renderer.setRenderTarget(this.sourceTarget);
    this.renderer.render(this.scene, this.camera);

   


    // running PING PONG
    this.renderer.setRenderTarget(this.targetA);
    this.renderer.render(this.fboScene, this.fboCamera);

    this.fboMaterial.uniforms.tDiffuse.value = this.sourceTarget.texture;
    this.fboMaterial.uniforms.tPrev.value = this.targetA.texture;
    this.fboMaterial.uniforms.time.value = this.time;
    this.fboMaterial.uniforms.mapInfluence.value = this.mapInfluence;


    // final OUTPUT
    this.finalQuad.material.map = this.targetA.texture;
    this.renderer.setRenderTarget(null);
    this.renderer.render(this.finalScene, this.fboCamera);




    


    // swap
    let temp = this.targetA;
    this.targetA = this.targetB;
    this.targetB = temp;






  }
}

const sketch = new Sketch({
  dom: document.getElementById("container")
});

// Expose globally for console access
window.sketch = sketch;
