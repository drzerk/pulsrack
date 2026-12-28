import * as THREE from 'https://unpkg.com/three@0.170.0/build/three.module.js';

const DEFAULT_SCREENSHOT = 'screenshots/kit-dark.png';

const VIEW_SCREENSHOTS = {
  hero: 'screenshots/kit-dark.png',
  kit: 'screenshots/kit-dark.png',
  pattern: 'screenshots/pattern-dark.png',
  mixer: 'screenshots/mixer-dark.png',
  scenes: 'screenshots/scenes-dark.png',
  projects: 'screenshots/projects-dark.png',
  copilot: 'screenshots/copilot-dark.png',
  safety: 'screenshots/live-dark.png',
  downloads: 'screenshots/setlist-dark.png',
};

const PAD_META = [
  { id: 'BD', name: 'Kick', color: 0xe05263, hex: '#e05263' },
  { id: 'SD', name: 'Snare', color: 0xe29d3e, hex: '#e29d3e' },
  { id: 'RS', name: 'Rim', color: 0x18b89a, hex: '#18b89a' },
  { id: 'CP', name: 'Clap', color: 0xe29d3e, hex: '#e29d3e' },
  { id: 'BT', name: 'Bass Tom', color: 0x18b89a, hex: '#18b89a' },
  { id: 'LT', name: 'Low Tom', color: 0x18b89a, hex: '#18b89a' },
  { id: 'MT', name: 'Mid Tom', color: 0x18b89a, hex: '#18b89a' },
  { id: 'HT', name: 'Hi Tom', color: 0x18b89a, hex: '#18b89a' },
  { id: 'CH', name: 'Clsd Hat', color: 0x4cc9b0, hex: '#4cc9b0' },
  { id: 'OH', name: 'Open Hat', color: 0x4cc9b0, hex: '#4cc9b0' },
  { id: 'CY', name: 'Cymbal', color: 0xe29d3e, hex: '#e29d3e' },
  { id: 'CB', name: 'Cowbell', color: 0xe05263, hex: '#e05263' },
];

const VIEW_PRESETS = {
  hero: {
    pos: [0.0, 2.35, 6.2],
    target: [0.0, 0.72, -0.35],
    pads: [0, 3, 8],
    led: 0x18b89a,
    label: 'PULSRACK STUDIO',
  },
  kit: {
    pos: [-1.45, 2.6, 4.35],
    target: [0.0, 0.35, 0.35],
    pads: [0, 1, 2, 3],
    led: 0x18b89a,
    label: 'KIT • 12 VOICES',
  },
  pattern: {
    pos: [1.5, 2.45, 4.65],
    target: [0.1, 0.52, -0.15],
    pads: [0, 4, 8, 9],
    led: 0xe29d3e,
    label: 'PATTERN • 64-STEP',
  },
  mixer: {
    pos: [0.0, 1.9, 5.1],
    target: [0.0, 0.9, -0.8],
    pads: [4, 5, 6, 7],
    led: 0x18b89a,
    label: 'MIXER • LEVELS',
  },
  scenes: {
    pos: [-2.1, 2.05, 5.3],
    target: [0.0, 0.85, -0.65],
    pads: [8, 9, 10, 11],
    led: 0xe29d3e,
    label: 'SCENES • PERF',
  },
  projects: {
    pos: [2.15, 2.25, 5.5],
    target: [-0.1, 0.82, -0.55],
    pads: [0, 5, 10],
    led: 0x18b89a,
    label: 'PROJECTS • LIB',
  },
  copilot: {
    pos: [0.0, 2.15, 4.8],
    target: [0.0, 1.05, -0.95],
    pads: [2, 6, 10],
    led: 0x18b89a,
    label: 'KI CO-PILOT',
  },
  safety: {
    pos: [-1.85, 2.35, 5.45],
    target: [0.0, 0.45, 0.1],
    pads: [0, 11],
    led: 0xe05263,
    label: 'READ-ONLY GATE',
  },
  downloads: {
    pos: [1.3, 2.85, 6.4],
    target: [0.0, 0.72, -0.4],
    pads: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
    led: 0x18b89a,
    label: 'RELEASE v0.1.0',
  },
};

