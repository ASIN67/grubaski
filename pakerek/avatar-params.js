'use strict';

globalThis.PakerekBodyParams = (() => {
  // Artist-defined anchors for a visual model. Values between anchors interpolate continuously.
  const ranges = Object.freeze({male: Object.freeze([7, 19, 45]), female: Object.freeze([14, 27, 50])});
  const muscles = Object.freeze({
    Muscle_Deltoids: 'Barki', Muscle_Pectorals: 'Klatka piersiowa', Muscle_Lats: 'Plecy',
    Muscle_Biceps: 'Bicepsy', Muscle_Triceps: 'Tricepsy', Muscle_Quadriceps: 'Przód ud', Muscle_Calves: 'Łydki',
  });
  const fat = Object.freeze({
    Fat_Abdomen_Visceral: 'Wysunięcie brzucha', Fat_Abdomen_Subcutaneous: 'Warstwa wokół talii',
    Fat_Chest: 'Klatka piersiowa', Fat_Thighs: 'Uda', Fat_Hips: 'Biodra', Fat_BackFlanks: 'Plecy i boki',
    Fat_Glutes: 'Pośladki', Fat_Arms: 'Ramiona', Fat_Calves: 'Łydki', Fat_NeckFace: 'Szyja i podbródek',
  });
  const palette = Object.freeze({skinHex: '#d9ab90', hairHex: '#534039', browHex: '#56423a',
    eyeHex: '#695544', topHex: '#78848b', shortsHex: '#3e4950', shoesHex: '#dedede'});
  const zoneNames = Object.keys({...muscles, ...fat});

  function number(value, min, max, name) {
    if (typeof value !== 'number' || !Number.isFinite(value)) throw new TypeError(name);
    return Math.max(min, Math.min(max, value));
  }

  function defaults(gender = 'male') {
    if (typeof gender !== "string" || !Object.hasOwn(ranges, gender)) throw new TypeError('gender');
    return {gender, heightCm: gender === 'male' ? 175 : 165, bodyFatPct: ranges[gender][1],
      muscleMassFactor: .5, zones: Object.fromEntries(zoneNames.map(name => [name, 0])),
      appearance: {...palette, outfit: 'training'}};
  }

  function fatCoordinate(pct, gender) {
    const [low, middle, high] = ranges[gender];
    return (pct - middle) / (pct < middle ? middle - low : high - middle);
  }

  function record(value, name) {
    if (!value || Array.isArray(value) || typeof value !== 'object') throw new TypeError(name);
    return value;
  }

  function applyBodyParams(patch = {}, previous) {
    record(patch, 'bodyParams');
    const gender = patch.gender ?? previous?.gender ?? 'male';
    const initial = defaults(gender);
    for (const key of Object.keys(patch)) {
      if (!Object.hasOwn(initial, key) || patch[key] === null) throw new TypeError(key);
    }
    const base = previous ?? initial;
    const [low, middle, high] = ranges[gender];
    const relativeFat = fatCoordinate(base.bodyFatPct, base.gender);
    const remapped = middle + relativeFat * (relativeFat < 0 ? middle - low : high - middle);
    const next = {gender, heightCm: number(patch.heightCm ?? base.heightCm, 140, 215, 'heightCm'),
      bodyFatPct: number(patch.bodyFatPct ?? remapped, low, high, 'bodyFatPct'),
      muscleMassFactor: number(patch.muscleMassFactor ?? base.muscleMassFactor, 0, 1, 'muscleMassFactor'),
      zones: {...base.zones}, appearance: {...base.appearance}};
    for (const [name, value] of Object.entries(record(patch.zones ?? {}, 'zones'))) {
      if (!zoneNames.includes(name)) throw new TypeError('zones.' + name);
      next.zones[name] = number(value, 0, 1, name);
    }
    for (const [name, value] of Object.entries(record(patch.appearance ?? {}, 'appearance'))) {
      if (name === 'outfit') {
        if (!['training', 'assessment'].includes(value)) throw new TypeError(name);
        next.appearance.outfit = value;
      } else {
        if (!Object.hasOwn(palette, name) || typeof value !== 'string' || !/^#[0-9a-f]{6}$/i.test(value)) throw new TypeError(name);
        next.appearance[name] = value.toLowerCase();
      }
    }
    return next;
  }

  function morphWeights(params) {
    const f = fatCoordinate(params.bodyFatPct, params.gender);
    const m = 2 * params.muscleMassFactor - 1;
    const heavy = Math.max(0, f);
    const weights = {Weight_Thin: Math.max(0, -f), Fat_Overall: heavy,
      Build_Light: Math.max(0, -m), Build_Athletic: Math.max(0, m) * (1 - .25 * heavy)};
    for (const name of zoneNames) {
      // Local volume remains adjustable at both endpoints. Fat smooths surface definition.
      const attenuation = Object.hasOwn(muscles, name) ? .46 : .38;
      weights[name] = params.zones[name] * (1 - attenuation * heavy);
    }
    return weights;
  }

  return {ranges, muscles, fat, palette, defaults, applyBodyParams, morphWeights, fatCoordinate};
})();
if (typeof module !== 'undefined') module.exports = globalThis.PakerekBodyParams;
