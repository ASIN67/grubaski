'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
require('../catalog.js');
require('../core.js');

const {PakerekCore: core, PakerekCatalog: catalog} = globalThis;

test('measures actual breaks across a pause and preserves the recorded sets', () => {
  const plan = {id: 'test', name: 'Test', items: [
    {exerciseId: 'dumbbell-bench-press', reps: 8, rest: 60, sets: 2},
  ]};
  let session = core.sessionFromPlan(plan, 1000, 'workout');
  session = core.recordSet(session, {kg: 20, reps: 8}, 16000);
  assert.equal(session.restStartedAt, 16000);
  assert.equal(core.recordSet(session, {kg: 20, reps: 8}, 20000), session);

  session = core.togglePause(session, 26000);
  assert.equal(core.sessionTimes(session, 66000).restNowMs, 10000);
  session = core.togglePause(session, 66000);
  session = core.endRest(session, 86000);
  assert.equal(session.restMs, 30000);

  session = JSON.parse(JSON.stringify(session));
  session = core.recordSet(session, {kg: 22, reps: 7}, 100000);
  assert.equal(session.endedAt, 100000);
  assert.equal(session.restStartedAt, null);
  assert.equal(core.recordSet(session, {kg: 30, reps: 9}, 105000), session);

  const summary = core.finishSession(session, 140000);
  assert.equal(summary.totalMs, 59000);
  assert.equal(summary.restMs, 30000);
  assert.deepEqual(summary.sets.map((set) => set.kg), [20, 22]);
  assert.deepEqual(summary.sets.map((set) => set.reps), [8, 7]);
  assert.deepEqual(summary.sets.map((set) => set.targetReps), [8, 8]);
});

test('keeps estimated maxes and repeated bodyweight results separate', () => {
  assert.equal(core.estimatedMax(80, 5).toFixed(1), '93.3');
  assert.equal(core.estimatedMax(100, 1), 100);
  assert.equal(core.estimatedMax(80, 11), null);
  assert.equal(core.estimatedMax(0, 8), null);
  assert.equal(core.bestResult([{kg: 0, reps: 9}, {kg: 0, reps: 7}], true), 9);
  assert.equal(core.progressLabel([90, 105]).label, 'Duży wzrost');
  assert.equal(core.progressLabel([90]).change, null);
});

test('fills a shorter session with matching alternatives without editing the saved plan', () => {
  const plan = catalog.starterPlans[0];
  const baseline = JSON.stringify(plan);
  const variant = core.adaptPlan(plan, 8, ['Maszyna', 'Hantle']);
  assert.equal(JSON.stringify(plan), baseline);
  assert.ok(variant.seconds <= 8 * 60);
  assert.ok(variant.plan.items.length);
  assert.ok(variant.plan.items.some((item) => item.exerciseId === 'incline-bench-press'));
  assert.ok(variant.removedSets > 0);
  assert.ok(variant.plan.items.every((item) => !catalog.byId[item.exerciseId].equipment.includes('Hantle')));
});

test('swaps only the unfinished part of the current exercise and keeps the running break', () => {
  const plan = {id: 'test', name: 'Test', items: [
    {exerciseId: 'barbell-back-squat', reps: 8, rest: 60, sets: 3},
    {exerciseId: 'leg-press', reps: 10, rest: 0, sets: 2},
  ]};
  const session = core.sessionFromPlan(plan, 1000, 'workout');
  const started = core.recordSet(session, {kg: 60, reps: 8}, 8000);
  assert.equal(core.replaceRemainingExercise(started, 'lat-pull-down'), started);
  const swapped = core.replaceRemainingExercise(started, 'leg-press');
  assert.equal(swapped.completed, started.completed);
  assert.equal(swapped.restStartedAt, started.restStartedAt);
  assert.equal(swapped.restGoal, started.restGoal);
  assert.deepEqual(swapped.slots.map(({exerciseId, setNumber, setCount, reps}) => [exerciseId, setNumber, setCount, reps]), [
    ['barbell-back-squat', 1, 1, 8],
    ['leg-press', 1, 2, 8],
    ['leg-press', 2, 2, 8],
    ['leg-press', 1, 2, 10],
    ['leg-press', 2, 2, 10],
  ]);
  assert.equal(started.slots[1].exerciseId, 'barbell-back-squat');
  const next = core.recordSet(core.endRest(swapped, 28000), {kg: 75, reps: 7}, 35000);
  assert.equal(next.completed[0].exerciseId, 'barbell-back-squat');
  assert.equal(next.completed[1].exerciseId, 'leg-press');
  assert.equal(next.completed[1].setNumber, 1);
  assert.equal(next.restMs, 20000);
});

test('corrects a recorded result without changing its timing, target or other sets', () => {
  const sets = [
    {exerciseId: 'dumbbell-bench-press', kg: 20, reps: 8, targetReps: 10, at: 5000},
    {exerciseId: 'glute-bridge', kg: 0, reps: 5, targetReps: 10, at: 65000},
  ];
  assert.equal(core.updateSet(sets, 2, {kg: 22.5, reps: 9}), sets);
  assert.equal(core.updateSet(sets, 0, {kg: 22.5, reps: 9.5}), sets);
  const corrected = core.updateSet(sets, 0, {kg: 22.5, reps: 9});
  assert.deepEqual(corrected[0], {...sets[0], kg: 22.5, reps: 9});
  assert.equal(corrected[1], sets[1]);
  assert.equal(sets[0].kg, 20);
  assert.equal(core.bestResult(corrected.slice(0, 1), false), 29.25);
  assert.equal(core.updateSet(corrected, 1, {kg: 30, reps: 7})[1].kg, 0);
});

test('preserves the added load and recorded body mass in a dip result', () => {
  const plan = {id: 'dips', name: 'Pompki na poręczach', items: [
    {exerciseId: 'chest-dip', reps: 8, rest: 0, sets: 1},
  ]};
  const session = core.sessionFromPlan(plan, 1000, 'dips-test');
  const saved = core.recordSet(session, {kg: 12.5, reps: 8, bodyweightKg: 77.4}, 6000);
  const finished = core.finishSession(saved, 6000);
  assert.equal(finished.sets[0].kg, 12.5);
  assert.equal(finished.sets[0].id, 'dips-test:1');
  assert.equal(finished.sets[0].at, 6000);
  assert.equal(finished.sets[0].bodyweightKg, 77.4);
  const [corrected] = core.updateSet(finished.sets, 0, {kg: 15, reps: 8});
  assert.equal(corrected.kg, 15);
  assert.equal(corrected.bodyweightKg, 77.4);
  assert.equal(core.recordSet(session, {reps: 8}, 6000).completed[0].kg, 0);
});
