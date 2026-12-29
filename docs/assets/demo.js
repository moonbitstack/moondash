const TEXT = {
  revenue: "Revenue",
  deals: "Retained rows",
  dealsUnit: "rows",
  mean: "Average row value",
  meanUnit: "k$",
  leader: "Leading region",
  revenueSub: "scoped revenue",
  dealsSub: "rows inside scope",
  meanSub: "revenue per row",
  readingTitle: "Reading 01 / scoped commentary",
  rankTitle: "Reading 02 / contribution ranking",
  graphTitle: "Reading 03 / callback graph",
  orderTitle: "Recompute order",
  noRows: "No records in the current scope. Widen the floor or reset the filters to restore the exhibit.",
  reading: "{leader} anchors the portfolio at {leaderVal} k$ ({share}), while {low} trails at {lowVal} k$. Across {count} retained rows, the average row value stands at {mean} k$.",
  pulse: "dispatched",
  tracePrefix: "TRACE",
  graphIdle: "Controls pulse the callback chain in topological order.",
  showing: "Showing {shown} of {total} rows",
  emptyTable: "No ledger rows match the current scope and search",
  sortHint: "Click column headers to sort",
  reset: "Reset",
  searchPh: "region / product / month",
  scopeRows: "{n} rows",
  viewBar: "Bar reading",
  viewLine: "Line reading",
  revenueTitle: "Revenue by region",
  revenueTitleProduct: "Revenue by product",
};

function t(key, vars = {}) {
  let text = TEXT[key] || key;
  for (const k of Object.keys(vars)) text = text.split(`{${k}}`).join(String(vars[k]));
  return text;
}

function labelText(source) {
  return source;
}

function fmt(n, digits = 1) {
  return Number(n).toLocaleString("en-US", {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  });
}

function unwrap(node) {
  if (Array.isArray(node) && typeof node[0] === "string" && node[1] && typeof node[1] === "object" && !Array.isArray(node[1])) {
    return { tag: node[0], data: node[1] };
  }
  return { tag: "Text", data: {} };
}

function makeEl(tag, cls, text) {
  const el = document.createElement(tag);
  if (cls) el.className = cls;
  if (text !== undefined) el.textContent = text;
  return el;
}

function makeI18n(tag, cls, key, fallback) {
  return makeEl(tag, cls, fallback);
}

function ariaLabel(el, source) {
  el.setAttribute("aria-label", labelText(source));
  el.dataset.srcAria = source;
  return el;
}

