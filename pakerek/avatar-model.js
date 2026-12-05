'use strict';

globalThis.PakerekAvatarModel = (() => {
  const directory = './assets/avatar/';
  const scripts = new Map();
  let bytes;

  function loadScript(name) {
    if (!scripts.has(name)) {
      const task = new Promise((resolve, reject) => {
        const script = document.createElement('script');
        script.src = directory + name;
        script.onload = resolve;
        script.onerror = () => {
          script.remove();
          reject(new Error('Nie udało się wczytać ' + name));
        };
        document.head.append(script);
      }).catch((error) => {
        scripts.delete(name);
        throw error;
      });
      scripts.set(name, task);
    }
    return scripts.get(name);
  }

  async function readModel() {
    if (location.protocol === 'file:') {
      await loadScript('athlete-offline.js');
      const packed = Uint8Array.from(atob(globalThis.PakerekAthleteGzip), (c) => c.charCodeAt(0));
      if (typeof DecompressionStream === 'undefined') {
        await loadScript('three-gltf.min.js');
        return globalThis.PakerekAvatarEngine.gunzipSync(packed).buffer;
      }
      const data = new Blob([packed]).stream().pipeThrough(new DecompressionStream('gzip'));
      return new Response(data).arrayBuffer();
    }
    const response = await fetch(directory + 'pakerek-athlete.glb');
    if (!response.ok) throw new Error('Błąd odczytu modelu: ' + response.status);
    return response.arrayBuffer();
  }

  // WebGL 1 has too few vertex attributes for twelve simultaneous position and normal targets.
  // Bake just the shape edits on those devices. The skeleton still animates on the GPU.
  function legacyMorphs(mesh) {
    const geometry = mesh.geometry;
    const names = Object.keys(mesh.morphTargetDictionary);
    const previous = new Float32Array(names.length).fill(-1);
    const channels = ['position', 'normal'].map((name) => ({
      output: geometry.attributes[name], base: geometry.attributes[name].array.slice(),
      deltas: geometry.morphAttributes[name].map((attribute) => attribute.array),
    }));
    geometry.morphAttributes = {};
    return (shape) => {
      if (names.every((name, i) => previous[i] === (shape[name] ?? 0))) return;
      names.forEach((name, i) => { previous[i] = shape[name] ?? 0; });
      for (const {output, base, deltas} of channels) {
        output.array.set(base);
        for (let i = 0; i < names.length; i++) {
          if (!previous[i]) continue;
          const factor = previous[i] / 100;
          const delta = deltas[mesh.morphTargetDictionary[names[i]]];
          for (let j = 0; j < delta.length; j++) output.array[j] += factor * delta[j];
        }
        output.needsUpdate = true;
      }
    };
  }

  async function create(canvas) {
    const options = {alpha: true, antialias: true};
    const modern = canvas.getContext('webgl2', options);
    const context = modern ?? canvas.getContext('webgl', options);
    if (!context || (!modern && (!context.getExtension('OES_texture_float') ||
        !context.getParameter(context.MAX_VERTEX_TEXTURE_IMAGE_UNITS)))) return null;
    bytes ??= readModel().catch((error) => { bytes = undefined; throw error; });
    const [, data] = await Promise.all([loadScript('three-gltf.min.js'), bytes]);
    if (!canvas.isConnected || context.isContextLost()) return null;
    const engine = globalThis.PakerekAvatarEngine;
    const gltf = await new engine.GLTFLoader().parseAsync(data, '');
    const renderer = new engine.WebGLRenderer({canvas, context, alpha: true, antialias: true});
    renderer.setSize(canvas.width, canvas.height, false);
    renderer.setClearColor(0, 0);
    renderer.outputColorSpace = engine.SRGBColorSpace;

    const scene = new engine.Scene();
    const model = gltf.scene;
    scene.add(model);
    const aspect = canvas.width / canvas.height;
    const halfHeight = .995;
    const camera = new engine.OrthographicCamera(-halfHeight * aspect, halfHeight * aspect, halfHeight, -halfHeight, .1, 15);
    camera.position.set(0, 1.26, 3.8);
    camera.lookAt(0, .86, 0);

    scene.add(new engine.HemisphereLight(0xfff8ef, 0xbfb8c8, 1.25));
    const key = new engine.DirectionalLight(0xfff1de, 2.0);
    key.position.set(-2.2, 3.6, 3.1);
    scene.add(key);
    const rim = new engine.DirectionalLight(0xdcd7ff, 1.6);
    rim.position.set(2.6, 2.2, -2.0);
    scene.add(rim);
    const podium = new engine.Mesh(new engine.CircleGeometry(.51, 72), new engine.MeshBasicMaterial({color: 0x2d233b}));
    podium.rotation.x = -Math.PI / 2;
    podium.position.y = -.023;
    scene.add(podium);

    const shapes = [];
    const cpuShapes = [];
    model.traverse((object) => {
      if (object.isSkinnedMesh) object.frustumCulled = false;
      if (!object.morphTargetDictionary) return;
      if (modern) shapes.push(object);
      else cpuShapes.push(legacyMorphs(object));
    });
    const mixer = new engine.AnimationMixer(model);
    const clip = gltf.animations.find((item) => item.name === 'Squat');
    const action = mixer.clipAction(clip);
    action.play();

    function draw(shape, depth, angle) {
      for (const fit of cpuShapes) fit(shape);
      for (const mesh of shapes) {
        for (const [name, index] of Object.entries(mesh.morphTargetDictionary)) {
          mesh.morphTargetInfluences[index] = (shape[name] ?? 0) / 100;
        }
      }
      // The first half of the exported rep goes from A-pose to the lowest position.
      mixer.setTime(depth * clip.duration / 2);
      model.rotation.y = angle;
      renderer.render(scene, camera);
    }

    function dispose() {
      mixer.stopAllAction();
      mixer.uncacheRoot(model);
      const geometries = new Set();
      const materials = new Set();
      const textures = new Set();
      const skeletons = new Set();
      scene.traverse((object) => {
        if (object.geometry) geometries.add(object.geometry);
        if (object.material) materials.add(object.material);
        if (object.skeleton) skeletons.add(object.skeleton);
      });
      for (const geometry of geometries) geometry.dispose();
      for (const material of materials) {
        if (material.map) textures.add(material.map);
        material.dispose();
      }
      for (const texture of textures) {
        texture.image?.close?.();
        texture.dispose();
      }
      for (const skeleton of skeletons) skeleton.dispose();
      renderer.dispose();
      if (!context.isContextLost()) renderer.forceContextLoss();
    }
    return {draw, dispose};
  }

  return {create};
})();
