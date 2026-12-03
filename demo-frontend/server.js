// FreshBasket demo dashboard: a tiny Node.js server that runs the project's SQL
// against the local PostgreSQL database and serves one web page.
// No npm packages: queries go through psql, which logs in with pgpass.conf,
// so no password is stored in this code.
// Run:  node server.js   then open http://localhost:3000
const http = require("http");
const fs = require("fs");
const path = require("path");
const { execFile } = require("child_process");

const PSQL = "C:/Program Files/PostgreSQL/17/bin/psql.exe";
const DB = ["-h", "localhost", "-U", "postgres", "-w", "-d", "freshbasket", "-X", "-q", "-A", "-t"];
const PORT = 3000;
const ZONES = ["All", "North", "South", "East", "West"];

// Each panel's query, written against the reporting view from 04_views.sql.
// {Z} becomes the zone filter (the zone is checked against ZONES first).
const QUERIES = {
  kpi: `SELECT COUNT(DISTINCT order_id)                                              AS orders,
       ROUND(SUM(net_value), 2)                                              AS net_revenue,
       ROUND(AVG(net_value), 2)                                              AS avg_order_value,
       ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_status = 'On Time') / COUNT(*), 1) AS on_time_pct,
       COUNT(*) FILTER (WHERE delivery_status = 'Pending')                   AS pending_orders,
       COALESCE(ROUND(SUM(net_value) FILTER (WHERE delivery_status = 'Pending'), 2), 0) AS pending_value
FROM fb.vw_order_lines {Z}`,
  category: `SELECT category, COUNT(*) AS orders, ROUND(SUM(net_value), 2) AS net_revenue
FROM fb.vw_order_lines {Z}
GROUP BY category
ORDER BY net_revenue DESC`,
  monthly: `SELECT TO_CHAR(order_month, 'Mon YYYY') AS month, COUNT(*) AS orders,
       ROUND(SUM(net_value), 2) AS net_revenue
FROM fb.vw_order_lines {Z}
GROUP BY order_month
ORDER BY order_month`,
  delivery: `SELECT zone,
       COUNT(*) FILTER (WHERE delivery_status = 'On Time')          AS on_time,
       COUNT(*) FILTER (WHERE delivery_status = 'Delayed')          AS delayed,
       COUNT(*) FILTER (WHERE delivery_status = 'Severely Delayed') AS severely_delayed,
       COUNT(*) FILTER (WHERE delivery_status = 'Pending')          AS pending,
       COUNT(*)                                                     AS total
FROM fb.vw_order_lines {Z}
GROUP BY zone
ORDER BY zone`,
  followup: `SELECT order_id, UPPER(customer_name) AS customer, city, zone,
       COALESCE(REPEAT('X', 6) || RIGHT(phone, 4), 'Not Provided') AS masked_phone,
       net_value, delivery_status
FROM fb.vw_order_lines
WHERE net_value >= 10000
  AND delivery_status IN ('Pending', 'Severely Delayed') {AND_Z}
ORDER BY net_value DESC
LIMIT 10`,
  quality: `SELECT column_name, action_taken, COUNT(*) AS rows_fixed
FROM fb.data_quality_log
GROUP BY column_name, action_taken
ORDER BY rows_fixed DESC`,
};

function psql(args) {
  return new Promise((resolve) => execFile(PSQL, [...DB, ...args], { windowsHide: true },
    (err, stdout, stderr) => resolve({ ok: !err, out: stdout.trim(), err: stderr.trim() })));
}

function withZone(sql, zone) {
  const z = zone === "All" ? "" : `zone = '${zone}'`; // safe: zone is one of ZONES
  return sql.replace("{Z}", z ? `WHERE ${z}` : "").replace("{AND_Z}", z ? `AND ${z}` : "");
}

async function dashboard(zone) {
  const sql = {};
  for (const [k, q] of Object.entries(QUERIES)) sql[k] = withZone(q, zone);
  // One round trip: every panel's rows as JSON in a single object
  const parts = Object.entries(sql).map(([k, q]) => `'${k}', (SELECT COALESCE(json_agg(t), '[]'::json) FROM (${q}) t)`);
  const r = await psql(["-c", `SELECT json_build_object(${parts.join(", ")})`]);
  if (!r.ok) throw new Error(r.err || "psql failed");
  return { zone, data: JSON.parse(r.out), sql };
}

// Integrity test: try to insert a customer with the given phone inside a
// transaction that is always rolled back, so nothing is ever saved.
async function phoneTest(phone) {
  const insert = `INSERT INTO fb.customers (customer_name, phone) VALUES ('Demo User', '${phone}')`;
  const r = await psql(["-c", "BEGIN", "-c", insert, "-c", "ROLLBACK"]);
  const error = r.err.split(/\r?\n/).find((l) => l.startsWith("ERROR")) || "";
  return { phone, accepted: !error, error, sql: `BEGIN;\n${insert};\nROLLBACK;` };
}

const send = (res, code, body, type = "application/json") => {
  res.writeHead(code, { "Content-Type": type + "; charset=utf-8" });
  res.end(type === "application/json" ? JSON.stringify(body) : body);
};

http.createServer(async (req, res) => {
  const url = new URL(req.url, "http://localhost");
  try {
    if (url.pathname === "/") return send(res, 200, fs.readFileSync(path.join(__dirname, "index.html")), "text/html");
    if (url.pathname === "/api/dashboard") {
      const zone = url.searchParams.get("zone") || "All";
      if (!ZONES.includes(zone)) return send(res, 400, { error: "Unknown zone" });
      return send(res, 200, await dashboard(zone));
    }
    if (url.pathname === "/api/phone-test") {
      const phone = (url.searchParams.get("phone") || "").trim();
      if (!/^\d{1,15}$/.test(phone)) return send(res, 400, { error: "Enter digits only (up to 15)" });
      return send(res, 200, await phoneTest(phone));
    }
    send(res, 404, { error: "Not found" });
  } catch (e) {
    send(res, 500, { error: e.message });
  }
}).listen(PORT, "127.0.0.1", () => console.log(`FreshBasket dashboard: http://localhost:${PORT}`));
