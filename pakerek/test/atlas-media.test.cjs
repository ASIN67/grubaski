'use strict';

const assert = require('node:assert/strict');
const {existsSync} = require('node:fs');
const path = require('node:path');
const test = require('node:test');

require('../catalog-expansion.js');
require('../catalog.js');
require('../core.js');
require('../views.js');

const {exercises} = globalThis.PakerekCatalog;
const views = globalThis.PakerekViews;

test('every exercise registered with a local clip has a playable asset and poster', () => {
  for (const exercise of exercises) {
    const markup = views.exerciseDetails(exercise.id, true, false);
    const hasVideo = exercise.techniqueVideo || exercise.repdbDemo || exercise.illustratedDemo?.video;
    assert.doesNotMatch(markup, /Zobacz animację w źródle/, exercise.id);
    if (!hasVideo) {
      assert.doesNotMatch(markup, /<video\b/, exercise.id);
      continue;
    }

    const source = markup.match(/<video[^>]*\ssrc="(\.\/assets\/[^"]+\.mp4)"/)?.[1];
    const poster = markup.match(/<video[^>]*\sposter="(\.\/assets\/[^"]+\.webp)"/)?.[1];
    assert.ok(source && existsSync(path.join(__dirname, '..', source)), exercise.id);
    assert.ok(poster && existsSync(path.join(__dirname, '..', poster)), exercise.id);
  }
});

test('the clips filter includes exercises with imported media', () => {
  const filters = {query: 'barbell bench press', group: '', gear: '', onlyVideo: true};
  assert.match(views.atlasResults(filters, []), /data-id="atlas-0025"/);
  const markup = views.exerciseDetails('atlas-0025', true, false);
  assert.match(markup, /src="\.\/assets\/animation\/atlas-0025\.mp4"/);
  assert.match(markup, /Schemat ruchu · Flow Exercise Dataset/);
});
