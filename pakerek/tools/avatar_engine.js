// Bundle with esbuild and the exact Three.js version documented in assets/avatar/README.md.
export { WebGLRenderer, Scene, PerspectiveCamera, HemisphereLight, DirectionalLight, AnimationMixer,
  CircleGeometry, ShadowMaterial, Mesh, Color, SRGBColorSpace, PCFSoftShadowMap } from 'three';
export { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
export { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
export { gunzipSync } from 'three/examples/jsm/libs/fflate.module.js';
