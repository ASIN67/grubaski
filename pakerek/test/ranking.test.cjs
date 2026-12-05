'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');

require('../catalog.js');
require('../ranking.js');

const service = globalThis.StrengthRankingService;
const now = Date.UTC(2026, 0, 15, 12);
const day = 86_400_000;
const profile = {bodyweightKg: 80, gender: 'male', unitPreference: 'kg'};
const set = (exerciseId, kg, reps, fields = {}) => ({exerciseId, kg, reps, at: now, ...fields});
const session = (...sets) => ({endedAt: now, sets});
const exercise = (result, id) => result.exercises.find((entry) => entry.id === id);
const muscle = (result, id) => result.muscles.find((entry) => entry.muscleId === id);
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-8, a + ' expected near ' + b);

test('all configured lifts have 24 rising divisions and every muscle can earn a primary rank', () => {
  const definitions = Object.values(service.definitions);
  assert.ok(definitions.length >= 15);
  assert.equal(service.MUSCLES.length, 15);
  for (const {id, rankThresholds, muscleWeights} of definitions) {
    assert.ok(globalThis.PakerekCatalog.byId[id]);
    assert.equal(rankThresholds.length, 24);
    assert.ok(rankThresholds.every((ratio, index) => !index || ratio > rankThresholds[index - 1]));
    near(Object.values(muscleWeights).reduce((total, weight) => total + weight, 0), 1);
  }
  for (const {id} of service.MUSCLES) {
    assert.ok(definitions.some(({muscleWeights}) => muscleWeights[id] >= .50), id);
  }
  assert.equal(service.rankAt(0).label, 'Bronze I');
  assert.equal(service.rankAt(23).label, 'Olympian III');
});

test('the bodyweight lift uses recorded body mass, external load, twelve-rep cap and gender factor', () => {
  const log = set('wide-grip-pull-up', 2, 15, {bodyweightKg: 66});
  const result = exercise(service.calculate([session(log)],
    {...profile, gender: 'female', unitPreference: 'lbs'}, now), log.exerciseId);

  near(result.estimated1RM, 68 * 1.4);
  near(result.strengthRatio, 68 * 1.4 / 66 * 1.35);
  const threshold = result.rankThresholds[result.nextRank.rankIndex];
  near(result.nextSetKg, threshold * 66 / 1.35 / 1.4 - 66);
  near(result.kgNeededForNextRank, result.nextSetKg - log.kg);
});

test('the best absolute e1RM and the best relative score are evaluated independently', () => {
  const relative = set('dumbbell-bench-press', 40, 6, {bodyweightKg: 80});
  const absolute = set('dumbbell-bench-press', 50, 8, {bodyweightKg: 120});
  const result = exercise(service.calculate([session(relative, absolute)], profile, now), relative.exerciseId);

  assert.equal(result.bestSet, relative);
  near(result.estimated1RM, 50 * (1 + 8 / 30));
  near(result.strengthRatio, .60);
  assert.equal(result.rank.label, 'Champion I');
  near(result.progress, 0);
});

test('a below-Bronze result shows fractional progress without obtaining a rank', () => {
  const result = exercise(service.calculate([session(set('barbell-back-squat', 20, 6))], profile, now),
    'barbell-back-squat');
  assert.equal(result.rank, null);
  assert.equal(result.nextRank.label, 'Bronze I');
  near(result.progress, .5);
  near(result.nextSetKg, 40);
  near(result.kgNeededForNextRank, 20);
});

test('weekly activity counts calibrated and uncalibrated movements without a bodyweight profile', () => {
  const history = [session(
    set('dumbbell-bench-press', 25, 8, {at: now - 7 * day}),
    set('dumbbell-bench-press', 25, 8, {at: undefined}),
    set('dumbbell-bench-press', 25, 8, {at: now - 7 * day - 1}),
    set('dumbbell-bench-press', 25, 8, {at: now + 1}),
    set('dumbbell-bench-press', 25, 0),
    set('glute-bridge', 0, 12),
  )];
  const result = service.calculate(history, null, now);

  assert.equal(result.peakRank, null);
  assert.equal(result.averageRank, null);
  near(muscle(result, 'chest').weeklyEffectiveSets, 1.30);
  near(muscle(result, 'glutes').weeklyEffectiveSets, .78);
  assert.equal(muscle(result, 'glutes').exercises[0].id, 'glute-bridge');
});

test('secondary achievements cannot create a muscle rank and add at most half a division', () => {
  const maximum = (id) => set(id, service.definitions[id].rankThresholds.at(-1) * 80 / 1.2, 6);
  const secondary = [maximum('barbell-back-squat'), maximum('leg-press'), maximum('stiff-leg-deadlift')];
  const unranked = muscle(service.calculate([session(...secondary)], profile, now), 'glutes');
  assert.equal(unranked.rank, null);

  const id = 'barbell-hip-thrust';
  const primary = set(id, service.definitions[id].rankThresholds[6] * 80 / 1.2, 6);
  const result = muscle(service.calculate([session(...secondary, primary)], profile, now), 'glutes');
  assert.equal(result.rank.label, 'Gold I');
  near(result.progress, .50);
});