function renderControl(node, ctx) {
  const { tag, data } = node;
  if (tag === "Dropdown") {
    const wrap = makeEl("div", "ctl");
    const label = makeEl("div", "ctl-label");
    const lab = makeEl("span", "src-label", labelText(data.label));
    const val = makeEl("b", "ctl-value", labelText(data.value));
    label.append(lab, val);
    const shell = makeEl("div", "select-shell");
    const select = makeEl("select");
    select.dataset.component = data.id;
    select.setAttribute("aria-label", labelText(data.label));
    for (const opt of data.options || []) {
      const o = document.createElement("option");
      o.value = opt;
      o.textContent = labelText(opt);
      if (opt === data.value) o.selected = true;
      select.append(o);
    }
    const apply = (next) => {
      const allowed = [...select.options].map((o) => o.value);
      if (!allowed.includes(next)) return;
      select.value = next;
      val.textContent = labelText(next);
      ctx.controlState[data.id] = next;
      ctx.dispatch(data.id, "value", next);
    };
    select.addEventListener("change", () => apply(select.value));
    ctx.setters[data.id] = apply;
    shell.append(select);
    wrap.append(label, shell);
    return wrap;
  }
  if (tag === "Slider") {
    const wrap = makeEl("div", "ctl");
    const id = data.id || "slider";
    const label = makeEl("div", "ctl-label");
    const lab = makeEl("span", "src-label", labelText(data.label));
    const val = makeEl("b", "ctl-value", `${fmt(data.value, 1)} k$`);
    label.append(lab, val);
    const input = document.createElement("input");
    input.type = "range";
    input.min = String(data.min);
    input.max = String(data.max);
    input.step = "1";
    input.value = String(data.value);
    input.dataset.component = id;
    input.setAttribute("aria-label", labelText(data.label));
    const pct = ((Number(data.value) - Number(data.min)) / (Number(data.max) - Number(data.min))) * 100;
    input.style.setProperty("--pct", `${pct}%`);
    const ticks = makeEl("div", "ticks");
    const steps = 4;
    for (let i = 0; i <= steps; i++) {
      const tick = makeEl("span", "", String(Math.round((Number(data.min) + (Number(data.max) - Number(data.min)) * i / steps) / 10) * 10));
      ticks.append(tick);
    }
    const apply = (raw) => {
      const current = Math.max(Number(data.min), Math.min(Number(data.max), Number(raw)));
      input.value = String(current);
      val.textContent = `${fmt(current, 1)} k$`;
      input.style.setProperty("--pct", `${((current - Number(data.min)) / (Number(data.max) - Number(data.min))) * 100}%`);
      ctx.controlState[id] = current;
      ctx.dispatch(id, "value", current);
    };
    input.addEventListener("input", () => apply(Number(input.value)));
    ctx.setters[id] = apply;
    wrap.append(label, input, ticks);
    return wrap;
  }
  if (tag === "Custom" && data.kind === "chips") {
    const props = data.props || {};
    const wrap = makeEl("div", "ctl chips-ctl");
    const label = makeEl("div", "ctl-label");
    const lab = makeEl("span", "src-label", labelText(props.label || data.id));
    lab.dataset.srcLabel = props.label || data.id;
    const val = makeEl("b", "ctl-value", "");
    label.append(lab, val);
    const group = makeEl("div", "chips");
    group.setAttribute("role", "group");
    ariaLabel(group, props.label || data.id);
    const allOptions = props.options || [];
    let selected = Array.isArray(props.value) ? [...props.value] : ["All"];
    const normalize = (next) => {
      let list = (Array.isArray(next) ? next : []).filter((x) => allOptions.includes(x));
      if (!list.length || list.includes("All")) list = ["All"];
      return list;
    };
    const describe = () => {
      if (selected.includes("All")) return "All regions";
      return selected.map((r) => labelText(r)).join(" · ");
    };
    const sync = () => {
      for (const btn of group.querySelectorAll("button")) {
        btn.setAttribute("aria-pressed", String(selected.includes(btn.dataset.value)));
      }
      val.textContent = describe();
    };
    const apply = (next) => {
      selected = normalize(next);
      sync();
      ctx.controlState[data.id] = [...selected];
      ctx.dispatch(data.id, "value", [...selected]);
    };
    ctx.setters[data.id] = apply;
    for (const opt of allOptions) {
      const btn = makeEl("button", "", labelText(opt));
      btn.type = "button";
      btn.dataset.value = opt;
      btn.addEventListener("click", () => {
        if (opt === "All") {
          apply(["All"]);
        } else {
          const next = selected.filter((x) => x !== "All");
          if (next.includes(opt)) apply(next.filter((x) => x !== opt));
          else apply([...next, opt]);
        }
      });
      group.append(btn);
    }
    sync();
    wrap.append(label, group);
    return wrap;
  }
  if (tag === "Custom" && data.kind === "segmented") {
    const props = data.props || {};
    const compact = ctx.compact;
    const wrap = makeEl("div", compact ? "seg-compact" : "ctl seg-ctl");
    let selected = props.value;
    const group = makeEl("div", `seg${data.id === "dimension" ? " dim" : ""}`);
    group.setAttribute("role", "group");
    ariaLabel(group, props.label || data.id);
    const options = props.options || [];
    const values = props.values || options;
    const buttons = [];
    const sync = () => {
      buttons.forEach((b, i) => b.setAttribute("aria-pressed", String(values[i] === selected)));
      if (!compact) {
        for (const el of wrap.querySelectorAll(".ctl-value")) el.textContent = labelText(options[values.indexOf(selected)] || "");
      }
    };
    const apply = (next) => {
      const idx = values.indexOf(next);
      if (idx < 0) return;
      selected = values[idx];
      sync();
      ctx.controlState[data.id] = selected;
      ctx.dispatch(data.id, "value", selected);
    };
    ctx.setters[data.id] = apply;
    options.forEach((opt, i) => {
      const btn = makeEl("button", "", labelText(opt));
      btn.type = "button";
      btn.dataset.value = values[i];
      btn.setAttribute("aria-pressed", "false");
      btn.addEventListener("click", () => apply(values[i]));
      group.append(btn);
      buttons.push(btn);
    });
    sync();
    if (!compact) {
      const label = makeEl("div", "ctl-label");
      const lab = makeEl("span", "src-label", labelText(props.label || data.id));
      const val = makeEl("b", "ctl-value", labelText(options[values.indexOf(selected)] || ""));
      label.append(lab, val);
      wrap.append(label, group);
    } else {
      wrap.append(group);
    }
    return wrap;
  }
  if (tag === "Graph") {
    return renderGraphNode(data);
  }
  if (tag === "Table") {
    return renderTableNode(data);
  }
  if (tag === "Custom" && data.kind === "kpi") {
    const row = makeEl("div", "metric-row");
    const cells = [
      { key: "revenue", fmt: (v) => fmt(v, 1), unit: "k$", subKey: "revenueSub", subFallback: "scoped revenue", id: "revenue" },
      { key: "deals", fmt: (v) => fmt(v, 0), unit: "rows", subKey: "dealsSub", subFallback: "rows inside scope", id: "deals" },
      { key: "mean", fmt: (v) => fmt(v, 1), unit: "k$", subKey: "meanSub", subFallback: "revenue per row", id: "mean" },
      { key: "leader", fmt: (v) => (v === undefined || v === null || v === "" ? "—" : String(v)), unit: "", subKey: null, subFallback: "", id: "leader" },
    ];
    for (const c of cells) {
      const cell = makeEl("div", "mcell");
      const small = makeI18n("small", "", `kpi.${c.id}`, c.id === "revenue" ? "Portfolio revenue" : c.id === "deals" ? "Retained rows" : c.id === "mean" ? "Average row value" : "Leading region");
      cell.append(small);
      const b = makeEl("b");
      const span = makeEl("span", "", "—");
      span.dataset.bind = `kpi.${c.key}`;
      b.append(span);
      if (c.unit) {
        const u = makeEl("span", "unit", c.unit === "rows" ? t("dealsUnit") : c.unit);
        u.dataset.bindUnit = c.id;
        b.append(u);
      }
      cell.append(b);
      const sub = makeEl("div", "sub", "");
      if (c.id === "leader") {
        sub.dataset.bind = "kpi.leaderShare";
        sub.dataset.bindText = "1";
      } else {
        sub.textContent = c.subFallback;
      }
      cell.append(sub);
      row.append(cell);
    }
    return row;
  }
  return makeEl("div", "fallback-node", `${tag}#${data.id || ""}`);
}

function renderGraphNode(data) {
  const fig = makeEl("figure", "scope-screen");
  fig.dataset.nodeId = data.id || "chart";
  const svgWrap = makeEl("div", "scope-svg");
  svgWrap.dataset.svg = "1";
  if (data.svg) svgWrap.innerHTML = data.svg;
  else svgWrap.append(makeEl("div", "scope-loading", "Rendering moonplot SVG…"));
  fig.append(svgWrap);
  return fig;
}

