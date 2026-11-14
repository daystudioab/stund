#!/usr/bin/env node
// Stund – brygga till Claude (MCP över stdio, inga beroenden).
// Läser appens datafil och svarar i samma form som Projektpuls verktyg
// harvest_time_entries, så att dashboarden DAY kan byta källa utan omskrivning.
// Bryggan läser bara. Den ändrar aldrig något i datafilen.
"use strict";
const fs = require("fs");
const os = require("os");
const path = require("path");

const DATA_FILE = process.env.STUND_DATA ||
  path.join(process.env.STUND_HOME || path.join(os.homedir(), "Library", "Application Support", "Stund"), "stund.json");

const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;
const pad = (n) => String(n).padStart(2, "0");
const day = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const isDay = (s) => typeof s === "string" && /^\d{4}-\d{2}-\d{2}$/.test(s);

function load() {
  let raw;
  try { raw = fs.readFileSync(DATA_FILE, "utf8"); }
  catch (e) {
    if (e.code === "ENOENT") throw new Error("Hittar ingen datafil från Stund. Starta appen Stund på den här Macen en gång först.");
    throw new Error("Kunde inte läsa Stunds datafil: " + e.message);
  }
  const data = JSON.parse(raw);
  const clients = new Map((data.clients || []).map((c) => [c.id, c]));
  const projects = new Map((data.projects || []).map((p) => [p.id, p]));
  return { data, clients, projects };
}

function liveSeconds(e, now) {
  let s = e.seconds || 0;
  if (e.runningSince) s += Math.max(0, Math.floor((now - Date.parse(e.runningSince)) / 1000));
  return s;
}

function timeEntries(args) {
  const now = Date.now();
  const to = isDay(args.to) ? args.to : day(new Date(now));
  const from = isDay(args.from) ? args.from : day(new Date(now - 30 * 86400000));
  const clientQ = (args.client || "").trim().toLowerCase();
  const projectQ = (args.project || "").trim().toLowerCase();
  const { data, clients, projects } = load();
  const entries = [];
  const byDay = {};
  const total = { hours: 0, amount: 0 };
  for (const e of (data.entries || []).slice().sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0))) {
    if (e.date < from || e.date > to) continue;
    const p = projects.get(e.projectId) || {};
    const c = clients.get(p.clientId) || {};
    if (clientQ && !(c.name || "").toLowerCase().includes(clientQ)) continue;
    if (projectQ && !(p.name || "").toLowerCase().includes(projectQ)) continue;
    const hours = round2(liveSeconds(e, now) / 3600);
    const rate = typeof e.rate === "number" ? e.rate : (typeof p.rate === "number" ? p.rate : 0);
    const billable = e.billable !== false;
    const amount = billable ? round2(hours * rate) : 0;
    entries.push({ date: e.date, hours, billable, rate, amount, project: p.name || "", client: c.name || "", task: e.task || "", notes: e.comment || "", running: !!e.runningSince });
    const d = (byDay[e.date] = byDay[e.date] || { hours: 0, amount: 0 });
    d.hours = round2(d.hours + hours); d.amount = round2(d.amount + amount);
    total.hours = round2(total.hours + hours); total.amount = round2(total.amount + amount);
  }
  return { source: "stund", from, to, total, byDay, entries };
}

function listProjects() {
  const { data, clients } = load();
  return { projects: (data.projects || []).filter((p) => !p.archived).map((p) => ({ id: p.id, name: p.name, client: (clients.get(p.clientId) || {}).name || "", rate: p.rate ?? null })) };
}

function status() {
  const now = Date.now();
  const { data, clients, projects } = load();
  const today = day(new Date(now));
  let todaySeconds = 0, running = null;
  for (const e of data.entries || []) {
    const s = liveSeconds(e, now);
    if (e.date === today) todaySeconds += s;
    if (e.runningSince) {
      const p = projects.get(e.projectId) || {};
      running = { project: p.name || "", client: (clients.get(p.clientId) || {}).name || "", notes: e.comment || "", hours: round2(s / 3600), since: e.runningSince };
    }
  }
  return { running, today: { date: today, hours: round2(todaySeconds / 3600) } };
}

const TOOLS = [
  { name: "time_entries", description: "Hämtar tidsposter ur Stund för en period, filtrerat på kund och/eller projekt. Returnerar varje post med datum, timmar, timpris och belopp, samt summor per dag. Samma form som harvest_time_entries.",
    inputSchema: { type: "object", properties: {
      from: { type: "string", description: "Från och med datum, ÅÅÅÅ-MM-DD. Standard: 30 dagar sedan." },
      to: { type: "string", description: "Till och med datum, ÅÅÅÅ-MM-DD. Standard: idag." },
      client: { type: "string", description: "Del av kundens namn, t.ex. Videotech." },
      project: { type: "string", description: "Del av projektets namn." } } },
    annotations: { readOnlyHint: true }, run: timeEntries },
  { name: "projects", description: "Listar aktiva projekt i Stund med id, namn, kund och timpris.", inputSchema: { type: "object", properties: {} }, annotations: { readOnlyHint: true }, run: listProjects },
  { name: "status", description: "Visar om klockan går just nu i Stund (projekt, kommentar, tid) och hur många timmar som är loggade idag.", inputSchema: { type: "object", properties: {} }, annotations: { readOnlyHint: true }, run: status },
];

function handle(msg) {
  const { id, method, params } = msg;
  const reply = (result) => ({ jsonrpc: "2.0", id, result });
  switch (method) {
    case "initialize":
      return reply({ protocolVersion: (params && params.protocolVersion) || "2024-11-05", capabilities: { tools: {} }, serverInfo: { name: "Stund", version: "1.0.0" } });
    case "ping": return reply({});
    case "tools/list": return reply({ tools: TOOLS.map(({ run, ...t }) => t) });
    case "tools/call": {
      const tool = TOOLS.find((t) => t.name === (params && params.name));
      if (!tool) return { jsonrpc: "2.0", id, error: { code: -32602, message: "Okänt verktyg: " + (params && params.name) } };
      try { return reply({ content: [{ type: "text", text: JSON.stringify(tool.run((params && params.arguments) || {})) }] }); }
      catch (e) { return reply({ content: [{ type: "text", text: e.message }], isError: true }); }
    }
    default:
      if (id === undefined || id === null) return null; // notiser besvaras inte
      return { jsonrpc: "2.0", id, error: { code: -32601, message: "Okänd metod: " + method } };
  }
}

if (require.main === module) {
  let buf = "";
  process.stdin.setEncoding("utf8");
  process.stdin.on("data", (chunk) => {
    buf += chunk;
    let i;
    while ((i = buf.indexOf("\n")) >= 0) {
      const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
      if (!line) continue;
      let out;
      try { out = handle(JSON.parse(line)); }
      catch (e) { out = { jsonrpc: "2.0", id: null, error: { code: -32700, message: "Ogiltig JSON" } }; }
      if (out) process.stdout.write(JSON.stringify(out) + "\n");
    }
  });
  process.stdin.on("end", () => process.exit(0));
} else {
  module.exports = { handle, timeEntries, listProjects, status };
}
