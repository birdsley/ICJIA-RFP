{
  const fmt = d3.format(',');
  const fmt1 = d3.format(',.1f');
  const OFF = ['Aggravated assault', 'Robbery', 'Rape', 'Murder and nonnegligent manslaughter'];
  const SHORT = {'Murder and nonnegligent manslaughter': 'Murder'};
  const short = (o) => SHORT[o] || o;
  const STATEWIDE = 'Statewide agency';
  const ETS = 'Exponential smoothing (ETS)';
  const ym = (t) => d3.utcFormat('%Y-%m')(t);
  const parseYM = d3.utcParse('%Y-%m');
  const fmtMonth = d3.utcFormat('%b %Y');
  const enc = (v) => String(v).replace(/%/g, '%25').replace(/&/g, '%26').replace(/=/g, '%3D');

  // ---- Shared helpers for the calcs (each calc lists what it reads) ----
  // Offenses the filter keeps; a row's count is the sum of those columns.
  const chosen = (p) => OFF.filter((o) => !(p.offenses_off || []).includes(o));
  const countOf = (r, offs) => offs.reduce((s, o) => s + (+r[o] || 0), 0);
  const inScope = (r, p) => +r.year >= 2021 && (!p.county || r.county === p.county);
  // Agency-years with all 12 months submitted (the FBI's full-year reporter).
  const fullYears = (am) => {
    const n = d3.rollup(am.filter((r) => r.submitted === 'TRUE'), (v) => v.length, (r) => r.ori + '|' + r.year);
    return new Set([...n].filter(([, k]) => k === 12).map(([key]) => key));
  };
  // Rate per 100,000 per year: offenses from full-year agency-years over the population those agency-years serve.
  const rateOf = (rows, offs, full) => {
    const fy = rows.filter((r) => full.has(r.ori + '|' + r.year));
    const pop = d3.sum(d3.rollup(fy, (v) => +v[0].population || 0, (r) => r.ori + '|' + r.year).values());
    return pop > 0 ? {rate: Math.round(d3.sum(fy, (r) => countOf(r, offs)) / pop * 1e6) / 10, pop} : {rate: null, pop: 0};
  };
  const coverageOf = (cov, p, county) => {
    const c = cov.filter((r) => +r.year >= +p.y0 && +r.year <= +p.y1 && (county ? r.county === county : true));
    const all = d3.sum(c, (r) => +r.pop_agencies), full = d3.sum(c, (r) => +r.pop_full_year);
    return all > 0 ? Math.round(full / all * 1000) / 10 : null;
  };

  dash.calc('kpis', {
    title: 'Headline figures',
    description: 'For the state, or the open county: reported offenses in the selected years and offenses, the yearly rate per 100,000 from full-year reporters, the share of population they cover, and the last 12 months vs the 12 before for agencies that reported all 24 months.',
    inputs: ['agency_month', 'coverage'],
    fn: (agencyMonth, coverage) => {
      const p = dash.params(), offs = chosen(p), full = fullYears(agencyMonth);
      const scope = agencyMonth.filter((r) => inScope(r, p));
      const sel = scope.filter((r) => +r.year >= +p.y0 && +r.year <= +p.y1);
      // Last 24 months of data; only agencies that submitted all 24, so new reporters can't look like a rise.
      const last = d3.max(agencyMonth, (r) => r.month), end = parseYM(last);
      const startPrev = ym(d3.utcMonth.offset(end, -23)), startLast = ym(d3.utcMonth.offset(end, -11));
      const win = scope.filter((r) => r.month >= startPrev && r.month <= last);
      const n24 = d3.rollup(win.filter((r) => r.submitted === 'TRUE'), (v) => v.length, (r) => r.ori);
      const steady = new Set([...n24].filter(([, k]) => k === 24).map(([o]) => o));
      const w = win.filter((r) => steady.has(r.ori));
      const last12 = d3.sum(w.filter((r) => r.month >= startLast), (r) => countOf(r, offs));
      const prev12 = d3.sum(w.filter((r) => r.month < startLast), (r) => countOf(r, offs));
      return [{
        scope: p.county || 'Illinois',
        total: d3.sum(sel, (r) => countOf(r, offs)),
        rate: rateOf(sel, offs, full).rate,
        coverage_pct: coverageOf(coverage, p, p.county),
        last12, prev12,
        change_pct: prev12 > 0 ? Math.round((last12 / prev12 - 1) * 1000) / 10 : null,
        agencies24: steady.size,
        window_start: startPrev, window_end: last
      }];
    }
  });

  dash.calc('county_table', {
    title: 'Offenses by county',
    description: 'For each county in the selected years and offenses: reported offenses, the yearly rate per 100,000 from full-year reporters, the most common offense, full-year reporters in the last selected year, and the share of population they cover.',
    inputs: ['agency_month', 'coverage'],
    fn: (agencyMonth, coverage) => {
      const p = dash.params(), offs = chosen(p), full = fullYears(agencyMonth);
      const sel = agencyMonth.filter((r) => +r.year >= +p.y0 && +r.year <= +p.y1 && +r.year >= 2021 && r.county && r.county !== STATEWIDE);
      const lastYear = coverage.filter((r) => +r.year === +p.y1);
      return d3.rollups(sel, (v) => {
        const county = v[0].county;
        const byOff = offs.map((o) => [o, d3.sum(v, (r) => +r[o] || 0)]).sort((a, b) => b[1] - a[1]);
        const c = lastYear.find((r) => r.county === county);
        return {
          county,
          offenses: d3.sum(v, (r) => countOf(r, offs)),
          rate: rateOf(v, offs, full).rate,
          top_offense: byOff.length && byOff[0][1] > 0 ? byOff[0][0] : 'None',
          full_agencies: c ? +c.agencies_full_year : 0,
          agencies: c ? +c.agencies : 0,
          coverage_pct: coverageOf(coverage, p, county)
        };
      }, (r) => r.county).map(([, s]) => s).sort((a, b) => b.offenses - a.offenses || d3.ascending(a.county, b.county));
    }
  });

  // Months of the selected years, up to the last month of data.
  const monthsOf = (p, last) => d3.utcMonths(new Date(Date.UTC(+p.y0, 0, 1)), new Date(Date.UTC(+p.y1 + 1, 0, 1))).map(ym).filter((m) => m <= last);

  dash.calc('monthly_total', {
    title: 'Offenses by month',
    description: 'Reported offenses each month of the selected years, for the selected offenses, statewide or in the open county.',
    inputs: ['agency_month'],
    fn: (agencyMonth) => {
      const p = dash.params(), offs = chosen(p), last = d3.max(agencyMonth, (r) => r.month);
      const n = d3.rollup(agencyMonth.filter((r) => inScope(r, p)), (v) => d3.sum(v, (r) => countOf(r, offs)), (r) => r.month);
      return monthsOf(p, last).map((month) => ({month, offenses: n.get(month) || 0}));
    }
  });
  dash.calc('monthly_offense', {
    title: 'Offenses by month and type',
    description: 'Reported offenses each month of the selected years for each selected offense, statewide or in the open county.',
    inputs: ['agency_month', 'monthly_total'],
    fn: (agencyMonth, monthlyTotal) => {
      const p = dash.params(), offs = chosen(p);
      const rows = agencyMonth.filter((r) => inScope(r, p));
      return offs.flatMap((offense) => {
        const n = d3.rollup(rows, (v) => d3.sum(v, (r) => +r[offense] || 0), (r) => r.month);
        return (monthlyTotal || []).map(({month}) => ({month, offense, offenses: n.get(month) || 0}));
      });
    }
  });
  dash.calc('monthly_agencies', {
    title: 'Agencies reporting by month',
    description: 'How many agencies sent NIBRS data each month of the selected years, statewide or in the open county.',
    inputs: ['agency_month', 'monthly_total'],
    fn: (agencyMonth, monthlyTotal) => {
      const p = dash.params();
      const n = d3.rollup(agencyMonth.filter((r) => inScope(r, p) && r.submitted === 'TRUE'), (v) => v.length, (r) => r.month);
      return (monthlyTotal || []).map(({month}) => ({month, agencies: n.get(month) || 0}));
    }
  });
  dash.calc('quarterly', {
    title: 'Offenses by quarter',
    description: 'Reported offenses each quarter of the selected years, for the selected offenses, in the open county.',
    inputs: ['monthly_total'],
    fn: (monthlyTotal) => d3.rollups(monthlyTotal || [], (v) => d3.sum(v, (r) => r.offenses),
      (r) => r.month.slice(0, 4) + '-Q' + (Math.floor((+r.month.slice(5) - 1) / 3) + 1))
      .map(([quarter, offenses]) => ({quarter, offenses}))
  });
  dash.calc('offense_mix', {
    title: 'Offenses by type',
    description: 'Reported offenses of each selected type in the open county and selected years, with each type\'s share.',
    inputs: ['agency_month'],
    fn: (agencyMonth) => {
      const p = dash.params(), offs = chosen(p);
      const sel = agencyMonth.filter((r) => inScope(r, p) && +r.year >= +p.y0 && +r.year <= +p.y1);
      const tot = d3.sum(sel, (r) => countOf(r, offs));
      return offs.map((offense) => {
        const n = d3.sum(sel, (r) => +r[offense] || 0);
        return {offense, offenses: n, share: tot ? Math.round(n / tot * 1000) / 10 : 0};
      }).sort((a, b) => b.offenses - a.offenses);
    }
  });
  dash.calc('agencies', {
    title: 'Agencies in the county',
    description: 'For each agency in the open county in the selected years: population served (last selected year), months reported, reported offenses for the selected types, and each offense type.',
    inputs: ['agency_month'],
    fn: (agencyMonth) => {
      const p = dash.params(), offs = chosen(p);
      if (!p.county) return [];
      const last = d3.max(agencyMonth, (r) => r.month), possible = monthsOf(p, last).length;
      const sel = agencyMonth.filter((r) => r.county === p.county && +r.year >= +p.y0 && +r.year <= +p.y1);
      return d3.rollups(sel, (v) => {
        const latest = v.reduce((a, b) => (b.month > a.month ? b : a));
        // The FBI names a county sheriff's office after the county; its ORI ends in 0000 (e.g. IL0720000).
        const row = {ori: latest.ori, agency: latest.agency + (/^IL\d{3}0000$/.test(latest.ori) ? ' County Sheriff' : ''), population: +latest.population || 0,
                     months: v.filter((r) => r.submitted === 'TRUE').length, possible, offenses: d3.sum(v, (r) => countOf(r, offs))};
        for (const o of OFF) row[o] = d3.sum(v, (r) => +r[o] || 0);
        return row;
      }, (r) => r.ori).map(([, s]) => s).sort((a, b) => b.offenses - a.offenses || d3.ascending(a.agency, b.agency));
    }
  });

  // Forecast tab: the open offense's model figures, next three months and model comparison.
  const round1 = (v) => v === null || v === '' ? null : Math.round(+v * 10) / 10;
  dash.calc('fc_card', {
    title: 'Forecast model figures',
    description: 'For the chosen offense: the ETS model form, its average miss in the 2025 backtest, the better simple rule and its miss, how often the 80% range held the actual count, and whether the series counts as reliable.',
    inputs: ['fc_summary'],
    fn: (summary) => {
      const s = summary.find((r) => r.offense === dash.params().fc_offense);
      return s ? [{offense: s.offense, ets_form: s.ets_form, ets_mape: round1(s.ets_mape), best_rule: s.best_rule,
                   best_rule_mape: round1(s.best_rule_mape), coverage80: round1(s.coverage80), ets_bias_pct: round1(s.ets_bias_pct),
                   reliable: s.reliable === 'TRUE' ? 'Yes' : 'No'}] : [];
    }
  });
  dash.calc('fc_next', {
    title: 'Forecast, next three months',
    description: 'The ETS forecast for the chosen offense with its 80% and 95% ranges.',
    inputs: ['fc_forecast'],
    fn: (forecast) => forecast.filter((r) => r.offense === dash.params().fc_offense)
      .map((r) => ({month: r.month, forecast: +r.forecast, lower80: +r.lower80, upper80: +r.upper80, lower95: +r.lower95, upper95: +r.upper95}))
  });
  dash.calc('fc_models', {
    title: 'Backtest accuracy by model',
    description: 'For the chosen offense: each model\'s average miss, bias and 80% range hit rate in the 2025 backtest, best first.',
    inputs: ['fc_accuracy'],
    fn: (accuracy) => accuracy.filter((r) => r.offense === dash.params().fc_offense)
      .map((r) => ({model: r.model, mape: round1(r.mape), bias_pct: round1(r.bias_pct), coverage80: round1(r.coverage80)}))
      .sort((a, b) => a.mape - b.mape)
  });

  // ---- Views and tabs: which view is open lives in the "view" and "county" filters. ----
  const openCounty = (name) => {
    dash.setParams({view: 'overview', county: name || ''});
    const top = document.querySelector('.vo'); if (top) top.scrollIntoView({block: 'start'});
  };
  for (const b of document.querySelectorAll('#vo-back')) b.addEventListener('click', () => openCounty(''));
  for (const b of document.querySelectorAll('.vo-tab')) b.addEventListener('click', () => dash.setParams({view: b.dataset.view, county: ''}));
  dash.onData(() => {
    const p = dash.params(), fc = p.view === 'forecast';
    for (const el of document.querySelectorAll('#overview-view')) el.hidden = fc || !!p.county;
    for (const el of document.querySelectorAll('#county-view')) el.hidden = fc || !p.county;
    for (const el of document.querySelectorAll('#forecast-view')) el.hidden = !fc;
    for (const b of document.querySelectorAll('.vo-tab')) b.setAttribute('aria-selected', String((b.dataset.view === 'forecast') === fc));
  });

  // ---- KPI text ----
  const row0 = (id) => { const k = dash.data(id); return k.status === 'ok' && k.data && k.data[0] ? k.data[0] : null; };
  const text = (name, id, f) => dash.draw(name, (el) => { const k = row0(id); el.textContent = k ? f(k) : '—'; });
  const signed = (v) => v === null ? 'n/a' : (v > 0 ? '+' : '') + v.toFixed(1) + '%';
  const pct = (v) => v === null ? 'n/a' : v.toFixed(1) + '%';
  text('total', 'kpis', (k) => fmt(k.total));
  text('total-lede', 'kpis', (k) => fmt(k.total));
  text('rate', 'kpis', (k) => k.rate === null ? 'n/a' : fmt1(k.rate));
  text('coverage', 'kpis', (k) => pct(k.coverage_pct));
  text('cov-lede', 'kpis', (k) => pct(k.coverage_pct));
  text('last12', 'kpis', (k) => fmt(k.last12));
  text('prev12', 'kpis', (k) => fmt(k.prev12));
  text('agencies24', 'kpis', (k) => fmt(k.agencies24));
  text('county-name', 'kpis', (k) => k.scope);
  text('window', 'kpis', (k) => fmtMonth(parseYM(k.window_start)) + ' to ' + fmtMonth(parseYM(k.window_end)));
  dash.draw('change', (el) => {
    const k = row0('kpis');
    el.textContent = k ? signed(k.change_pct) : '—';
    el.classList.toggle('vo-up', !!k && k.change_pct > 0);
    el.classList.toggle('vo-down', !!k && k.change_pct < 0);
  });

  // ---- Filters ----
  dash.draw('years', {
    mount: (el) => {
      const val = document.createElement('div'); val.className = 'vo-yearval'; val.setAttribute('aria-live', 'polite');
      const box = document.createElement('div'); box.className = 'vo-range';
      const track = document.createElement('div'); track.className = 'vo-track';
      const fill = document.createElement('div'); fill.className = 'vo-fill'; track.append(fill);
      const ends = document.createElement('div'); ends.className = 'vo-ends';
      const lo = document.createElement('span'), hi = document.createElement('span'); ends.append(lo, hi);
      const make = (key, label) => {
        const input = document.createElement('input'); input.type = 'range'; input.step = 1;
        input.id = 'vo-' + key + (el.closest('#county-view') ? '-county' : '');
        input.setAttribute('aria-label', label);
        input.addEventListener('input', () => {
          const p = dash.params(); let v = +input.value;
          if (key === 'y0' && v > +p.y1) v = +p.y1;
          if (key === 'y1' && v < +p.y0) v = +p.y0;
          input.value = v;
          dash.setParams({[key]: v});
        });
        return input;
      };
      const from = make('y0', 'Start year'), to = make('y1', 'End year');
      box.append(track, from, to); el.append(val, box, ends);
      return {val, fill, lo, hi, from, to};
    },
    update: (el, m) => {
      const d = dash.data('agency_month');
      const years = d.status === 'ok' ? d.data.map((r) => +r.year).filter((y) => y >= 2021) : [];
      const lo = years.length ? d3.min(years) : 2021, hi = years.length ? d3.max(years) : 2025;
      const p = dash.params(), y0 = +p.y0, y1 = +p.y1;
      for (const [x, v] of [[m.from, y0], [m.to, y1]]) {
        x.min = lo; x.max = hi;
        if (document.activeElement !== x) x.value = v;
      }
      m.from.style.zIndex = y0 >= hi ? 3 : 1; m.to.style.zIndex = 2;
      const pos = (v) => hi > lo ? (v - lo) / (hi - lo) * 100 : 0;
      m.fill.style.left = pos(y0) + '%'; m.fill.style.width = (pos(y1) - pos(y0)) + '%';
      m.val.textContent = y0 === y1 ? String(y0) : y0 + ' to ' + y1;
      m.lo.textContent = lo; m.hi.textContent = hi;
    }
  });

  dash.draw('offenses', (el) => {
    const off = dash.params().offenses_off || [];
    const row = (labelText, checked, onChange, cls) => {
      const lab = document.createElement('label'); if (cls) lab.className = cls;
      const box = document.createElement('input'); box.type = 'checkbox'; box.checked = checked;
      box.addEventListener('change', () => onChange(box.checked));
      const span = document.createElement('span'); span.textContent = labelText;
      lab.append(box, span); return [lab, box];
    };
    const [allLab, allBox] = row('Select all', off.length === 0, (on) => dash.setParams({offenses_off: on ? [] : OFF.slice()}), 'vo-all');
    allBox.indeterminate = off.length > 0 && off.length < OFF.length;
    const items = OFF.map((o) => row(o, !off.includes(o), (on) => {
      const cur = new Set(dash.params().offenses_off || []);
      on ? cur.delete(o) : cur.add(o);
      dash.setParams({offenses_off: [...cur]});
    })[0]);
    el.replaceChildren(allLab, ...items);
  });

  // ---- Map: counties shaded by rate in five classes (equal counts of counties); no full-year reporter = hatched. ----
  const SHADES = [22, 40, 58, 78, 100];
  const shade = (i) => `color-mix(in oklab, ${dash.colors[0]} ${SHADES[i]}%, var(--color-bg))`;
  const rateClasses = (rows) => {
    const rates = rows.map((r) => r.rate).filter((v) => v !== null);
    return rates.length ? d3.scaleQuantile().domain(rates).range(d3.range(5)) : null;
  };
  dash.draw('map', (el) => {
    const f = dash.data('county_table'), g = dash.data('counties');
    if (f.status !== 'ok' || g.status !== 'ok' || !g.data || !g.data.features) {
      el.replaceChildren(); el.textContent = f.status === 'error' || g.status === 'error' ? 'The map could not load.' : '—'; return;
    }
    const W = el.clientWidth || 400, H = 520;
    const by = new Map(f.data.map((r) => [r.county, r]));
    const cls = rateClasses(f.data);
    const svg = d3.create('svg').attr('viewBox', `0 0 ${W} ${H}`).attr('role', 'img')
      .attr('aria-label', 'Map of Illinois counties shaded by reported violent offenses per 100,000 residents');
    const defs = svg.append('defs');
    defs.append('pattern').attr('id', 'vo-hatch').attr('patternUnits', 'userSpaceOnUse').attr('width', 6).attr('height', 6)
      .attr('patternTransform', 'rotate(45)')
      .append('line').attr('x1', 0).attr('y1', 0).attr('x2', 0).attr('y2', 6).style('stroke', 'var(--cds-chart-axis)').style('stroke-width', 1.5);
    const proj = d3.geoMercator().fitExtent([[6, 6], [W - 6, H - 6]], g.data);
    const path = d3.geoPath(proj);
    const tip = document.createElement('div'); tip.className = 'vo-tip'; tip.hidden = true;
    svg.append('g').selectAll('path').data(g.data.features).join('path').attr('d', path)
      .style('fill', (ft) => { const r = by.get(ft.properties.name); return r && r.rate !== null && cls ? shade(cls(r.rate)) : 'url(#vo-hatch)'; })
      .style('stroke', 'var(--color-panel)').style('stroke-width', 0.8).style('cursor', 'pointer')
      .on('pointerenter pointermove', (ev, ft) => {
        const r = by.get(ft.properties.name);
        tip.replaceChildren();
        const s = document.createElement('strong'); s.textContent = ft.properties.name + ' County';
        const lines = r ? [fmt(r.offenses) + ' reported offenses',
                           r.rate === null ? 'No agency reported all 12 months' : fmt1(r.rate) + ' per 100,000 per year',
                           'Population covered: ' + pct(r.coverage_pct)]
                        : ['No NIBRS reports in these years'];
        tip.append(s, ...lines.map((t) => { const d = document.createElement('div'); d.textContent = t; return d; }));
        const c = document.createElement('div'); c.className = 'vo-none'; c.textContent = 'Click for this county'; tip.append(c);
        tip.hidden = false;
        const [x, y] = d3.pointer(ev, el);
        tip.style.left = Math.min(x + 12, W - 250) + 'px'; tip.style.top = Math.max(0, y - 10) + 'px';
      })
      .on('pointerleave', () => { tip.hidden = true; })
      .on('click', (ev, ft) => openCounty(ft.properties.name));
    el.replaceChildren(svg.node(), tip);
  });
  dash.draw('map-legend', (ul) => {
    const f = dash.data('county_table');
    ul.replaceChildren();
    if (f.status !== 'ok') return;
    const cls = rateClasses(f.data);
    const item = (label, bg) => {
      const li = document.createElement('li'); const sw = document.createElement('i'); sw.style.background = bg;
      const t = document.createElement('span'); t.textContent = label; li.append(sw, t); return li;
    };
    if (cls) {
      const q = cls.quantiles(), rates = f.data.map((r) => r.rate).filter((v) => v !== null);
      const edges = [d3.min(rates), ...q, d3.max(rates)];
      for (let i = 0; i < 5; i++) ul.append(item(d3.format(',.0f')(edges[i]) + '–' + d3.format(',.0f')(edges[i + 1]), shade(i)));
    }
    ul.append(item('No full-year reporter', 'repeating-linear-gradient(45deg, var(--cds-chart-axis) 0 1.5px, transparent 1.5px 5px)'));
  });

  // ---- Monthly chart: bars for all selected offenses, a line per offense; hover for numbers. ----
  const offColor = (o) => dash.colors[(OFF.indexOf(o) + 1) % dash.colors.length];
  dash.draw('trend-legend', (ul) => {
    const off = dash.params().offenses_off || [];
    const item = (label, cls, color) => {
      const li = document.createElement('li'); const sw = document.createElement('i');
      if (cls) sw.className = cls; sw.style.background = color;
      const t = document.createElement('span'); t.textContent = label; li.append(sw, t); return li;
    };
    ul.replaceChildren(item('All selected offenses', 'vo-bar', 'var(--cds-chart-muted)'),
      ...OFF.filter((o) => !off.includes(o)).map((o) => item(short(o), '', offColor(o))));
  });

  // Shared bar chart: rows [{key, label, value}], optional lines [[name, [{key, value}]]].
  const barChart = (el, rows, lines, opts) => {
    const W = el.clientWidth || 500, H = opts.height, M = {top: 8, right: 8, bottom: 26, left: 40};
    const x = d3.scaleBand().domain(rows.map((r) => r.key)).range([M.left, W - M.right]).paddingInner(rows.length > 60 ? 0.15 : 0.25);
    const y = d3.scaleLinear().domain([0, d3.max(rows, (r) => r.value) || 1]).nice().range([H - M.bottom, M.top]);
    const svg = d3.create('svg').attr('viewBox', `0 0 ${W} ${H}`).attr('role', 'img').attr('aria-label', opts.label);
    svg.append('g').attr('class', 'vo-grid').attr('transform', `translate(${M.left},0)`)
      .call(d3.axisLeft(y).ticks(5).tickSize(-(W - M.left - M.right)).tickFormat(d3.format(',d')))
      .call((g) => g.selectAll('text').attr('x', -6));
    const years = [...new Set(rows.map((r) => r.key.slice(0, 4)))];
    const step = Math.ceil(years.length / Math.max(1, Math.floor((W - M.left) / 46)));
    const firstOfYear = new Map(); for (const r of rows) if (!firstOfYear.has(r.key.slice(0, 4))) firstOfYear.set(r.key.slice(0, 4), r.key);
    svg.append('g').attr('class', 'vo-axis').attr('transform', `translate(0,${H - M.bottom})`)
      .call(d3.axisBottom(x).tickValues(years.filter((_, i) => i % step === 0).map((yr) => firstOfYear.get(yr)))
        .tickFormat((k) => k.slice(0, 4)).tickSizeOuter(0));
    svg.append('g').selectAll('rect').data(rows).join('rect')
      .attr('x', (r) => x(r.key)).attr('width', x.bandwidth()).attr('y', (r) => y(r.value)).attr('height', (r) => y(0) - y(r.value))
      .style('fill', opts.barColor);
    const line = d3.line().x((r) => x(r.key) + x.bandwidth() / 2).y((r) => y(r.value));
    svg.append('g').selectAll('path').data(lines).join('path').attr('d', ([, v]) => line(v))
      .style('fill', 'none').style('stroke', ([n]) => offColor(n)).style('stroke-width', 1.5).style('stroke-linejoin', 'round');
    const guide = svg.append('line').attr('y1', M.top).attr('y2', H - M.bottom).style('stroke', 'var(--cds-chart-reference)').style('visibility', 'hidden');
    const tip = document.createElement('div'); tip.className = 'vo-tip'; tip.hidden = true;
    svg.append('rect').attr('x', M.left).attr('y', M.top).attr('width', W - M.left - M.right).attr('height', H - M.top - M.bottom)
      .style('fill', 'transparent')
      .on('pointermove', (ev) => {
        const [px, py] = d3.pointer(ev);
        const i = Math.max(0, Math.min(rows.length - 1, Math.floor((px - M.left) / x.step())));
        const r = rows[i], cx = x(r.key) + x.bandwidth() / 2;
        guide.attr('x1', cx).attr('x2', cx).style('visibility', 'visible');
        tip.replaceChildren();
        const head = document.createElement('strong'); head.textContent = r.label + ': ' + fmt(r.value) + ' reported';
        tip.append(head);
        const tbl = document.createElement('table');
        for (const [n, v] of lines) {
          const tr = tbl.insertRow(); const a = tr.insertCell(); const b = tr.insertCell();
          const sw = document.createElement('i'); sw.style.cssText = 'display:inline-block;width:10px;height:3px;margin-right:6px;vertical-align:middle;background:' + offColor(n);
          a.append(sw, document.createTextNode(short(n))); b.textContent = fmt(v[i] ? v[i].value : 0);
        }
        if (tbl.rows.length) tip.append(tbl);
        tip.hidden = false;
        tip.style.left = (cx > W / 2 ? Math.max(0, cx - 250) : cx + 12) + 'px'; tip.style.top = Math.max(0, py - 20) + 'px';
      })
      .on('pointerleave', () => { guide.style('visibility', 'hidden'); tip.hidden = true; });
    el.replaceChildren(svg.node(), tip);
  };

  dash.draw('trend', (el) => {
    const t = dash.data('monthly_total'), m = dash.data('monthly_offense');
    if (t.status !== 'ok' || m.status !== 'ok') { el.replaceChildren(); el.textContent = '—'; return; }
    const rows = t.data.map((r) => ({key: r.month, label: fmtMonth(parseYM(r.month)), value: r.offenses}));
    const lines = d3.groups(m.data, (r) => r.offense).map(([o, v]) => [o, v.map((r) => ({key: r.month, value: r.offenses}))]);
    barChart(el, rows, lines, {height: 380, barColor: 'var(--cds-chart-muted)', label: 'Bar chart of reported violent offenses per month, with a line for each offense'});
  });
  dash.draw('qtrend', (el) => {
    const q = dash.data('quarterly');
    if (q.status !== 'ok') { el.replaceChildren(); el.textContent = '—'; return; }
    const rows = q.data.map((r) => ({key: r.quarter, label: r.quarter.slice(5) + ' ' + r.quarter.slice(0, 4), value: r.offenses}));
    barChart(el, rows, [], {height: 380, barColor: dash.colors[0], label: 'Bar chart of reported violent offenses per quarter in this county'});
  });

  // Coverage strip: agencies reporting each month, under the trend.
  dash.draw('strip', (el) => {
    const a = dash.data('monthly_agencies');
    if (a.status !== 'ok' || !a.data.length) { el.replaceChildren(); return; }
    const W = el.clientWidth || 500, H = 74, M = {top: 16, right: 8, bottom: 18, left: 40};
    const x = d3.scaleBand().domain(a.data.map((r) => r.month)).range([M.left, W - M.right]).paddingInner(0.1);
    const y = d3.scaleLinear().domain([0, d3.max(a.data, (r) => r.agencies) || 1]).range([H - M.bottom, M.top]);
    const svg = d3.create('svg').attr('viewBox', `0 0 ${W} ${H}`).attr('role', 'img').attr('aria-label', 'Agencies reporting each month');
    svg.append('text').attr('x', M.left).attr('y', 10).text('Agencies reporting');
    svg.append('g').selectAll('rect').data(a.data).join('rect')
      .attr('x', (r) => x(r.month)).attr('width', x.bandwidth()).attr('y', (r) => y(r.agencies)).attr('height', (r) => y(0) - y(r.agencies))
      .style('fill', 'var(--cds-chart-axis)').append('title').text((r) => fmtMonth(parseYM(r.month)) + ': ' + fmt(r.agencies) + ' agencies');
    svg.append('text').attr('x', M.left - 6).attr('y', y(d3.max(a.data, (r) => r.agencies))).attr('text-anchor', 'end').attr('dominant-baseline', 'middle')
      .text(fmt(d3.max(a.data, (r) => r.agencies)));
    svg.append('text').attr('x', M.left - 6).attr('y', H - M.bottom).attr('text-anchor', 'end').text('0');
    el.replaceChildren(svg.node());
  });

  // ---- County table ----
  dash.draw('county-rows', (tb) => {
    const f = dash.data('county_table');
    tb.replaceChildren();
    if (f.status !== 'ok') { const td = tb.insertRow().insertCell(); td.colSpan = 6; td.textContent = f.status === 'error' ? 'The table could not load.' : 'Loading…'; return; }
    for (const d of f.data) {
      const tr = tb.insertRow(); tr.dataset.key = d.county; tr.className = 'vo-click';
      tr.addEventListener('click', () => openCounty(d.county));
      const first = tr.insertCell(); const btn = document.createElement('button'); btn.type = 'button'; btn.className = 'vo-link';
      btn.textContent = d.county; first.append(btn);
      const cells = [[fmt(d.offenses), 'num'], [d.rate === null ? 'n/a' : fmt1(d.rate), 'num'], [short(d.top_offense), ''],
                     [d.full_agencies + ' of ' + d.agencies, 'num'], [pct(d.coverage_pct), 'num']];
      for (const [v, cls] of cells) { const td = tr.insertCell(); td.textContent = v; if (cls) td.className = cls; }
    }
  });

  // ---- County view: offense mix and agencies ----
  dash.draw('mix', (el) => {
    const d = dash.data('offense_mix');
    el.replaceChildren();
    if (d.status !== 'ok') { el.textContent = '—'; return; }
    for (const r of d.data) {
      const row = document.createElement('div'); row.className = 'vo-barrow';
      const lab = document.createElement('span'); lab.className = 'lab'; lab.textContent = r.offense;
      const val = document.createElement('span'); val.className = 'val';
      const n = document.createElement('b'); n.textContent = fmt(r.offenses);
      n.dataset.source = 'offense_mix'; n.dataset.field = 'offenses'; n.dataset.where = 'offense=' + enc(r.offense);
      val.append(n, document.createTextNode(' · ' + r.share.toFixed(1) + '%'));
      const trk = document.createElement('div'); trk.className = 'trk';
      const bar = document.createElement('div'); bar.className = 'bar'; bar.style.width = r.share + '%'; bar.style.background = offColor(r.offense);
      trk.append(bar); row.append(lab, val, trk); el.append(row);
    }
  });
  dash.draw('agency-rows', (tb) => {
    const f = dash.data('agencies');
    tb.replaceChildren();
    if (f.status !== 'ok') { const td = tb.insertRow().insertCell(); td.colSpan = 8; td.textContent = 'Loading…'; return; }
    if (!f.data.length) { const td = tb.insertRow().insertCell(); td.colSpan = 8; td.textContent = 'No agency in this county reported in these years.'; return; }
    for (const d of f.data) {
      const tr = tb.insertRow(); tr.dataset.key = d.ori;
      const cells = [[d.agency, ''], [fmt(d.population), 'num'], [d.months + ' of ' + d.possible, 'num'], [fmt(d.offenses), 'num'],
                     ...OFF.map((o) => [fmt(d[o]), 'num'])];
      for (const [v, cls] of cells) { const td = tr.insertCell(); td.textContent = v; if (cls) td.className = cls; }
    }
  });

  // ---- Forecast tab ----
  dash.draw('fc-agencies', (el) => { const d = dash.data('fc_notes'); const r = d.status === 'ok' && d.data.find((x) => x.key === 'panel_agencies'); el.textContent = r ? fmt(+r.value) : '—'; });
  dash.draw('fc-share', (el) => { const d = dash.data('fc_notes'); const r = d.status === 'ok' && d.data.find((x) => x.key === 'panel_share_pct'); el.textContent = r ? r.value : '—'; });
  dash.draw('fc-pop', (el) => { const d = dash.data('fc_notes'); const r = d.status === 'ok' && d.data.find((x) => x.key === 'panel_population'); el.textContent = r ? fmt(+r.value) : '—'; });

  const SERIES = ['All violent offenses', ...OFF];
  dash.draw('fc-offenses', (el) => {
    const s = dash.data('fc_summary'), cur = dash.params().fc_offense;
    const ok = new Map(s.status === 'ok' ? s.data.map((r) => [r.offense, r.reliable === 'TRUE']) : []);
    el.replaceChildren(...SERIES.map((o) => {
      const lab = document.createElement('label');
      const box = document.createElement('input'); box.type = 'radio'; box.name = 'vo-fc-offense'; box.checked = o === cur;
      box.addEventListener('change', () => dash.setParams({fc_offense: o}));
      const span = document.createElement('span'); span.textContent = o;
      if (ok.has(o)) { const tag = document.createElement('span'); tag.className = 'vo-tag'; tag.textContent = ok.get(o) ? 'Reliable' : 'Not reliable'; span.append(tag); }
      lab.append(box, span); return lab;
    }));
  });
  dash.draw('fc-horizon', (el) => {
    const cur = +dash.params().fc_h;
    el.replaceChildren(...[1, 2, 3].map((h) => {
      const lab = document.createElement('label');
      const box = document.createElement('input'); box.type = 'radio'; box.name = 'vo-fc-h'; box.checked = h === cur;
      box.addEventListener('change', () => dash.setParams({fc_h: h}));
      const span = document.createElement('span'); span.textContent = h === 1 ? '1 month ahead' : h + ' months ahead';
      lab.append(box, span); return lab;
    }));
  });

  text('fc-mape', 'fc_card', (k) => k.ets_mape.toFixed(1));
  text('fc-rule-mape', 'fc_card', (k) => k.best_rule_mape.toFixed(1));
  text('fc-rule', 'fc_card', (k) => k.best_rule.replace('Seasonal naive (same month last year)', 'same month last year').replace('Naive (last month)', 'same as last month'));
  text('fc-cov', 'fc_card', (k) => k.coverage80.toFixed(1));
  text('fc-form', 'fc_card', (k) => k.ets_form);
  // ETS(error, trend, season): say the trend and season letters in words.
  const formWords = (f) => {
    const m = /ETS\((\w+),(\w+),(\w+)\)/.exec(f || ''); if (!m) return '';
    const trend = {N: 'no trend', A: 'a trend', Ad: 'a damped trend'}[m[2]] || 'a trend';
    const season = {N: 'no yearly pattern', A: 'a yearly pattern of fixed size', M: 'a yearly pattern that grows with the level'}[m[3]] || 'a yearly pattern';
    return 'Exponential smoothing with ' + trend + ' and ' + season + '.';
  };
  text('fc-form-words', 'fc_card', (k) => formWords(k.ets_form));
  dash.draw('fc-verdict', (el) => {
    const k = row0('fc_card'); el.replaceChildren();
    if (!k) { el.textContent = '—'; return; }
    const b = document.createElement('span'); b.className = 'vo-badge ' + (k.reliable === 'Yes' ? 'ok' : 'warn');
    b.textContent = k.reliable === 'Yes' ? 'Yes, reliable' : 'No, use with caution';
    el.append(b);
  });
  dash.draw('fc-alert', (el) => {
    const k = row0('fc_card');
    el.classList.toggle('vo-off', !k || k.reliable === 'Yes');
    if (!k || k.reliable === 'Yes') { el.textContent = ''; return; }
    el.textContent = 'In the 2025 test, the forecast for ' + k.offense.toLowerCase() + ' did not clearly beat the simple rule "' +
      (k.best_rule.includes('last year') ? 'same month last year' : 'same as last month') + '", or its 80% range was not honest. It is shown for comparison; do not use it for planning.';
  });
  dash.draw('fc-chart-title', (el) => { el.textContent = dash.params().fc_offense + ': reported and forecast, per month'; });
  dash.draw('fc-legend', (ul) => {
    const item = (label, style) => {
      const li = document.createElement('li'); const sw = document.createElement('i'); sw.style.cssText = style;
      const t = document.createElement('span'); t.textContent = label; li.append(sw, t); return li;
    };
    ul.replaceChildren(
      item('Reported', 'background:var(--color-fg)'),
      item('Forecast', `background:repeating-linear-gradient(90deg, ${dash.colors[0]} 0 4px, transparent 4px 7px)`),
      item('80% range', `height:10px;width:14px;background:color-mix(in oklab, ${dash.colors[0]} 30%, var(--color-bg))`),
      item('95% range', `height:10px;width:14px;background:color-mix(in oklab, ${dash.colors[0]} 14%, var(--color-bg))`));
  });

  dash.draw('fc-chart', (el) => {
    const s = dash.data('fc_series'), b = dash.data('fc_backtest'), f = dash.data('fc_forecast');
    if (s.status !== 'ok' || b.status !== 'ok' || f.status !== 'ok') { el.replaceChildren(); el.textContent = '—'; return; }
    const p = dash.params(), o = p.fc_offense, h = +p.fc_h;
    const act = s.data.filter((r) => r.offense === o).map((r) => ({date: parseYM(r.month), month: r.month, n: +r.n}));
    const bt = b.data.filter((r) => r.offense === o && r.model === ETS && +r.horizon === h)
      .map((r) => ({date: parseYM(r.month), month: r.month, f: +r.forecast, lo: +r.lower80, hi: +r.upper80, actual: +r.actual}));
    const fut = f.data.filter((r) => r.offense === o)
      .map((r) => ({date: parseYM(r.month), month: r.month, f: +r.forecast, lo: +r.lower80, hi: +r.upper80, lo95: +r.lower95, hi95: +r.upper95}));
    if (!act.length) { el.textContent = 'No data for this offense.'; return; }
    const W = el.clientWidth || 600, H = 420, M = {top: 14, right: 12, bottom: 26, left: 48};
    const x = d3.scaleUtc().domain([act[0].date, (fut.length ? fut[fut.length - 1] : act[act.length - 1]).date]).range([M.left, W - M.right]);
    const y = d3.scaleLinear().domain([0, d3.max([...act.map((r) => r.n), ...bt.map((r) => r.hi), ...fut.map((r) => r.hi95)]) * 1.04]).nice().range([H - M.bottom, M.top]);
    const svg = d3.create('svg').attr('viewBox', `0 0 ${W} ${H}`).attr('role', 'img')
      .attr('aria-label', 'Line chart of reported ' + o.toLowerCase() + ' per month, with 2025 test forecasts and the next three months');
    svg.append('g').attr('class', 'vo-grid').attr('transform', `translate(${M.left},0)`)
      .call(d3.axisLeft(y).ticks(6).tickSize(-(W - M.left - M.right)).tickFormat(d3.format(',d'))).call((g) => g.selectAll('text').attr('x', -6));
    svg.append('g').attr('class', 'vo-axis').attr('transform', `translate(0,${H - M.bottom})`)
      .call(d3.axisBottom(x).ticks(d3.utcYear.every(W < 520 ? 2 : 1)).tickFormat(d3.utcFormat('%Y')).tickSizeOuter(0));
    const c = dash.colors[0];
    const band = (rows, lo, hi, op) => svg.append('path').datum(rows)
      .attr('d', d3.area().x((r) => x(r.date)).y0((r) => y(r[lo])).y1((r) => y(r[hi])))
      .style('fill', `color-mix(in oklab, ${c} ${op}%, var(--color-bg))`);
    const lastAct = act[act.length - 1];
    // Boundary between data and forecast.
    svg.append('line').attr('x1', x(lastAct.date)).attr('x2', x(lastAct.date)).attr('y1', M.top).attr('y2', H - M.bottom)
      .style('stroke', 'var(--cds-chart-reference)').style('stroke-dasharray', '3 3');
    svg.append('text').attr('x', W - M.right).attr('y', M.top + 10).attr('text-anchor', 'end').text('Forecast');
    if (bt.length) svg.append('text').attr('x', x(bt[0].date) + 2).attr('y', M.top + 10).text('2025 test');
    if (fut.length) {
      const futBand = [{date: lastAct.date, lo: lastAct.n, hi: lastAct.n, lo95: lastAct.n, hi95: lastAct.n}, ...fut];
      band(futBand, 'lo95', 'hi95', 14); band(futBand, 'lo', 'hi', 30);
    }
    if (bt.length) band(bt, 'lo', 'hi', 30);
    svg.append('path').datum(act).attr('d', d3.line().x((r) => x(r.date)).y((r) => y(r.n)))
      .style('fill', 'none').style('stroke', 'var(--color-fg)').style('stroke-width', 1.6);
    const dashed = (rows) => svg.append('path').datum(rows).attr('d', d3.line().x((r) => x(r.date)).y((r) => y(r.f)))
      .style('fill', 'none').style('stroke', c).style('stroke-width', 2).style('stroke-dasharray', '5 3');
    if (bt.length) dashed(bt);
    if (fut.length) dashed([{date: lastAct.date, f: lastAct.n}, ...fut]);
    svg.append('g').selectAll('circle').data(fut).join('circle').attr('cx', (r) => x(r.date)).attr('cy', (r) => y(r.f)).attr('r', 3).style('fill', c);
    // Hover: the nearest month's numbers.
    const pts = [...act.map((r) => ({...r, kind: 'act'})), ...fut.map((r) => ({...r, kind: 'fut'}))];
    const btBy = new Map(bt.map((r) => [r.month, r]));
    const guide = svg.append('line').attr('y1', M.top).attr('y2', H - M.bottom).style('stroke', 'var(--cds-chart-reference)').style('visibility', 'hidden');
    const tip = document.createElement('div'); tip.className = 'vo-tip'; tip.hidden = true;
    const line = (t) => { const d = document.createElement('div'); d.textContent = t; return d; };
    svg.append('rect').attr('x', M.left).attr('y', M.top).attr('width', W - M.left - M.right).attr('height', H - M.top - M.bottom)
      .style('fill', 'transparent')
      .on('pointermove', (ev) => {
        const [px, py] = d3.pointer(ev);
        const t = x.invert(px);
        const r = pts.reduce((a, q) => (Math.abs(q.date - t) < Math.abs(a.date - t) ? q : a));
        const cx = x(r.date);
        guide.attr('x1', cx).attr('x2', cx).style('visibility', 'visible');
        tip.replaceChildren();
        const head = document.createElement('strong'); head.textContent = fmtMonth(r.date); tip.append(head);
        if (r.kind === 'act') {
          tip.append(line('Reported: ' + fmt(r.n)));
          const q = btBy.get(r.month);
          if (q) tip.append(line('Forecast ' + h + (h === 1 ? ' month' : ' months') + ' ahead: ' + fmt(Math.round(q.f))),
                            line('80% range: ' + fmt(Math.round(q.lo)) + ' to ' + fmt(Math.round(q.hi))));
        } else {
          tip.append(line('Forecast: ' + fmt(r.f)), line('80% range: ' + fmt(r.lo) + ' to ' + fmt(r.hi)), line('95% range: ' + fmt(r.lo95) + ' to ' + fmt(r.hi95)));
        }
        tip.hidden = false;
        tip.style.left = (cx > W / 2 ? Math.max(0, cx - 230) : cx + 12) + 'px'; tip.style.top = Math.max(0, py - 20) + 'px';
      })
      .on('pointerleave', () => { guide.style('visibility', 'hidden'); tip.hidden = true; });
    el.replaceChildren(svg.node(), tip);
  });

  dash.draw('fc-next-rows', (tb) => {
    const f = dash.data('fc_next'); tb.replaceChildren();
    if (f.status !== 'ok') { const td = tb.insertRow().insertCell(); td.colSpan = 4; td.textContent = 'Loading…'; return; }
    for (const d of f.data) {
      const tr = tb.insertRow(); tr.dataset.key = d.month;
      const cells = [[fmtMonth(parseYM(d.month)), 'date'], [fmt(d.forecast), 'num'], [fmt(d.lower80) + ' to ' + fmt(d.upper80), 'num'], [fmt(d.lower95) + ' to ' + fmt(d.upper95), 'num']];
      for (const [v, cls] of cells) { const td = tr.insertCell(); td.textContent = v; td.className = cls; }
    }
  });
  dash.draw('fc-model-rows', (tb) => {
    const f = dash.data('fc_models'); tb.replaceChildren();
    if (f.status !== 'ok') { const td = tb.insertRow().insertCell(); td.colSpan = 4; td.textContent = 'Loading…'; return; }
    for (const d of f.data) {
      const tr = tb.insertRow(); tr.dataset.key = d.model; if (d.model === ETS) tr.className = 'vo-best';
      const cells = [[d.model + (d.model === ETS ? ' (used)' : ''), ''], [d.mape.toFixed(1) + '%', 'num'], [(d.bias_pct > 0 ? '+' : '') + d.bias_pct.toFixed(1) + '%', 'num'], [d.coverage80.toFixed(1) + '%', 'num']];
      for (const [v, cls] of cells) { const td = tr.insertCell(); td.textContent = v; if (cls) td.className = cls; }
    }
  });
}