function renderTableNode(data) {
  const wrap = makeEl("div", "table-node");
  wrap.dataset.nodeId = data.id || "table";
  const table = makeEl("table");
  const thead = makeEl("thead");
  const trh = makeEl("tr");
  const columns = data.columns || [];
  const keys = ["region", "product", "month", "revenue", "orders"];
  columns.forEach((col, idx) => {
    const th = makeEl("th", idx >= 2 ? "num" : "", labelText(col));
    th.dataset.srcCol = col;
    th.dataset.key = keys[idx] || col;
    th.tabIndex = 0;
    trh.append(th);
  });
  thead.append(trh);
  const tbody = makeEl("tbody");
  table.append(thead, tbody);
  wrap.append(table);
  wrap._columns = columns;
  wrap._rows = data.rows || [];
  return wrap;
}

function renderTableBody(nodeWrap, rows, sort, query) {
  const tbody = nodeWrap.querySelector("tbody");
  const keys = (nodeWrap._columns || []).map((_, i) => ["region", "product", "month", "revenue", "orders"][i] || "");
  let list = rows.filter((row) => {
    if (!query) return true;
    const hay = row.join(" ").toLowerCase();
    return hay.includes(query.toLowerCase());
  });
  if (sort && sort.key) {
    const idx = keys.indexOf(sort.key);
    if (idx >= 0) {
      list = [...list].sort((a, b) => {
        const av = a[idx];
        const bv = b[idx];
        const numA = Number(av);
        const numB = Number(bv);
        const numeric = !Number.isNaN(numA) && !Number.isNaN(numB) && av !== "" && bv !== "";
        const cmp = numeric ? numA - numB : String(av).localeCompare(String(bv));
        return cmp * sort.dir;
      });
    }
  }
  const shown = list.slice(0, 8);
  tbody.innerHTML = "";
  if (!shown.length) {
    const tr = makeEl("tr", "empty");
    const td = makeEl("td", "", t("emptyTable"));
    td.colSpan = Math.max(1, (nodeWrap._columns || []).length);
    tr.append(td);
    tbody.append(tr);
  } else {
    for (const row of shown) {
      const tr = makeEl("tr");
      row.forEach((cell, idx) => {
        let text = cell;
        if (idx === 0) text = labelText(cell);
        if (idx === 1) text = labelText(cell);
        if (idx === 3) {
          const num = Number(cell);
          text = Number.isNaN(num) ? cell : fmt(num, 1);
        }
        tr.append(makeEl("td", idx >= 2 ? "num" : "", text));
      });
      tbody.append(tr);
    }
  }
  nodeWrap.querySelectorAll("th").forEach((th) => {
    const active = sort && sort.key === th.dataset.key;
    th.dataset.arrow = active ? (sort.dir > 0 ? "▲" : "▼") : "";
    th.setAttribute("aria-sort", active ? (sort.dir > 0 ? "ascending" : "descending") : "none");
  });
  return { shown: shown.length, total: list.length };
}

