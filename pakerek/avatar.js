'use strict';

globalThis.PakerekAvatar = (() => {
  const api = globalThis.PakerekBodyParams;
  const storeKey = 'pakerek.avatar.body.v2';
  const proportions = {shoulders: 100, waist: 100, thighs: 100};
  const planarControls = {shoulders: 'Szerokość barków', waist: 'Szerokość talii', thighs: 'Grubość ud'};
  const colors = {skinHex: 'Skóra', hairHex: 'Włosy', browHex: 'Brwi', eyeHex: 'Tęczówki',
    topHex: 'Góra stroju', shortsHex: 'Spodenki', shoesHex: 'Buty'};
  let state;
  function read() {
    try { return api.applyBodyParams(JSON.parse(localStorage.getItem(storeKey)) ?? {}); }
    catch { return api.defaults(); }
  }
  function save() { try { localStorage.setItem(storeKey, JSON.stringify(state)); } catch { /* Optional on file:// */ } }
  function range(name, label, min, max, value, unit = '') {
    return `<label class="field"><span>${label} <output>${value}${unit}</output></span>
      <input type="range" name="${name}" min="${min}" max="${max}" step="1" value="${value}" data-unit="${unit}"></label>`;
  }
  function zones(labels) {
    return Object.entries(labels).map(([name,label]) => range(name,label,0,100,Math.round(state.zones[name]*100),'%')).join('');
  }

  function view() {
    state = read();
    const [min,,max] = api.ranges[state.gender];
    return `<header class="page-title"><div><h1>Awatar</h1></div><a class="button" href="#postepy">Wróć do postępów</a></header>
    <div class="avatar-layout"><section class="panel avatar-stage" aria-label="Podgląd awatara">
      <canvas width="800" height="680" role="img" aria-label="Sylwetka 3D"></canvas>
      <p class="subtle" role="status" data-avatar-loading>Wczytywanie modelu 3D…</p>
      <div class="avatar-rotation" hidden><div class="avatar-presets" aria-label="Ujęcie">
        <button type="button" class="button" data-angle="0">Przód</button>
        <button type="button" class="button" data-angle="90">Bok</button>
        <button type="button" class="button" data-angle="180">Tył</button>
        <button type="button" class="button" data-zoom="1.2" aria-label="Przybliż">+</button>
        <button type="button" class="button" data-zoom="0.833333" aria-label="Oddal">−</button></div>
        <label for="avatar-angle"><strong>Obrót 360°</strong><span data-avatar-angle></span></label>
        <input id="avatar-angle" type="range" min="0" max="360" step="1" aria-describedby="avatar-rotation-help">
        <p class="subtle" id="avatar-rotation-help">Przeciągnij, aby obrócić lub pochylić widok. Zbliż dwoma palcami lub kółkiem myszy.</p></div>
      <p class="subtle" data-avatar-fallback hidden>Uproszczony podgląd 2D. Pełny model możesz pobrać w formacie GLB.</p>
      <div class="progress-actions"><button type="button" class="button button-primary" data-avatar-play disabled>Pokaż przysiad</button>
        <button type="button" class="button" data-download>Pobierz bazę GLB</button></div></section>
      <section class="panel avatar-controls" aria-label="Parametry modelu">
        <fieldset data-body disabled><legend>Sylwetka</legend>
          <label class="field">Wariant<select name="gender"><option value="male">Męski</option><option value="female">Żeński</option></select></label>
          <label class="field">Strój<select name="outfit"><option value="training">Treningowy</option><option value="assessment">Ocena sylwetki</option></select></label>
          ${range('heightCm','Wzrost',140,215,state.heightCm,' cm')}
          ${range('bodyFatPct','Tkanka tłuszczowa',min,max,Math.round(state.bodyFatPct),'%')}
          ${range('muscleMassFactor','Umięśnienie',0,100,Math.round(state.muscleMassFactor*100),'%')}
        </fieldset>
        <details data-body><summary>Mięśnie</summary><fieldset data-avatar-zones disabled><legend class="sr-only">Mięśnie</legend>${zones(api.muscles)}</fieldset></details>
        <details data-body><summary>Rozkład tkanki tłuszczowej</summary><fieldset data-avatar-zones disabled><legend class="sr-only">Tkanka tłuszczowa</legend>${zones(api.fat)}</fieldset></details>
        <details data-body><summary>Kolory</summary><fieldset data-avatar-zones disabled><legend class="sr-only">Kolory</legend>
          ${Object.entries(colors).map(([key,label]) => `<label class="field">${label}<input type="color" name="${key}" value="${state.appearance[key]}"></label>`).join('')}</fieldset></details>
        <button type="button" class="button" data-body data-reset>Przywróć ustawienia początkowe</button>
        <fieldset data-avatar-planar hidden><legend>Proporcje 2D</legend>${Object.entries(planarControls).map(([n,l]) => range(n,l,75,125,proportions[n],'%')).join('')}</fieldset>
      </section></div>`;
  }

  function mount(screen) {
    let canvas = screen.querySelector('.avatar-stage canvas');
    const find = s => screen.querySelector(s);
    const play = find('[data-avatar-play]'), loading = find('[data-avatar-loading]');
    const slider = find('#avatar-angle'), rotation = find('.avatar-rotation'), controls = find('.avatar-controls');
    let active = true, model, context, depth = 0, frame = null, start;
    let revision = 0;
    function reflect() {
      const bf = find('[name="bodyFatPct"]');
      [bf.min,,bf.max] = api.ranges[state.gender];
      const values = {...state.appearance, gender: state.gender, heightCm: state.heightCm,
        bodyFatPct: Math.round(state.bodyFatPct), muscleMassFactor: Math.round(state.muscleMassFactor * 100)};
      for (const [key,value] of Object.entries(state.zones)) values[key] = Math.round(value * 100);
      for (const [name,value] of Object.entries(values)) {
        const input = controls.querySelector('[name="'+name+'"]');
        input.value = value;
        if (input.type === 'range') input.closest('label').querySelector('output').value = value + input.dataset.unit;
      }
    }
    function render() {
      if (model) model.setPose(depth);
      else if (context) draw(context, proportions, depth);
    }
    function showFallback() {
      canvas.removeEventListener('webglcontextlost', showFallback);
      model?.dispose();
      model = null;
      const replacement = canvas.cloneNode(true);
      replacement.width = 800; replacement.height = 680;
      replacement.classList.remove('avatar-rotatable');
      replacement.setAttribute('aria-label','Uproszczona postać 2D');
      canvas.replaceWith(replacement);
      canvas = replacement;
      context = canvas.getContext('2d');
      context?.scale(canvas.width / 320, canvas.height / 272);
      rotation.hidden = true;
      loading.hidden = true;
      for (const group of controls.querySelectorAll('[data-body]')) group.hidden = true;
      find('[data-avatar-planar]').hidden = false;
      find('[data-avatar-fallback]').hidden = false;
      play.disabled = !context;
      render();
    }

    async function update(patch) {
      const ticket = ++revision;
      const previous = state;
      state = api.applyBodyParams(patch, state);
      reflect();
      try {
        await model.applyBodyParams(state);
        if (active && ticket === revision) save();
      } catch {
        if (!active || ticket !== revision) return;
        state = previous;
        reflect();
        loading.textContent = 'Nie udało się wczytać wybranego modelu.';
        loading.hidden = false;
      }
    }
    function onView(v) {
      const angle = Math.round(v.angle) % 360;
      slider.value = angle;
      slider.setAttribute('aria-valuetext', angle + '°');
      find('[data-avatar-angle]').textContent = angle + '°';
    }
    controls.addEventListener('input', event => {
      const el = event.target, name = el.name;
      if (!name) return;
      if (el.closest('[data-avatar-planar]')) {
        proportions[name] = el.valueAsNumber;
        el.closest('label').querySelector('output').value = el.value + '%';
        render();
      } else if (Object.hasOwn(state.zones, name)) update({zones: {[name]: el.valueAsNumber / 100}});
      else if (Object.hasOwn(state.appearance, name)) update({appearance: {[name]: el.value}});
      else if (name === 'gender') update({gender: el.value});
      else update({[name]: name === 'muscleMassFactor' ? el.valueAsNumber / 100 : el.valueAsNumber});
    });
    function stop() {
      cancelAnimationFrame(frame);
      depth = 0; frame = null; start = undefined;
      play.textContent = 'Pokaż przysiad';
      render();
    }
    function animate(time) {
      if (!active) return;
      start ??= time;
      const progress = (time - start) / 2400;
      if (progress >= 1) return stop();
      depth = (1 - Math.cos(progress * 2 * Math.PI)) / 2;
      render();
      frame = requestAnimationFrame(animate);
    }
    play.addEventListener('click', () => {
      if (frame !== null) return stop();
      play.textContent = 'Zatrzymaj przysiad';
      frame = requestAnimationFrame(animate);
    });
    find('[data-reset]').addEventListener('click', () => {
      stop();
      model.setView({angle: 0, tilt: 3, zoom: 1});
      update(api.defaults(state.gender));
    });
    find('[data-download]').addEventListener('click', () => globalThis.PakerekAvatarModel.download(state.gender).catch(() => {
      loading.textContent = 'Nie udało się pobrać modelu.'; loading.hidden = false;
    }));
    slider.addEventListener('input', () => model?.setView({angle: slider.valueAsNumber}));
    rotation.addEventListener('click', event => {
      const button = event.target.closest('button');
      if (!button || !model) return;
      if (button.hasAttribute('data-angle')) model.setView({angle: +button.dataset.angle, tilt: 0});
      else model.setView({zoom: model.getView().zoom * Number(button.dataset.zoom)});
    });
    reflect();
    globalThis.PakerekAvatarModel.create(canvas, state, onView).then(loaded => {
      if (!active) { loaded?.dispose(); return; }
      model = loaded;
      if (!model) return showFallback();
      play.disabled = false;
      loading.hidden = true;
      for (const group of controls.querySelectorAll('fieldset:not([data-avatar-planar])')) group.disabled = false;
      canvas.classList.add('avatar-rotatable');
      canvas.addEventListener('webglcontextlost', showFallback, {once: true});
      rotation.hidden = false;
    }).catch(error => {
      if (active) { console.warn('Podgląd 3D jest niedostępny.', error); showFallback(); }
    });
    return () => {
      active = false;
      cancelAnimationFrame(frame);
      canvas.removeEventListener('webglcontextlost', showFallback);
      model?.dispose();
    };
  }


  function shift(point, x, y) {
    return {x: point.x + x, y: point.y + y};
  }

  // Intersect two circles to bend the knee while the foot and segment lengths stay fixed.
  function kneeBetween(hip, ankle) {
    const dx = ankle.x - hip.x;
    const dy = ankle.y - hip.y;
    const distance = Math.hypot(dx, dy);
    const thighLength = 59;
    const shinLength = 58;
    const along = (thighLength ** 2 - shinLength ** 2 + distance ** 2) / (2 * distance);
    const bend = Math.sqrt(Math.max(0, thighLength ** 2 - along ** 2));
    return shift(hip, (dx * along + dy * bend) / distance, (dy * along - dx * bend) / distance);
  }

  function pose(depth, shoulderWidth) {
    const hips = {x: 154 - 34 * depth, y: 126 + 49 * depth};
    const tilt = .04 + .57 * depth;
    const chest = shift(hips, 58 * Math.sin(tilt), -58 * Math.cos(tilt));
    const head = shift(chest, 6 + 9 * depth, -27);
    const sides = [-1, 1].map((side) => {
      const hip = shift(hips, -side * 11, side * 4);
      const ankle = {x: 151 - side * 11, y: 242 + side * 4};
      const shoulder = shift(chest, -side * shoulderWidth * .78, side * 3);
      const upperArm = .31 * depth;
      const forearm = .12 + 1.65 * depth;
      const elbow = shift(shoulder, 32 * Math.sin(upperArm), 32 * Math.cos(upperArm));
      const hand = shift(elbow, 28 * Math.sin(forearm), 28 * Math.cos(forearm));
      return {hip, knee: kneeBetween(hip, ankle), ankle, shoulder, elbow, hand};
    });
    return {hips, head, tilt, sides};
  }

  function ellipse(ctx, point, radiusX, radiusY, color, angle = 0) {
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.ellipse(point.x, point.y, radiusX, radiusY, angle, 0, 2 * Math.PI);
    ctx.fill();
  }

  const skin = {
    lit: ['#ffcfad', '#e9a47e', '#a86053'],
    shadow: ['#dba085', '#b77b64', '#774b47'],
  };
  const violet = {
    lit: ['#c5a5ff', '#9366dc', '#533489'],
    shadow: ['#9b77d1', '#6d4ba4', '#3e285c'],
  };
  const charcoal = {
    lit: ['#666178', '#3e394e', '#231e2f'],
    shadow: ['#4e495e', '#322d42', '#1d1928'],
  };

  function shade(ctx, left, right, colors) {
    const gradient = ctx.createLinearGradient(left, 0, right, 0);
    gradient.addColorStop(0, colors[0]);
    gradient.addColorStop(.52, colors[1]);
    gradient.addColorStop(1, colors[2]);
    return gradient;
  }

  function fill(ctx, path, color) {
    ctx.fillStyle = color;
    ctx.fill(new Path2D(path));
  }

  function detail(ctx, path, width, color) {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke(new Path2D(path));
  }

  function limb(ctx, start, end, radii, colors, trim) {
    const [top, belly, bottom] = radii;
    const length = Math.hypot(end.x - start.x, end.y - start.y);
    ctx.save();
    ctx.translate(start.x, start.y);
    ctx.rotate(Math.atan2(start.x - end.x, end.y - start.y));
    fill(ctx, `M ${-top} 0
      C ${-belly} ${length * .26} ${-belly} ${length * .53} ${-bottom} ${length}
      Q 0 ${length + bottom * .52} ${bottom} ${length}
      C ${belly * .9} ${length * .53} ${belly * .9} ${length * .22} ${top} 0
      Q 0 ${-top * .8} ${-top} 0 Z`, shade(ctx, -belly, belly, colors));
    if (trim) {
      detail(ctx, `M ${-bottom * .6} ${length - 4} Q 0 ${length} ${bottom * .6} ${length - 4}`, .85, trim);
    }
    ctx.restore();
  }

  function shoe(ctx, ankle, near) {
    ctx.save();
    ctx.translate(ankle.x, ankle.y);
    ctx.scale(near ? 1 : .91, 1);
    fill(ctx, 'M-7 0 Q-6 -5 0 -6 L5 -4 Q8 2 15 3 Q23 3 23 8 Q22 11 14 11 L-5 10 Q-10 10 -9 6 Z',
      shade(ctx, -9, 23, near ? ['#fff8f1', '#d8d1e8', '#9c8fb0'] : ['#d5cbdc', '#a8a0b7', '#766d87']));
    fill(ctx, 'M-9 7 Q-4 9 10 8 Q19 8 23 6 L23 9 Q22 12 16 12 L-5 11 Q-10 11 -9 7Z',
      near ? '#eee5fa' : '#b0a4c0');
    fill(ctx, 'M-7 2 L-2 -2 L4 1 L0 5 L-7 5 Z', near ? '#8866c1' : '#644f8a');
    detail(ctx, 'M3 0 L9 1 M5 2 L11 3 M8 4 L14 5', .85, near ? '#fbf5ff' : '#e1d7ec');
    ctx.restore();
  }

  function drawLeg(ctx, side, thighWidth, near) {
    const {hip, knee, ankle} = side;
    const tone = near ? 'lit' : 'shadow';
    const hem = shift(knee, (hip.x - knee.x) * .22, (hip.y - knee.y) * .22);
    const sock = shift(ankle, (knee.x - ankle.x) * .2, (knee.y - ankle.y) * .2);
    limb(ctx, knee, ankle, [8, 11, 5], skin[tone]);
    limb(ctx, hem, knee, [8.6, 9.5, 8], skin[tone]);
    limb(ctx, hip, hem, [thighWidth * .51, thighWidth * .66, thighWidth * .45],
      charcoal[tone], '#b1a2c363');
    limb(ctx, sock, ankle, [5.1, 5.2, 5.2], near ? ['#f5eefe', '#cabfd7', '#9688a5'] : ['#cec3d7', '#aba0b8', '#7f728e']);
    shoe(ctx, ankle, near);
  }

  function drawArm(ctx, side, near) {
    const {shoulder, elbow, hand} = side;
    const tone = near ? 'lit' : 'shadow';
    const sleeve = shift(shoulder, (elbow.x - shoulder.x) * .42, (elbow.y - shoulder.y) * .42);
    limb(ctx, elbow, hand, [6.6, 8, 4.5], skin[tone]);
    limb(ctx, shoulder, elbow, [9.5, 10.2, 6.7], skin[tone]);
    limb(ctx, shoulder, sleeve, [10, 11.6, 9.1], violet[tone], '#e3d1ff80');

    ctx.save();
    ctx.translate(hand.x, hand.y);
    ctx.rotate(Math.atan2(elbow.x - hand.x, hand.y - elbow.y));
    fill(ctx, 'M-4 -1 Q-5 2 -6 5 Q-8 9 -5 10 L-3 7 Q-2 14 2 13 Q7 11 6 5 L4 -1 Z',
      shade(ctx, -5, 6, skin[tone]));
    detail(ctx, 'M0 9 Q2 10 4 8', .75, '#9d625760');
    ctx.restore();
  }

  function drawTorso(ctx, hips, tilt, shoulderWidth, waistWidth) {
    const hipWidth = 19 + (waistWidth - 18) * .4;
    ctx.save();
    ctx.translate(hips.x, hips.y);
    ctx.rotate(tilt);
    fill(ctx, `M ${-hipWidth} 3
      C ${-waistWidth} -13 ${-waistWidth} -20 ${-waistWidth} -27
      C ${-shoulderWidth - 3} -39 ${-shoulderWidth - 11} -58 -5 -63
      Q 4 -54 14 -62
      C ${shoulderWidth + 8} -59 ${shoulderWidth + 3} -43 ${waistWidth + 2} -28
      Q ${waistWidth + 1} -12 ${hipWidth} 3 Q 0 11 ${-hipWidth} 3 Z`,
      shade(ctx, -shoulderWidth, shoulderWidth, violet.lit));
    detail(ctx, 'M-5 -62 Q4 -52 14 -61', 2, '#4e317f');
    detail(ctx, `M ${-hipWidth + 4} 0 Q 1 7 ${hipWidth - 3} 0`, .9, '#e3cbff6a');
    detail(ctx, `M ${-waistWidth + 4} -21 Q -7 -16 -2 -16 M 8 -34 Q 14 -32 ${waistWidth - 2} -35`,
      1.1, '#46316355');
    fill(ctx, 'M11 -46 L17 -46 L15 -42 L10 -42 Z', '#f3e8ff');
    ctx.restore();
  }

  function eye(ctx, x, y, scale) {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    fill(ctx, 'M-4.8 1.4 Q-3 -3.4 1 -3.1 Q5 -3 5.5 .8 Q1.6 4.4 -4.8 1.4 Z', '#fff3e6');
    ellipse(ctx, {x: 1.6, y: .1}, 2.45, 2.9, '#72503c');
    ellipse(ctx, {x: 2, y: .1}, 1.35, 1.8, '#31222c');
    ellipse(ctx, {x: 1.25, y: -.9}, .65, .65, '#fff6e8');
    detail(ctx, 'M-4.8 1.4 Q-2.8 -3.1 1 -3.1 Q4 -3.1 5.5 .8', 1.05, '#603931');
    detail(ctx, 'M-5 -5.7 Q-1 -9 4.5 -6.5', 2, '#513039');
    ctx.restore();
  }

  function drawHead(ctx, head, tilt) {
    ctx.save();
    ctx.translate(head.x, head.y);
    ctx.rotate(tilt * .32);
    ellipse(ctx, {x: -17, y: 1}, 5.4, 7, '#c9876c', -.28);
    ellipse(ctx, {x: -18, y: 1}, 2.3, 4, '#a35f59', -.28);
    fill(ctx, 'M-16 -12 Q-12 -24 3 -23 Q17 -23 20 -11 Q21 -4 20 1 Q23 4 22 6 L19 7 Q18 18 10 22 Q3 25 -4 21 Q-14 16 -16 8 Q-20 -2 -16 -12 Z',
      shade(ctx, -17, 22, ['#c48168', '#f5b992', '#ec9b7a']));
    const light = ctx.createRadialGradient(-1, -8, 1, -1, -8, 20);
    light.addColorStop(0, '#ffdcc46b');
    light.addColorStop(1, '#ffdcc400');
    ellipse(ctx, {x: 1, y: -1}, 15, 16, light);
    ellipse(ctx, {x: -5, y: 8}, 5.5, 2.5, '#d6726a42', -.2);
    eye(ctx, -3, 0, 1);
    eye(ctx, 14, -1.5, .76);
    fill(ctx, 'M9 -1 Q10 2 13 5 Q14 8 9.6 8.5 Q6 8 7.3 6 Q8.7 5 9 -1 Z', '#d28267');
    detail(ctx, 'M6.5 6.4 Q7.9 7.8 10.8 7.2', .8, '#a45d54');
    fill(ctx, 'M1 12 Q6 14 14 11.6 Q11.2 17 6.6 16.4 Q3.3 16 1 12 Z', '#a65b5c');
    fill(ctx, 'M2.8 12.7 Q7 13.7 12.6 12.2 Q10.4 14.6 7 14.7 Q4.7 14.6 2.8 12.7 Z', '#fff2dd');
    detail(ctx, 'M5.5 19 Q8.9 19.8 12.5 18.1', .85, '#ffe0be7a');
    fill(ctx, 'M-17 2 Q-21 -4 -21 -12 Q-21 -20 -15 -23 Q-15 -28 -8 -29 Q-2 -33 5 -29 Q12 -32 17 -26 Q24 -25 24 -19 Q27 -16 21 -10 Q18 -13 17 -16 Q11 -9 2 -13 Q-5 -9 -12 -13 Q-13 -6 -15 -3 L-15 3 Z',
      shade(ctx, -21, 24, ['#352339', '#634038', '#2c212d']));
    detail(ctx, 'M-16 -19 Q-11 -26 -4 -23 Q1 -28 6 -25 Q13 -29 18 -23 M-12 -16 Q-6 -21 1 -19 Q7 -24 14 -20',
      1.35, '#a777596e');
    detail(ctx, 'M-11 -25 Q-6 -29 1 -27', 1.15, '#cf976663');
    ctx.restore();
  }

  function draw(ctx, shape, depth) {
    const shoulderWidth = shape.shoulders * .25;
    const waistWidth = shape.waist * .18;
    const thighWidth = shape.thighs * .235;
    const {hips, head, tilt, sides: [far, near]} = pose(depth, shoulderWidth);
    ctx.clearRect(0, 0, 320, 272);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    const shadow = ctx.createRadialGradient(156, 0, 7, 156, 0, 73);
    shadow.addColorStop(0, '#080510d9');
    shadow.addColorStop(1, '#08051000');
    ctx.save();
    ctx.translate(0, 255);
    ctx.scale(1, .14);
    ellipse(ctx, {x: 156, y: 0}, 73, 73, shadow);
    ctx.restore();
    drawLeg(ctx, far, thighWidth, false);
    drawArm(ctx, far, false);
    drawLeg(ctx, near, thighWidth, true);
    limb(ctx, shift(head, -2, 12), shift(head, -4, 31), [8.5, 9.5, 8.5], skin.shadow);
    drawTorso(ctx, hips, tilt, shoulderWidth, waistWidth);
    drawArm(ctx, near, true);
    drawHead(ctx, head, tilt);
  }

  return {view, mount};
})();
