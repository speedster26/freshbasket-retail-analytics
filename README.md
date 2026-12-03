# FreshBasket Retail Analytics: PostgreSQL End-Semester Project

**IILM University, Greater Noida | MBA-MT Semester III | SQL and Data Management**

FreshBasket is a retail chain selling groceries, home essentials, personal care and electronics in 15 Indian cities. Its order data arrives from several store systems with inconsistent spellings and missing values. This project builds a normalised PostgreSQL database for the Q3 2026 orders (July to September), cleans and loads the data, and answers questions from the Head of Operations and the Marketing Head with SQL.

## Author

| Name | Roll number | Programme |
|---|---|---|
| Harshit Verma | 25SOM2039000226 | MBA in Management Technology, 2025-2027 |

Individual project, submitted to Dr. Lalit K Jindal.

## Repository contents

| Path | What it is |
|---|---|
| `data/FreshBasket_Sales.csv` | Source dataset: 320 order lines, 13 columns |
| `sql/01_create_schema.sql` | Schema `fb`: 10 tables, primary and foreign keys, CHECK constraints, indexes |
| `sql/02_load_staging.sql` | All-TEXT staging table and CSV load |
| `sql/03_clean_transform.sql` | Data profiling, data-quality log, cleaning and load into the 3NF model |
| `sql/04_views.sql` | `vw_order_lines` reporting view (joins all model tables) |
| `sql/05_business_analysis.sql` | 17 business queries (A1-A17): joins, aggregation, subqueries, CTEs, window functions |
| `sql/06_transactions_integrity.sql` | Audit trigger, stored procedure, transactions, SAVEPOINT and integrity tests |
| `results/query_output.txt` | Output of every query, for comparison |
| `report/` | Project report (PDF and editable Word) and chart images |
| `presentation/` | Presentation deck (14 slides, PPTX and PDF) with speaker notes; `screenshots/` holds the pgAdmin captures used in it |
| `demo-frontend/` | Live dashboard: a small Node.js server runs the project's SQL on PostgreSQL and serves one web page (see its README) |

## How to run (pgAdmin 4, PostgreSQL 15 or later)

1. Copy `data/FreshBasket_Sales.csv` to `C:/Users/Public/` (the PostgreSQL service must be able to read it).
2. Open the Query Tool on any database and run the scripts in order, `01` to `06`.
3. If `COPY` in script 02 gives a permission error, right-click `fb > Tables > stg_sales > Import/Export Data`, choose the CSV, set Format `csv` and Header ON, then continue from script 03.
4. In script 06, run each numbered block on its own. Blocks marked **EXPECTED ERROR** are meant to fail: they show the database rejecting bad data.
5. Optional dashboard: run the scripts into a database named `freshbasket`, then `node demo-frontend/server.js` and open http://localhost:3000.

## Key findings (Q3 2026)

- Net revenue **₹36.44 lakh** from 320 orders; average order value ₹11,387; September up 21.4% on August.
- Electronics and Home Essentials provide **86%** of revenue; the LED Smart TV alone provides 29%.
- Only **37%** of orders are delivered within 3 days. North is the weakest zone (27% on time), and Delhi averages 6.2 days.
- 23 orders worth ₹3.23 lakh were still pending at quarter end, 9 of them for more than 60 days.
- Discounts of 11-20% take 77% of discount spend but do not raise order value.

## Database design

![ER diagram](report/images/fig_er_diagram.png)