function createDrumSynth() {
  let ctx = null;
  let noiseBuffer = null;

  function ensureContext() {
    if (!ctx) {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return null;
      ctx = new AudioCtx();
    }
    if (ctx.state === 'suspended') {
      ctx.resume().catch(() => {});
    }
    if (!noiseBuffer && ctx) {
      const len = ctx.sampleRate * 0.6;
      noiseBuffer = ctx.createBuffer(1, len, ctx.sampleRate);
      const data = noiseBuffer.getChannelData(0);
      for (let i = 0; i < len; i += 1) {
        data[i] = Math.random() * 2 - 1;
      }
    }
    return ctx;
  }

  function playKick(c, t) {
    const osc = c.createOscillator();
    const gain = c.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(145, t);
    osc.frequency.exponentialRampToValueAtTime(42, t + 0.16);
    gain.gain.setValueAtTime(0.85, t);
    gain.gain.exponentialRampToValueAtTime(0.001, t + 0.34);
    osc.connect(gain);
    gain.connect(c.destination);
    osc.start(t);
    osc.stop(t + 0.36);
  }

  function playNoiseBurst(c, t, freq, q, dur, amp, type = 'bandpass') {
    const src = c.createBufferSource();
    src.buffer = noiseBuffer;
    const filter = c.createBiquadFilter();
    filter.type = type;
    filter.frequency.setValueAtTime(freq, t);
    filter.Q.setValueAtTime(q, t);
    const gain = c.createGain();
    gain.gain.setValueAtTime(amp, t);
    gain.gain.exponentialRampToValueAtTime(0.001, t + dur);
    src.connect(filter);
    filter.connect(gain);
    gain.connect(c.destination);
    src.start(t);
    src.stop(t + dur + 0.02);
  }

  function playTom(c, t, startFreq, endFreq, dur) {
    const osc = c.createOscillator();
    const gain = c.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(startFreq, t);
    osc.frequency.exponentialRampToValueAtTime(endFreq, t + dur * 0.7);
    gain.gain.setValueAtTime(0.55, t);
    gain.gain.exponentialRampToValueAtTime(0.001, t + dur);
    osc.connect(gain);
    gain.connect(c.destination);
    osc.start(t);
    osc.stop(t + dur + 0.02);
  }

  function trigger(index) {
    const c = ensureContext();
    if (!c) return;
    const t = c.currentTime;
    switch (index % 12) {
      case 0: // Kick
        playKick(c, t);
        break;
      case 1: // Snare
        playTom(c, t, 210, 110, 0.14);
        playNoiseBurst(c, t, 1800, 0.9, 0.19, 0.42, 'highpass');
        break;
      case 2: // Rim
        playTom(c, t, 920, 420, 0.045);
        playNoiseBurst(c, t, 2600, 3.2, 0.04, 0.25, 'bandpass');
        break;
      case 3: // Clap
        playNoiseBurst(c, t, 1300, 1.4, 0.09, 0.36, 'bandpass');
        playNoiseBurst(c, t + 0.015, 1600, 1.2, 0.18, 0.32, 'bandpass');
        break;
      case 4: // Bass Tom
        playTom(c, t, 125, 62, 0.26);
        break;
      case 5: // Low Tom
        playTom(c, t, 165, 86, 0.22);
        break;
      case 6: // Mid Tom
        playTom(c, t, 225, 128, 0.2);
        break;
      case 7: // High Tom
        playTom(c, t, 310, 178, 0.17);
        break;
      case 8: // Closed Hat
        playNoiseBurst(c, t, 7200, 1.1, 0.055, 0.24, 'highpass');
        break;
      case 9: // Open Hat
        playNoiseBurst(c, t, 6400, 0.9, 0.28, 0.24, 'highpass');
        break;
      case 10: // Cymbal
        playNoiseBurst(c, t, 5200, 0.6, 0.48, 0.2, 'highpass');
        break;
      case 11: { // Cowbell
        const freqs = [560, 845];
        freqs.forEach((f) => {
          const osc = c.createOscillator();
          const gain = c.createGain();
          osc.type = 'square';
          osc.frequency.setValueAtTime(f, t);
          gain.gain.setValueAtTime(0.16, t);
          gain.gain.exponentialRampToValueAtTime(0.001, t + 0.22);
          osc.connect(gain);
          gain.connect(c.destination);
          osc.start(t);
          osc.stop(t + 0.24);
        });
        break;
      }
      default:
        break;
    }
  }

  return {
    trigger,
    dispose() {
      if (ctx) {
        ctx.close().catch(() => {});
        ctx = null;
      }
    },
  };
}

