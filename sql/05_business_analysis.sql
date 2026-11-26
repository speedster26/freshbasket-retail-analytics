-- =====================================================================
-- Script 05: Business analysis for decision making
-- Joins, aggregation, subqueries, CTEs and window functions
-- =====================================================================
SET search_path TO fb;

-- A1. Executive KPI summary (Q3 2026: July to September)
SELECT COUNT(DISTINCT order_id)                          AS total_orders,
       COUNT(DISTINCT customer_id)                       AS unique_customers,
       SUM(quantity)                                     AS units_sold,
       ROUND(SUM(gross_value), 2)                        AS gross_revenue,
       ROUND(SUM(discount_value), 2)                     AS discount_given,
       ROUND(SUM(net_value), 2)                          AS net_revenue,
       ROUND(AVG(net_value), 2)                          AS avg_order_value,
       ROUND(AVG(delivery_days), 1)                      AS avg_delivery_days,
       ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_status = 'Pending') / COUNT(*), 1) AS pct_pending
FROM vw_order_lines;

-- A2. Revenue by zone with share of total (window function over an aggregate)
SELECT zone,
       COUNT(*)                                              AS orders,
       ROUND(SUM(net_value), 2)                              AS net_revenue,
       ROUND(100 * SUM(net_value) / SUM(SUM(net_value)) OVER (), 1) AS revenue_share_pct,
       ROUND(AVG(net_value), 2)                              AS avg_order_value
FROM vw_order_lines
GROUP BY zone
ORDER BY net_revenue DESC;

-- A3. Revenue by category: multi-table join written out explicitly
SELECT cat.category_name                                         AS category,
       COUNT(DISTINCT o.order_id)                                AS orders,
       SUM(oi.quantity)                                          AS units,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100)), 2) AS net_revenue,
       ROUND(AVG(oi.discount_pct), 1)                            AS avg_discount_pct
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p     ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id
GROUP BY cat.category_name
ORDER BY net_revenue DESC;

-- A4. Monthly revenue trend with month-on-month growth (LAG)
WITH monthly AS (
    SELECT order_month,
           COUNT(*)        AS orders,
           SUM(net_value)  AS net_revenue
    FROM vw_order_lines
    GROUP BY order_month
)
SELECT TO_CHAR(order_month, 'Mon YYYY')                   AS month,
       orders,
       ROUND(net_revenue, 2)                              AS net_revenue,
       ROUND(100 * (net_revenue - LAG(net_revenue) OVER (ORDER BY order_month))
                 / LAG(net_revenue) OVER (ORDER BY order_month), 1) AS mom_growth_pct
FROM monthly
ORDER BY order_month;

-- A5. Product ranking: top 5 products by net revenue (RANK)
SELECT *
FROM (
    SELECT product_name,
           category,
           SUM(quantity)                                   AS units,
           ROUND(SUM(net_value), 2)                        AS net_revenue,
           RANK() OVER (ORDER BY SUM(net_value) DESC)      AS revenue_rank
    FROM vw_order_lines
    GROUP BY product_name, category
) ranked
WHERE revenue_rank <= 5
ORDER BY revenue_rank;

-- A6. Best-selling product in each category (ROW_NUMBER with PARTITION BY)
WITH product_sales AS (
    SELECT category,
           product_name,
           SUM(net_value) AS net_revenue,
           ROW_NUMBER() OVER (PARTITION BY category ORDER BY SUM(net_value) DESC) AS rn
    FROM vw_order_lines
    GROUP BY category, product_name
)
SELECT category, product_name AS top_product, ROUND(net_revenue, 2) AS net_revenue
FROM product_sales
WHERE rn = 1
ORDER BY net_revenue DESC;

-- A7. Delivery performance by city (conditional aggregation)
SELECT city,
       zone,
       COUNT(*)                                                       AS orders,
       ROUND(AVG(delivery_days), 1)                                   AS avg_days,
       ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_status = 'On Time') / COUNT(*), 1) AS pct_on_time,
       COUNT(*) FILTER (WHERE delivery_status = 'Severely Delayed')   AS severely_delayed,
       COUNT(*) FILTER (WHERE delivery_status = 'Pending')            AS pending
FROM vw_order_lines
GROUP BY city, zone
ORDER BY avg_days DESC;

-- A8. Delivery status distribution by zone (pivot with FILTER)
SELECT zone,
       COUNT(*) FILTER (WHERE delivery_status = 'On Time')          AS on_time,
       COUNT(*) FILTER (WHERE delivery_status = 'Delayed')          AS delayed,
       COUNT(*) FILTER (WHERE delivery_status = 'Severely Delayed') AS severely_delayed,
       COUNT(*) FILTER (WHERE delivery_status = 'Pending')          AS pending,
       COUNT(*)                                                     AS total
FROM vw_order_lines
GROUP BY zone
ORDER BY zone;

