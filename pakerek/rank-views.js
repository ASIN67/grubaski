'use strict';

globalThis.PakerekRankViews = (() => {
  const service = globalThis.StrengthRankingService;
  const map = globalThis.PakerekMuscleMap;
  const {escape} = globalThis.PakerekViews;
  const number = new Intl.NumberFormat('pl-PL', {maximumFractionDigits: 2});
  const profileNumber = new Intl.NumberFormat('pl-PL', {maximumFractionDigits: 4, useGrouping: false});
  const kilogramsPerPound = .45359237;
  const neutral = '#2A303C';
  const activityScale = [
    {label: '0', limit: 0, color: neutral},
    {label: 'Poniżej 6', limit: 6, color: '#7F1D1D'},
    {label: 'Od 6 do poniżej 12', limit: 12, color: '#DC2626'},
    {label: '12 lub więcej', limit: Infinity, color: '#FF3B30'},
  ];

  const marks = [
    '<path d="m25 14 9 10-9 10-9-10Z"/>',
    '<path d="m25 14 10 5v10l-10 5-10-5V19Z"/><path d="m15 19 10 5 10-5m-10 5v10"/>',
    '<path d="m13 19 6 4 6-9 6 9 6-4-3 13H16Z"/><path d="M19 36h12"/>',
    '<path d="m25 13 13 9-13 13-13-13Z"/><path d="M12 22h26M20 17l-2 5 7 13 7-13-2-5"/>',
    '<path d="m15 17 10-4 10 4 4 7-14 15-14-15Z"/><path d="m15 17 10 22 10-22m-24 7h28"/>',
    '<path d="M19 16h12v10l-6 7-6-7Zm0 3h-5v5l5 4m12-9h5v5l-5 4m-6 5v5m-6 0h12"/>',
    '<path d="m14 18 7 3v-6l4-3 4 3v6l7-3-3 14-8 7-8-7Z"/><path d="m19 26 6 5 6-5"/>',
    '<path d="m25 12 3 9 9 3-9 3-3 11-3-11-9-3 9-3Z"/><path d="m14 15-5 4 4 8m23-12 5 4-4 8"/>',
  ];

  const clamp = (value) => Number.isFinite(value) ? Math.min(1, Math.max(0, value)) : 0;
  const unit = (profile) => profile?.unitPreference === 'lbs' ? 'lb' : 'kg';
  const weight = (kg, profile) => unit(profile) === 'lb' ? kg / kilogramsPerPound : kg;
  const mass = (kg, profile) => Number.isFinite(kg) ? `${number.format(weight(kg, profile))} ${unit(profile)}` : '—';
  const normalize = (value) => value.toLocaleLowerCase('pl').replaceAll('ł', 'l')
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim();
  const tierIndex = (rank) => Math.floor(rank.rankIndex / 3);

  function option(value, label, selected) {
    return `<option value="${escape(value)}"${value === selected ? ' selected' : ''}>${escape(label)}</option>`;
  }

  function emblem(tier) {
    const trim = tier >= 5 ? '<path d="m12 35-6-7m32 7 6-7M15 43l-7-8m27 8 7-8"/>' : '';
    return `<svg class="rank-emblem" viewBox="0 0 50 54" aria-hidden="true">
      <path class="rank-emblem-edge" d="M25 3 43 12v18l-7 11-11 9-11-9-7-11V12Z"/>
      <path class="rank-emblem-inset" d="m25 8 13 7v14l-5 10-8 6-8-6-5-10V15Z"/>
      <g class="rank-emblem-mark">${trim}${marks[tier] ?? '<path d="M18 25h14"/>'}</g>
    </svg>`;
  }

  function badge(rank, variant = '') {
    if (!rank) return '<span class="rank-badge rank-badge-empty">Bez rangi</span>';
    return `<span class="rank-badge ${variant}" style="--tier:${rank.colorHex}" lang="en">
      ${emblem(tierIndex(rank))}<span>${escape(rank.rankTier)} <b>${escape(rank.divisionRoman)}</b></span>
    </span>`;
  }

  function summaryCard(label, rank) {
    return `<article class="rank-summary-card" style="--tier:${rank?.colorHex ?? neutral}">
      ${emblem(rank ? tierIndex(rank) : -1)}
      <div><h2>${label}</h2>${rank
        ? `<strong lang="en">${escape(rank.rankTier)} <span>${escape(rank.divisionRoman)}</span></strong>`
        : '<strong>Bez rangi</strong>'}</div>
    </article>`;
  }

  function pageHeader(title, target, link, sample) {
    return `<header class="rank-heading">
      <h1>${title}</h1>
      <div class="rank-heading-actions">
        <button type="button" class="button button-ghost rank-profile-button" data-action="rank-profile">Profil siłowy</button>
        <a class="button button-primary" href="${target}">${link}</a>
      </div>
    </header>${sample
      ? `<div class="rank-demo"><strong>Dane przykładowe</strong>
        <button type="button" class="button button-small" data-action="rank-demo">Pokaż moje dane</button></div>`
      : `<div class="rank-demo rank-demo-personal"><button type="button" class="link" data-action="rank-demo">Pokaż przykład</button></div>`}`;
  }

  function activityColor(sets = 0) {
    if (sets <= 0) return neutral;
    return activityScale.slice(1).find((level) => sets < level.limit)?.color ?? activityScale.at(-1).color;
  }

  function mapColors(muscles, mode) {
    return Object.fromEntries(muscles.map((muscle) => [
      muscle.muscleId,
      mode === 'week' ? activityColor(muscle.weeklyEffectiveSets) : muscle.rank?.colorHex ?? neutral,
    ]));
  }

  function mapLegend(mode) {
    if (mode === 'week') {
      return `<div class="rank-legend">
        <h3>Serie efektywne w ciągu 7 dni</h3>
        <ul class="rank-heat-legend">${activityScale.map((level) => `<li><span style="--tier:${level.color}"></span>
          ${level.label}</li>`).join('')}</ul>
        <p class="subtle">Serie liczymy proporcjonalnie do udziału danej partii w ćwiczeniu.</p>
      </div>`;
    }

    return `<div class="rank-legend">
      <h3>Kolory rang</h3>
      <ul class="rank-tier-legend">${service.TIERS.map((tier, index) => `<li style="--tier:${tier.colorHex}">
        ${emblem(index)}<span lang="en">${escape(tier.name)}</span></li>`).join('')}</ul>
    </div>`;
  }

  function overview({result, profile, mode = 'rank', previousMode, sample = false}) {
    const muscles = result?.muscles ?? [];
    const colors = mapColors(muscles, mode);
    const previousColors = previousMode && previousMode !== mode ? mapColors(muscles, previousMode) : undefined;
    return `<div class="rank-screen">
      ${pageHeader('Rangi', '#rangi-cwiczen', 'Rangi ćwiczeń', sample)}
      ${!profile?.bodyweightKg && !sample ? '<p class="rank-note">Podaj masę ciała w profilu, aby obliczyć rangi z zapisanych serii.</p>' : ''}
      <section class="rank-summary" aria-label="Podsumowanie rang">
        ${summaryCard('Najwyższa ranga', result?.peakRank)}
        ${summaryCard('Średnia ranga', result?.averageRank)}
      </section>
      <section class="rank-panel rank-map-panel" aria-labelledby="rank-map-heading">
        <header class="rank-map-heading">
          <div><h2 id="rank-map-heading">Mapa mięśni</h2><p class="subtle">Wybierz partię, aby zobaczyć jej wyniki.</p></div>
          <div class="rank-segmented" role="group" aria-label="Widok mapy">
            <button type="button" data-action="rank-mode" data-mode="rank" aria-pressed="${mode === 'rank'}">Rangi siłowe</button>
            <button type="button" data-action="rank-mode" data-mode="week" aria-pressed="${mode === 'week'}">Ostatnie 7 dni</button>
          </div>
        </header>
        <div class="rank-body-duo">
          <figure>${map.body('front', colors, {label: 'Mięśnie z przodu', previousColors})}<figcaption>Przód</figcaption></figure>
          <figure>${map.body('back', colors, {label: 'Mięśnie z tyłu', previousColors})}<figcaption>Tył</figcaption></figure>
        </div>
        ${mapLegend(mode)}
      </section>
      <details class="rank-method">
        <summary>Jak liczymy rangi?</summary>
        <p>Rangi to skala gry oparta na szacowanym maksymalnym ciężarze na jedno powtórzenie i stosunku tego wyniku do masy ciała. Do szacowania liczymy maksymalnie 12 powtórzeń. Dla profilu kobiety mnożymy wskaźnik przez 1,35.</p>
        <p>Rangę partii wyznacza jej najlepsze ćwiczenie główne. Ćwiczenia wspomagające mogą dodać do połowy dywizji. Mapa z ostatnich 7 dni pokazuje aktywność treningową.</p>
      </details>
    </div>`;
  }

  function progressBar(progress, nextRank, rank, hasResult, emptyMessage = 'Zapisz serię, aby wyznaczyć rangę.') {
    if (!hasResult) return `<p class="subtle rank-unranked">${emptyMessage}</p>`;
    const value = clamp(progress);
    const percent = value < 1 ? Math.min(99.9, Math.round(value * 1000) / 10) : 100;
    const color = rank?.colorHex ?? nextRank?.colorHex ?? neutral;
    const label = nextRank
      ? `Do <span lang="en">${escape(nextRank.label)}</span>`
      : 'Najwyższa dywizja';
    const description = nextRank ? `Postęp do ${nextRank.label}` : 'Postęp w najwyższej dywizji';
    return `<div class="rank-progress">
      <div class="rank-progress-caption"><span>${label}</span><strong>${number.format(percent)}%</strong></div>
      <progress style="--tier:${color}" max="1" value="${value}" aria-label="${escape(description)}"></progress>
    </div>`;
  }

  function exerciseCard(exercise, profile) {
    const {id, name, rank, estimated1RM, strengthRatio, progress, nextRank, kgNeededForNextRank, bestSet} = exercise;
    const ratio = Number.isFinite(strengthRatio) ? `${number.format(strengthRatio)}×` : '—';
    const previousBodyweight = Number.isFinite(bestSet?.bodyweightKg) && Number.isFinite(profile?.bodyweightKg)
      && Math.abs(bestSet.bodyweightKg - profile.bodyweightKg) >= .05;
    const estimatedLabel = exercise.perHand ? 'Szac. 1RM na hantlę'
      : exercise.isBodyweight ? 'Szac. 1RM z masą ciała' : 'Szac. 1RM';
    const colors = Object.fromEntries(Object.entries(exercise.muscleWeights ?? {}).map(
      ([part, importance]) => [part, importance >= .5 ? '#CBB1FF' : '#74609B'],
    ));
    return `<article class="rank-panel rank-exercise-card">
      <div class="rank-exercise-top">
        <h2><button type="button" class="rank-exercise-name" data-action="exercise" data-id="${escape(id)}">${escape(name)}</button></h2>
        ${badge(rank)}
      </div>
      <div class="rank-exercise-info">
        <dl class="rank-metrics">
          <div><dt>${estimatedLabel}</dt><dd>${mass(estimated1RM, profile)}</dd></div>
          <div><dt>Względem masy ciała</dt><dd>${ratio}</dd></div>
        </dl>
        <div class="rank-mini" role="img" aria-label="Jasny fiolet oznacza mięśnie główne, ciemny wspomagające">
          ${map.body('front', colors, {interactive: false})}${map.body('back', colors, {interactive: false})}
        </div>
      </div>
      ${previousBodyweight ? `<p class="subtle rank-next-mass">Masa ciała w serii wyznaczającej rangę · ${mass(bestSet.bodyweightKg, profile)}</p>` : ''}
      ${progressBar(progress, nextRank, rank, Number.isFinite(strengthRatio), Number.isFinite(estimated1RM)
        ? 'Uzupełnij masę ciała w profilu, aby wyznaczyć rangę.' : undefined)}
      ${nextRank && Number.isFinite(kgNeededForNextRank) && bestSet?.reps
        ? `<p class="subtle rank-next-mass">Do kolejnej rangi przy ${number.format(bestSet.reps)} powt. brakuje ${mass(kgNeededForNextRank, profile)}${exercise.perHand ? ' na hantlę' : ''}.</p>`
        : ''}
    </article>`;
  }

  function rankListResults({result, profile, query = '', muscle = ''}) {
    const terms = normalize(query).split(/\s+/).filter(Boolean);
    const exercises = (result?.exercises ?? []).filter((entry) => {
      if (muscle && !(entry.muscleWeights?.[muscle] > 0)) return false;
      const name = normalize(entry.name);
      return terms.every((term) => name.includes(term));
    }).sort((a, b) => (b.rank?.rankIndex ?? -1) - (a.rank?.rankIndex ?? -1)
      || (b.progress ?? 0) - (a.progress ?? 0) || a.name.localeCompare(b.name, 'pl'));

    if (!exercises.length) return '<p class="rank-panel empty" role="status">Brak ćwiczeń dla tych filtrów.</p>';
    return `<p class="rank-result-count" role="status">Liczba ćwiczeń · ${exercises.length}</p>
      <div class="rank-exercises">${exercises.map((exercise) => exerciseCard(exercise, profile)).join('')}</div>`;
  }

  function list({result, profile, query = '', muscle = '', sample = false}) {
    return `<div class="rank-screen rank-list-screen">
      ${pageHeader('Rangi ćwiczeń', '#rangi', 'Mapa mięśni', sample)}
      ${!profile?.bodyweightKg && !sample ? '<p class="rank-note">Podaj masę ciała w profilu, aby obliczyć rangi z zapisanych serii.</p>' : ''}
      <div class="rank-panel rank-filters" role="search" aria-label="Filtry rang ćwiczeń">
        <label class="field">Szukaj ćwiczenia
          <input type="search" data-field="rank-query" value="${escape(query)}" placeholder="Np. przysiad" autocomplete="off">
        </label>
        <label class="field">Partia mięśniowa
          <select data-field="rank-muscle-filter">
            ${option('', 'Wszystkie partie', muscle)}
            ${service.MUSCLES.map((part) => option(part.id, part.label, muscle)).join('')}
          </select>
        </label>
      </div>
      <div id="rank-list-results">${rankListResults({result, profile, query, muscle})}</div>
    </div>`;
  }

  function muscleDetail({result, muscle, profile}) {
    const current = result?.muscles.find((entry) => entry.muscleId === muscle);
    if (!current) return '<p class="empty">Brak wyników dla tej partii.</p>';
    const rank = current.rank;
    const nextIndex = (rank?.rankIndex ?? -1) + 1;
    const next = nextIndex < service.TIERS.length * 3 ? service.rankAt(nextIndex) : null;
    const contributing = current.exercises;
    const emptyMessage = profile?.bodyweightKg
      ? 'Rangę partii wyznaczy wynik w ćwiczeniu głównym.'
      : 'Uzupełnij masę ciała w profilu, aby wyznaczyć rangę.';
    return `<div class="rank-sheet-content">
      <div class="rank-sheet-summary">
        <div><p class="subtle">Obecna ranga</p>${badge(rank)}</div>
        <div><p class="subtle">Serie efektywne · 7 dni</p><strong class="rank-sheet-number">${number.format(current.weeklyEffectiveSets)}</strong></div>
      </div>
      ${progressBar(current.progress, next, rank, Boolean(rank) || current.progress > 0, emptyMessage)}
      <h3>Ćwiczenia uwzględnione w wyniku</h3>
      ${contributing.length ? `<ul class="rank-contributors">${contributing.map((exercise) => `<li>
        <div><strong>${escape(exercise.name)}</strong><small>${exercise.weight >= .5 ? 'Mięsień główny' : 'Mięsień wspomagający'} ·
          ${number.format(exercise.weeklyEffectiveSets)} serii efektywnych</small></div>
        ${badge(exercise.rank)}
      </li>`).join('')}</ul>` : '<p class="empty">Zapisz serie ćwiczeń angażujących tę partię, aby zobaczyć ich udział.</p>'}
      <button type="button" class="button button-primary rank-sheet-list" data-action="rank-filter-muscle"
        data-muscle="${escape(muscle)}">Zobacz rangi ćwiczeń</button>
    </div>`;
  }

  function profileForm(profile) {
    const preference = profile?.unitPreference ?? 'kg';
    const bodyweight = profile?.bodyweightKg ? profileNumber.format(weight(profile.bodyweightKg, profile)) : '';
    return `<form id="rank-profile-form" class="rank-profile-form">
      <p class="subtle">Masa ciała i płeć służą do obliczania rang z serii zapisanych w dzienniku.</p>
      <div class="rank-profile-fields">
        <label class="field"><span data-rank-weight-label>Masa ciała (${unit(profile)})</span>
          <input name="bodyweight" data-field="rank-bodyweight" inputmode="decimal" autocomplete="off"
            value="${escape(bodyweight)}" required>
        </label>
        <label class="field">Jednostka
          <select name="unitPreference" data-field="rank-unit">
            ${option('kg', 'Kilogramy (kg)', preference)}${option('lbs', 'Funty (lb)', preference)}
          </select>
        </label>
        <label class="field">Płeć
          <select name="gender">
            ${option('unspecified', 'Nie podaję', profile?.gender ?? 'unspecified')}
            ${option('female', 'Kobieta', profile?.gender)}
            ${option('male', 'Mężczyzna', profile?.gender)}
          </select>
        </label>
      </div>
      <div><button type="submit" class="button button-primary">Zapisz profil</button></div>
    </form>`;
  }

  return Object.freeze({overview, list, rankListResults, muscleDetail, profileForm});
})();
