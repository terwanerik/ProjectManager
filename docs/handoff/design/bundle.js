/* @ds-bundle: {"format":4,"namespace":"PM","components":[{"name":"Glyph"},{"name":"AgentBadge"},{"name":"RelayTrack"},{"name":"IssueCard"},{"name":"BoardColumn"},{"name":"AgentRow"},{"name":"LogView"},{"name":"NeedsYou"},{"name":"SettingsGroup"},{"name":"Window"}]} */
(function () {
  var h = React.createElement;
  function x() { return [].filter.call(arguments, Boolean).join(" "); }

  /* GLYPHS: the single source of truth for every icon in the app. 24-unit grid, 1.8 stroke,
     round caps. assets/Glyphs/*.svg are exported from this object; edit here, then re-export. */
  var GLYPHS = {
    coordinator: "M4 5h16v11H10l-5 4v-4H4zM8 10h8",
    triage: "M4 5h16l-6 7v6l-4 2v-8z",
    comment: "M5 5h14v10h-7l-5 4v-4H5z",
    code: "M9 7l-5 5 5 5M15 7l5 5-5 5",
    build: "M12 3l8 4.5v9L12 21l-8-4.5v-9zM4 7.5l8 4.5 8-4.5M12 12v9",
    test: "M9 4h6M10 4v6l-5 8a1.5 1.5 0 001.4 2h11.2a1.5 1.5 0 001.4-2l-5-8V4M8 15h8",
    check: "M5 12.5l4.5 4.5L19 7", cross: "M6 6l12 12M18 6L6 18",
    question: "M12 17.5v.1M9 9a3 3 0 114.5 2.6c-1 .6-1.5 1.2-1.5 2.4",
    plus: "M12 5v14M5 12h14", pause: "M9 6v12M15 6v12", stop: "M7 7h10v10H7z",
    search: "M11 5a6 6 0 100 12 6 6 0 000-12zM15.5 15.5L20 20",
    sidebar: "M4 5h16v14H4zM10 5v14", inspector: "M4 5h16v14H4zM14 5v14",
    board: "M4 5h4v14H4zM10 5h4v10h-4zM16 5h4v7h-4z",
    agents: "M8 8h8v8H8zM4 10h4M4 14h4M16 10h4M16 14h4M10 4v4M14 4v4M10 16v4M14 16v4",
    actions: "M12 4a8 8 0 100 16 8 8 0 000-16zM10 9l5 3-5 3z",
    settings: "M4 8h10M18 8h2M16 6v4M4 16h2M10 16h10M8 14v4",
    repos: "M4 5h7v6H4zM13 5h7v6h-7zM4 13h7v6H4zM13 13h7v6h-7z",
    pr: "M7 8v8M7 8a2 2 0 100-4 2 2 0 000 4zM7 20a2 2 0 100-4 2 2 0 000 4zM17 20a2 2 0 100-4 2 2 0 000 4zM17 16V9a3 3 0 00-3-3h-2",
    mac: "M3 5h18v11H3zM9 20h6M12 16v4", send: "M12 19V6M6 11l6-6 6 6",
    external: "M13 5h6v6M19 5l-8 8M17 14v5H5V7h5", chevrons: "M8 10l4-4 4 4M8 14l4 4 4-4",
    app: "M4 6l6 6-6 6M15 8h2M15 12h5M15 16h3"
  };
  function Glyph(p) {
    var s = p.size || 16;
    return h("svg", { width: s, height: s, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", strokeWidth: 1.8, strokeLinecap: "round", strokeLinejoin: "round", "aria-hidden": true, className: "pm-glyph" }, h("path", { d: GLYPHS[p.name] || GLYPHS.code }));
  }

  var ROLES = { coordinator: "Coordinator", triage: "Triage", comment: "Comment", code: "Code", build: "Build", test: "Test" };
  function AgentBadge(p) {
    return h("span", { className: x("pm-badge", "r-" + p.role, p.running && "is-running") },
      h(Glyph, { name: p.role, size: 13 }), h("span", null, p.label || ROLES[p.role]));
  }

  var STAGES = ["triage", "code", "build", "test"];
  function RelayTrack(p) {
    var st = p.stages || {};
    var words = STAGES.map(function (s) { return ROLES[s] + " " + (st[s] || "not started"); }).join(", ");
    return h("div", { className: x("pm-relay", p.labelled && "is-labelled"), role: "img", "aria-label": words },
      STAGES.map(function (s) {
        var v = st[s] || "idle";
        return h("div", { key: s, className: x("pm-seg", "r-" + s, "s-" + v) }, h("i", null),
          p.labelled && h("span", null, v === "done" ? h(Glyph, { name: "check", size: 11 }) : v === "failed" ? h(Glyph, { name: "cross", size: 11 }) : v === "blocked" ? h(Glyph, { name: "question", size: 11 }) : null, ROLES[s]));
      }));
  }

  function IssueCard(p) {
    return h("article", { className: x("pm-card", p.selected && "is-selected") },
      h("div", { className: "pm-card-top" }, h("span", { className: "ref" }, "#" + p.number),
        h("span", { className: "pm-tag" }, p.type || "enhancement"),
        p.ready && h("span", { className: "pm-tag is-ready" }, h(Glyph, { name: "check", size: 11 }), "ready")),
      h("h3", null, p.title),
      p.stages && h(RelayTrack, { stages: p.stages }),
      (p.role || p.pr || p.needs || p.note) && h("div", { className: "pm-card-foot" },
        p.needs ? h("span", { className: "pm-state attention" }, h(Glyph, { name: "question", size: 13 }), p.needs)
          : p.role ? h(AgentBadge, { role: p.role, running: true, label: p.roleLabel }) : h("span", { className: "pm-note" }, p.note || ""),
        p.pr && h("span", { className: x("pm-pr", p.checks === "fail" && "fail", p.checks === "ok" && "ok") }, h(Glyph, { name: "pr", size: 13 }), "#" + p.pr,
          p.checks && h(Glyph, { name: p.checks === "ok" ? "check" : "cross", size: 12 }))));
  }

  function BoardColumn(p) {
    return h("section", { className: "pm-column", "aria-label": p.title },
      h("header", null, h("h2", { className: "headline" }, p.title), h("span", { className: "pm-count" }, p.count),
        p.onAdd !== false && h("button", { className: "pm-icon-btn", "aria-label": "New issue in " + p.title }, h(Glyph, { name: "plus", size: 14 }))),
      p.hint && h("p", { className: "pm-hint" }, p.hint),
      h("div", { className: "pm-cards" }, p.children));
  }

  function AgentRow(p) {
    var icon = p.state === "done" ? "check" : p.state === "failed" ? "cross" : p.state === "blocked" ? "question" : null;
    var tone = p.state === "done" ? "ok" : p.state === "failed" ? "fail" : p.state === "blocked" ? "attention" : "";
    return h("div", { className: x("pm-agent", p.selected && "is-selected", "r-" + p.role) },
      h("span", { className: x("pm-disc", p.state === "running" && "is-running") }, h(Glyph, { name: p.role, size: 15 })),
      h("div", { className: "pm-agent-text" }, h("b", null, ROLES[p.role] + " · #" + p.number), h("span", null, p.task), h("span", { className: "ref" }, p.meta)),
      icon ? h("span", { className: "pm-state " + tone, title: p.state }, h(Glyph, { name: icon, size: 14 })) : h("span", { className: "pm-elapsed ref" }, p.elapsed));
  }

  function LogView(p) {
    return h("div", { className: "pm-log", role: "log" }, p.lines.map(function (l, i) {
      return h("div", { key: i, className: x("pm-line", "k-" + l[1]) },
        h("time", null, l[0]), h("span", { className: "pm-kind" }, l[1]), h("code", null, l[2]));
    }));
  }

  function NeedsYou(p) {
    return h("div", { className: "pm-needs" },
      h("div", { className: "pm-needs-head" }, h(Glyph, { name: "question", size: 15 }), h("b", null, p.title)),
      h("p", null, p.question),
      p.options && h("div", { className: "pm-options" }, p.options.map(function (o, i) {
        return h("label", { key: o }, h("input", { type: "radio", name: "q", defaultChecked: i === 0 }), h("span", null, o));
      })),
      h("div", { className: "pm-actions" }, h("button", { className: "pm-btn prominent" }, p.action || "Answer"), h("button", { className: "pm-btn" }, "Reply on GitHub")));
  }

  function Control(r) {
    if (r.kind === "toggle") {
      return h("input", { type: "checkbox", role: "switch", className: "pm-switch", defaultChecked: r.value, "aria-label": r.label });
    }
    if (r.kind === "popup") {
      return h("label", { className: "pm-popup" }, h("select", { defaultValue: r.value, "aria-label": r.label }, (r.options || [r.value]).map(function (o) { return h("option", { key: o }, o); })), h(Glyph, { name: "chevrons", size: 11 }));
    }
    if (r.kind === "button") return h("button", { className: "pm-btn" }, r.value);
    return h("span", { className: "pm-value" }, r.value);
  }
  function SettingsGroup(p) {
    return h("section", { className: "pm-group" }, p.title && h("h2", { className: "headline" }, p.title),
      h("div", { className: "pm-group-box" }, p.rows.map(function (r) {
        return h("div", { key: r.label, className: "pm-row" },
          h("div", { className: "pm-row-text" }, r.role ? h(AgentBadge, { role: r.role }) : h("span", null, r.label), r.help && h("small", null, r.help)),
          h(Control, r));
      })), p.footer && h("p", { className: "pm-hint" }, p.footer));
  }

  var NAV = [["board", "Board"], ["agents", "Agents"], ["actions", "Actions"], ["coordinator", "Coordinator"], ["settings", "Settings"]];
  function Window(p) {
    var tabs = [["home", "Repositories"], ["Fieldnote", "Fieldnote"], ["fieldnote-sync", "fieldnote-sync"]];
    var active = p.tab || "Fieldnote";
    var home = active === "home";
    return h("div", { className: "pm-window" },
      h("div", { className: "pm-body" },
        !home && h("nav", { className: "pm-sidebar", "aria-label": "Repository" },
          h("div", { className: "pm-lights" }, h("i", null), h("i", null), h("i", null), h("button", { className: "pm-icon-btn", "aria-label": "Hide sidebar" }, h(Glyph, { name: "sidebar" }))),
          h("ul", null, NAV.map(function (n) {
            return h("li", { key: n[0], className: p.section === n[0] ? "is-selected" : "" }, h(Glyph, { name: n[0] }), h("span", null, n[1]), n[0] === "agents" && h("em", null, "2"), n[0] === "board" && h("em", { className: "attention" }, "1"));
          })),
          h("div", { className: "pm-runner" }, h(Glyph, { name: "mac" }), h("div", null, h("b", null, "This Mac"), h("span", { className: "pm-state ok" }, h(Glyph, { name: "check", size: 11 }), "Runner online")))),
        h("div", { className: "pm-main" },
          h("header", { className: x("pm-toolbar", home && "is-home") },
            home && h("div", { className: "pm-lights" }, h("i", null), h("i", null), h("i", null)),
            h("div", { className: "pm-title" }, h("h1", null, p.title), p.subtitle && h("span", null, p.subtitle)),
            p.toolbar || h("div", { className: "pm-tools" },
              h("div", { className: "pm-glass" }, h("button", { className: "pm-icon-btn", "aria-label": "New issue" }, h(Glyph, { name: "plus" })), h("button", { className: "pm-icon-btn", "aria-label": "Pause agents" }, h(Glyph, { name: "pause" }))),
              h("div", { className: "pm-glass" }, h("button", { className: "pm-icon-btn", "aria-label": "Toggle inspector" }, h(Glyph, { name: "inspector" }))),
              h("div", { className: "pm-glass pm-search" }, h(Glyph, { name: "search", size: 14 }), h("span", null, "Search")))),
          h("div", { className: "pm-tabbar", role: "tablist" }, tabs.map(function (t) {
            return h("div", { key: t[0], role: "tab", "aria-selected": t[0] === active, className: x("pm-tab", t[0] === active && "is-selected") }, t[0] === "home" && h(Glyph, { name: "repos", size: 13 }), t[1], t[0] === "Commons" && h("span", { className: "pm-dot", title: "Needs you" }));
          }), h("button", { className: "pm-icon-btn", "aria-label": "New tab" }, h(Glyph, { name: "plus", size: 14 }))),
          h("main", { className: "pm-content" }, p.children))));
  }

  window.PM = { GLYPHS: GLYPHS, Glyph: Glyph, AgentBadge: AgentBadge, RelayTrack: RelayTrack, IssueCard: IssueCard, BoardColumn: BoardColumn, AgentRow: AgentRow, LogView: LogView, NeedsYou: NeedsYou, SettingsGroup: SettingsGroup, Window: Window };
})();
