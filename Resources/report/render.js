// Stund – rapportmotorn.
// Körs i appen (JavaScriptCore) och i testerna (Node). Ingen DOM, inga beroenden.
//
//   stundRender(mall, json)  →  färdig HTML
//
// Mallspråket är en liten Mustache-variant:
//   {{namn}}            värde (HTML-skyddat)        {{{namn}}}  värde utan skydd
//   {{#lista}}…{{/lista}}  upprepas per rad, eller visas om värdet är sant
//   {{^lista}}…{{/lista}}  visas om listan är tom eller värdet falskt
//   {{! kommentar }}

var STUND_WEEKDAYS = ["sön", "mån", "tis", "ons", "tors", "fre", "lör"];
var STUND_WEEKDAYS_LONG = ["söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag"];
var STUND_MONTHS = ["januari", "februari", "mars", "april", "maj", "juni", "juli", "augusti", "september", "oktober", "november", "december"];
var STUND_MONTHS_SHORT = ["jan", "feb", "mars", "apr", "maj", "juni", "juli", "aug", "sep", "okt", "nov", "dec"];

function stundParseDay(s) {
  var p = String(s).split("-");
  return { y: +p[0], m: +p[1], d: +p[2], wd: new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])).getUTCDay() };
}

function stundLastDayOfMonth(y, m) {
  return new Date(Date.UTC(y, m, 0)).getUTCDate();
}

function stundPeriodLabel(from, to) {
  var a = stundParseDay(from), b = stundParseDay(to);
  if (from === to) return a.d + " " + STUND_MONTHS[a.m - 1] + " " + a.y;
  if (a.y === b.y && a.m === b.m) {
    if (a.d === 1 && b.d === stundLastDayOfMonth(b.y, b.m)) return STUND_MONTHS[a.m - 1] + " " + a.y;
    return a.d + "–" + b.d + " " + STUND_MONTHS[a.m - 1] + " " + a.y;
  }
  if (a.y === b.y) return a.d + " " + STUND_MONTHS_SHORT[a.m - 1] + " – " + b.d + " " + STUND_MONTHS_SHORT[b.m - 1] + " " + b.y;
  return a.d + " " + STUND_MONTHS_SHORT[a.m - 1] + " " + a.y + " – " + b.d + " " + STUND_MONTHS_SHORT[b.m - 1] + " " + b.y;
}

function stundGroupThousands(intStr) {
  return intStr.replace(/\B(?=(\d{3})+(?!\d))/g, " ");
}

function stundNumber(n, decimals) {
  var neg = n < 0;
  var fixed = Math.abs(n).toFixed(decimals).split(".");
  return (neg ? "−" : "") + stundGroupThousands(fixed[0]) + (decimals ? "," + fixed[1] : "");
}

function stundMoney(n) {
  var whole = Math.abs(n - Math.round(n)) < 0.005;
  return stundNumber(n, whole ? 0 : 2) + " kr";
}

function stundClock(seconds) {
  var mins = Math.round(seconds / 60);
  var h = Math.floor(mins / 60), m = mins % 60;
  return h + ":" + (m < 10 ? "0" : "") + m;
}

function stundRound2(n) {
  return Math.round((n + Number.EPSILON) * 100) / 100;
}

// Bygger allt mallen kan använda utifrån rådata från appen.
function stundBuildModel(input) {
  var showAmounts = input.showAmounts !== false;
  var vatRate = typeof input.vatRate === "number" ? input.vatRate : 0.25;
  var raw = (input.entries || []).slice().sort(function (a, b) {
    return a.date < b.date ? -1 : a.date > b.date ? 1 : (a.createdAt || "") < (b.createdAt || "") ? -1 : 1;
  });

  function sums() { return { seconds: 0, hoursNum: 0, amountNum: 0 }; }
  function add(s, e) { s.seconds += e.seconds; s.hoursNum = stundRound2(s.hoursNum + e.hoursNum); s.amountNum = stundRound2(s.amountNum + e.amountNum); }
  function finish(s) {
    s.hours = stundNumber(s.hoursNum, 2);
    s.time = stundClock(s.seconds);
    s.amount = stundMoney(s.amountNum);
    return s;
  }

  var total = sums(), days = [], dayIndex = {}, projects = [], projectIndex = {}, clientNames = [];
  var entries = raw.map(function (r) {
    var d = stundParseDay(r.date);
    var hoursNum = stundRound2(r.seconds / 3600);
    var rate = typeof r.rate === "number" ? r.rate : 0;
    var billable = r.billable !== false;
    var e = {
      date: r.date,
      dateLabel: STUND_WEEKDAYS[d.wd] + " " + d.d + " " + STUND_MONTHS_SHORT[d.m - 1],
      dateShort: d.d + "/" + d.m,
      weekday: STUND_WEEKDAYS_LONG[d.wd],
      project: r.project || "",
      client: r.client || "",
      comment: r.comment || "",
      hasComment: !!(r.comment && String(r.comment).trim()),
      task: r.task || "",
      seconds: r.seconds,
      hoursNum: hoursNum,
      hours: stundNumber(hoursNum, 2),
      time: stundClock(r.seconds),
      billable: billable,
      rateNum: rate,
      rate: rate ? stundMoney(rate) : "",
      amountNum: billable ? stundRound2(hoursNum * rate) : 0
    };
    e.amount = e.amountNum ? stundMoney(e.amountNum) : "";
    add(total, e);

    if (!dayIndex[e.date]) {
      dayIndex[e.date] = finish(sums());
      dayIndex[e.date].date = e.date; dayIndex[e.date].label = e.dateLabel; dayIndex[e.date].weekday = e.weekday; dayIndex[e.date].entries = [];
      days.push(dayIndex[e.date]);
    }
    add(dayIndex[e.date], e); dayIndex[e.date].entries.push(e);

    var key = e.client + "\u0000" + e.project;
    if (!projectIndex[key]) {
      projectIndex[key] = sums();
      projectIndex[key].name = e.project; projectIndex[key].client = e.client; projectIndex[key].rate = e.rate; projectIndex[key].entries = [];
      projects.push(projectIndex[key]);
    }
    add(projectIndex[key], e); projectIndex[key].entries.push(e);
    if (e.client && clientNames.indexOf(e.client) < 0) clientNames.push(e.client);
    return e;
  });

  days.forEach(finish); projects.forEach(finish); finish(total);
  // Markera första raden per dag så att mallen kan skriva datumet en gång.
  days.forEach(function (day) { day.entries.forEach(function (e, i) { e.firstOfDay = i === 0; }); day.count = day.entries.length; });

  total.vatNum = stundRound2(total.amountNum * vatRate);
  total.vat = stundMoney(total.vatNum);
  total.inclVat = stundMoney(stundRound2(total.amountNum + total.vatNum));
  total.vatPercent = Math.round(vatRate * 100);
  total.days = days.length;
  total.entries = entries.length;

  var sender = input.sender || {};
  var details = String(sender.details || "").split(/\r?\n/).filter(function (l) { return l.trim(); });
  var gen = stundParseDay(input.generated || input.to);

  return {
    title: input.title || "Tidsrapport",
    period: { from: input.from, to: input.to, label: stundPeriodLabel(input.from, input.to) },
    generated: gen.d + " " + STUND_MONTHS[gen.m - 1] + " " + gen.y,
    sender: { name: sender.name || "", details: details.join(", "), lines: details, hasDetails: details.length > 0 },
    client: input.clientName || (clientNames.length === 1 ? clientNames[0] : ""),
    clients: clientNames,
    project: input.projectName || "",
    showAmounts: showAmounts && total.amountNum > 0,
    total: total,
    days: days,
    projects: projects,
    manyProjects: projects.length > 1,
    manyClients: clientNames.length > 1,
    entries: entries,
    empty: entries.length === 0
  };
}

