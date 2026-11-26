-- =====================================================================
-- Script 03: Data profiling, cleaning and transformation into the 3NF model
-- =====================================================================
SET search_path TO fb;

-- ---------------------------------------------------------------------
-- 3.1 Data profiling: how dirty is the raw data?
-- ---------------------------------------------------------------------
-- P1. Missing values per column
SELECT COUNT(*)                                                     AS total_rows,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(quantity), '')       IS NULL) AS missing_quantity,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(unit_price), '')     IS NULL) AS missing_unit_price,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(discount_pct), '')   IS NULL) AS missing_discount,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(payment_mode), '')   IS NULL) AS missing_payment_mode,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(customer_phone), '') IS NULL) AS missing_phone,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(delivery_date), '')  IS NULL) AS missing_delivery_date
FROM stg_sales;

-- P2. Inconsistent spellings of the same value
SELECT 'zone' AS column_name, COUNT(DISTINCT zone) AS raw_variants,
       COUNT(DISTINCT INITCAP(TRIM(zone))) AS true_values FROM stg_sales
UNION ALL
SELECT 'category', COUNT(DISTINCT category), COUNT(DISTINCT INITCAP(TRIM(category))) FROM stg_sales
UNION ALL
SELECT 'payment_mode', COUNT(DISTINCT payment_mode), COUNT(DISTINCT UPPER(TRIM(payment_mode))) FROM stg_sales
UNION ALL
SELECT 'customer_name', COUNT(DISTINCT customer_name), COUNT(DISTINCT INITCAP(TRIM(customer_name))) FROM stg_sales;

-- P3. Duplicate order ids (should be none)
SELECT order_id, COUNT(*) FROM stg_sales GROUP BY order_id HAVING COUNT(*) > 1;

-- ---------------------------------------------------------------------
-- 3.2 Cleaned view over staging: trim, standardise case, cast types
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_stg_clean AS
SELECT TRIM(order_id)::INTEGER                                  AS order_id,
       TRIM(order_date)::DATE                                   AS order_date,
       INITCAP(TRIM(customer_name))                             AS customer_name,
       NULLIF(TRIM(customer_phone), '')                         AS phone,
       INITCAP(TRIM(city))                                      AS city,
       INITCAP(TRIM(zone))                                      AS zone,
       TRIM(product_name)                                       AS product_name,
       INITCAP(TRIM(category))                                  AS category,
       NULLIF(TRIM(quantity), '')::INTEGER                      AS quantity,
       NULLIF(TRIM(unit_price), '')::NUMERIC(10,2)              AS unit_price,
       NULLIF(TRIM(discount_pct), '')::NUMERIC(5,2)             AS discount_pct,
       COALESCE(NULLIF(UPPER(TRIM(payment_mode)), ''), 'NOT RECORDED') AS payment_mode,
       NULLIF(TRIM(delivery_date), '')::DATE                    AS delivery_date
FROM stg_sales;

-- ---------------------------------------------------------------------
-- 3.3 Log every data-quality issue before fixing it
-- ---------------------------------------------------------------------
INSERT INTO data_quality_log (order_id, column_name, issue, action_taken)
SELECT order_id, 'quantity', 'Missing value', 'Set to 1 (minimum billable unit)'
FROM v_stg_clean WHERE quantity IS NULL
UNION ALL
SELECT order_id, 'unit_price', 'Missing value', 'Imputed with product average unit price'
FROM v_stg_clean WHERE unit_price IS NULL
UNION ALL
SELECT order_id, 'discount_pct', 'Missing value', 'Set to 0 (no discount recorded)'
FROM v_stg_clean WHERE discount_pct IS NULL
UNION ALL
SELECT order_id, 'payment_mode', 'Missing value', 'Recorded as NOT RECORDED'
FROM v_stg_clean WHERE payment_mode = 'NOT RECORDED'
UNION ALL
SELECT order_id, 'customer_phone', 'Missing value', 'Stored as NULL'
FROM v_stg_clean WHERE phone IS NULL;

SELECT column_name, issue, action_taken, COUNT(*) AS rows_affected
FROM data_quality_log
GROUP BY column_name, issue, action_taken
ORDER BY rows_affected DESC;

-- ---------------------------------------------------------------------
-- 3.4 Populate master tables (DISTINCT removes repetition = normalisation)
-- ---------------------------------------------------------------------
INSERT INTO zones (zone_name)
SELECT DISTINCT zone FROM v_stg_clean ORDER BY zone;

INSERT INTO cities (city_name, zone_id)
SELECT DISTINCT s.city, z.zone_id
FROM v_stg_clean s
JOIN zones z ON z.zone_name = s.zone
ORDER BY s.city;

INSERT INTO categories (category_name)
SELECT DISTINCT category FROM v_stg_clean ORDER BY category;

INSERT INTO products (product_name, category_id)
SELECT DISTINCT s.product_name, c.category_id
FROM v_stg_clean s
JOIN categories c ON c.category_name = s.category
ORDER BY s.product_name;

INSERT INTO customers (customer_name, phone)
SELECT DISTINCT customer_name, phone FROM v_stg_clean ORDER BY customer_name;

INSERT INTO payment_modes (mode_name)
SELECT DISTINCT payment_mode FROM v_stg_clean ORDER BY payment_mode;

-- ---------------------------------------------------------------------
-- 3.5 Populate fact tables with foreign-key look-ups
-- ---------------------------------------------------------------------
INSERT INTO orders (order_id, order_date, customer_id, city_id, payment_mode_id, delivery_date)
SELECT s.order_id, s.order_date, cu.customer_id, ci.city_id, pm.payment_mode_id, s.delivery_date
FROM v_stg_clean s
JOIN customers cu     ON cu.customer_name = s.customer_name
                     AND cu.phone IS NOT DISTINCT FROM s.phone
JOIN cities ci        ON ci.city_name = s.city
JOIN payment_modes pm ON pm.mode_name = s.payment_mode;

-- Missing unit_price is imputed with the average price of the same product
-- (a correlated subquery), and the row is flagged price_imputed = TRUE.
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct, price_imputed)
SELECT s.order_id,
       p.product_id,
       COALESCE(s.quantity, 1),
       COALESCE(s.unit_price,
                (SELECT ROUND(AVG(s2.unit_price), 2)
                 FROM v_stg_clean s2
                 WHERE s2.product_name = s.product_name
                   AND s2.unit_price IS NOT NULL)),
       COALESCE(s.discount_pct, 0),
       s.unit_price IS NULL
FROM v_stg_clean s
JOIN products p ON p.product_name = s.product_name;

-- ---------------------------------------------------------------------
-- 3.6 Reconciliation: nothing lost between staging and the model
-- ---------------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM stg_sales)     AS staged_rows,
       (SELECT COUNT(*) FROM orders)        AS orders_loaded,
       (SELECT COUNT(*) FROM order_items)   AS items_loaded,
       (SELECT COUNT(*) FROM customers)     AS customers,
       (SELECT COUNT(*) FROM products)      AS products,
       (SELECT COUNT(*) FROM cities)        AS cities,
       (SELECT COUNT(*) FROM zones)         AS zones,
       (SELECT COUNT(*) FROM categories)    AS categories,
       (SELECT COUNT(*) FROM payment_modes) AS payment_modes;
