'use strict';

globalThis.PakerekCore = (() => {
  const {byId} = globalThis.PakerekCatalog;

  function copyPlan(plan) {
    return {...plan, items: plan.items.map((item) => ({...item}))};
  }

  function sessionFromPlan(plan, now, id) {
    return {
      id,
      name: plan.name,
      planId: plan.id,
      startedAt: now,
      endedAt: null,
      pausedAt: null,
      pauseMs: 0,
      restStartedAt: null,
      restGoal: 0,
      restMs: 0,
      completed: [],
      slots: plan.items.flatMap((item) => Array.from({length: item.sets}, (_, index) => ({
        exerciseId: item.exerciseId,
        setNumber: index + 1,
        setCount: item.sets,
        reps: item.reps,
        rest: item.rest,
      }))),
    };
  }

  function sessionTimes(session, now) {
    const timestamp = session.endedAt ?? session.pausedAt ?? now;
    const restNowMs = session.restStartedAt === null
      ? 0
      : Math.max(0, timestamp - session.restStartedAt);
    return {
      totalMs: Math.max(0, timestamp - session.startedAt - session.pauseMs),
      restMs: session.restMs + restNowMs,
      restNowMs,
    };
  }

  function togglePause(session, now) {
    if (session.endedAt !== null) return session;
    if (session.pausedAt === null) return {...session, pausedAt: now};

    const pausedFor = Math.max(0, now - session.pausedAt);
    return {
      ...session,
      pausedAt: null,
      pauseMs: session.pauseMs + pausedFor,
      restStartedAt: session.restStartedAt === null
        ? null
        : session.restStartedAt + pausedFor,
    };
  }

  function endRest(session, now) {
    if (session.restStartedAt === null || session.pausedAt !== null) return session;
    return {
      ...session,
      restMs: sessionTimes(session, now).restMs,
      restStartedAt: null,
    };
  }

  function recordSet(session, result, now) {
    if (session.pausedAt !== null || session.restStartedAt !== null || session.endedAt !== null) {
      return session;
    }
    const slot = session.slots[session.completed.length];
    if (!slot) return session;
    const values = setValues(slot.exerciseId, result);
    if (!values) return session;
    const completed = [...session.completed, {
      ...slot,
      id: `${session.id}:${session.completed.length + 1}`,
      targetReps: slot.reps,
      ...values,
      at: now,
      ...(Number.isFinite(result.bodyweightKg) && result.bodyweightKg > 0
        ? {bodyweightKg: result.bodyweightKg}
        : {}),
    }];
    const done = completed.length === session.slots.length;
    return {
      ...session,
      completed,
      endedAt: done ? now : null,
      restStartedAt: done || slot.rest === 0 ? null : now,
      restGoal: slot.rest,
    };
  }

  function setValues(exerciseId, {kg, reps}) {
    const exercise = byId[exerciseId];
    const weight = exercise.bodyweight ? (exercise.addedWeight ? kg ?? 0 : 0) : kg;
    if (!Number.isFinite(weight) || weight < 0 || weight > 1000) return null;
    if (!Number.isInteger(reps) || reps < 1 || reps > 200) return null;
    return {kg: weight, reps};
  }

  function updateSet(sets, index, result) {
    const set = sets[index];
    if (!Number.isInteger(index) || !set) return sets;
    const values = setValues(set.exerciseId, result);
    if (!values) return sets;
    const updated = sets.slice();
    updated[index] = {...set, ...values};
    return updated;
  }

  function replaceRemainingExercise(session, replacementId) {
    const cursor = session.completed.length;
    const current = session.slots[cursor];
    const replacement = byId[replacementId];
    if (!current || session.endedAt !== null || current.exerciseId === replacementId ||
        !replacement || replacement.group !== byId[current.exerciseId].group) return session;

    const completedCount = current.setNumber - 1;
    const remainingCount = current.setCount - completedCount;
    const blockStart = cursor - completedCount;
    const slots = session.slots.slice();
    for (let index = blockStart; index < cursor; index += 1) {
      slots[index] = {...slots[index], setCount: completedCount};
    }
    for (let offset = 0; offset < remainingCount; offset += 1) {
      slots[cursor + offset] = {
        ...slots[cursor + offset],
        exerciseId: replacementId,
        setNumber: offset + 1,
        setCount: remainingCount,
      };
    }
    return {...session, slots};
  }

  function finishSession(session, now) {
    const timestamp = session.endedAt ?? session.pausedAt ?? now;
    const {totalMs, restMs} = sessionTimes(session, now);
    return {
      id: session.id,
      name: session.name,
      planId: session.planId,
      startedAt: session.startedAt,
      endedAt: timestamp,
      totalMs,
      restMs,
      sets: session.completed,
    };
  }

  function estimatedMax(kg, reps) {
    if (!Number.isFinite(kg) || kg <= 0 || !Number.isInteger(reps) || reps < 1 || reps > 10) {
      return null;
    }
    return reps === 1 ? kg : kg * (1 + reps / 30);
  }

  function bestResult(sets, bodyweight) {
    if (bodyweight) return Math.max(0, ...sets.map((set) => set.reps));
    return Math.max(0, ...sets.map((set) => estimatedMax(set.kg, set.reps) ?? 0));
  }

  function exerciseHistory(history, exerciseId) {
    const exercise = byId[exerciseId];
    return history
      .map((session) => {
        const sets = session.sets.filter((set) => set.exerciseId === exerciseId);
        return {
          at: session.endedAt,
          sets,
          best: bestResult(sets, exercise.bodyweight),
        };
      })
      .filter((entry) => entry.sets.length > 0)
      .sort((a, b) => a.at - b.at);
  }

  function pastSet(history, exerciseId, setNumber) {
    for (const session of history) {
      const matches = session.sets.filter((set) => set.exerciseId === exerciseId);
      if (matches.length) return matches.find((set) => set.setNumber === setNumber) ?? matches.at(-1);
    }
    return null;
  }

  function progressLabel(values) {
    if (values.length === 0) return {label: 'Zbieramy dane', change: null};
    if (values.length === 1) return {label: 'Punkt startu', change: null};
    const change = (values.at(-1) / values[0] - 1) * 100;
    let label = 'Stabilnie';
    if (change >= 15) label = 'Duży wzrost';
    else if (change >= 5) label = 'Wzrost';
    else if (change <= -5) label = 'Poniżej startu';
    return {label, change};
  }

  function secondsForPlan(plan) {
    let seconds = 0;
    let lastRest = 0;
    for (const item of plan.items) {
      seconds += 20 + item.sets * (item.reps * 3 + item.rest);
      lastRest = item.rest;
    }
    return Math.max(0, seconds - lastRest);
  }

  function adaptPlan(plan, minutes, blockedEquipment) {
    const blocked = new Set(blockedEquipment);
    const used = new Set(plan.items
      .filter((item) => !byId[item.exerciseId].equipment.some((equipment) => blocked.has(equipment)))
      .map((item) => item.exerciseId));
    const alternatives = Object.values(byId);
    const items = [];
    const changes = [];
    for (const item of plan.items) {
      const original = byId[item.exerciseId];
      if (!original.equipment.some((equipment) => blocked.has(equipment))) {
        items.push({...item});
        continue;
      }
      const replacement = alternatives.find((exercise) =>
        exercise.group === original.group &&
        exercise.pattern === original.pattern &&
        !used.has(exercise.id) &&
        !exercise.equipment.some((equipment) => blocked.has(equipment))
      );
      if (replacement) {
        used.add(replacement.id);
        items.push({...item, exerciseId: replacement.id});
        changes.push({from: original.title, to: replacement.title});
      } else {
        changes.push({from: original.title, to: null});
      }
    }

    const adapted = {...plan, items};
    const budget = minutes * 60;
    let removedSets = 0;
    while (secondsForPlan(adapted) > budget && items.length) {
      const lastMultiSet = items.findLastIndex((item) => item.sets > 1);
      if (lastMultiSet >= 0) {
        items[lastMultiSet].sets -= 1;
        removedSets += 1;
      } else {
        changes.push({from: byId[items.pop().exerciseId].title, to: null});
      }
    }

    return {plan: adapted, changes, removedSets, seconds: secondsForPlan(adapted)};
  }

  return Object.freeze({
    copyPlan, sessionFromPlan, sessionTimes, togglePause, endRest, recordSet,
    updateSet, replaceRemainingExercise, finishSession, estimatedMax, bestResult, exerciseHistory, pastSet, progressLabel,
    secondsForPlan, adaptPlan,
  });
})();