function makeBrushedMetalTexture(isDark) {
  const c = document.createElement('canvas');
  c.width = 512;
  c.height = 512;
  const g = c.getContext('2d');
  g.fillStyle = isDark ? '#1e2127' : '#d8dde5';
  g.fillRect(0, 0, 512, 512);
  for (let y = 0; y < 512; y += 2) {
    const alpha = (Math.random() * 0.06).toFixed(3);
    g.fillStyle = isDark ? `rgba(255,255,255,${alpha})` : `rgba(0,0,0,${alpha})`;
    g.fillRect(0, y, 512, 1);
  }
  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(2, 2);
  return tex;
}

function makeScreenFallbackTexture(label = 'PULSRACK') {
  const c = document.createElement('canvas');
  c.width = 1024;
  c.height = 640;
  const g = c.getContext('2d');
  const grad = g.createLinearGradient(0, 0, 1024, 640);
  grad.addColorStop(0, '#0f141c');
  grad.addColorStop(1, '#192230');
  g.fillStyle = grad;
  g.fillRect(0, 0, 1024, 640);

  g.strokeStyle = 'rgba(24,184,154,0.22)';
  g.lineWidth = 2;
  g.strokeRect(28, 28, 968, 584);

  g.fillStyle = '#18b89a';
  g.font = '700 44px -apple-system, BlinkMacSystemFont, sans-serif';
  g.fillText('PULSRACK', 64, 120);

  g.fillStyle = '#c8d1dc';
  g.font = '500 26px -apple-system, BlinkMacSystemFont, sans-serif';
  g.fillText(label, 64, 170);

  g.fillStyle = '#7f8c9b';
  g.font = '400 20px monospace';
  g.fillText('Elektron Analog Rytm MKII • OS 1.72', 64, 215);

  for (let i = 0; i < 12; i += 1) {
    const x = 64 + (i % 4) * 228;
    const y = 265 + Math.floor(i / 4) * 105;
    g.fillStyle = 'rgba(255,255,255,0.05)';
    g.fillRect(x, y, 206, 84);
    g.fillStyle = i % 3 === 0 ? '#e05263' : i % 2 === 0 ? '#18b89a' : '#e29d3e';
    g.fillRect(x, y, 6, 84);
  }
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

class PulsrackSceneController {
  constructor() {
    this.canvas = null;
    this.renderer = null;
    this.scene = null;
    this.camera = null;
    this.rafId = null;
    this.clock = new THREE.Clock();
    this.disposed = false;

    this.theme = 'dark';
    this.audioEnabled = true;
    this.currentView = 'hero';
    this.synth = createDrumSynth();

    this.mouse = { x: 0, y: 0, tx: 0, ty: 0 };
    this.camTargetPos = new THREE.Vector3(...VIEW_PRESETS.hero.pos);
    this.camLookAt = new THREE.Vector3(...VIEW_PRESETS.hero.target);
    this.camCurrentLookAt = new THREE.Vector3(...VIEW_PRESETS.hero.target);

    this.root = null;
    this.hardwareGroup = null;
    this.screenGroup = null;
    this.screenMat = null;
    this.pads = [];
    this.padHitMeshes = [];
    this.padStates = [];
    this.statusLeds = [];
    this.oledCtx = null;
    this.oledTexture = null;
    this.lastPadLabel = 'READY';
    this.highlightSet = new Set(VIEW_PRESETS.hero.pads);

    this.lights = {};
    this.floorMat = null;
    this.chassisMat = null;
    this.textureLoader = new THREE.TextureLoader();

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();

    this._onResize = this._onResize.bind(this);
    this._onPointerMove = this._onPointerMove.bind(this);
    this._onPointerDown = this._onPointerDown.bind(this);
    this._animate = this._animate.bind(this);
  }

  init(canvas) {
    if (!canvas) return this;
    if (this.renderer) this.dispose();

    this.disposed = false;
    this.canvas = canvas;

    this.renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: true,
      alpha: true,
      powerPreference: 'high-performance',
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight, false);
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.15;

    this.scene = new THREE.Scene();

    const aspect = window.innerWidth / Math.max(window.innerHeight, 1);
    this.camera = new THREE.PerspectiveCamera(36, aspect, 0.1, 60);
    this.camera.position.copy(this.camTargetPos);
    this.camera.lookAt(this.camCurrentLookAt);

    this.root = new THREE.Group();
    this.scene.add(this.root);

    this._buildLights();
    this._buildFloor();
    this._buildHardware();
    this._buildDisplay();

    this.setTheme(this.theme);
    this.setScreenshot(DEFAULT_SCREENSHOT);
    this._updateOled(VIEW_PRESETS.hero.label, 'OS 1.72 • READY');

    window.addEventListener('resize', this._onResize, { passive: true });
    window.addEventListener('pointermove', this._onPointerMove, { passive: true });
    canvas.addEventListener('pointerdown', this._onPointerDown);

    this.clock.start();
    this._animate();
    return this;
  }

  _buildLights() {
    const hemi = new THREE.HemisphereLight(0xdce8f8, 0x161920, 0.9);
    const key = new THREE.DirectionalLight(0xffffff, 2.2);
    key.position.set(4.5, 6.5, 5.2);
    const rim = new THREE.DirectionalLight(0x18b89a, 1.35);
    rim.position.set(-4.8, 3.2, -3.5);
    const accent = new THREE.PointLight(0xe29d3e, 0.8, 12);
    accent.position.set(2.2, 1.8, 2.4);

    this.scene.add(hemi, key, rim, accent);
    this.lights = { hemi, key, rim, accent };
  }

  _buildFloor() {
    const geo = new THREE.CircleGeometry(14, 64);
    this.floorMat = new THREE.MeshStandardMaterial({
      color: 0x0d1016,
      roughness: 0.78,
      metalness: 0.18,
      transparent: true,
      opacity: 0.55,
    });
    const floor = new THREE.Mesh(geo, this.floorMat);
    floor.rotation.x = -Math.PI / 2;
    floor.position.y = -0.32;
    this.root.add(floor);
  }

  _buildHardware() {
    this.hardwareGroup = new THREE.Group();
    this.hardwareGroup.position.set(0, 0.02, 0.45);
    this.hardwareGroup.rotation.x = 0.24;
    this.root.add(this.hardwareGroup);

    // Chamfered brushed aluminum chassis
    const shape = new THREE.Shape();
    const w = 1.95;
    const h = 1.12;
    const r = 0.09;
    shape.moveTo(-w + r, -h);
    shape.lineTo(w - r, -h);
    shape.quadraticCurveTo(w, -h, w, -h + r);
    shape.lineTo(w, h - r);
    shape.quadraticCurveTo(w, h, w - r, h);
    shape.lineTo(-w + r, h);
    shape.quadraticCurveTo(-w, h, -w, h - r);
    shape.lineTo(-w, -h + r);
    shape.quadraticCurveTo(-w, -h, -w + r, -h);

    const chassisGeo = new THREE.ExtrudeGeometry(shape, {
      depth: 0.22,
      bevelEnabled: true,
      bevelThickness: 0.035,
      bevelSize: 0.035,
      bevelSegments: 3,
    });
    chassisGeo.center();
    chassisGeo.rotateX(-Math.PI / 2);

    this.chassisMat = new THREE.MeshStandardMaterial({
      color: 0x22262e,
      map: makeBrushedMetalTexture(true),
      roughness: 0.38,
      metalness: 0.72,
    });
    const chassis = new THREE.Mesh(chassisGeo, this.chassisMat);
    this.hardwareGroup.add(chassis);

    // Subtle dark recessed top deck
    const deckGeo = new THREE.BoxGeometry(3.58, 0.03, 1.92);
    const deckMat = new THREE.MeshStandardMaterial({
      color: 0x15181e,
      roughness: 0.52,
      metalness: 0.55,
    });
    const deck = new THREE.Mesh(deckGeo, deckMat);
    deck.position.y = 0.135;
    this.hardwareGroup.add(deck);

    // Mini OLED display canvas
    const oledCanvas = document.createElement('canvas');
    oledCanvas.width = 512;
    oledCanvas.height = 192;
    this.oledCtx = oledCanvas.getContext('2d');
    this.oledTexture = new THREE.CanvasTexture(oledCanvas);
    this.oledTexture.colorSpace = THREE.SRGBColorSpace;

    const oledFrame = new THREE.Mesh(
      new THREE.BoxGeometry(1.06, 0.025, 0.48),
      new THREE.MeshStandardMaterial({ color: 0x0a0c10, roughness: 0.2, metalness: 0.8 })
    );
    oledFrame.position.set(-1.05, 0.155, -0.58);
    this.hardwareGroup.add(oledFrame);

    const oledScreen = new THREE.Mesh(
      new THREE.PlaneGeometry(0.96, 0.38),
      new THREE.MeshBasicMaterial({ map: this.oledTexture })
    );
    oledScreen.rotation.x = -Math.PI / 2;
    oledScreen.position.set(-1.05, 0.17, -0.58);
    this.hardwareGroup.add(oledScreen);

    // 8 rotary encoders above the pads (2 rows x 4 cols on the right)
    const knobBodyGeo = new THREE.CylinderGeometry(0.085, 0.095, 0.14, 24);
    const knobBodyMat = new THREE.MeshStandardMaterial({
      color: 0x14171c,
      roughness: 0.35,
      metalness: 0.65,
    });
    const knobCapGeo = new THREE.CylinderGeometry(0.072, 0.072, 0.025, 24);
    const knobCapMat = new THREE.MeshStandardMaterial({
      color: 0x2f3540,
      roughness: 0.28,
      metalness: 0.85,
    });
    const tickGeo = new THREE.BoxGeometry(0.014, 0.028, 0.052);
    const tickMat = new THREE.MeshBasicMaterial({ color: 0xe6edf5 });

    for (let i = 0; i < 8; i += 1) {
      const col = i % 4;
      const row = Math.floor(i / 4);
      const knob = new THREE.Group();
      knob.position.set(0.32 + col * 0.38, 0.21, -0.7 + row * 0.34);

      const body = new THREE.Mesh(knobBodyGeo, knobBodyMat);
      const cap = new THREE.Mesh(knobCapGeo, knobCapMat);
      cap.position.y = 0.075;
      const tick = new THREE.Mesh(tickGeo, tickMat);
      tick.position.set(0, 0.08, -0.032);
      knob.add(body, cap, tick);
      knob.rotation.y = -0.9 + (i * 0.32);
      this.hardwareGroup.add(knob);
    }

    // 12 glowing velocity-sensitive drum pads (3 rows x 4 cols)
    const padGeo = new THREE.BoxGeometry(0.56, 0.075, 0.34);
    this.pads = [];
    this.padHitMeshes = [];
    this.padStates = [];

    for (let i = 0; i < 12; i += 1) {
      const row = Math.floor(i / 4);
      const col = i % 4;
      const meta = PAD_META[i];
      const mat = new THREE.MeshStandardMaterial({
        color: 0x1b2028,
        emissive: new THREE.Color(meta.color),
        emissiveIntensity: this.highlightSet.has(i) ? 0.55 : 0.12,
        roughness: 0.36,
        metalness: 0.15,
      });
      const mesh = new THREE.Mesh(padGeo, mat);
      const baseY = 0.175;
      mesh.position.set(-1.14 + col * 0.72, baseY, -0.08 + row * 0.42);
      mesh.userData = { padIndex: i };
      this.hardwareGroup.add(mesh);

      this.pads.push(mesh);
      this.padHitMeshes.push(mesh);
      this.padStates.push({ baseY, press: 0, flash: 0 });
    }

    // Glowing status LEDs (emerald, amber, crimson)
    const ledColors = [0x18b89a, 0x18b89a, 0xe29d3e, 0xe05263, 0x18b89a, 0xe29d3e];
    const ledGeo = new THREE.SphereGeometry(0.028, 12, 12);
    this.statusLeds = ledColors.map((hex, i) => {
      const mat = new THREE.MeshStandardMaterial({
        color: hex,
        emissive: new THREE.Color(hex),
        emissiveIntensity: 1.5,
        roughness: 0.2,
      });
      const led = new THREE.Mesh(ledGeo, mat);
      led.position.set(-1.42 + i * 0.14, 0.16, -0.88);
      this.hardwareGroup.add(led);
      return led;
    });
  }

  _buildDisplay() {
    this.screenGroup = new THREE.Group();
    this.screenGroup.position.set(0, 1.52, -1.25);
    this.screenGroup.rotation.x = 0.08;
    this.root.add(this.screenGroup);

    const frame = new THREE.Mesh(
      new THREE.BoxGeometry(4.18, 2.52, 0.08),
      new THREE.MeshStandardMaterial({
        color: 0x12151b,
        roughness: 0.28,
        metalness: 0.78,
      })
    );
    this.screenGroup.add(frame);

    const fallbackTex = makeScreenFallbackTexture('KIT • 12 VOICES');
    this.screenMat = new THREE.MeshBasicMaterial({
      map: fallbackTex,
    });
    const screenPlane = new THREE.Mesh(new THREE.PlaneGeometry(3.96, 2.3), this.screenMat);
    screenPlane.position.z = 0.046;
    this.screenGroup.add(screenPlane);

    // Subtle stand neck
    const stand = new THREE.Mesh(
      new THREE.BoxGeometry(0.46, 0.9, 0.06),
      new THREE.MeshStandardMaterial({ color: 0x2a303a, roughness: 0.3, metalness: 0.85 })
    );
    stand.position.set(0, -1.38, -0.14);
    stand.rotation.x = -0.16;
    this.screenGroup.add(stand);
  }

  _updateOled(title, subtitle) {
    if (!this.oledCtx || !this.oledTexture) return;
    const g = this.oledCtx;
    g.fillStyle = '#070a0f';
    g.fillRect(0, 0, 512, 192);

    g.strokeStyle = 'rgba(24,184,154,0.4)';
    g.lineWidth = 3;
    g.strokeRect(8, 8, 496, 176);

    g.fillStyle = '#18b89a';
    g.font = '700 34px monospace';
    g.fillText(title.slice(0, 18), 26, 62);

    g.fillStyle = '#e6edf5';
    g.font = '500 24px monospace';
    g.fillText(subtitle.slice(0, 26), 26, 108);

    // Simple mini activity bars
    for (let i = 0; i < 12; i += 1) {
      const active = this.highlightSet.has(i) || this.padStates[i]?.flash > 0.2;
      g.fillStyle = active ? PAD_META[i].hex : 'rgba(255,255,255,0.16)';
      g.fillRect(26 + i * 38, active ? 132 : 148, 28, active ? 32 : 16);
    }

    this.oledTexture.needsUpdate = true;
  }

  setView(viewName) {
    const preset = VIEW_PRESETS[viewName] || VIEW_PRESETS.hero;
    this.currentView = viewName in VIEW_PRESETS ? viewName : 'hero';
    this.camTargetPos.set(...preset.pos);
    this.camLookAt.set(...preset.target);
    this.highlightSet = new Set(preset.pads);

    if (this.lights.rim) {
      this.lights.rim.color.setHex(preset.led);
    }

    const screenshot = VIEW_SCREENSHOTS[this.currentView];
    if (screenshot) {
      this.setScreenshot(screenshot);
    }
    this._updateOled(preset.label, `VIEW: ${this.currentView.toUpperCase()}`);
  }

  setScreenshot(url) {
    if (!url || !this.screenMat) return;
    this.textureLoader.load(
      url,
      (tex) => {
        if (this.disposed || !this.screenMat) {
          tex.dispose();
          return;
        }
        tex.colorSpace = THREE.SRGBColorSpace;
        const old = this.screenMat.map;
        this.screenMat.map = tex;
        this.screenMat.needsUpdate = true;
        if (old && old !== tex) old.dispose();
      },
      undefined,
      () => {
        // Keep existing or fallback texture silently
      }
    );
  }

  triggerPad(index) {
    const i = ((index % 12) + 12) % 12;
    const state = this.padStates[i];
    if (state) {
      state.press = 1.0;
      state.flash = 1.0;
    }
    const meta = PAD_META[i];
    this.lastPadLabel = `${meta.id} • ${meta.name.toUpperCase()}`;
    const preset = VIEW_PRESETS[this.currentView] || VIEW_PRESETS.hero;
    this._updateOled(preset.label, this.lastPadLabel);
    if (this.audioEnabled) {
      this.synth.trigger(i);
    }
  }

  setTheme(mode) {
    this.theme = mode === 'light' ? 'light' : 'dark';
    const isDark = this.theme === 'dark';
    if (this.lights.hemi) {
      this.lights.hemi.intensity = isDark ? 0.9 : 1.5;
      this.lights.hemi.color.setHex(isDark ? 0xdce8f8 : 0xffffff);
    }
    if (this.lights.key) {
      this.lights.key.intensity = isDark ? 2.2 : 1.8;
    }
    if (this.floorMat) {
      this.floorMat.color.setHex(isDark ? 0x0d1016 : 0xe4e9f0);
      this.floorMat.opacity = isDark ? 0.52 : 0.65;
    }
    if (this.chassisMat) {
      this.chassisMat.color.setHex(isDark ? 0x22262e : 0xcbd2dc);
      const oldMap = this.chassisMat.map;
      this.chassisMat.map = makeBrushedMetalTexture(isDark);
      this.chassisMat.needsUpdate = true;
      if (oldMap) oldMap.dispose();
    }
  }

  setAudioEnabled(on) {
    this.audioEnabled = Boolean(on);
  }

  _onResize() {
    if (!this.renderer || !this.camera) return;
    const w = window.innerWidth;
    const h = Math.max(window.innerHeight, 1);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h, false);
  }

  _onPointerMove(e) {
    this.mouse.tx = (e.clientX / Math.max(window.innerWidth, 1)) * 2 - 1;
    this.mouse.ty = (e.clientY / Math.max(window.innerHeight, 1)) * 2 - 1;
  }

  _onPointerDown(e) {
    if (!this.canvas || !this.camera || this.padHitMeshes.length === 0) return;
    const rect = this.canvas.getBoundingClientRect();
    this.pointer.x = ((e.clientX - rect.left) / Math.max(rect.width, 1)) * 2 - 1;
    this.pointer.y = -((e.clientY - rect.top) / Math.max(rect.height, 1)) * 2 + 1;
    this.raycaster.setFromCamera(this.pointer, this.camera);
    const hits = this.raycaster.intersectObjects(this.padHitMeshes, false);
    if (hits.length > 0 && typeof hits[0].object.userData.padIndex === 'number') {
      this.triggerPad(hits[0].object.userData.padIndex);
    }
  }

  _animate() {
    if (this.disposed) return;
    this.rafId = requestAnimationFrame(this._animate);

    const dt = Math.min(this.clock.getDelta(), 0.05);
    const t = this.clock.elapsedTime;

    this.mouse.x += (this.mouse.tx - this.mouse.x) * 0.06;
    this.mouse.y += (this.mouse.ty - this.mouse.y) * 0.06;

    // Smooth camera choreography + subtle parallax & breathing
    const targetX = this.camTargetPos.x + this.mouse.x * 0.42;
    const targetY = this.camTargetPos.y - this.mouse.y * 0.24 + Math.sin(t * 0.7) * 0.04;
    const targetZ = this.camTargetPos.z;

    this.camera.position.x += (targetX - this.camera.position.x) * 0.06;
    this.camera.position.y += (targetY - this.camera.position.y) * 0.06;
    this.camera.position.z += (targetZ - this.camera.position.z) * 0.06;
    this.camCurrentLookAt.lerp(this.camLookAt, 0.07);
    this.camera.lookAt(this.camCurrentLookAt);

    if (this.screenGroup) {
      this.screenGroup.position.y = 1.52 + Math.sin(t * 0.9) * 0.035;
    }

    // Pad depression & emissive flash decay
    for (let i = 0; i < this.pads.length; i += 1) {
      const st = this.padStates[i];
      const pad = this.pads[i];
      st.press = Math.max(0, st.press - dt * 5.8);
      st.flash = Math.max(0, st.flash - dt * 3.2);
      pad.position.y = st.baseY - st.press * 0.048;

      const baseGlow = this.highlightSet.has(i) ? 0.52 + Math.sin(t * 2.2 + i) * 0.1 : 0.12;
      pad.material.emissiveIntensity = baseGlow + st.flash * 1.9;
    }

    // Subtle LED pulse
    for (let i = 0; i < this.statusLeds.length; i += 1) {
      this.statusLeds[i].material.emissiveIntensity = 1.1 + Math.sin(t * 3.0 + i * 0.8) * 0.5;
    }

    this.renderer.render(this.scene, this.camera);
  }

  dispose() {
    this.disposed = true;
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    window.removeEventListener('resize', this._onResize);
    window.removeEventListener('pointermove', this._onPointerMove);
    if (this.canvas) {
      this.canvas.removeEventListener('pointerdown', this._onPointerDown);
    }
    if (this.renderer) {
      this.renderer.dispose();
      this.renderer = null;
    }
    this.synth.dispose();
    this.scene = null;
    this.camera = null;
  }
}

const controller = new PulsrackSceneController();
window.PulsrackScene = {
  init: (canvas) => controller.init(canvas),
  setView: (viewName) => controller.setView(viewName),
  setScreenshot: (url) => controller.setScreenshot(url),
  triggerPad: (index) => controller.triggerPad(index),
  setTheme: (mode) => controller.setTheme(mode),
  setAudioEnabled: (on) => controller.setAudioEnabled(on),
  dispose: () => controller.dispose(),
};