async function createDesk(mount) {
  const ctx = {
    mount,
    compact: false,
    controlState: {},
    setters: {},
    tipAnchor: null,
    dispatch: () => {},
  };
  const state = {
    kpi: {},
    series: [],
    order: [],
    graph: [],
    search: "",
    sort: { key: null, dir: 1 },
    scenario: "base",
    dimension: "region",
  };
  let engine = null;
  try {
    engine = await import(new URL("../engine/moondash.js", import.meta.url).href);
  } catch (err) {
    mount.innerHTML = "";
    const box = makeEl("div", "desk-error");
    const title = makeEl("b", "", "Engine bundle not built yet");
    const p = makeEl("p", "", "Run the docs workflow or `moon build --target js --release src/examples/browser` and copy the artifact to docs/engine/moondash.js.");
    box.append(title, p);
    mount.append(box);
    return;
  }

  const shell = makeEl("div", "desk-shell");
  const bar = makeEl("div", "desk-bar");
  const dt = makeEl("div", "dt");
  dt.append(makeEl("i", "live-dot"));
  const titleSpan = makeI18n("span", "", "demo.title", "Live operating desk");
  const subSpan = makeEl("span", "dt-sub", "MD-EX-04 / single dispatch pipeline");
  dt.append(titleSpan, subSpan);
  const tools = makeEl("div", "tools");
  const scopeWrap = makeEl("span", "tool-scope");
  scopeWrap.append(makeI18n("span", "", "demo.scope", "Scope"), document.createTextNode(" "), (() => { const b = makeEl("b", "", "—"); b.dataset.deskScope = "1"; return b; })());
  const rowsWrap = makeEl("span", "tool-rows");
  rowsWrap.append(makeI18n("span", "", "demo.rows", "Rows"), document.createTextNode(" "), (() => { const b = makeEl("b", "", "—"); b.dataset.deskRows = "1"; return b; })());
  const resetBtn = makeI18n("button", "desk-reset", "demo.reset", "Reset");
  resetBtn.type = "button";
  resetBtn.dataset.deskReset = "1";
  tools.append(scopeWrap, rowsWrap, resetBtn);
  bar.append(dt, tools);

  const controlsSlot = makeEl("div", "desk-controls");
  controlsSlot.dataset.slot = "controls";
  const kpiSlot = makeEl("div", "kpi-slot");
  kpiSlot.dataset.slot = "kpi";
  const main = makeEl("div", "desk-main");
  const chartPane = makeEl("div", "chart-pane");
  const paneHead = makeEl("div", "pane-head");
  const h2 = makeEl("h2");
  const overline = makeI18n("span", "", "demo.exhibit", "Exhibit 01 · live reading");
  const chartTitle = makeEl("span", "chart-title", "—");
  chartTitle.dataset.chartTitle = "1";
  h2.append(overline, chartTitle);
  const viewToggles = makeEl("div", "view-toggles");
  viewToggles.dataset.slot = "exhibit-controls";
  paneHead.append(h2, viewToggles);
  const chartWrap = makeEl("div", "chart-wrap");
  chartWrap.dataset.slot = "chart";
  const chartFoot = makeEl("div", "chart-foot");
  const fl = makeEl("span");
  const footLeft = makeEl("b", "", "Bar reading");
  footLeft.dataset.viewLabel = "1";
  const footNote = makeI18n("span", "", "demo.chartNote", "values in k$ · click a bar to filter");
  footNote.dataset.chartNote = "1";
  fl.append(footLeft, document.createTextNode(" · "), footNote);
  const fr = makeEl("span");
  fr.innerHTML = "<b>moonplot</b> → SVG node · <b>moondata</b> filter";
  chartFoot.append(fl, fr);
  chartPane.append(paneHead, chartWrap, chartFoot);
  const side = makeEl("aside", "board-side");
  side.dataset.slot = "insights";
  main.append(chartPane, side);

  const ledgerSection = makeEl("div", "ledger-section");
  const ledgerHead = makeEl("div", "ledger-head");
  const ledgerTitle = makeEl("h3");
  const lt = makeI18n("span", "", "demo.ledger", "Operating ledger");
  const lts = makeI18n("span", "ledger-sub", "demo.ledgerSub", "searchable · sortable");
  ledgerTitle.append(lt, lts);
  const ledgerTools = makeEl("div", "ledger-tools");
  const searchLabel = makeEl("label", "search");
  const searchSpan = makeI18n("span", "", "demo.find", "Find");
  const searchInput = makeEl("input");
  searchInput.type = "search";
  searchInput.dataset.ledgerSearch = "1";
  searchInput.placeholder = "region / product / month";
  searchInput.setAttribute("aria-label", "Search ledger");
  searchLabel.append(searchSpan, searchInput);
  const tableMeta = makeEl("span", "ledger-meta", "—");
  tableMeta.dataset.tableMeta = "1";
  ledgerTools.append(searchLabel, tableMeta);
  ledgerHead.append(ledgerTitle, ledgerTools);
  const tableWrap = makeEl("div", "table-wrap");
  tableWrap.dataset.slot = "table";
  const deskNote = makeI18n("div", "desk-note", "demo.note", "Delta patches applied in order · chart and ledger rebuilt from ReplaceNode");
  ledgerSection.append(ledgerHead, tableWrap, deskNote);

  shell.append(bar, controlsSlot, kpiSlot, main, ledgerSection);
  mount.append(shell);

  let graphMeta = [];
  let currentTable = null;

  function setBind(key, value, isText = false) {
    const nodes = mount.querySelectorAll(`[data-bind="${key}"]`);
    for (const el of nodes) {
      if (el.classList.contains("mcell") || el.closest(".mcell")) {
        // data-bind is on inner span
      }
      el.textContent = value;
      el.classList.remove("pulse");
      void el.offsetWidth;
      el.classList.add("pulse");
    }
  }

  function updateScopeText() {
    const regionsVal = ctx.controlState.regions || ["All"];
    const regionsTxt = regionsVal.includes("All")
      ? "All regions"
      : regionsVal.join(", ");
    const product = ctx.controlState.product || "All";
    const productTxt = product === "All" ? "All products" : product;
    const floor = Number(ctx.controlState.floor || 0);
    const scen = ({ base: "Base", upside: "Upside", stress: "Stress" })[ctx.controlState.scenario || "base"];
    const el = mount.querySelector("[data-desk-scope]");
    if (el) el.textContent = `${regionsTxt} · ${productTxt} · floor ${fmt(floor, 0)} k$ · ${scen}`;
  }

  function updateChartTitle() {
    const dim = ctx.controlState.dimension || state.dimension || "region";
    const view = ctx.controlState.view || "bar";
    const title = mount.querySelector("[data-chart-title]");
    if (title) title.textContent = dim === "product" ? t("revenueTitleProduct") : t("revenueTitle");
    const vlabel = mount.querySelector("[data-view-label]");
    if (vlabel) vlabel.textContent = view === "line" ? t("viewLine") : t("viewBar");
  }

  function updateInsights(order) {
    state.order = order || [];
    const sideEl = side;
    const reading = sideEl.querySelector("[data-reading]");
    if (reading) {
      const total = state.kpi.revenue || 0;
      const deals = state.kpi.deals || 0;
      const mean = state.kpi.mean || 0;
      const leader = state.kpi.leader || "—";
      const share = state.kpi.leaderShare || "";
      const leaders = [...state.series].filter((d) => Number(d.value) > 0).sort((a, b) => Number(b.value) - Number(a.value));
      if (!deals || !leaders.length) {
        reading.textContent = t("noRows");
      } else {
        const top = leaders[0];
        const low = leaders[leaders.length - 1];
        reading.textContent = t("reading", {
          leader: labelText(String(leader)),
          leaderVal: fmt(top.value, 1),
          share,
          low: labelText(String(low.label)),
          lowVal: fmt(low.value, 1),
          count: deals,
          mean: fmt(mean, 1),
        });
      }
    }
    const rank = sideEl.querySelector("[data-rank]");
    if (rank) {
      const leaders = [...state.series].sort((a, b) => Number(b.value) - Number(a.value));
      const max = Math.max(...leaders.map((d) => Number(d.value)), 1);
      const total = leaders.reduce((a, d) => a + Math.max(0, Number(d.value)), 0);
      rank.innerHTML = "";
      if (!leaders.length || total <= 0) {
        rank.append(makeEl("div", "rank-empty", "—"));
      } else {
        for (const d of leaders) {
          const rawLabel = String(d.label);
          const row = makeEl("button", "rank-row");
          row.type = "button";
          row.title = `Filter the desk to ${rawLabel}`;
          row.setAttribute("aria-label", `Filter the desk to ${rawLabel}`);
          const dim = ctx.controlState.dimension || "region";
          const active = dim === "product"
            ? ctx.controlState.product === rawLabel
            : (ctx.controlState.regions || []).length === 1 && ctx.controlState.regions[0] === rawLabel;
          if (active) row.classList.add("is-active");
          row.append(makeEl("span", "", labelText(rawLabel)));
          const track = makeEl("div", "track");
          const fill = makeEl("div", "fill");
          fill.style.width = `${Math.max(0, Number(d.value) / max * 100).toFixed(1)}%`;
          track.append(fill);
          row.append(track);
          row.append(makeEl("em", "", `${Math.round(Math.max(0, Number(d.value)) / total * 100)}%`));
          row.addEventListener("click", () => ctx.applySeriesFilter(rawLabel));
          rank.append(row);
        }
      }
    }
    const graphEl = sideEl.querySelector("[data-graph-list]");
    if (graphEl) {
      const fired = new Set();
      for (const cb of graphMeta) {
        if ((cb.inputs || []).some((k) => state.order.includes(k))) fired.add(cb.id);
      }
      graphEl.innerHTML = "";
      graphMeta.forEach((cb, idx) => {
        const item = makeEl("div", `cb-node${fired.has(cb.id) ? " on" : ""}`);
        const head = makeEl("div", "cb-node-head");
        const step = makeEl("span", "cb-step", String(idx + 1).padStart(2, "0"));
        head.append(step, makeEl("span", "cb-id", cb.id));
        const io = makeEl("div", "cb-io", `${cb.inputs.join(" · ")} → ${cb.outputs.join(" · ")}`);
        item.append(head, io);
        graphEl.append(item);
      });
    }
    const orderEl = sideEl.querySelector("[data-order-line]");
    if (orderEl) {
      orderEl.textContent = state.order.length ? state.order.join(" → ") : t("graphIdle");
    }
    const traceEl = mount.querySelector("[data-trace]");
    if (traceEl) {
      const patchCount = Number(traceEl.dataset.patchCount || 0);
      traceEl.textContent = `${t("tracePrefix")} · ${state.order.length} keys · ${patchCount} patches`;
    }
  }

  function buildInsights() {
    side.innerHTML = "";
    const readingBlock = makeEl("div", "insight");
    const rk = makeI18n("div", "k", "demo.readingTitle", "Reading 01 / scoped commentary");
    const rp = makeEl("p");
    rp.dataset.reading = "1";
    rp.textContent = "—";
    readingBlock.append(rk, rp);

    const rankBlock = makeEl("div", "insight");
    const rkk = makeI18n("div", "k", "demo.rankTitle", "Reading 02 / contribution ranking");
    const rank = makeEl("div", "rank");
    rank.dataset.rank = "1";
    rankBlock.append(rkk, rank);

    const graphBlock = makeEl("div", "insight");
    const gk = makeI18n("div", "k", "demo.graphTitle", "Reading 03 / callback graph");
    const graphList = makeEl("div", "cb-list");
    graphList.dataset.graphList = "1";
    const orderBox = makeEl("div", "order-box");
    const ok = makeI18n("div", "order-title", "demo.orderTitle", "Recompute order");
    const orderLine = makeEl("div", "order-line");
    orderLine.dataset.orderLine = "1";
    const trace = makeEl("div", "order-trace");
    trace.dataset.trace = "1";
    trace.textContent = "TRACE · —";
    orderBox.append(ok, orderLine, trace);
    graphBlock.append(gk, graphList, orderBox);

    side.append(readingBlock, rankBlock, graphBlock);
  }

  function bindTableEvents(nodeWrap) {
    nodeWrap.querySelectorAll("th").forEach((th) => {
      const doSort = () => {
        if (state.sort.key === th.dataset.key) state.sort.dir *= -1;
        else {
          state.sort.key = th.dataset.key;
          state.sort.dir = 1;
        }
        renderCurrentTable();
      };
      th.addEventListener("click", doSort);
      th.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          doSort();
        }
      });
    });
  }

  function renderCurrentTable() {
    if (!currentTable) return;
    const res = renderTableBody(currentTable, currentTable._rows, state.sort, state.search);
    const meta = mount.querySelector("[data-table-meta]");
    if (meta) meta.textContent = t("showing", { shown: res.shown, total: res.total });
  }

  ctx.applySeriesFilter = (label) => {
    const dim = ctx.controlState.dimension || state.dimension || "region";
    if (dim === "product") {
      const current = ctx.controlState.product || "All";
      if (ctx.setters.product) ctx.setters.product(current === label ? "All" : label);
    } else {
      const current = ctx.controlState.regions || ["All"];
      const only = current.length === 1 && current[0] === label;
      if (ctx.setters.regions) ctx.setters.regions(only ? ["All"] : [label]);
    }
  };

  function updateChartNote() {
    const dim = ctx.controlState.dimension || state.dimension || "region";
    const view = ctx.controlState.view || "bar";
    const order = dim === "product" ? "Hardware, Sensors, Cloud" : "North, South, East, West";
    const note = mount.querySelector("[data-chart-note]");
    if (!note) return;
    note.textContent = view === "line"
      ? `steps follow ${order} · click a point to filter`
      : "values in k$ · click a bar to filter";
  }

  function enhanceChart() {
    const svg = mount.querySelector(".scope-svg svg");
    if (!svg) return;
    const fig = svg.closest(".scope-screen");
    if (!fig) return;
    const NS = "http://www.w3.org/2000/svg";
    const series = Array.isArray(state.series)
      ? state.series.map((d) => ({ label: String(d.label), value: Number(d.value) || 0 }))
      : [];
    fig.querySelectorAll(".chart-tip, .chart-empty").forEach((el) => el.remove());
    if (series.length && !series.some((d) => d.value > 0.0005)) {
      const empty = makeEl("div", "chart-empty", "No rows in scope — widen the floor or reset the filters.");
      fig.append(empty);
    }
    const dim = ctx.controlState.dimension || state.dimension || "region";
    const view = ctx.controlState.view || "bar";
    const panel = svg.querySelector('rect[fill="rgb(22,26,35)"]');
    const px = panel ? parseFloat(panel.getAttribute("x")) : 56;
    const py = panel ? parseFloat(panel.getAttribute("y")) : 20;
    const pw = panel ? parseFloat(panel.getAttribute("width")) : 562;
    const ph = panel ? parseFloat(panel.getAttribute("height")) : 244;
    const baseY = py + ph;

    let defs = svg.querySelector("defs");
    if (!defs) {
      defs = document.createElementNS(NS, "defs");
      svg.insertBefore(defs, svg.firstChild);
    }
    const addGradient = (id, attrs, stops) => {
      const g = document.createElementNS(NS, "linearGradient");
      g.setAttribute("id", id);
      for (const [k, v] of Object.entries(attrs)) g.setAttribute(k, v);
      for (const s of stops) {
        const stop = document.createElementNS(NS, "stop");
        for (const [k, v] of Object.entries(s)) stop.setAttribute(k, v);
        g.append(stop);
      }
      defs.append(g);
      return g;
    };

    if (panel) {
      addGradient("md-panel-fill", { x1: "0", y1: "0", x2: "0", y2: "1" }, [
        { offset: "0", "stop-color": "#12282f" },
        { offset: "0.55", "stop-color": "#0d1c22" },
        { offset: "1", "stop-color": "#0a151a" },
      ]);
      panel.setAttribute("fill", "url(#md-panel-fill)");
      panel.setAttribute("stroke", "#2a4148");
    }
    svg.querySelectorAll(":scope > path").forEach((path) => {
      if ((path.getAttribute("stroke") || "").replace(/\s/g, "") !== "rgb(45,55,72)") return;
      const d = path.getAttribute("d") || "";
      const m = d.match(/^M\s*[-\d.]+\s+([-\d.]+)/);
      const y = m ? parseFloat(m[1]) : -1;
      path.classList.add(Math.abs(y - baseY) < 0.8 ? "md-axis-line" : "md-grid-line");
    });
    svg.querySelectorAll("text").forEach((t) => {
      const fs = parseFloat(t.getAttribute("font-size") || "0");
      const anchor = t.getAttribute("text-anchor");
      const text = (t.textContent || "").trim();
      if (!text) return;
      if (fs >= 13) {
        t.style.display = "none";
        return;
      }
      if (fs === 10) t.classList.add("md-axis-title");
      else if (anchor === "end") t.classList.add("md-tick");
      else if (anchor === "middle") t.classList.add("md-xtick");
      else if (anchor === "start") t.classList.add("md-ytitle");
    });

    const tip = makeEl("div", "chart-tip");
    tip.setAttribute("role", "status");
    const tipLabel = makeEl("b");
    const tipValue = makeEl("span");
    const tipHint = makeEl("em", "", "click to filter");
    tip.append(tipLabel, tipValue, tipHint);
    fig.append(tip);
    const showTip = (el, evt) => {
      const rect = fig.getBoundingClientRect();
      const x = Math.max(8, Math.min(rect.width - 152, (evt.clientX || rect.left + rect.width / 2) - rect.left + 12));
      const y = Math.max(8, Math.min(rect.height - 72, (evt.clientY || rect.top + rect.height / 2) - rect.top - 42));
      tip.style.transform = `translate(${x}px, ${y}px)`;
      tip.classList.add("is-on");
    };
    const hideTip = () => tip.classList.remove("is-on");

    const valueText = (v) => `${fmt(v, 1)} k$`;
    const bindSeriesHit = (el, item, index, vis) => {
      const hot = vis || el;
      if (!el.classList.contains("md-bar")) el.classList.add("md-hit");
      el.style.cursor = "pointer";
      el.setAttribute("tabindex", "0");
      el.setAttribute("role", "button");
      el.setAttribute("aria-label", `${item.label}, ${valueText(item.value)}. Activate to filter the desk.`);
      const title = document.createElementNS(NS, "title");
      title.textContent = `${item.label} · ${valueText(item.value)}`;
      el.append(title);
      const enter = (evt) => {
        if (ctx.tipAnchor && evt && typeof evt.clientX === "number") {
          const dx = evt.clientX - ctx.tipAnchor.x;
          const dy = evt.clientY - ctx.tipAnchor.y;
          if (Math.abs(dx) <= 2 && Math.abs(dy) <= 2) return;
          ctx.tipAnchor = null;
        }
        hot.classList.add("is-hot");
        tipLabel.textContent = item.label;
        tipValue.textContent = valueText(item.value);
        tipHint.textContent = "click to filter";
        showTip(el, evt);
      };
      const leave = () => {
        hot.classList.remove("is-hot");
        hideTip();
      };
      el.addEventListener("pointerenter", enter);
      el.addEventListener("pointermove", enter);
      el.addEventListener("pointerleave", leave);
      el.addEventListener("focus", () => enter({}));
      el.addEventListener("blur", leave);
      const activate = (evt) => {
        leave();
        if (evt && evt.type === "click") ctx.tipAnchor = { x: evt.clientX, y: evt.clientY };
        ctx.applySeriesFilter(item.label);
        mount.querySelectorAll(".chart-tip.is-on").forEach((el) => el.classList.remove("is-on"));
      };
      el.addEventListener("click", activate);
      el.addEventListener("keydown", (evt) => {
        if (evt.key === "Enter" || evt.key === " ") {
          evt.preventDefault();
          activate(evt);
        }
      });
    };
    const addValueLabel = (x, y, value) => {
      if (!(value > 0.0005)) return;
      const t = document.createElementNS(NS, "text");
      const clampedX = Math.max(px + 20, Math.min(px + pw - 28, x));
      t.setAttribute("x", String(clampedX));
      t.setAttribute("y", String(Math.max(py - 4, y)));
      t.setAttribute("text-anchor", "middle");
      t.setAttribute("class", "md-value");
      t.textContent = fmt(value, 1);
      svg.append(t);
    };

    const barColors = [
      ["#ffe3a8", "#d39a36"],
      ["#9df0df", "#2ea692"],
      ["#f4aa95", "#c5573e"],
      ["#ccd7d9", "#6f8388"],
    ];
    const bars = [...svg.querySelectorAll("g[clip-path] rect")];
    if (view !== "line" && bars.length) {
      bars.forEach((rect, i) => {
        const pair = barColors[i % barColors.length];
        const gid = `md-bar-${i}-${Math.random().toString(36).slice(2, 7)}`;
        addGradient(gid, { x1: "0", y1: "0", x2: "0", y2: "1" }, [
          { offset: "0", "stop-color": pair[0] },
          { offset: "1", "stop-color": pair[1] },
        ]);
        rect.setAttribute("fill", `url(#${gid})`);
        rect.setAttribute("rx", "4");
        rect.classList.add("md-bar");
        const item = series[i] || { label: `Series ${i + 1}`, value: 0 };
        if (item.value > 0.0005) {
          bindSeriesHit(rect, item, i);
          const x = parseFloat(rect.getAttribute("x")) + parseFloat(rect.getAttribute("width")) / 2;
          const top = parseFloat(rect.getAttribute("y"));
          addValueLabel(x, Math.max(py + 12, top - 7), item.value);
        } else {
          rect.setAttribute("aria-hidden", "true");
          rect.style.pointerEvents = "none";
        }
      });
      return;
    }

    const line = svg.querySelector("g[clip-path] path");
    if (view === "line" && line) {
      const pts = [];
      const re = /[ML]\s*([-\d.]+)\s+([-\d.]+)/g;
      let m;
      while ((m = re.exec(line.getAttribute("d") || ""))) pts.push([parseFloat(m[1]), parseFloat(m[2])]);
      addGradient("md-area-fill", { x1: "0", y1: "0", x2: "0", y2: "1" }, [
        { offset: "0", "stop-color": "#ffc070", "stop-opacity": "0.3" },
        { offset: "0.62", "stop-color": "#6fc7b5", "stop-opacity": "0.08" },
        { offset: "1", "stop-color": "#6fc7b5", "stop-opacity": "0" },
      ]);
      addGradient("md-line-stroke", { x1: "0", y1: "0", x2: "1", y2: "0" }, [
        { offset: "0", "stop-color": "#6fc7b5" },
        { offset: "1", "stop-color": "#ffc070" },
      ]);
      const active = [];
      pts.forEach(([x, y], i) => {
        const item = series[i] || { label: `Series ${i + 1}`, value: 0 };
        if (item.value > 0.0005) active.push([x, y, i, item]);
      });
      if (active.length >= 2) {
        const area = document.createElementNS(NS, "path");
        const d = `M ${active[0][0]} ${baseY} ` + active.map(([x, y]) => `L ${x} ${y}`).join(" ") + ` L ${active[active.length - 1][0]} ${baseY} Z`;
        area.setAttribute("d", d);
        area.setAttribute("fill", "url(#md-area-fill)");
        area.setAttribute("class", "md-area");
        line.parentNode.insertBefore(area, line);
      }
      const lineD = active.length >= 2
        ? "M " + active.map(([x, y]) => `${x} ${y}`).join(" L ")
        : "M " + (active.length ? `${active[0][0]} ${active[0][1]}` : "0 0");
      line.setAttribute("d", lineD);
      line.setAttribute("stroke", "url(#md-line-stroke)");
      line.setAttribute("stroke-width", "2.8");
      line.setAttribute("stroke-linecap", "round");
      line.setAttribute("stroke-linejoin", "round");
      line.setAttribute("class", "md-line");
      if (active.length < 2) line.style.display = "none";
      const xticks = [...svg.querySelectorAll("text.md-xtick")];
      xticks.forEach((t, i) => {
        if (series[i]) t.textContent = series[i].label;
      });
      const group = line.parentNode;
      active.forEach(([x, y, i, item]) => {
        const dot = document.createElementNS(NS, "circle");
        dot.setAttribute("cx", String(x));
        dot.setAttribute("cy", String(y));
        dot.setAttribute("r", "4.6");
        dot.setAttribute("class", "md-point");
        svg.append(dot);
        addValueLabel(x, Math.max(py - 6, y - 11), item.value);
        const hit = document.createElementNS(NS, "circle");
        hit.setAttribute("cx", String(x));
        hit.setAttribute("cy", String(y));
        hit.setAttribute("r", "13");
        hit.setAttribute("fill", "transparent");
        bindSeriesHit(hit, item, i, dot);
        svg.append(hit);
      });
      if (group) {
        // keep the area clipped inside the plot group
        line.parentNode.setAttribute("data-md", "line");
      }
    }
  }

  function applyPatches(patches, order) {
    let chartChanged = false;
    for (const patch of patches) {
      if (!Array.isArray(patch)) continue;
      const kind = patch[0];
      const body = patch[1] || {};
      if (kind === "SetProp") {
        const key = `${body.target.component_id}.${body.target.prop}`;
        const val = body.value;
        if (key === "chart.series") {
          state.series = Array.isArray(val) ? val : [];
          updateInsights(order);
          continue;
        }
        if (key.startsWith("kpi.")) {
          let text = val;
          if (key === "kpi.revenue") { state.kpi.revenue = Number(val); text = fmt(val, 1); }
          else if (key === "kpi.mean") { state.kpi.mean = Number(val); text = fmt(val, 1); }
          else if (key === "kpi.deals") { state.kpi.deals = Number(val); text = fmt(val, 0); }
          else if (key === "kpi.leader") { state.kpi.leader = String(val); text = labelText(String(val)); }
          else if (key === "kpi.leaderShare") { state.kpi.leaderShare = String(val); text = String(val); }
          else text = String(val);
          setBind(key, text);
          if (key === "kpi.deals") {
            const rows = mount.querySelector("[data-desk-rows]");
            if (rows) rows.textContent = fmt(val, 0);
          }
        }
      } else if (kind === "ReplaceNode") {
        const id = body.id;
        const node = unwrap(body.node);
        if (id === "chart") {
          const next = renderGraphNode(node.data);
          const old = mount.querySelector(`[data-node-id="chart"]`);
          if (old) old.replaceWith(next);
          else chartWrap.append(next);
          chartChanged = true;
        } else if (id === "table") {
          const next = renderTableNode(node.data);
          currentTable = next;
          bindTableEvents(next);
          const old = mount.querySelector(`[data-node-id="table"]`);
          if (old) old.replaceWith(next);
          else tableWrap.append(next);
          renderCurrentTable();
        }
      }
    }
    updateScopeText();
    updateChartTitle();
    updateChartNote();
    if (chartChanged) enhanceChart();
    updateInsights(order);
  }

  function populateFromLayout(layout) {
    const nodes = (layout || []).map(unwrap);
    const controls = nodes.find((n) => n.tag === "Container" && n.data.id === "controls");
    const exhibitControls = nodes.find((n) => n.tag === "Container" && n.data.id === "exhibit-controls");
    const displays = nodes.find((n) => n.tag === "Container" && n.data.id === "displays");
    const kpi = nodes.find((n) => n.tag === "Custom" && n.data.kind === "kpi");
    controlsSlot.innerHTML = "";
    if (controls) {
      for (const child of controls.data.children || []) controlsSlot.append(renderControl(unwrap(child), ctx));
    }
    viewToggles.innerHTML = "";
    if (exhibitControls) {
      ctx.compact = true;
      for (const child of exhibitControls.data.children || []) viewToggles.append(renderControl(unwrap(child), ctx));
      ctx.compact = false;
    }
    kpiSlot.innerHTML = "";
    if (kpi) kpiSlot.append(renderControl(kpi, ctx));
    chartWrap.innerHTML = "";
    tableWrap.innerHTML = "";
    if (displays) {
      for (const child of displays.data.children || []) {
        const n = unwrap(child);
        if (n.tag === "Graph") chartWrap.append(renderGraphNode(n.data));
        else if (n.tag === "Table") {
          currentTable = renderTableNode(n.data);
          bindTableEvents(currentTable);
          tableWrap.append(currentTable);
        }
      }
    }
  }

  function resetState() {
    state.kpi = {};
    state.series = [];
    state.order = [];
    state.sort = { key: null, dir: 1 };
    state.search = "";
    ctx.controlState = {};
    ctx.setters = {};
    const search = mount.querySelector("[data-ledger-search]");
    if (search) search.value = "";
  }

  ctx.dispatch = (componentId, prop, value) => {
    const raw = engine.moondash_dispatch(componentId, prop, JSON.stringify(value));
    let res;
    try {
      res = JSON.parse(raw);
    } catch (err) {
      return;
    }
    if (res.error) return;
    const traceEl = mount.querySelector("[data-trace]");
    if (traceEl) traceEl.dataset.patchCount = String((res.patches || []).length);
    applyPatches(res.patches || [], res.order || []);
    updateScopeText();
  };

  const resetBtnEl = mount.querySelector("[data-desk-reset]");
  const searchEl = mount.querySelector("[data-ledger-search]");
  if (searchEl) {
    searchEl.addEventListener("input", () => {
      state.search = searchEl.value.trim();
      renderCurrentTable();
    });
  }

  async function boot() {
    resetState();
    const data = JSON.parse(engine.moondash_boot());
    if (data.error) {
      const box = makeEl("div", "desk-error", data.error);
      mount.append(box);
      return;
    }
    graphMeta = data.graph || [];
    populateFromLayout(data.layout);
    buildInsights();
    ctx.controlState = { regions: ["All"], product: "All", floor: 0, scenario: "base", dimension: "region", view: "bar" };
    const traceEl = mount.querySelector("[data-trace]");
    if (traceEl) traceEl.dataset.patchCount = String((data.patches || []).length);
    applyPatches(data.patches || [], data.order || []);
    mount.dataset.engine = "ready";
    mount.dataset.bootOrder = (data.order || []).join(",");
  }

  if (resetBtnEl) {
    resetBtnEl.addEventListener("click", () => {
      mount.dataset.engine = "booting";
      boot();
    });
  }


  await boot();
}

const mounts = document.querySelectorAll("[data-moondash-demo]");
for (const mount of mounts) {
  createDesk(mount);
}