-- A9. Payment mode mix
SELECT payment_mode,
       COUNT(*)                                                AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)      AS pct_orders,
       ROUND(AVG(net_value), 2)                                AS avg_order_value
FROM vw_order_lines
GROUP BY payment_mode
ORDER BY orders DESC;

-- A10. Customers who spend more than the average customer (subquery in HAVING)
SELECT customer_name,
       COUNT(*)                  AS orders,
       ROUND(SUM(net_value), 2)  AS total_spend
FROM vw_order_lines
GROUP BY customer_id, customer_name
HAVING SUM(net_value) > (
    SELECT AVG(customer_total)
    FROM (SELECT SUM(net_value) AS customer_total
          FROM vw_order_lines
          GROUP BY customer_id) t
)
ORDER BY total_spend DESC
LIMIT 10;

-- A11. Discount effectiveness: do bigger discounts buy bigger baskets?
SELECT CASE
           WHEN discount_pct = 0   THEN '1. No discount'
           WHEN discount_pct <= 10 THEN '2. 1-10%'
           WHEN discount_pct <= 15 THEN '3. 11-15%'
           ELSE                         '4. 16-20%'
       END                                     AS discount_band,
       COUNT(*)                                AS orders,
       ROUND(AVG(quantity), 2)                 AS avg_units,
       ROUND(AVG(net_value), 2)                AS avg_net_value,
       ROUND(SUM(discount_value), 2)           AS discount_cost
FROM vw_order_lines
GROUP BY discount_band
ORDER BY discount_band;

-- A12. Products discounted more heavily than the company average (scalar subquery)
SELECT product_name,
       ROUND(AVG(discount_pct), 2) AS avg_discount_pct,
       (SELECT ROUND(AVG(discount_pct), 2) FROM order_items) AS company_avg_pct
FROM vw_order_lines
GROUP BY product_name
HAVING AVG(discount_pct) > (SELECT AVG(discount_pct) FROM order_items)
ORDER BY avg_discount_pct DESC;

-- A13. Customer value segmentation with NTILE (CTE)
WITH customer_value AS (
    SELECT customer_id,
           customer_name,
           COUNT(*)            AS orders,
           SUM(net_value)      AS spend,
           MAX(order_date)     AS last_order
    FROM vw_order_lines
    GROUP BY customer_id, customer_name
),
quartiles AS (
    SELECT *, NTILE(4) OVER (ORDER BY spend DESC) AS spend_quartile
    FROM customer_value
)
SELECT CASE spend_quartile
           WHEN 1 THEN 'High value (top 25%)'
           WHEN 2 THEN 'Upper-mid'
           WHEN 3 THEN 'Lower-mid'
           ELSE        'Low value'
       END                                AS segment,
       COUNT(*)                           AS customers,
       ROUND(SUM(spend), 2)               AS segment_revenue,
       ROUND(100 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS revenue_share_pct,
       ROUND(AVG(spend), 2)               AS avg_spend
FROM quartiles
GROUP BY spend_quartile
ORDER BY spend_quartile;

-- A14. Cumulative revenue by week (running total window)
SELECT DATE_TRUNC('week', order_date)::DATE                    AS week_start,
       ROUND(SUM(net_value), 2)                                AS weekly_revenue,
       ROUND(SUM(SUM(net_value)) OVER (ORDER BY DATE_TRUNC('week', order_date)), 2) AS cumulative_revenue
FROM vw_order_lines
GROUP BY DATE_TRUNC('week', order_date)
ORDER BY week_start;

-- A15. Products with no order in September (NOT EXISTS)
SELECT p.product_name, c.category_name
FROM products p
JOIN categories c ON c.category_id = p.category_id
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE oi.product_id = p.product_id
      AND o.order_date BETWEEN '2026-09-01' AND '2026-09-30'
);

-- A16. Pending-order ageing as of 30 Sep 2026 (end of the reporting quarter)
SELECT CASE
           WHEN DATE '2026-09-30' - order_date <= 30 THEN '0-30 days'
           WHEN DATE '2026-09-30' - order_date <= 60 THEN '31-60 days'
           ELSE                                           'Over 60 days'
       END                         AS age_bucket,
       COUNT(*)                    AS pending_orders,
       ROUND(SUM(net_value), 2)    AS value_at_risk
FROM vw_order_lines
WHERE delivery_status = 'Pending'
GROUP BY age_bucket
ORDER BY age_bucket;

-- A17. Priority follow-up list: high-value orders that are pending or severely delayed
SELECT order_id,
       UPPER(customer_name)                                     AS customer,
       city,
       zone,
       COALESCE(REPEAT('X', 6) || RIGHT(phone, 4), 'Not Provided') AS masked_phone,
       net_value,
       delivery_status
FROM vw_order_lines
WHERE net_value >= 10000
  AND delivery_status IN ('Pending', 'Severely Delayed')
ORDER BY net_value DESC
LIMIT 10;
