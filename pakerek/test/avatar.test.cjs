'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {test} = require('node:test');
const {gunzipSync} = require('node:zlib');

test('opening Pakerek from disk uses the same rig and shape keys as the downloadable GLB', () => {
  const directory = path.join(__dirname, '..', 'assets', 'avatar');
  const asset = fs.readFileSync(path.join(directory, 'pakerek-athlete.glb'));
  const script = fs.readFileSync(path.join(directory, 'athlete-offline.js'), 'ascii');
  const match = /^globalThis\.PakerekAthleteGzip="([\w+/=]+)";\s*$/.exec(script);
  assert.ok(match);
  assert.ok(gunzipSync(Buffer.from(match[1], 'base64')).equals(asset));

  const doc = JSON.parse(asset.subarray(20, 20 + asset.readUInt32LE(12)).toString('utf8'));
  const body = doc.meshes.find((mesh) => mesh.name === 'Athlete');
  const names = body.extras.targetNames;
  assert.equal(names.filter((name) => name.startsWith('Muscle_')).length, 7);
  assert.equal(names.filter((name) => name.startsWith('Fat_')).length, 5);
  assert.ok(body.primitives.every((primitive) => primitive.targets.length === names.length));
  assert.ok(doc.animations.some((clip) => clip.name === 'Squat'));
});
