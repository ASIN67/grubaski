'use strict';

(() => {
  const {groups, byId, starterPlans} = globalThis.PakerekCatalog;
  const core = globalThis.PakerekCore;
  const view = globalThis.PakerekViews;
  const ranking = globalThis.StrengthRankingService;
  const rankView = globalThis.PakerekRankViews;
  const avatar = globalThis.PakerekAvatar;
  const screen = document.querySelector('#screen');
  const dialog = document.querySelector('#modal');
  const toast = document.querySelector('#toast');
  const storageKey = 'pakerek.local.v1';
  const rankRoutes = new Set(['rangi', 'rangi-cwiczen']);
  const routes = ['dzisiaj', 'atlas', 'plany', 'postepy', 'awatar', 'trening', ...rankRoutes];
  const genders = ['male', 'female', 'unspecified'];
  const units = ['kg', 'lbs'];
  const kgPerPound = .45359237;
  const weightFormat = new Intl.NumberFormat('pl-PL', {maximumFractionDigits: 3, useGrouping: false});

  let storageOK = true;
  let toastTimer;
  let draft = null;
  let proposal = null;
  const defaultAtlasFilters = {query: '', group: '', gear: '', onlyFavorites: false, onlyVideo: false, page: 1};
  const atlasFilters = {...defaultAtlasFilters};
  let progressGroup = groups[0];
  let progressExercise = '';
  let route = 'dzisiaj';
  let unmountAvatar;
  let state = loadState();
  let rankSample = !state.profile;
  let rankMode = 'rank';
  let previousRankMode = '';
  let rankData = null;
  const rankFilters = {query: '', muscle: ''};

  function loadState() {
    const fresh = {
      version: 1,
      plans: starterPlans.map(core.copyPlan),
      preferred: starterPlans[0].id,
      active: null,
      history: [],
      favorites: [],
      profile: null,
    };
    try {
      const saved = localStorage.getItem(storageKey);
      if (saved === null) return fresh;
      const value = JSON.parse(saved);
      if (value?.version !== 1 || !Array.isArray(value.plans) || !Array.isArray(value.history)) {
        return fresh;
      }
      const favorites = Array.isArray(value.favorites)
        ? [...new Set(value.favorites.filter((id) => typeof id === 'string' && byId[id]?.id === id))]
        : [];
      const profile = cleanProfile(value.profile);
      return {...fresh, ...value, plans: value.plans.length ? value.plans : fresh.plans, favorites, profile};
    } catch {
      storageOK = false;
      return fresh;
    }
  }

  function cleanProfile(profile) {
    if (!Number.isFinite(profile?.bodyweightKg) || profile.bodyweightKg <= 0 ||
        !genders.includes(profile.gender) || !units.includes(profile.unitPreference)) return null;
    return {bodyweightKg: profile.bodyweightKg, gender: profile.gender, unitPreference: profile.unitPreference};
  }

  function save() {
    try {
      localStorage.setItem(storageKey, JSON.stringify(state));
      storageOK = true;
    } catch {
      storageOK = false;
      notify('Przeglądarka nie zapisała danych. Pozostaną dostępne w tej karcie.');
    }
  }

  function notify(message) {
    toast.textContent = message;
    toast.classList.add('visible');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toast.classList.remove('visible'), 3400);
  }

  function uid() {
    return globalThis.crypto?.randomUUID?.()
      ?? `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 11)}`;
  }

  function activePlan() {
    return state.plans.find((plan) => plan.id === state.preferred) ?? state.plans[0];
  }

  function rankContext() {
    return {...rankData, mode: rankMode, previousMode: previousRankMode, sample: rankSample, ...rankFilters};
  }

  function rankSource(now) {
    if (rankSample) return ranking.demo(now);
    if (!state.active?.completed.length) return state;
    return {
      profile: state.profile,
      history: [...state.history, {id: state.active.id, endedAt: now, sets: state.active.completed}],
    };
  }

  function refreshRankList() {
    document.querySelector('#rank-list-results').innerHTML = rankView.rankListResults(rankContext());
  }

  function readWeight(value) {
    const text = value.trim();
    return /^\d+(?:[.,]\d+)?$/.test(text) ? Number(text.replace(',', '.')) : NaN;
  }

  function profileWeightKg(form, unit) {
    if (form.dataset.bodyweightKg) return Number(form.dataset.bodyweightKg);
    const weight = readWeight(form.elements.namedItem('bodyweight').value);
    return unit === 'lbs' ? weight * kgPerPound : weight;
  }

  function updateRankUnit(select) {
    const form = select.form;
    const weight = form.elements.namedItem('bodyweight');
    const previous = form.dataset.unit ?? state.profile?.unitPreference ?? 'kg';
    const next = select.value;
    if (previous !== next && units.includes(next)) {
      const kg = profileWeightKg(form, previous);
      if (Number.isFinite(kg) && kg > 0) {
        form.dataset.bodyweightKg = String(kg);
        weight.value = weightFormat.format(next === 'lbs' ? kg / kgPerPound : kg);
      }
      form.dataset.unit = next;
      form.querySelector('[data-rank-weight-label]').textContent = next === 'lbs' ? 'Masa ciała (lb)' : 'Masa ciała (kg)';
      weight.setCustomValidity('');
    }
  }

  function render(animate = false) {
    const data = {...state, plan: activePlan()};
    const now = Date.now();
    const isRankRoute = rankRoutes.has(route);
    document.body.classList.toggle('rank-page', isRankRoute);
    if (isRankRoute) {
      const source = rankSource(now);
      rankData = {profile: source.profile, result: ranking.calculate(source.history, source.profile, now)};
    }
    const pages = {
      dzisiaj: () => view.home(data, now),
      atlas: () => view.atlas(atlasFilters, state.favorites),
      plany: () => draft ? view.editPlan(draft) : view.plans(data),
      postepy: () => view.progress({history: state.history, group: progressGroup, exerciseId: progressExercise}),
      awatar: avatar.view,
      rangi: () => rankView.overview(rankContext()),
      'rangi-cwiczen': () => rankView.list(rankContext()),
      trening: () => state.active
        ? view.workout(state.active, state.history, now)
        : state.history.length
          ? view.recap(state.history[0])
          : view.home(data, now),
    };
    unmountAvatar?.();
    screen.innerHTML = pages[route]();
    unmountAvatar = route === 'awatar' ? avatar.mount(screen) : undefined;
    previousRankMode = '';
    if (animate) {
      screen.classList.remove('screen-enter');
      requestAnimationFrame(() => screen.classList.add('screen-enter'));
    }

    for (const link of document.querySelectorAll('[data-route]')) {
      const current = link.dataset.route === route ||
        (route === 'awatar' && link.dataset.route === 'postepy') ||
        (route === 'rangi-cwiczen' && link.dataset.route === 'rangi') ||
        (route === 'trening' && link.dataset.route === 'dzisiaj');
      if (current) link.setAttribute('aria-current', 'page');
      else link.removeAttribute('aria-current');
    }

    const storageStatus = document.querySelector('.sidebar-footer span');
    storageStatus.textContent = storageOK
      ? 'Zapis w tej przeglądarce'
      : 'Zapis lokalny niedostępny';
  }

  function routeChanged() {
    if (dialog.open) dialog.close();
    const target = location.hash.slice(1);
    route = routes.includes(target) ? target : 'dzisiaj';
    render(true);
    window.scrollTo({top: 0});
  }

  function go(target) {
    if (location.hash === '#' + target) render();
    else location.hash = target;
  }

  function updateClocks() {
    if (route !== 'trening' || !state.active) return;
    const session = state.active;
    const times = core.sessionTimes(session, Date.now());
    const planned = session.restGoal * 1000;
    const values = {
      total: view.duration(times.totalMs),
      rest: view.duration(times.restMs),
      restNow: view.duration(times.restNowMs),
      remaining: view.duration(Math.ceil(Math.max(0, planned - times.restNowMs) / 1000) * 1000),
    };
    for (const element of screen.querySelectorAll('[data-timer]')) {
      const key = element.dataset.timer;
      if (key === 'bar') element.value = Math.min(times.restNowMs, planned);
      else if (element.textContent !== values[key]) element.textContent = values[key];
    }
  }

  function openDialog(title, content, sheet = false) {
    dialog.classList.toggle('rank-sheet', sheet);
    dialog.innerHTML = `<div class="modal-header">
      <h2 id="modal-title">${view.escape(title)}</h2>
      <button type="button" class="button modal-close" data-action="close-modal" autofocus>${view.icon('close')}Zamknij</button>
    </div><div class="modal-body">${content}</div>`;
    dialog.scrollTop = 0;
    if (dialog.open) dialog.querySelector('.modal-close').focus();
    else dialog.showModal();
  }

  function refreshAtlas() {
    document.querySelector('#atlas-results').innerHTML = view.atlasResults(atlasFilters, state.favorites);
  }

  function historySession(id) {
    return state.history.find((session) => session.id === id);
  }

  function showSession(session) {
    openDialog(session.name, view.sessionDetails(session));
  }

  function setResult(form) {
    const fields = new FormData(form);
    return {kg: Number(fields.get('kg') ?? 0), reps: Number(fields.get('reps'))};
  }

  function routeToPlan(exerciseId) {
    if (!draft) draft = {id: null, name: '', items: []};
    if (!draft.items.some((item) => item.exerciseId === exerciseId)) {
      draft.items.push({exerciseId, sets: 3, reps: 10, rest: 90});
    }
    if (dialog.open) dialog.close();
    go('plany');
  }

  function startPlan(plan) {
    if (dialog.open) dialog.close();
    if (state.active) {
      go('trening');
      return;
    }
    if (!plan?.items.length) return;
    state.active = core.sessionFromPlan(plan, Date.now(), uid());
    save();
    go('trening');
  }

  function completeWorkout() {
    const active = state.active;
    if (!active) return;
    if (dialog.open) dialog.close();
    if (active.completed.length) {
      const finished = core.finishSession(active, Date.now());
      state.history.unshift(finished);
      const mostRecent = finished.sets[0]?.exerciseId;
      if (mostRecent) {
        progressExercise = mostRecent;
        progressGroup = byId[mostRecent].group;
      }
    }
    state.active = null;
    save();
    if (!active.completed.length) go('dzisiaj');
    else render(true);
  }

  function moveExercise(index, offset) {
    const next = index + offset;
    if (!draft || next < 0 || next >= draft.items.length) return;
    [draft.items[index], draft.items[next]] = [draft.items[next], draft.items[index]];
    render();
  }

  const handlers = {
    exercise(button) {
      const exercise = byId[button.dataset.id];
      if (exercise) {
        openDialog(exercise.title, view.exerciseDetails(exercise.id, route !== 'trening', state.favorites.includes(exercise.id)));
      }
    },
    'toggle-favorite'(button) {
      const id = button.dataset.id;
      const selected = !state.favorites.includes(id);
      state.favorites = selected ? [...state.favorites, id] : state.favorites.filter((favorite) => favorite !== id);
      save();
      if (route === 'atlas' && atlasFilters.onlyFavorites) {
        const focusFilter = !dialog.open && !selected;
        refreshAtlas();
        if (focusFilter) document.querySelector('[data-action="filter-favorites"]').focus();
      }
      for (const toggle of document.querySelectorAll(`[data-action="toggle-favorite"][data-id="${id}"]`)) {
        toggle.setAttribute('aria-pressed', String(selected));
      }
      if (storageOK) notify(selected ? 'Dodano do ulubionych.' : 'Usunięto z ulubionych.');
    },
    'filter-favorites'(button) {
      atlasFilters.onlyFavorites = !atlasFilters.onlyFavorites;
      atlasFilters.page = 1;
      button.setAttribute('aria-pressed', String(atlasFilters.onlyFavorites));
      refreshAtlas();
    },
    'filter-video'(button) {
      atlasFilters.onlyVideo = !atlasFilters.onlyVideo;
      atlasFilters.page = 1;
      button.setAttribute('aria-pressed', String(atlasFilters.onlyVideo));
      refreshAtlas();
    },
    'atlas-page'(button) {
      atlasFilters.page = Number(button.dataset.page);
      refreshAtlas();
      document.querySelector('#atlas-results .result-count')?.focus();
    },
    'reset-atlas'() {
      Object.assign(atlasFilters, defaultAtlasFilters);
      render();
      document.querySelector('[data-field="atlas-query"]').focus();
    },
    'close-modal'() { dialog.close(); },
    'new-plan'() {
      draft = {id: null, name: '', items: []};
      render(true);
    },
    'edit-plan'(button) {
      const plan = state.plans.find((candidate) => candidate.id === button.dataset.id);
      if (!plan) return;
      draft = core.copyPlan(plan);
      render(true);
    },
    'duplicate-plan'(button) {
      const source = state.plans.find((plan) => plan.id === button.dataset.id);
      if (!source) return;
      draft = {...core.copyPlan(source), id: null, name: source.name.slice(0, 52) + ' — kopia'};
      render(true);
    },
    'close-editor'() {
      draft = null;
      render();
    },
    'exercise-to-plan'(button) { routeToPlan(button.dataset.id); },
    'add-exercise'() {
      const id = document.querySelector('#exercise-picker')?.value;
      if (id) routeToPlan(id);
    },
    'remove-exercise'(button) {
      if (!draft) return;
      draft.items.splice(Number(button.dataset.index), 1);
      render();
    },
    'move-up'(button) { moveExercise(Number(button.dataset.index), -1); },
    'move-down'(button) { moveExercise(Number(button.dataset.index), 1); },
    'select-plan'(button) {
      state.preferred = button.dataset.id;
      save();
      render();
      notify('Plan ustawiony na dziś.');
    },
    'start-plan'(button) {
      startPlan(state.plans.find((plan) => plan.id === button.dataset.id));
    },
    pause() {
      if (!state.active) return;
      state.active = core.togglePause(state.active, Date.now());
      save();
      render();
    },
    'end-rest'() {
      if (!state.active) return;
      state.active = core.endRest(state.active, Date.now());
      save();
      render();
    },
    'swap-exercise'() {
      const active = state.active;
      const slot = active?.slots[active.completed.length];
      if (slot) openDialog('Zamień ćwiczenie', view.swapOptions(slot));
    },
    'apply-swap'(button) {
      if (!state.active) return;
      const updated = core.replaceRemainingExercise(state.active, button.dataset.id);
      if (updated === state.active) return;
      state.active = updated;
      save();
      dialog.close();
      render();
      if (storageOK) notify('Zmieniono ćwiczenie w tej sesji.');
    },
    'history-session'(button) {
      const session = historySession(button.dataset.id);
      if (session) showSession(session);
    },
    'edit-set'(button) {
      const {historyId, index} = button.dataset;
      const sets = historyId ? historySession(historyId)?.sets : state.active?.completed;
      const set = sets?.[Number(index)];
      if (!set) return;
      openDialog('Edytuj serię', view.setEditor(set, Number(index), historyId));
    },
    'finish-early'() {
      if (!state.active) return;
      const hasSets = state.active.completed.length > 0;
      openDialog('Zakończyć trening?', `<p>${hasSets
        ? 'Pakerek zapisze wykonane serie w historii.'
        : 'Sesja jest jeszcze pusta.'}</p>
        <div class="form-actions"><button class="button button-primary" type="button" data-action="complete-workout">
        ${hasSets ? 'Zapisz i zakończ' : 'Zamknij trening'}</button></div>`);
    },
    'complete-workout': completeWorkout,
    'rank-profile'() {
      openDialog('Profil siły', rankView.profileForm(state.profile), true);
      if (state.profile) dialog.querySelector('#rank-profile-form').dataset.bodyweightKg = String(state.profile.bodyweightKg);
    },
    'rank-demo'() {
      rankSample = !rankSample;
      render();
      screen.querySelector('[data-action="rank-demo"]')?.focus({preventScroll: true});
    },
    'rank-mode'(button) {
      const mode = button.dataset.mode;
      if (!['rank', 'week'].includes(mode) || mode === rankMode) return;
      previousRankMode = rankMode;
      rankMode = mode;
      render();
      screen.querySelector(`[data-action="rank-mode"][data-mode="${mode}"]`)?.focus({preventScroll: true});
    },
    'rank-muscle'(button) {
      if (!rankRoutes.has(route)) return;
      const muscleId = button.dataset.muscle;
      const muscle = ranking.MUSCLES.find((entry) => entry.id === muscleId);
      if (muscle) openDialog(muscle.label, rankView.muscleDetail({...rankContext(), muscle: muscleId}), true);
    },
    'rank-filter-muscle'(button) {
      rankFilters.muscle = button.dataset.muscle || '';
      rankFilters.query = '';
      if (dialog.open) dialog.close();
      go('rangi-cwiczen');
    },
    'progress-group'(button) {
      progressGroup = button.dataset.group;
      progressExercise = '';
      render();
    },
    adapt() {
      proposal = null;
      openDialog('Dopasuj trening', view.adaptForm(activePlan()));
    },
    'start-adapted'() {
      if (!proposal?.plan.items.length) return;
      startPlan({...proposal.plan, name: proposal.plan.name + ' · wariant'});
    },
  };

  const forms = {
    'rank-profile-form'(form) {
      const fields = new FormData(form);
      const unitPreference = fields.get('unitPreference');
      const bodyweightKg = profileWeightKg(form, unitPreference);
      const profile = cleanProfile({bodyweightKg, gender: fields.get('gender'), unitPreference});
      if (!profile) {
        const input = form.elements.namedItem('bodyweight');
        input.setCustomValidity('Podaj dodatnią masę ciała.');
        input.reportValidity();
        return;
      }
      state.profile = profile;
      rankSample = false;
      save();
      dialog.close();
      render();
      screen.querySelector('[data-action="rank-profile"]')?.focus({preventScroll: true});
      if (storageOK) notify('Profil siły zapisany.');
    },
    'edit-plan-form'(form) {
      if (!draft) return;
      const name = draft.name.trim();
      if (!name || !draft.items.length) {
        notify('Wpisz nazwę i dodaj co najmniej jedno ćwiczenie.');
        return;
      }
      const plan = {
        id: draft.id ?? uid(),
        name,
        items: draft.items.map((item) => ({
          exerciseId: item.exerciseId,
          sets: Number(item.sets),
          reps: Number(item.reps),
          rest: Number(item.rest),
        })),
      };
      if (draft.id) {
        state.plans = state.plans.map((existing) => existing.id === plan.id ? plan : existing);
      } else {
        state.plans.push(plan);
      }
      state.preferred = plan.id;
      draft = null;
      save();
      render();
      notify('Plan zapisany.');
    },
    'set-form'(form) {
      if (!state.active) return;
      const active = core.recordSet(state.active, {
        ...setResult(form), bodyweightKg: state.profile?.bodyweightKg,
      }, Date.now());
      if (active === state.active) return;
      state.active = active;
      if (active.endedAt !== null) {
        completeWorkout();
        return;
      }
      save();
      render();
    },
    'edit-set-form'(form) {
      const {historyId, index} = form.dataset;
      const session = historyId ? historySession(historyId) : state.active;
      if (!session) return;
      const sets = historyId ? session.sets : session.completed;
      const next = core.updateSet(sets, Number(index), setResult(form));
      if (next === sets) return;
      if (historyId) {
        session.sets = next;
        render();
        showSession(session);
      } else {
        session.completed = next;
        dialog.close();
        document.querySelector('#active-set-results').innerHTML = view.setRows(next, {newestFirst: true});
        document.querySelector(`#active-set-results [data-index="${Number(index)}"]`)?.focus({preventScroll: true});
      }
      save();
      if (storageOK) notify('Seria poprawiona.');
    },
    'adapt-form'(form) {
      const data = new FormData(form);
      proposal = core.adaptPlan(activePlan(), Number(data.get('minutes')), data.getAll('unavailable'));
      document.querySelector('#adapt-result').innerHTML = view.adaptedPreview(proposal);
    },
  };

  document.addEventListener('click', (event) => {
    const button = event.target.closest('[data-action]');
    if (button && !button.disabled) handlers[button.dataset.action]?.(button);
  });

  document.addEventListener('keydown', (event) => {
    if (event.key !== 'Enter' && event.key !== ' ') return;
    const region = event.target.closest('svg [data-action="rank-muscle"]');
    if (!region) return;
    event.preventDefault();
    if (!event.repeat) handlers['rank-muscle'](region);
  });

  document.addEventListener('submit', (event) => {
    const handle = forms[event.target.id];
    if (!handle) return;
    event.preventDefault();
    handle(event.target);
  });

  document.addEventListener('input', (event) => {
    const target = event.target;
    if (target.dataset.field === 'atlas-query') {
      atlasFilters.query = target.value;
      atlasFilters.page = 1;
      refreshAtlas();
    }
    if (draft && target.dataset.field === 'plan-exercise-query') {
      const picker = document.querySelector('#exercise-picker');
      picker.innerHTML = view.planExerciseChoices(draft, target.value);
      const add = document.querySelector('[data-action="add-exercise"]');
      picker.disabled = !picker.value;
      add.disabled = picker.disabled;
    }
    if (target.dataset.field === 'rank-query') {
      rankFilters.query = target.value;
      refreshRankList();
    }
    if (target.dataset.field === 'rank-bodyweight') {
      delete target.form.dataset.bodyweightKg;
      target.setCustomValidity('');
    }
    if (!draft || target.form?.id !== 'edit-plan-form') return;
    if (target.name === 'name') draft.name = target.value;
    if (target.dataset.planField) {
      draft.items[Number(target.dataset.index)][target.dataset.planField] = target.value;
    }
  });

  document.addEventListener('change', (event) => {
    const target = event.target;
    if (target.dataset.field === 'atlas-group') {
      atlasFilters.group = target.value;
      atlasFilters.page = 1;
      refreshAtlas();
    }
    if (target.dataset.field === 'atlas-gear') {
      atlasFilters.gear = target.value;
      atlasFilters.page = 1;
      refreshAtlas();
    }
    if (target.dataset.field === 'rank-muscle-filter') {
      rankFilters.muscle = target.value;
      refreshRankList();
    }
    if (target.dataset.field === 'rank-unit') updateRankUnit(target);
    if (target.dataset.field === 'progress-exercise') {
      progressExercise = target.value;
      render();
      document.querySelector('[data-field="progress-exercise"]').focus();
    }
    if (target.form?.id === 'adapt-form' && proposal) {
      proposal = null;
      document.querySelector('#adapt-result').replaceChildren();
    }
  });

  dialog.addEventListener('click', (event) => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener('close', () => {
    if (!dialog.open) {
      dialog.replaceChildren();
      dialog.classList.remove('rank-sheet');
    }
  });
  document.querySelector('.skip-link').addEventListener('click', (event) => {
    event.preventDefault();
    document.querySelector('#main-panel').focus();
  });
  window.addEventListener('hashchange', routeChanged);
  setInterval(updateClocks, 250);
  routeChanged();
})();