// ---- Mustache-motorn -------------------------------------------------------

function stundEscape(v) {
  return String(v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function stundParseTemplate(tpl) {
  var re = /\{\{\{\s*([^}]+?)\s*\}\}\}|\{\{\s*([#^\/!&]?)\s*([^}]*?)\s*\}\}/g;
  var root = { children: [] }, stack = [root], last = 0, m;
  function push(n) { stack[stack.length - 1].children.push(n); }
  while ((m = re.exec(tpl))) {
    if (m.index > last) push({ t: "text", v: tpl.slice(last, m.index) });
    last = re.lastIndex;
    if (m[1] !== undefined) { push({ t: "raw", k: m[1] }); continue; }
    var sig = m[2], key = m[3];
    if (sig === "!") continue;
    if (sig === "#" || sig === "^") {
      var node = { t: sig === "#" ? "section" : "inverted", k: key, children: [] };
      push(node); stack.push(node);
    } else if (sig === "/") {
      var open = stack.pop();
      if (!open || open.k !== key || stack.length === 0) throw new Error("Mallfel: {{/" + key + "}} stänger inget öppet block" + (open && open.k ? " (öppet: {{#" + open.k + "}})" : ""));
    } else if (sig === "&") push({ t: "raw", k: key });
    else push({ t: "var", k: key });
  }
  if (stack.length > 1) throw new Error("Mallfel: {{#" + stack[stack.length - 1].k + "}} stängs aldrig");
  if (last < tpl.length) push({ t: "text", v: tpl.slice(last) });
  return root.children;
}

function stundLookup(ctx, key) {
  if (key === ".") return ctx[ctx.length - 1];
  var parts = key.split(".");
  for (var i = ctx.length - 1; i >= 0; i--) {
    var v = ctx[i];
    if (v === null || typeof v !== "object" || !(parts[0] in v)) continue;
    for (var j = 0; j < parts.length && v !== null && v !== undefined; j++) v = v[parts[j]];
    return v;
  }
  return undefined;
}

function stundIsEmpty(v) {
  return v === undefined || v === null || v === false || v === "" || v === 0 || (Array.isArray(v) && v.length === 0);
}

function stundRenderNodes(nodes, ctx) {
  var out = "";
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i];
    if (n.t === "text") out += n.v;
    else if (n.t === "var" || n.t === "raw") {
      var v = stundLookup(ctx, n.k);
      if (v === undefined || v === null || v === false) continue;
      out += n.t === "raw" ? String(v) : stundEscape(v);
    } else if (n.t === "section") {
      var s = stundLookup(ctx, n.k);
      if (stundIsEmpty(s)) continue;
      if (Array.isArray(s)) for (var j = 0; j < s.length; j++) out += stundRenderNodes(n.children, ctx.concat([s[j]]));
      else if (typeof s === "object") out += stundRenderNodes(n.children, ctx.concat([s]));
      else out += stundRenderNodes(n.children, ctx);
    } else if (n.t === "inverted") {
      if (stundIsEmpty(stundLookup(ctx, n.k))) out += stundRenderNodes(n.children, ctx);
    }
  }
  return out;
}

var stundRender = function (template, json) {
  var input = typeof json === "string" ? JSON.parse(json) : json;
  return stundRenderNodes(stundParseTemplate(template), [stundBuildModel(input)]);
};

if (typeof module !== "undefined" && module.exports) {
  module.exports = { stundRender: stundRender, stundBuildModel: stundBuildModel, stundPeriodLabel: stundPeriodLabel, stundClock: stundClock, stundMoney: stundMoney };
}
