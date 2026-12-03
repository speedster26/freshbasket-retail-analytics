# FreshBasket demo dashboard

A one-page web dashboard that runs the project's SQL live against the local PostgreSQL database `freshbasket` (schema `fb`).

## Run it

1. Make sure PostgreSQL 17 is running and scripts `01` to `06` have been run.
2. In this folder, run `node server.js`.
3. Open http://localhost:3000 in a browser.

No npm install is needed. The server runs each query through `psql`, which logs in with `%APPDATA%\postgresql\pgpass.conf`, so no password is stored in the code.

## What it shows

| Panel | SQL behind it |
|---|---|
| Key figures (revenue, orders, average order value, % on time, pending) | Aggregates with `FILTER` on `vw_order_lines` (like A1) |
| Net revenue by category | `GROUP BY category` (like A3) |
| Monthly net revenue | `GROUP BY order_month` (like A4) |
| Delivery performance by zone | Pivot with `COUNT(*) FILTER` (A8) |
| Priority follow-up list | A17, phones masked with `REPEAT('X',6) \|\| RIGHT(phone,4)` |
| Data cleaning log | `GROUP BY` on `data_quality_log` |
| Try the data rules | `INSERT` into `customers` inside `BEGIN ... ROLLBACK`: the phone `CHECK` rule rejects invalid numbers, and nothing is ever saved |

The zone buttons (All, North, South, East, West) re-run every query with a `WHERE zone = ...` filter. Every panel has **Show SQL** to display the exact query it ran.

## How it is built

- `server.js`: Node.js built-in `http` module. It checks the zone and phone inputs (fixed zone list; digits only), runs the SQL with `psql`, and returns JSON.
- `index.html`: plain HTML, CSS and JavaScript; the charts are CSS bars, with no external libraries.
