'use strict';

globalThis.StrengthRankingService = (() => {
  const {byId} = globalThis.PakerekCatalog;
  const day = 24 * 60 * 60 * 1000;
  const divisions = ['I', 'II', 'III'];
  const TIERS = Object.freeze([
    ['Bronze', '#8C5230'],
    ['Silver', '#9EA7B3'],
    ['Gold', '#E5B83B'],
    ['Platinum', '#2EC4B6'],
    ['Diamond', '#3A66DB'],
    ['Champion', '#9B51E0'],
    ['Titan', '#D92638'],
    ['Olympian', '#38BDF8'],
  ].map(([name, colorHex]) => Object.freeze({name, colorHex})));
  const MUSCLES = Object.freeze([
    ['chest', 'Klatka piersiowa'],
    ['front_delts', 'Przednie aktony barków'],
    ['side_delts', 'Boczne aktony barków'],
    ['rear_delts', 'Tylne aktony barków'],
    ['biceps', 'Bicepsy'],
    ['triceps', 'Tricepsy'],
    ['forearms', 'Przedramiona'],
    ['abs', 'Brzuch'],
    ['upper_back_traps', 'Górna część pleców i kaptury'],
    ['lats', 'Najszersze grzbietu'],
    ['lower_back', 'Dolna część pleców'],
    ['quads', 'Czworogłowe uda'],
    ['hamstrings', 'Tylna grupa uda'],
    ['glutes', 'Pośladki'],
    ['calves', 'Łydki'],
  ].map(([id, label]) => Object.freeze({id, label})));
  const ranks = TIERS.flatMap(({name, colorHex}, tierIndex) => divisions.map((divisionRoman, index) =>
    Object.freeze({
      rankIndex: tierIndex * divisions.length + index,
      rankTier: name,
      divisionRoman,
      colorHex,
      label: name + ' ' + divisionRoman,
    })));

  // First division of each tier and the last Olympian division. Relative load is
  // per dumbbell for exercises logged per hand, and total effective load for dips/pull-ups.
  // These are game thresholds, calibrated with plausible strength ratios and spaced by exercise.
  const standards = {
    'barbell-back-squat': [
      {quads: .65, glutes: .25, lower_back: .10},
      [.60, .85, 1.10, 1.35, 1.60, 1.90, 2.20, 2.55, 2.85],
    ],
    'dumbbell-bench-press': [
      {chest: .65, triceps: .20, front_delts: .15},
      [.18, .24, .32, .40, .49, .60, .71, .84, .96],
    ],
    'incline-bench-press': [
      {chest: .57, front_delts: .27, triceps: .16},
      [.40, .55, .72, .89, 1.06, 1.24, 1.42, 1.64, 1.85],
    ],
    'incline-db-press': [
      {chest: .58, front_delts: .25, triceps: .17},
      [.15, .22, .29, .37, .45, .55, .67, .78, .89],
    ],
    'chest-dip': [
      {chest: .56, triceps: .30, front_delts: .14},
      [1, 1.10, 1.20, 1.32, 1.48, 1.64, 1.83, 2.06, 2.30],
    ],
    'wide-grip-pull-up': [
      {lats: .64, biceps: .20, upper_back_traps: .16},
      [1, 1.10, 1.20, 1.30, 1.42, 1.56, 1.72, 1.91, 2.10],
    ],
    'lat-pull-down': [
      {lats: .67, biceps: .21, upper_back_traps: .12},
      [.35, .50, .64, .80, .96, 1.13, 1.31, 1.52, 1.72],
    ],
    'reverse-grip-lat-pulldown': [
      {lats: .57, biceps: .30, upper_back_traps: .13},
      [.34, .48, .63, .78, .94, 1.11, 1.30, 1.50, 1.70],
    ],
    'bent-over-row': [
      {upper_back_traps: .53, lats: .27, biceps: .12, lower_back: .08},
      [.40, .54, .69, .85, 1.01, 1.19, 1.38, 1.57, 1.76],
    ],
    'seated-cable-row': [
      {upper_back_traps: .50, lats: .30, biceps: .15, rear_delts: .05},
      [.32, .47, .63, .80, .97, 1.15, 1.34, 1.55, 1.76],
    ],
    'bent-over-db-row': [
      {lats: .50, upper_back_traps: .30, biceps: .16, lower_back: .04},
      [.13, .20, .29, .39, .50, .62, .75, .88, 1.00],
    ],
    'military-press': [
      {front_delts: .63, triceps: .23, side_delts: .14},
      [.26, .37, .50, .62, .74, .88, 1.02, 1.17, 1.33],
    ],
    'dumbbell-lateral-raise': [
      {side_delts: .83, upper_back_traps: .12, front_delts: .05},
      [.046, .069, .093, .119, .151, .185, .226, .272, .32],
    ],
    'bent-over-low-pulley-rear-delt-fly': [
      {rear_delts: .76, upper_back_traps: .24},
      [.038, .064, .092, .125, .160, .199, .245, .296, .35],
    ],
    'standing-barbell-curl': [
      {biceps: .78, forearms: .22},
      [.15, .22, .29, .37, .46, .57, .69, .82, .96],
    ],
    'bicep-curl': [
      {biceps: .77, forearms: .23},
      [.061, .093, .128, .166, .210, .259, .314, .374, .43],
    ],
    'incline-dumbbell-curl': [
      {biceps: .84, forearms: .16},
      [.055, .082, .112, .146, .187, .231, .281, .339, .40],
    ],
    'close-grip-bench-press': [
      {triceps: .56, chest: .29, front_delts: .15},
      [.35, .49, .64, .80, .96, 1.14, 1.34, 1.56, 1.77],
    ],
    'ez-bar-skullcrusher': [
      {triceps: .92, forearms: .08},
      [.10, .15, .21, .27, .33, .40, .48, .58, .69],
    ],
    'seated-barbell-wrist-curl': [
      {forearms: 1},
      [.055, .086, .12, .157, .20, .25, .31, .38, .45],
    ],
    'reverse-grip-barbell-curl': [
      {forearms: .62, biceps: .38},
      [.12, .17, .23, .30, .38, .47, .57, .69, .80],
    ],
    'barbell-shrug': [
      {upper_back_traps: .83, forearms: .17},
      [.41, .59, .78, .98, 1.20, 1.43, 1.68, 1.95, 2.21],
    ],
    'barbell-upright-row': [
      {side_delts: .54, upper_back_traps: .32, front_delts: .14},
      [.17, .25, .33, .42, .53, .65, .78, .93, 1.08],
    ],
    'weighted-crunch': [
      {abs: 1},
      [.035, .063, .095, .133, .18, .24, .31, .40, .49],
    ],
    'good-mornings': [
      {lower_back: .50, hamstrings: .29, glutes: .21},
      [.22, .32, .44, .57, .70, .85, 1.01, 1.18, 1.33],
    ],
    'stiff-leg-deadlift': [
      {hamstrings: .57, glutes: .24, lower_back: .19},
      [.53, .73, .94, 1.17, 1.43, 1.69, 1.96, 2.23, 2.51],
    ],
    'seated-leg-curl': [
      {hamstrings: .94, calves: .06},
      [.22, .33, .45, .58, .73, .88, 1.04, 1.21, 1.38],
    ],
    'barbell-hip-thrust': [
      {glutes: .77, hamstrings: .17, quads: .06},
      [.53, .75, .99, 1.25, 1.52, 1.81, 2.12, 2.44, 2.76],
    ],
    'barbell-reverse-lunge': [
      {glutes: .51, quads: .38, hamstrings: .11},
      [.29, .42, .57, .73, .90, 1.09, 1.29, 1.52, 1.74],
    ],
    'front-squat': [
      {quads: .72, glutes: .17, lower_back: .11},
      [.48, .67, .87, 1.08, 1.31, 1.55, 1.80, 2.07, 2.34],
    ],
    'leg-press': [
      {quads: .68, glutes: .26, hamstrings: .06},
      [.79, 1.10, 1.45, 1.82, 2.22, 2.63, 3.08, 3.57, 4.05],
    ],
    'standing-machine-calf-raise': [
      {calves: 1},
      [.27, .42, .58, .76, .95, 1.16, 1.39, 1.64, 1.89],
    ],
    'seated-calf-raise': [
      {calves: 1},
      [.17, .25, .35, .45, .57, .70, .84, .99, 1.15],
    ],
  };

  // Other movements count in the activity map without assigning a strength threshold.
  const volumeWeights = {
    'lying-floor-leg-raise': {abs: 1},
    'exercise-ball-dumbbell-bench-press': {chest: .62, triceps: .20, front_delts: .18},
    'dumbbell-hammer-preacher-curl': {biceps: .57, forearms: .43},
    'dumbbell-shrug': {upper_back_traps: .83, forearms: .17},
    'machine-t-bar-row': {upper_back_traps: .51, lats: .31, biceps: .18},
    'straight-arm-lat-pull-down': {lats: .89, triceps: .11},
    'superman': {lower_back: .65, glutes: .25, hamstrings: .10},
    'sit-up': {abs: 1},
    'tall-kneeling-cable-lift': {abs: .80, front_delts: .20},
    'tall-kneeling-cable-chop': {abs: .83, lats: .17},
    'split-stance-cable-lift': {abs: .76, front_delts: .14, glutes: .10},
    'hyperextension': {lower_back: .50, glutes: .30, hamstrings: .20},
    'machine-hack-squat': {quads: .79, glutes: .21},
    'exercise-ball-wall-squat': {quads: .75, glutes: .25},
    'exercise-ball-leg-curl': {hamstrings: .76, glutes: .24},
    'nordic-hamstring-curl': {hamstrings: .92, calves: .08},
    '45-degree-leg-press-calf-raise': {calves: 1},
    'alternating-lateral-lunge-with-overhead-reach': {glutes: .58, quads: .32, abs: .10},
    'cable-hip-abduction': {glutes: 1},
    'ab-wheel-rollout': {abs: .66, lats: .20, front_delts: .14},
    'balance-dome-crunch': {abs: 1},
    'banded-lateral-walk': {glutes: .86, quads: .14},
    'bench-leg-pull-in': {abs: 1},
    'cat-cow': {lower_back: .50, abs: .50},
    'concentration-curl': {biceps: .85, forearms: .15},
    'cross-body-hammer-curl': {forearms: .55, biceps: .45},
    'decline-db-fly': {chest: .84, front_delts: .16},
    'ez-bar-spider-curl': {biceps: .80, forearms: .20},
    'glute-bridge': {glutes: .78, hamstrings: .22},
    'kneeling-cable-row': {lats: .55, upper_back_traps: .24, biceps: .15, rear_delts: .06},
    'machine-chest-fly': {chest: .87, front_delts: .13},
    'mountain-climbers': {abs: .73, quads: .17, front_delts: .10},
    'one-arm-kettlebell-row': {lats: .60, upper_back_traps: .26, biceps: .14},
    'side-lying-lateral-raise': {side_delts: .92, upper_back_traps: .08},
    'single-arm-tricep-pushdown': {triceps: .94, forearms: .06},
    'single-leg-box-squat': {quads: .62, glutes: .38},
    'smith-machine-front-squat': {quads: .72, glutes: .18, lower_back: .10},
    'thruster': {quads: .48, glutes: .20, front_delts: .18, triceps: .14},
  };
  const weightsFor = Object.fromEntries([
    ...Object.entries(volumeWeights),
    ...Object.entries(standards).map(([id, [weights]]) => [id, weights]),
  ]);
  const definitions = Object.freeze(Object.fromEntries(
    Object.entries(standards).map(([id, [weights, anchors]]) => {
      const {title, group, bodyweight, perHand} = byId[id];
      return [id, Object.freeze({
        id,
        name: title,
        category: group,
        isBodyweight: Boolean(bodyweight),
        perHand: Boolean(perHand),
        muscleWeights: Object.freeze(weights),
        rankThresholds: Object.freeze(ranks.map(({rankIndex}) => {
          const tier = Math.floor(rankIndex / divisions.length);
          const steps = tier === TIERS.length - 1 ? 2 : 3;
          const lower = anchors[tier];
          return Number((lower + (anchors[tier + 1] - lower) * (rankIndex % 3) / steps).toFixed(4));
        })),
      })];
    }),
  ));

  const rankAt = (index) => Number.isInteger(index) ? ranks[index] ?? null : null;
  const positive = (value) => Number.isFinite(value) && value > 0;
  const clamp = (value) => Math.min(1, Math.max(0, value));

  function fromRatio(strengthRatio, thresholds) {
    if (strengthRatio === null) return {score: null, rank: null, nextRank: rankAt(0), progress: 0};
    const index = thresholds.findLastIndex((threshold) => threshold <= strengthRatio + 1e-10);
    const nextRank = rankAt(index + 1);
    const floor = thresholds[index] ?? 0;
    const progress = nextRank ? clamp((strengthRatio - floor) / (thresholds[index + 1] - floor)) : 1;
    return {score: index + (nextRank ? progress : 0), rank: rankAt(index), nextRank, progress};
  }

  function evaluateSet(set, definition, profile) {
    const bodyweightKg = positive(set.bodyweightKg) ? set.bodyweightKg : profile?.bodyweightKg;
    const knownBodyweight = positive(bodyweightKg);
    if (definition.isBodyweight && !knownBodyweight) return null;

    const load = definition.isBodyweight ? bodyweightKg + set.kg : set.kg;
    if (!positive(load)) return null;
    const repFactor = 1 + Math.min(set.reps, 12) / 30;
    const estimated1RM = load * repFactor;
    const multiplier = profile?.gender === 'female' ? 1.35 : 1;
    const strengthRatio = knownBodyweight ? estimated1RM / bodyweightKg * multiplier : null;
    return {set, bodyweightKg, estimated1RM, strengthRatio, repFactor, multiplier};
  }

  function evaluate(history, profile, now) {
    const stats = new Map(Object.keys(weightsFor).map((id) =>
      [id, {sets: 0, weeklySets: 0, bestOneRepMax: null, bestRelative: null}]));
    for (const session of Array.isArray(history) ? history : []) {
      for (const set of Array.isArray(session?.sets) ? session.sets : []) {
        const stat = stats.get(set?.exerciseId);
        const at = Number.isFinite(set?.at) ? set.at : session.endedAt;
        if (!stat || !Number.isInteger(set.reps) || set.reps <= 0 ||
            !Number.isFinite(set.kg) || set.kg < 0 || !Number.isFinite(at) || at > now) continue;

        stat.sets += 1;
        if (at >= now - 7 * day) stat.weeklySets += 1;
        const definition = definitions[set.exerciseId];
        if (!definition) continue;
        const result = evaluateSet(set, definition, profile);
        if (!result) continue;
        if (result.estimated1RM > (stat.bestOneRepMax?.estimated1RM ?? 0)) stat.bestOneRepMax = result;
        if (result.strengthRatio > (stat.bestRelative?.strengthRatio ?? 0)) stat.bestRelative = result;
      }
    }
    return stats;
  }

  function exerciseRanks(stats) {
    return Object.values(definitions).map((definition) => {
      const {bestRelative, bestOneRepMax} = stats.get(definition.id);
      const strengthRatio = bestRelative?.strengthRatio ?? null;
      const result = fromRatio(strengthRatio, definition.rankThresholds);
      let nextSetKg = null;
      if (bestRelative && result.nextRank) {
        const {bodyweightKg, repFactor, multiplier} = bestRelative;
        const threshold = definition.rankThresholds[result.nextRank.rankIndex];
        const required = threshold * bodyweightKg / multiplier / repFactor;
        nextSetKg = Math.max(0, required - (definition.isBodyweight ? bodyweightKg : 0));
      }
      return {
        ...definition,
        ...result,
        estimated1RM: bestOneRepMax?.estimated1RM ?? null,
        strengthRatio,
        bestSet: bestRelative?.set ?? bestOneRepMax?.set ?? null,
        nextSetKg,
        kgNeededForNextRank: nextSetKg === null ? null : Math.max(0, nextSetKg - bestRelative.set.kg),
      };
    }).sort((a, b) => (b.score ?? -2) - (a.score ?? -2) || a.name.localeCompare(b.name, 'pl'));
  }

  function muscleRanks(exercises, stats) {
    const byExercise = new Map(exercises.map((exercise) => [exercise.id, exercise]));
    return MUSCLES.map(({id: muscleId, label}) => {
      let strongestPrimary = null;
      let secondaryBonus = 0;
      let weeklyEffectiveSets = 0;
      const contributing = [];
      for (const [id, weights] of Object.entries(weightsFor)) {
        const weight = weights[muscleId];
        const statsEntry = stats.get(id);
        if (!weight || !statsEntry.sets) continue;
        const exercise = byExercise.get(id);
        const score = exercise?.score ?? null;
        const effectiveSets = statsEntry.weeklySets * weight;
        weeklyEffectiveSets += effectiveSets;
        if (score !== null) {
          if (weight >= .50) strongestPrimary = Math.max(strongestPrimary ?? -1, score);
          else secondaryBonus += weight * clamp((score + 1) / ranks.length);
        }
        contributing.push({id, name: byId[id].title, weight, rank: exercise?.rank ?? null,
          weeklyEffectiveSets: roundedVolume(effectiveSets)});
      }
      const score = strongestPrimary === null
        ? null
        : Math.min(ranks.length - 1, strongestPrimary + Math.min(.50, secondaryBonus));
      const index = score === null ? -1 : Math.floor(score);
      const rank = rankAt(index);
      const nextRank = rankAt(index + 1);
      return {
        muscleId, label, rank, nextRank,
        rankTier: rank?.rankTier ?? null,
        divisionRoman: rank?.divisionRoman ?? null,
        rankIndex: rank?.rankIndex ?? null,
        colorHex: rank?.colorHex ?? '#2A303C',
        progress: score === null ? 0 : nextRank ? clamp(score - index) : 1,
        weeklyEffectiveSets: roundedVolume(weeklyEffectiveSets),
        exercises: contributing.sort((a, b) => b.weight - a.weight || a.name.localeCompare(b.name, 'pl')),
      };
    });
  }

  function roundedVolume(value) {
    // Decimal weight coefficients should not move an exact bucket boundary by a floating-point epsilon.
    return Math.round(value * 100) / 100;
  }

  function calculate(history = [], profile = null, now = Date.now()) {
    const stats = evaluate(history, profile, now);
    const exercises = exerciseRanks(stats);
    const muscles = muscleRanks(exercises, stats);
    const peak = Math.max(-1, ...muscles.map((muscle) => muscle.rankIndex ?? -1));
    const total = muscles.reduce((sum, muscle) => sum + (muscle.rankIndex ?? 0), 0);
    return {
      exercises, muscles,
      peakRank: rankAt(peak),
      averageRank: peak >= 0 ? rankAt(Math.round(total / muscles.length)) : null,
    };
  }

  function demo(now = Date.now()) {
    const profile = {bodyweightKg: 80, gender: 'male', unitPreference: 'kg'};
    const workouts = [
      ['Góra i ramiona', 1, [
        ['dumbbell-bench-press', 44, 8, 4], ['military-press', 55, 7, 3],
        ['dumbbell-lateral-raise', 13, 10, 3], ['close-grip-bench-press', 75, 8, 3],
        ['standing-barbell-curl', 34, 8, 3], ['seated-barbell-wrist-curl', 13, 11, 3],
      ]],
      ['Plecy i brzuch', 3, [
        ['wide-grip-pull-up', 15, 8, 4], ['bent-over-row', 83, 8, 3],
        ['bent-over-low-pulley-rear-delt-fly', 9, 12, 3], ['weighted-crunch', 15, 12, 4],
      ]],
      ['Nogi i pośladki', 5, [
        ['barbell-back-squat', 150, 6, 4], ['good-mornings', 46, 10, 3],
        ['seated-leg-curl', 47, 10, 4], ['barbell-hip-thrust', 118, 8, 4],
        ['standing-machine-calf-raise', 53, 12, 3],
      ]],
      ['Klatka i brzuch', 6, [
        ['incline-bench-press', 78, 8, 4], ['chest-dip', 10, 8, 4],
        ['weighted-crunch', 8, 12, 4], ['ab-wheel-rollout', 0, 10, 4],
        ['lying-floor-leg-raise', 0, 12, 3],
      ]],
    ];
    const history = workouts.map(([name, daysAgo, movements], index) => {
      const endedAt = now - daysAgo * day;
      const id = 'rank-demo-' + index;
      const sets = movements.flatMap(([exerciseId, kg, reps, count]) =>
        Array.from({length: count}, (_, number) => ({
          id: id + '-' + exerciseId + '-' + number,
          exerciseId, kg,
          reps: number === 0 ? reps : Math.max(1, reps - 1),
          at: endedAt - (count - number) * 90_000,
          bodyweightKg: profile.bodyweightKg,
        })));
      return {id, name, endedAt, sets};
    });
    return {profile, history};
  }

  return Object.freeze({TIERS, MUSCLES, definitions, rankAt, calculate, demo});
})();
