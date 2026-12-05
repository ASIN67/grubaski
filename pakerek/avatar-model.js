'use strict';

globalThis.PakerekAvatarModel = (() => {
  const params = globalThis.PakerekBodyParams;
  const directory = './assets/avatar/';
  const scripts = new Map();
  const files = new Map();

  function cached(map, key, read) {
    if (!map.has(key)) map.set(key, read().catch(error => { map.delete(key); throw error; }));
    return map.get(key);
  }

  function script(name) {
    return cached(scripts, name, () => new Promise((resolve, reject) => {
      const tag = document.createElement('script');
      tag.src = directory + name;
      tag.onload = resolve;
      tag.onerror = () => { tag.remove(); reject(new Error('Błąd odczytu ' + name)); };
      document.head.append(tag);
    }));
  }

  const suffix = gender => gender === 'female' ? '-female' : '';
  const filename = gender => 'pakerek-athlete' + suffix(gender) + '.glb';

  function modelBytes(gender) {
    if (!Object.hasOwn(params.ranges, gender)) throw new TypeError('gender');
    return cached(files, gender, async () => {
      if (location.protocol !== 'file:') {
        const response = await fetch(directory + filename(gender));
        if (!response.ok) throw new Error('Błąd odczytu ' + filename(gender));
        return response.arrayBuffer();
      }
      await script('athlete' + suffix(gender) + '-offline.js');
      const packed = Uint8Array.from(atob(globalThis.PakerekAthleteData[gender]), c => c.charCodeAt(0));
      if (typeof DecompressionStream !== 'undefined') {
        return new Response(new Blob([packed]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
      }
      await script('three-gltf.min.js');
      return globalThis.PakerekAvatarEngine.gunzipSync(packed).buffer;
    });
  }

  async function download(gender) {
    const blob = new Blob([await modelBytes(gender)], {type: 'model/gltf-binary'});
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = filename(gender);
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 30000);
  }

  // WebGL 1 has a small vertex attribute budget. Compose shape edits once, then skin on the GPU.
  function shapeWriter(mesh, modern) {
    const entries = Object.entries(mesh.morphTargetDictionary);
    if (modern) return weights => {
      for (const [name, i] of entries) mesh.morphTargetInfluences[i] = weights[name];
    };
    const geometry = mesh.geometry;
    const channels = ['position', 'normal'].map(name => ({
      output: geometry.attributes[name], base: geometry.attributes[name].array.slice(),
      deltas: geometry.morphAttributes[name].map(attribute => attribute.array),
    }));
    geometry.morphAttributes = {};
    return weights => {
      for (const {output, base, deltas} of channels) {
        output.array.set(base);
        for (const [name, i] of entries) {
          const weight = weights[name];
          if (!weight) continue;
          for (let j = 0; j < base.length; j++) output.array[j] += weight * deltas[i][j];
        }
        output.needsUpdate = true;
      }
    };
  }

  function character(engine, gltf, modern) {
    const root = gltf.scene;
    const materials = new Map();
    const meshes = [], writers = [];
    const geometries = new Set(), skeletons = new Set(), textures = new Set();
    root.traverse(object => {
      if (!object.isMesh) return;
      object.frustumCulled = false;
      object.castShadow = true;
      object.receiveShadow = modern;
      geometries.add(object.geometry);
      if (object.skeleton) skeletons.add(object.skeleton);
      const material = object.material;
      materials.set(material.name, material);
      meshes.push([object, material]);
      if (object.morphTargetDictionary) writers.push(shapeWriter(object, modern));
      for (const value of Object.values(material)) if (value?.isTexture) textures.add(value);
    });
    const mixer = new engine.AnimationMixer(root);
    const clip = gltf.animations.find(item => item.name === 'Squat');
    mixer.clipAction(clip).play();
    const skin = materials.get('Skin');
    const skinWhite = new engine.Color(params.palette.skinHex);
    const irises = {value: new engine.Color()};
    // The light sclera and dark pupil keep their luminance while grey iris fibres receive the tint.
    materials.get('Eyes').onBeforeCompile = shader => {
      shader.uniforms.irisTint = irises;
      shader.fragmentShader = 'uniform vec3 irisTint;\n' + shader.fragmentShader.replace('#include <map_fragment>',
        '#include <map_fragment>\nfloat eyeLuma = dot(diffuseColor.rgb,vec3(.2126,.7152,.0722));\n' +
        'diffuseColor.rgb *= mix(vec3(1.),irisTint,(1.-smoothstep(.25,.68,eyeLuma))*smoothstep(.002,.035,eyeLuma));');
    };
    const referenceHeight = gltf.parser.json.asset.extras.heightMeters;

    function apply(p) {
      root.scale.setScalar(p.heightCm / 100 / referenceHeight);
      const weights = params.morphWeights(p);
      for (const write of writers) write(weights);
      const a = p.appearance;
      skin.color.set(a.skinHex);
      skin.color.setRGB(skin.color.r / skinWhite.r, skin.color.g / skinWhite.g, skin.color.b / skinWhite.b);
      const adiposity = (params.fatCoordinate(p.bodyFatPct, p.gender) + 1) / 2;
      skin.normalScale.setScalar(.36 - .24 * adiposity);
      for (const [name, key] of Object.entries({Hair: 'hairHex', Brows: 'browHex', Jersey: 'topHex',
        SportsBra: 'topHex', Shorts: 'shortsHex', Trainers: 'shoesHex'})) {
        const material = materials.get(name);
        if (material) material.color.set(a[key]);
      }
      irises.value.set(a.eyeHex).multiplyScalar(2.2);
      for (const [mesh, original] of meshes) {
        mesh.material = original.name === 'Jersey' && a.outfit === 'assessment' ? skin : original;
      }
    }

    function dispose() {
      mixer.stopAllAction();
      mixer.uncacheRoot(root);
      for (const geometry of geometries) geometry.dispose();
      for (const material of materials.values()) material.dispose();
      for (const texture of textures) { texture.image?.close?.(); texture.dispose(); }
      for (const skeleton of skeletons) skeleton.dispose();
    }
    return {root, apply, pose: depth => mixer.setTime(depth * clip.duration / 2), dispose};
  }

  async function create(canvas, initial = {}, onView = () => {}) {
    const options = {alpha: true, antialias: true};
    const modern = canvas.getContext('webgl2', options);
    const context = modern ?? canvas.getContext('webgl', options);
    if (!context || (!modern && (!context.getExtension('OES_texture_float') ||
        !context.getParameter(context.MAX_VERTEX_TEXTURE_IMAGE_UNITS)))) return null;
    await script('three-gltf.min.js');
    if (!canvas.isConnected || context.isContextLost()) return null;
    const E = globalThis.PakerekAvatarEngine;
    const renderer = new E.WebGLRenderer({canvas, context, ...options});
    renderer.setClearColor(0, 0);
    renderer.outputColorSpace = E.SRGBColorSpace;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = E.PCFSoftShadowMap;
    const scene = new E.Scene();
    scene.add(new E.HemisphereLight(0xfffaf3, 0xb9aebe, 1.22));
    const key = new E.DirectionalLight(0xffeee0, 2.15);
    key.position.set(-2.6, 4.8, 2.9);
    key.castShadow = true;
    key.shadow.mapSize.set(1024, 1024);
    Object.assign(key.shadow.camera, {left: -1.65, right: 1.65, top: 2.0, bottom: -1.55, near: .5, far: 9});
    key.shadow.camera.updateProjectionMatrix();
    key.shadow.bias = -.0004;
    key.shadow.normalBias = .008;
    scene.add(key);
    const rim = new E.DirectionalLight(0xe5edff, 1.1);
    rim.position.set(1.7, 2.0, -2.6);
    scene.add(rim);
    const floor = new E.Mesh(new E.CircleGeometry(2.3, 64), new E.ShadowMaterial({opacity: .22}));
    floor.rotation.x = -Math.PI / 2;
    floor.position.y = -.018;
    floor.receiveShadow = true;
    scene.add(floor);

    const camera = new E.PerspectiveCamera(32, 1, .05, 25);
    const orbit = new E.OrbitControls(camera, canvas);
    const distance = 3.85;
    orbit.enablePan = false;
    orbit.minDistance = distance / 2.5;
    orbit.maxDistance = distance * 1.28;
    orbit.minPolarAngle = Math.PI * .38;
    orbit.maxPolarAngle = Math.PI * .58;
    orbit.rotateSpeed = .78;
    let desired, current, depth = 0, generation = 0, disposed = false;
    const characters = new Map();
    const render = () => { if (!disposed) renderer.render(scene, camera); };
    const view = () => ({angle: ((orbit.getAzimuthalAngle() * 180 / Math.PI) % 360 + 360) % 360,
      tilt: 90 - orbit.getPolarAngle() * 180 / Math.PI, zoom: distance / orbit.getDistance()});

    function setView(patch) {
      const v = {...view(), ...patch};
      const r = Math.max(orbit.minDistance, Math.min(orbit.maxDistance, distance / v.zoom));
      const polar = Math.max(orbit.minPolarAngle, Math.min(orbit.maxPolarAngle, (90 - v.tilt) * Math.PI / 180));
      camera.position.setFromSphericalCoords(r, polar, v.angle * Math.PI / 180).add(orbit.target);
      orbit.update();
      render();
    }

    function resized() {
      const width = Math.max(1, canvas.clientWidth), height = Math.max(1, canvas.clientHeight);
      renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
      renderer.setSize(width, height, false);
      camera.aspect = width / height;
      camera.updateProjectionMatrix();
      render();
    }
    function changed() { onView(view()); render(); }
    orbit.addEventListener('change', changed);
    const observer = new ResizeObserver(resized);
    observer.observe(canvas);
    window.addEventListener('resize', resized);
    orbit.target.set(0, .87, 0);
    setView({angle: 0, tilt: 3, zoom: 1});
    resized();

    async function applyBodyParams(patch) {
      const next = params.applyBodyParams(patch, desired);
      desired = next;
      const ticket = ++generation;
      let model = current;
      if (!model || model.gender !== next.gender) {
        model = await cached(characters, next.gender, async () => {
          const parsed = await new E.GLTFLoader().parseAsync(await modelBytes(next.gender), '');
          const item = character(E, parsed, !!modern);
          item.gender = next.gender;
          return item;
        });
      }
      if (disposed || ticket !== generation) return;
      if (current !== model) {
        if (current) scene.remove(current.root);
        scene.add(model.root);
        current = model;
      }
      model.apply(next);
      model.pose(depth);
      const newCenter = next.heightCm * .005;
      camera.position.y += newCenter - orbit.target.y;
      orbit.target.y = newCenter;
      orbit.update();
      render();
      return next;
    }

    function setPose(value) {
      depth = Math.max(0, Math.min(1, value));
      current?.pose(depth);
      render();
    }
    function dispose() {
      if (disposed) return;
      disposed = true;
      observer.disconnect();
      window.removeEventListener('resize', resized);
      orbit.removeEventListener('change', changed);
      orbit.dispose();
      for (const task of characters.values()) task.then(item => item.dispose(), () => {});
      floor.geometry.dispose();
      floor.material.dispose();
      key.shadow.dispose();
      renderer.dispose();
      if (!context.isContextLost()) renderer.forceContextLoss();
    }
    try { await applyBodyParams(initial); } catch (error) { dispose(); throw error; }
    return {applyBodyParams, setPose, setView, getView: view, dispose};
  }

  return {create, download};
})();
