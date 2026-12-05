'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {test} = require('node:test');
const {gunzipSync} = require('node:zlib');

const api = require('../avatar-params.js');

for (const gender of ['male', 'female']) test(gender + ' opening Pakerek from disk uses the same rig and shape keys as the downloadable GLB', () => {
  const directory = path.join(__dirname, '..', 'assets', 'avatar');
  const suffix = gender === 'male' ? '' : '-female';
  const asset = fs.readFileSync(path.join(directory, `pakerek-athlete${suffix}.glb`));
  const script = fs.readFileSync(path.join(directory, `athlete${suffix}-offline.js`), 'ascii');
  const context = {};
  require('node:vm').runInNewContext(script, context);
  assert.deepEqual(gunzipSync(Buffer.from(context.PakerekAthleteData[gender], 'base64')), asset);

  const doc = JSON.parse(asset.subarray(20, 20 + asset.readUInt32LE(12)).toString('utf8'));
  const body = doc.meshes.find((mesh) => mesh.name === 'Athlete');
  const names = body.extras.targetNames;
  assert.equal(names.filter((name) => name.startsWith('Muscle_')).length, 7);
  assert.deepEqual([...names].sort(), Object.keys(api.morphWeights(api.defaults(gender))).sort());
  assert.equal(doc.asset.extras.gender, gender);
  assert.equal(doc.skins[0].joints.length, 53);
  assert.ok(doc.materials.find(m => m.name === 'Skin').normalTexture);
  assert.ok(doc.extensions.KHR_materials_variants);
  assert.ok(body.primitives.every((primitive) => primitive.targets.length === names.length));
  assert.ok(doc.animations.some((clip) => clip.name === 'Squat'));
});

test('anchors, simultaneous extremes and interpolation for both bodies', () => {
  for (const [gender, [low, mid, high]] of Object.entries(api.ranges)) {
    const zones = Object.fromEntries(Object.keys(api.defaults().zones).map(k => [k, 1]));
    for (const bodyFatPct of [low, mid, high, (mid + high) / 2]) {
      const w = api.morphWeights(api.applyBodyParams({gender, bodyFatPct, zones, muscleMassFactor: 1}));
      assert.equal(w.Weight_Thin, +(bodyFatPct === low));
      assert.equal(w.Fat_Overall, Math.max(0, (bodyFatPct - mid) / (high - mid)));
      assert.ok(Object.values(w).every(x => x >= 0 && x <= 1));
    }
  }
});

test('patches preserve other zones, remap BF and reject invalid input', () => {
  const a = api.applyBodyParams({bodyFatPct: 7, zones: {Fat_Hips: .4}});
  const b = api.applyBodyParams({gender: 'female', heightCm: 300, appearance: {skinHex: '#AAFFFF'}}, a);
  assert.equal(b.heightCm, 215);
  assert.equal(b.bodyFatPct, 14);
  assert.deepEqual(a.zones, b.zones);
  assert.notEqual(a.zones, b.zones);
  assert.equal(b.appearance.skinHex, '#aaffff');
  for (const patch of [{gender: 'x'}, {heightCM: 170}, {bodyFatPct: null}, {heightCm: NaN}, {zones: {typo: 1}},
    {appearance: {outfit: 'x'}}, {appearance: {eyeHex: 'red'}}]) {
    assert.throws(() => api.applyBodyParams(patch), TypeError);
  }
});
