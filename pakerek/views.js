'use strict';

globalThis.PakerekViews = (() => {
  const {byId, groups, exercises, equipment} = globalThis.PakerekCatalog;
  const core = globalThis.PakerekCore;
  const number = new Intl.NumberFormat('pl-PL', {maximumFractionDigits: 1});
  const fullDate = new Intl.DateTimeFormat('pl-PL', {weekday: 'long', day: 'numeric', month: 'long'});
  const shortDate = new Intl.DateTimeFormat('pl-PL', {day: 'numeric', month: 'short'});
  const sessionDate = new Intl.DateTimeFormat('pl-PL', {dateStyle: 'long', timeStyle: 'short'});

  const escape = (value) => String(value ?? '').replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[char]);
  const icon = (name) => `<svg class="icon" aria-hidden="true"><use href="#i-${name}"></use></svg>`;
  const atlasPageSize = 36;
  const normalize = (value) => value.toLocaleLowerCase('pl').replaceAll('ł', 'l')
    .normalize('NFD').replace(/\p{M}/gu, '');
  const searchWords = (query) => normalize(query.trim()).split(/\s+/).filter(Boolean);
  const searchIndex = new Map(exercises.map((exercise) => [exercise.id,
    normalize([exercise.title, exercise.alias, exercise.group, exercise.muscles, ...exercise.equipment].join(' '))]));
  const matchesWords = (exercise, words) => words.every((word) => searchIndex.get(exercise.id).includes(word));
  const illustratedSources = {
    flow: 'Flow Exercise Dataset',
    'open-exercise': 'Open Exercise Illustrations',
  };
  const hasVideo = (exercise) => Boolean(exercise.repdbDemo || exercise.techniqueVideo || exercise.illustratedDemo?.video);
  function mediaPath(exercise) {
    if (exercise.illustratedDemo) return `./assets/animation/${exercise.id}`;
    if (exercise.repdbDemo) return `./assets/repdb/${exercise.repdbDemo.slug}`;
    if (exercise.techniqueVideo) return `./assets/technique/${exercise.id}`;
    return '';
  }
  function posterPath(exercise) {
    const path = mediaPath(exercise);
    if (path) return `${path}.webp`;
    return exercise.picture ? `./assets/atlas/${exercise.picture}.webp` : '';
  }

  function image(id, className = '') {
    const exercise = byId[id];
    const poster = posterPath(exercise);
    if (!poster) return `<span class="${className} exercise-placeholder" aria-hidden="true">${icon('layers')}</span>`;
    const repdb = Boolean(exercise.repdbDemo || exercise.picture);
    const illustrated = Boolean(exercise.illustratedDemo);
    const mediaClass = illustrated ? 'illustrated-poster' : repdb ? 'repdb-poster' : '';
    const square = illustrated || repdb;
    return `<img class="${[className, mediaClass].filter(Boolean).join(' ')}" src="${poster}" alt=""
      width="${square ? 480 : 560}" height="${square ? 480 : 315}" loading="lazy">`;
  }
  const duration = (ms) => {
    const total = Math.max(0, Math.floor(ms / 1000));
    const seconds = String(total % 60).padStart(2, '0');
    const minutes = String(Math.floor(total / 60) % 60).padStart(2, '0');
    const hours = Math.floor(total / 3600);
    return hours ? `${hours}:${minutes}:${seconds}` : `${minutes}:${seconds}`;
  };
  const minutesLabel = (ms) => ms > 0 && ms < 60000 ? '< 1 min' : `${Math.round(ms / 60000)} min`;
  const few = (count) => count % 10 >= 2 && count % 10 <= 4 && (count % 100 < 12 || count % 100 > 14);
  const exerciseCount = (count) => `${count} ${count === 1 ? 'ćwiczenie' : few(count) ? 'ćwiczenia' : 'ćwiczeń'}`;
  const setsCount = (count) => `${count} ${count === 1 ? 'seria' : few(count) ? 'serie' : 'serii'}`;
  const countPlanSets = (plan) => plan.items.reduce((total, item) => total + item.sets, 0);
  const planDuration = (plan) => `ok. ${Math.ceil(core.secondsForPlan(plan) / 60)} min`;
  const displaySet = (set) => set.kg > 0
    ? `${byId[set.exerciseId]?.addedWeight ? '+' : ''}${number.format(set.kg)} kg × ${set.reps}`
    : `${set.reps} powt.`;

  function pageTitle(title, text = '', addon = '') {
    return `<header class="page-title"><div><h1>${title}</h1>${text ? `<p>${text}</p>` : ''}</div>${addon}</header>`;
  }

  function option(value, label, selected) {
    return `<option value="${escape(value)}"${value === selected ? ' selected' : ''}>${escape(label)}</option>`;
  }

  function stat(value, label, iconName = '', attributes = '') {
    return `<div class="stat">
      ${iconName ? `<span class="stat-icon">${icon(iconName)}</span>` : ''}
      <div><strong ${attributes}>${escape(value)}</strong><span>${escape(label)}</span></div>
    </div>`;
  }

  function upcomingStats(history, now) {
    const week = new Date(now);
    week.setHours(0, 0, 0, 0);
    week.setDate(week.getDate() - (week.getDay() + 6) % 7);
    const latest = history.filter((session) => session.endedAt >= +week);
    return {
      workouts: latest.length,
      sets: latest.reduce((total, session) => total + session.sets.length, 0),
      ms: latest.reduce((total, session) => total + session.totalMs, 0),
    };
  }

  function exerciseRow(item) {
    const exercise = byId[item.exerciseId];
    return `<li><button class="exercise-row" type="button" data-action="exercise" data-id="${exercise.id}">
      ${image(exercise.id, 'exercise-thumb')}
      <span><strong>${escape(exercise.title)}</strong><small>${exercise.group} · ${exercise.equipment.join(' + ')}</small></span>
      <span class="exercise-sets" aria-label="${setsCount(item.sets)} po ${item.reps} powtórzeń">${item.sets} × ${item.reps}</span>
      ${icon('play')}
    </button></li>`;
  }

  function sessionLink(session, label) {
    return `<button type="button" class="link" data-action="history-session"
      data-id="${escape(session.id)}">${label}</button>`;
  }

  function home({history, active, plan}, now) {
    const week = upcomingStats(history, now);
    const recent = history[0];
    const queued = active
      ? active.slots.filter((slot) => slot.setNumber === 1).map((slot) => ({...slot, sets: slot.setCount}))
      : plan.items;
    const date = `<span class="date">${icon('plan')}<time>${fullDate.format(now)}</time></span>`;
    return `${pageTitle('Dzisiaj', '', date)}
      <section class="hero" aria-labelledby="hero-title">
        <div class="hero-copy">
          <p class="eyebrow">${active ? 'Sesja w toku' : 'Następny trening'}</p>
          <h2 id="hero-title">${escape(active?.name ?? plan.name)}</h2>
          <p class="hero-meta">
            ${active
              ? `${active.completed.length} z ${active.slots.length} zapisanych serii`
              : `${exerciseCount(plan.items.length)} <span class="meta-dot" aria-hidden="true"></span>
                ${setsCount(countPlanSets(plan))} <span class="meta-dot" aria-hidden="true"></span> ${planDuration(plan)}`}
          </p>
          <div class="hero-actions">
            ${active
              ? `<a class="button button-primary" href="#trening">${icon('play')}Wznów trening</a>`
              : `<button type="button" class="button button-primary" data-action="start-plan" data-id="${escape(plan.id)}">${icon('play')}Zacznij trening</button>`}
            <a class="button button-dark" href="#plany">Moje plany</a>
          </div>
        </div>
      </section>
      <section class="stat-grid" aria-label="Podsumowanie tygodnia">
        ${stat(week.workouts, 'Treningi w tygodniu', 'plan')}
        ${stat(week.sets, 'Serie w tygodniu', 'layers')}
        ${stat(minutesLabel(week.ms), 'Czas w tygodniu', 'clock')}
      </section>
      <div class="dashboard-grid">
        <section class="panel" aria-labelledby="upcoming-title">
          <div class="panel-header">
            <h2 id="upcoming-title">Kolejność ćwiczeń</h2>
            <a class="link" href="#atlas">Atlas ćwiczeń</a>
          </div>
          <ul class="exercise-list">${queued.map(exerciseRow).join('')}</ul>
        </section>
        <div class="stack">
          <section class="panel callout" aria-labelledby="adapt-home-title">
            <span class="card-icon">${icon('bolt')}</span>
            <div>
              <h2 id="adapt-home-title">Dopasuj trening</h2>
              <p class="subtle">Masz mniej czasu albo zajęty sprzęt?</p>
              <button type="button" class="link" data-action="adapt" ${active ? 'hidden' : ''}>Sprawdź wariant</button>
              ${active ? '<p class="subtle">Wariant możesz przygotować przed kolejną sesją.</p>' : ''}
            </div>
          </section>
          <section class="panel" aria-labelledby="recent-title">
            <div class="panel-header"><h2 id="recent-title">Ostatnia sesja</h2></div>
            ${recent
              ? `<strong>${escape(recent.name)}</strong><p class="subtle">${shortDate.format(recent.endedAt)} · ${setsCount(recent.sets.length)} · ${duration(recent.totalMs)}</p>${sessionLink(recent, 'Zobacz serie')}`
              : '<p class="empty">Tutaj pojawi się Twój pierwszy zapisany trening.</p>'}
          </section>
        </div>
      </div>`;
  }

  function favoriteButton(exercise, selected, labeled = false) {
    return `<button class="button favorite-toggle" type="button" data-action="toggle-favorite"
      data-id="${exercise.id}" aria-label="Ulubione · ${escape(exercise.title)}" aria-pressed="${selected}"
      ${labeled ? '' : 'title="Ulubione"'}>${icon('star')}${labeled ? 'Ulubione' : ''}</button>`;
  }

  function atlasResults({query, group, gear, onlyFavorites, onlyVideo, page = 1}, favorites) {
    const words = searchWords(query);
    const saved = new Set(favorites);
    const visible = exercises.filter((exercise) => {
      if ((group && exercise.group !== group) || (gear && !exercise.equipment.includes(gear)) ||
          (onlyFavorites && !saved.has(exercise.id)) || (onlyVideo && !hasVideo(exercise))) return false;
      return matchesWords(exercise, words);
    });
    if (!visible.length) return `<div class="panel"><p class="empty">${onlyFavorites && !favorites.length
      ? 'Oznacz ćwiczenie gwiazdką, aby dodać je do ulubionych.'
      : 'Brak ćwiczeń pasujących do filtrów.'}</p>
      <button class="link" type="button" data-action="reset-atlas">Pokaż cały atlas</button></div>`;
    const lastPage = Math.ceil(visible.length / atlasPageSize);
    const currentPage = Math.max(1, Math.min(page, lastPage));
    const start = (currentPage - 1) * atlasPageSize;
    const end = Math.min(start + atlasPageSize, visible.length);
    return `<p class="result-count subtle" role="status" tabindex="-1">${exerciseCount(visible.length)}
      ${lastPage > 1 ? ` · Wyniki ${start + 1}–${end}` : ''}</p><div class="atlas-grid">
      ${visible.slice(start, end).map((exercise) => `<article class="atlas-entry">
        <button type="button" class="exercise-card" data-action="exercise" data-id="${exercise.id}">
          <span class="exercise-media">${image(exercise.id)}${hasVideo(exercise) ? `<span class="media-play">${icon('play')}</span>` : ''}</span>
          <span class="exercise-copy"><strong>${escape(exercise.title)}</strong><span class="subtle">${exercise.group} · ${exercise.equipment.join(' + ')}</span></span>
        </button>
        ${favoriteButton(exercise, saved.has(exercise.id))}
      </article>`).join('')}
    </div>${lastPage > 1 ? `<nav class="atlas-pagination" aria-label="Strony atlasu">
      <button type="button" class="button" data-action="atlas-page" data-page="${currentPage - 1}" ${currentPage === 1 ? 'disabled' : ''}>Wstecz</button>
      <span class="subtle">${currentPage} z ${lastPage}</span>
      <button type="button" class="button" data-action="atlas-page" data-page="${currentPage + 1}" ${currentPage === lastPage ? 'disabled' : ''}>Dalej</button>
    </nav>` : ''}`;
  }

  function atlas(filters, favorites) {
    const {query, group, gear, onlyFavorites, onlyVideo} = filters;
    return `${pageTitle('Atlas ćwiczeń', 'Znajdź ćwiczenia, sprawdź technikę i dodaj je do planu.')}
      <div class="toolbar" role="search" aria-label="Filtry atlasu">
        <label class="field search-field">
          <span>Szukaj ćwiczenia</span>${icon('search')}
          <input type="search" data-field="atlas-query" value="${escape(query)}" placeholder="Np. przysiad, hantle" autocomplete="off">
        </label>
        <label class="field">
          <span>Partia</span>
          <select data-field="atlas-group">
            ${option('', 'Wszystkie partie', group)}
            ${groups.map((value) => option(value, value, group)).join('')}
          </select>
        </label>
        <label class="field">
          <span>Sprzęt</span>
          <select data-field="atlas-gear">
            ${option('', 'Dowolny sprzęt', gear)}
            ${equipment.map((value) => option(value, value === 'Masa ciała' ? 'Bez sprzętu' : value, gear)).join('')}
          </select>
        </label>
        <button class="button favorite-toggle" type="button" data-action="filter-favorites"
          aria-pressed="${onlyFavorites}">${icon('star')}Ulubione</button>
        <button class="button favorite-toggle" type="button" data-action="filter-video"
          aria-pressed="${onlyVideo}">${icon('play')}Klipy w aplikacji</button>
      </div>
      <div id="atlas-results">${atlasResults(filters, favorites)}</div>`;
  }

  function exerciseDetails(id, allowAdd, favorite) {
    const exercise = byId[id];
    const poster = posterPath(exercise);
    const demo = exercise.repdbDemo;
    const illustration = exercise.illustratedDemo;
    const video = hasVideo(exercise) ? `${mediaPath(exercise)}.mp4` : '';
    const videoClass = illustration ? 'illustrated-video' : demo ? 'repdb-video' : '';
    return `${video ? `<video class="${videoClass}" muted playsinline loop controls preload="metadata"
        aria-label="Animacja techniki · ${escape(exercise.title)}"
        poster="${poster}" src="${video}">
      Odtwarzanie tego klipu wymaga obsługi wideo.
    </video>` : poster ? image(id, 'atlas-detail-image') : ''}
    <div class="modal-detail">
      ${demo ? `<p class="subtle repdb-credit">Animacja i ilustracja od <a href="https://repdb.co/" target="_blank" rel="noopener noreferrer">RepDB</a> ·
        <a href="https://creativecommons.org/licenses/by-nc/4.0/" target="_blank" rel="noopener noreferrer">CC BY-NC 4.0</a></p>` : ''}
      ${demo?.note ? `<p class="subtle">${escape(demo.note)}</p>` : ''}
      ${illustration ? `<p class="subtle">${illustration.video ? 'Schemat ruchu' : 'Ilustracja pozycji'} · ${illustratedSources[illustration.source]} · CC0</p>`
        : exercise.picture && !demo ? '<p class="subtle repdb-credit"><a href="https://repdb.co/" target="_blank" rel="noopener noreferrer">Exercise data by RepDB (repdb.co)</a></p>' : ''}
      <div class="pill-row">
        <span class="pill">${exercise.group}</span>
        ${exercise.equipment.map((name) => `<span class="pill">${name}</span>`).join('')}
      </div>
      ${exercise.description ? `<p>${escape(exercise.description)}</p>` : ''}
      <p class="subtle"><strong>Pracujące mięśnie</strong><br>${escape(exercise.muscles)}</p>
      <div><h3>Jak wykonać ćwiczenie</h3><ul>${exercise.cues.map((cue) => `<li>${escape(cue)}</li>`).join('')}</ul></div>
      <div class="form-actions">
        ${allowAdd ? `<button class="button button-primary" type="button" data-action="exercise-to-plan" data-id="${id}">${icon('plus')}Dodaj do planu</button>` : ''}
        ${favoriteButton(exercise, favorite, true)}
      </div>
    </div>`;
  }

  function plans({plans, plan: selected, active}) {
    return `${pageTitle('Moje plany', '', `<button type="button" class="button button-primary" data-action="new-plan">${icon('plus')}Nowy plan</button>`)}
      <div class="plans-grid">
        ${plans.map((plan) => `<article class="panel plan-card ${plan.id === selected.id ? 'selected' : ''}">
          <div>
            <h2>${escape(plan.name)}</h2>
            <p class="subtle">${exerciseCount(plan.items.length)} · ${setsCount(countPlanSets(plan))} · ${planDuration(plan)}</p>
          </div>
          <ul>${plan.items.map((item) => `<li>${escape(byId[item.exerciseId].title)}</li>`).join('')}</ul>
          <div class="plan-card-actions">
            ${active ? '' : `<button type="button" class="button button-primary button-small" data-action="start-plan" data-id="${escape(plan.id)}">${icon('play')}Zacznij</button>`}
            <button type="button" class="button button-small" data-action="edit-plan" data-id="${escape(plan.id)}">${icon('pencil')}Edytuj</button>
            <button type="button" class="button button-small button-ghost" data-action="duplicate-plan" data-id="${escape(plan.id)}">Powiel</button>
            ${plan.id === selected.id ? '<span class="pill">Na dziś</span>'
              : `<button type="button" class="button button-small button-ghost" data-action="select-plan" data-id="${escape(plan.id)}">Ustaw na dziś</button>`}
          </div>
        </article>`).join('')}
      </div>`;
  }

  function planExerciseChoices(draft, query = '') {
    const words = searchWords(query);
    const used = new Set(draft.items.map((item) => item.exerciseId));
    const unused = exercises.filter((exercise) => !used.has(exercise.id) && matchesWords(exercise, words))
      .sort((a, b) => a.title.localeCompare(b.title, 'pl'));
    if (!unused.length) return option('', 'Brak pasujących ćwiczeń', '');
    return groups.map((group) => {
      const entries = unused.filter((exercise) => exercise.group === group);
      return entries.length ? `<optgroup label="${group}">${entries.map((exercise) => option(exercise.id, exercise.title)).join('')}</optgroup>` : '';
    }).join('');
  }

  function editPlan(draft) {
    const editing = Boolean(draft.id);
    const field = (index, name, label, value, min, max) => `<label class="field">${label}
      <input type="number" data-plan-field="${name}" data-index="${index}" value="${escape(value)}" min="${min}" max="${max}" inputmode="numeric" required>
    </label>`;
    return `${pageTitle(editing ? 'Edytuj plan' : 'Nowy plan', '', '<button type="button" class="button" data-action="close-editor">Wróć do planów</button>')}
      <form class="panel plan-edit" id="edit-plan-form">
        <label class="field plan-edit-main">Nazwa planu
          <input name="name" value="${escape(draft.name)}" maxlength="60" required placeholder="Np. Plecy i barki">
        </label>
        <h2>Ćwiczenia w planie</h2>
        ${draft.items.length === 0 ? '<p class="empty">Wybierz pierwsze ćwiczenie z atlasu.</p>' : ''}
        <ol class="editor-list">
          ${draft.items.map((item, index) => `<li class="editor-row">
            <strong>${escape(byId[item.exerciseId].title)}</strong>
            ${field(index, 'sets', 'Serie', item.sets, 1, 10)}
            ${field(index, 'reps', 'Powt.', item.reps, 1, 99)}
            ${field(index, 'rest', 'Przerwa w sek.', item.rest, 0, 600)}
            <div class="editor-row-tools">
              <button type="button" class="button button-small" aria-label="Przesuń ćwiczenie w górę" data-action="move-up" data-index="${index}" ${index === 0 ? 'disabled' : ''}>${icon('up')}</button>
              <button type="button" class="button button-small" aria-label="Przesuń ćwiczenie w dół" data-action="move-down" data-index="${index}" ${index === draft.items.length - 1 ? 'disabled' : ''}>${icon('down')}</button>
              <button type="button" class="button button-small" aria-label="Usuń ćwiczenie" data-action="remove-exercise" data-index="${index}">${icon('trash')}</button>
            </div>
          </li>`).join('')}
        </ol>
        ${draft.items.length < exercises.length ? `<div class="editor-add">
          <label class="field">Szukaj w atlasie
            <input type="search" data-field="plan-exercise-query" placeholder="Nazwa, partia lub sprzęt" autocomplete="off">
          </label>
          <label class="field">Ćwiczenie z atlasu
            <select id="exercise-picker">${planExerciseChoices(draft)}</select>
          </label>
          <button type="button" class="button" data-action="add-exercise">${icon('plus')}Dodaj ćwiczenie</button>
        </div>` : ''}
        <div class="form-actions">
          <button type="submit" class="button button-primary">${icon('check')}Zapisz plan</button>
        </div>
      </form>`;
  }

  function setFields(exercise, reps, weight) {
    const weightLabel = exercise.addedWeight ? 'Dodatkowe obciążenie (kg)'
      : exercise.perHand ? 'Ciężar jednej hantli (kg)' : 'Ciężar (kg)';
    return `<div class="form-grid">
      ${exercise.bodyweight && !exercise.addedWeight ? '' : `<label class="field">${weightLabel}
        <input type="number" name="kg" value="${weight}" min="0" max="1000" step="any" inputmode="decimal" required>
      </label>`}
      <label class="field">Powtórzenia
        <input type="number" name="reps" value="${reps}" min="1" max="200" inputmode="numeric" required>
      </label>
    </div>`;
  }

  function workout(session, history, now) {
    const setIndex = session.completed.length;
    const slot = session.slots[setIndex];
    const exercise = byId[slot.exerciseId];
    const times = core.sessionTimes(session, now);
    const paused = session.pausedAt !== null;
    const isRest = session.restStartedAt !== null;
    const previous = core.pastSet(history, slot.exerciseId, slot.setNumber);
    const sameSession = session.completed.filter((set) => set.exerciseId === slot.exerciseId).at(-1);
    const previousInputWeight = sameSession?.kg ?? previous?.kg ?? (exercise.addedWeight ? 0 : '');
    const previousInputReps = sameSession?.reps ?? slot.reps;
    let controls;
    if (paused) {
      controls = `<div class="workout-actions"><button type="button" class="button button-primary" data-action="pause">${icon('play')}Wznów pomiar</button></div>`;
    } else if (isRest) {
      controls = `<div class="timer-value" data-timer="remaining">${duration(Math.ceil((Math.max(0, session.restGoal * 1000 - times.restNowMs)) / 1000) * 1000)}</div>
        <progress class="timer-track" data-timer="bar" max="${session.restGoal * 1000}" value="${Math.min(times.restNowMs, session.restGoal * 1000)}" aria-label="Postęp zaplanowanej przerwy"></progress>
        <p class="subtle rest-target">Minęło <b data-timer="restNow">${duration(times.restNowMs)}</b> · Zaplanowano ${duration(session.restGoal * 1000)}</p>
        <button type="button" class="button button-primary" data-action="end-rest">${icon('play')}Zacznij następną serię</button>`;
    } else {
      controls = `<form id="set-form" class="set-form">
        ${setFields(exercise, previousInputReps, previousInputWeight)}
        <button type="submit" class="button button-primary">${icon('check')}Zapisz serię</button>
      </form>`;
    }

    return `${pageTitle(escape(session.name), `${setIndex} z ${session.slots.length} zapisanych serii`,
          `<button type="button" class="button" data-action="pause">${icon(paused ? 'play' : 'pause')}${paused ? 'Wznów' : 'Wstrzymaj'}</button>`)}
      <div class="session-metrics">
        ${stat(duration(times.totalMs), 'Czas treningu', 'clock', 'data-timer="total"')}
        ${stat(duration(times.restMs), 'Łączny czas przerw', 'clock', 'data-timer="rest"')}
      </div>
      <div class="workout-grid">
        <section class="panel workout-card" aria-label="Bieżąca seria">
          <div class="workout-info">
            <p class="eyebrow">${paused ? 'Pomiar wstrzymany' : isRest ? 'Przerwa między seriami' : `Seria ${slot.setNumber} z ${slot.setCount}`}</p>
            <h2>${escape(exercise.title)}</h2>
            <p class="target-note">${isRest ? `Następna seria ${slot.setNumber} z ${slot.setCount} · ` : ''}Cel ${slot.reps} powtórzeń</p>
            <div class="workout-tools">
              <button type="button" class="link" data-action="exercise" data-id="${exercise.id}">${icon('play')}Pokaż technikę</button>
              <button type="button" class="link" data-action="swap-exercise">${icon('swap')}Zamień ćwiczenie</button>
            </div>
            ${previous ? `<p class="previous">Ostatnia sesja · ${displaySet(previous)}</p>` : ''}
          </div>
          ${controls}
          <div class="workout-actions"><button type="button" class="button button-ghost button-small" data-action="finish-early">Zakończ trening</button></div>
        </section>
        <div class="stack">
          <section class="panel">
            <div class="panel-header"><h2>W planie</h2></div>
            ${session.slots.map((entry, index) => {
              if (entry.setNumber !== 1) return '';
              const count = Math.max(0, Math.min(entry.setCount, setIndex - index));
              const current = index <= setIndex && setIndex < index + entry.setCount;
              return `<div class="active-row ${current ? 'current' : ''}"><span>${escape(byId[entry.exerciseId].title)}</span><strong>${count}/${entry.setCount}</strong></div>`;
            }).join('')}
          </section>
          <section class="panel">
            <div class="panel-header"><h2>Zapisane serie</h2></div>
            <div id="active-set-results">${session.completed.length
              ? setRows(session.completed, {newestFirst: true})
              : '<p class="empty">Zapisz pierwszą serię, by zobaczyć wynik.</p>'}</div>
          </section>
        </div>
      </div>`;
  }

  function swapOptions(slot) {
    const current = byId[slot.exerciseId];
    const choices = exercises.filter((exercise) => exercise.id !== current.id && exercise.group === current.group)
      .sort((a, b) => Number(b.pattern === current.pattern) - Number(a.pattern === current.pattern) ||
        a.title.localeCompare(b.title, 'pl'));
    return `<p class="subtle">Wybierz zamiennik dla ćwiczenia „${escape(current.title)}”. Zamiana obejmie pozostałe serie tego ćwiczenia w tej sesji.</p>
      <ul class="swap-list">${choices.map((exercise) => `<li>
        <button type="button" class="exercise-row" data-action="apply-swap" data-id="${exercise.id}">
          ${image(exercise.id, 'exercise-thumb')}
          <span><strong>${escape(exercise.title)}</strong><small>${exercise.equipment.join(' + ')}
            ${exercise.pattern === current.pattern ? '<span class="swap-match"> · Podobny ruch</span>' : ''}</small></span>
          ${icon('swap')}
        </button>
      </li>`).join('')}</ul>`;
  }

  function setRows(sets, {historyId = '', newestFirst = false} = {}) {
    const entries = sets.map((set, index) => ({set, index}));
    if (newestFirst) entries.reverse();
    return `<ul class="set-records">${entries.map(({set, index}) => {
      const title = byId[set.exerciseId].title;
      return `<li>
        <span>${escape(title)} · ${set.setNumber}</span>
        <div class="set-result">
          <strong>${displaySet(set)}</strong>
          <button type="button" class="button set-edit" data-action="edit-set" data-index="${index}" data-history-id="${escape(historyId)}"
            aria-label="Edytuj serię ${set.setNumber} · ${escape(title)}" title="Edytuj serię">${icon('pencil')}</button>
        </div>
      </li>`;
    }).join('')}</ul>`;
  }

  function setEditor(set, index, historyId) {
    const exercise = byId[set.exerciseId];
    return `<p class="subtle">${escape(exercise.title)} · Seria ${set.setNumber}</p>
      <form id="edit-set-form" class="coach-form" data-index="${index}" data-history-id="${escape(historyId)}">
        ${setFields(exercise, set.reps, set.kg)}
        <div class="form-actions">
          <button type="submit" class="button button-primary">${icon('check')}Zapisz poprawkę</button>
          ${historyId ? `<button type="button" class="button" data-action="history-session" data-id="${escape(historyId)}">Wróć do serii</button>` : ''}
        </div>
      </form>`;
  }

  function sessionDetails(session) {
    return `<p class="subtle">${sessionDate.format(session.endedAt)} · ${duration(session.totalMs)} treningu · ${duration(session.restMs)} przerw</p>
      <div class="session-sets">${setRows(session.sets, {historyId: session.id})}</div>`;
  }

  function recap(session) {
    return `${pageTitle('Trening zapisany', escape(session.name), '<a href="#dzisiaj" class="button">Wróć do Dzisiaj</a>')}
      <div class="stat-grid">
        ${stat(session.sets.length, 'Zapisane serie', 'layers')}
        ${stat(duration(session.totalMs), 'Czas treningu', 'clock')}
        ${stat(duration(session.restMs), 'Łączna przerwa', 'clock')}
      </div>
      <section class="panel">
        <div class="panel-header"><h2>Wyniki</h2><a href="#postepy" class="link">Otwórz postępy</a></div>
        ${setRows(session.sets, {historyId: session.id})}
      </section>`;
  }

  function progress({history, group, exerciseId}) {
    const statsByGroup = Object.fromEntries(groups.map((part) => [part, 0]));
    for (const session of history) {
      for (const set of session.sets) {
        const part = byId[set.exerciseId]?.group;
        if (part) statsByGroup[part] += 1;
      }
    }

    const groupExercises = exercises.filter((exercise) => exercise.group === group);
    const chosen = groupExercises.find((exercise) => exercise.id === exerciseId)
      ?? groupExercises.find((exercise) => history.some((session) =>
        session.sets.some((set) => set.exerciseId === exercise.id)))
      ?? groupExercises[0];
    const records = core.exerciseHistory(history, chosen.id);
    const validRecords = records.filter((entry) => entry.best > 0);
    const top = Math.max(0, ...validRecords.map((entry) => entry.best));
    const bestSet = !chosen.bodyweight && top > 0
      ? validRecords.find((entry) => entry.best === top).sets.find((set) => core.estimatedMax(set.kg, set.reps) === top)
      : null;
    const rank = core.progressLabel(validRecords.map((entry) => entry.best));
    const unit = chosen.bodyweight ? ' powt.' : ' kg';
    const value = (measured) => measured > 0 ? `${number.format(measured)}${unit}` : '—';
    const trend = rank.change === null
      ? rank.label
      : `${rank.change > 0 ? '+' : ''}${number.format(rank.change)}%`;
    const chart = validRecords.slice(-8);
    return `${pageTitle('Postępy', 'Serie według partii i wyniki w poszczególnych ćwiczeniach',
      `<div class="progress-actions">
        <a class="button" href="#awatar">Awatar</a>
        <a class="button" href="#rangi">${icon('rank')}Rangi siły</a>
      </div>`)}
      <div class="group-grid" aria-label="Partie ciała">
        ${groups.map((part) => `<button type="button" class="button group-card" data-action="progress-group"
            data-group="${part}" aria-pressed="${part === group}">
          <strong>${part}</strong><small>${setsCount(statsByGroup[part])}</small>
        </button>`).join('')}
      </div>
      <div class="wide-stack">
        <section class="panel progress-panel" aria-labelledby="exercise-progress-title">
          <div class="progress-controls">
            <h2 id="exercise-progress-title">${group}</h2>
            <label class="field">Ćwiczenie
              <select data-field="progress-exercise">${groupExercises.map((exercise) => option(exercise.id, exercise.title, chosen.id)).join('')}</select>
            </label>
          </div>
          <div class="progress-metrics">
            ${stat(value(top), chosen.bodyweight ? 'Rekord powtórzeń' : 'Najlepszy e1RM')}
            ${stat(trend, rank.change === null ? 'Trend własny' : rank.label)}
            ${stat(records.reduce((total, entry) => total + entry.sets.length, 0), 'Zapisane serie')}
          </div>
          ${chart.length ? `<div class="chart" role="list" aria-label="Wyniki z ostatnich sesji">
            ${chart.map((entry) => `<div class="chart-item" role="listitem">
              <b>${value(entry.best)}</b><span class="chart-bar" style="--bar:${Math.round(entry.best / top * 100)}" aria-hidden="true"></span><span>${shortDate.format(entry.at)}</span>
            </div>`).join('')}
          </div>` : `<p class="empty">${records.length ? 'Brak serii z dodatnim ciężarem w zakresie 1–10 powtórzeń.' : 'Wyniki pojawią się po zapisaniu serii w tym ćwiczeniu.'}</p>`}
          <p class="subtle">${chosen.bodyweight
            ? 'Trend porównuje liczbę powtórzeń z pierwszej i ostatniej zapisanej sesji.'
            : 'e1RM to szacowany ciężar na jedno powtórzenie. Trend porównuje szacunki z pierwszej i ostatniej sesji.'}</p>
          ${bestSet ? `<p class="subtle">Seria użyta do najlepszego e1RM · ${displaySet(bestSet)}</p>` : ''}
        </section>
        <section class="panel">
          <div class="panel-header"><h2>Historia treningów</h2></div>
          ${history.length ? `<ul class="history-list">${history.map((session) => `<li class="history-row">
            <span><strong>${escape(session.name)}</strong><small>${shortDate.format(session.endedAt)}</small></span>
            <span>${setsCount(session.sets.length)} · ${duration(session.totalMs)}<small>Przerwy ${duration(session.restMs)}</small></span>
            ${sessionLink(session, 'Zobacz serie')}
          </li>`).join('')}</ul>` : '<p class="empty">Historia jest pusta. Zapisane treningi znajdziesz w tym miejscu.</p>'}
        </section>
      </div>`;
  }

  function adaptForm(plan) {
    return `<p class="subtle">Plan ${escape(plan.name)}. Pakerek dobiera zamienniki z atlasu i skraca liczbę serii do dostępnego czasu.</p>
      <form class="coach-form" id="adapt-form">
        <label class="field">Ile minut masz na trening?
          <input type="number" name="minutes" value="${Math.min(180, Math.max(5, Math.ceil(core.secondsForPlan(plan) / 60)))}" min="5" max="180" inputmode="numeric" required>
        </label>
        <fieldset>
          <legend>Niedostępny sprzęt</legend>
          <div class="check-row">
            ${equipment.filter((name) => name !== 'Masa ciała').map((name) => `<label><input type="checkbox" name="unavailable" value="${name}">${name}</label>`).join('')}
          </div>
        </fieldset>
        <div><button type="submit" class="button">${icon('bolt')}Pokaż wariant</button></div>
      </form>
      <div id="adapt-result" aria-live="polite"></div>`;
  }

  function adaptedPreview({plan, changes, removedSets, seconds}) {
    if (!plan.items.length) {
      return '<div class="adapt-result"><p>Wybierz dodatkowy sprzęt lub inny plan. W atlasie nie ma pasujących zamienników dla tej sesji.</p></div>';
    }
    return `<div class="adapt-result">
      <h3>${exerciseCount(plan.items.length)} · ${setsCount(countPlanSets(plan))} · ok. ${Math.ceil(seconds / 60)} min</h3>
      ${changes.length ? `<ul>${changes.map((entry) => `<li>${escape(entry.from)} ${entry.to ? `→ ${escape(entry.to)}` : '· pominięto'}</li>`).join('')}</ul>` : ''}
      ${removedSets > 0 ? `<p class="subtle">Usunięto z planu ${setsCount(removedSets)}, by zmieścić się w czasie.</p>` : ''}
      <ul>${plan.items.map((item) => `<li>${escape(byId[item.exerciseId].title)} · ${item.sets} × ${item.reps}</li>`).join('')}</ul>
      <button type="button" class="button button-primary" data-action="start-adapted">${icon('play')}Zacznij ten wariant</button>
    </div>`;
  }

  return Object.freeze({
    escape, icon, duration, home, atlas, atlasResults, exerciseDetails, plans, editPlan, planExerciseChoices,
    workout, recap, progress, swapOptions, setRows, setEditor, sessionDetails, adaptForm, adaptedPreview,
  });
})();
