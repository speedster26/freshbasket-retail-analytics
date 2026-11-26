-- =====================================================================
-- Script 02: Load the raw CSV into a staging table
-- All staging columns are TEXT so that no raw row is rejected at load time;
-- types are enforced later, during transformation (Script 03).
-- =====================================================================
SET search_path TO fb;

DROP TABLE IF EXISTS stg_sales;
CREATE TABLE stg_sales (
    order_id        TEXT,
    order_date      TEXT,
    customer_name   TEXT,
    customer_phone  TEXT,
    city            TEXT,
    zone            TEXT,
    product_name    TEXT,
    category        TEXT,
    quantity        TEXT,
    unit_price      TEXT,
    discount_pct    TEXT,
    payment_mode    TEXT,
    delivery_date   TEXT
);

-- Option A (pgAdmin GUI): right-click fb > Tables > stg_sales > Import/Export Data,
--           Format csv, Header ON.
-- Option B (SQL): copy the CSV to a folder the PostgreSQL service can read.
COPY stg_sales
FROM 'C:/Users/Public/FreshBasket_Sales.csv'
WITH (FORMAT csv, HEADER true);

-- Row count check: 320 raw order lines expected
SELECT COUNT(*) AS staged_rows FROM stg_sales;
