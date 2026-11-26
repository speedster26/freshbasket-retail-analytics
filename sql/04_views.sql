-- =====================================================================
-- Script 04: Reporting view joining all seven model tables
-- Net order value = quantity * unit_price * (1 - discount_pct / 100)
-- =====================================================================
SET search_path TO fb;

CREATE OR REPLACE VIEW vw_order_lines AS
SELECT o.order_id,
       o.order_date,
       DATE_TRUNC('month', o.order_date)::DATE                AS order_month,
       cu.customer_id,
       cu.customer_name,
       cu.phone,
       ci.city_name                                           AS city,
       z.zone_name                                            AS zone,
       p.product_name,
       cat.category_name                                      AS category,
       pm.mode_name                                           AS payment_mode,
       oi.quantity,
       oi.unit_price,
       oi.discount_pct,
       oi.price_imputed,
       ROUND(oi.quantity * oi.unit_price, 2)                  AS gross_value,
       ROUND(oi.quantity * oi.unit_price * oi.discount_pct / 100, 2) AS discount_value,
       ROUND(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100), 2) AS net_value,
       o.delivery_date,
       o.delivery_date - o.order_date                         AS delivery_days,
       CASE
           WHEN o.delivery_date IS NULL               THEN 'Pending'
           WHEN o.delivery_date - o.order_date <= 3   THEN 'On Time'
           WHEN o.delivery_date - o.order_date <= 6   THEN 'Delayed'
           ELSE 'Severely Delayed'
       END                                                    AS delivery_status
FROM orders o
JOIN customers     cu  ON cu.customer_id      = o.customer_id
JOIN cities        ci  ON ci.city_id          = o.city_id
JOIN zones         z   ON z.zone_id           = ci.zone_id
JOIN payment_modes pm  ON pm.payment_mode_id  = o.payment_mode_id
JOIN order_items   oi  ON oi.order_id         = o.order_id
JOIN products      p   ON p.product_id        = oi.product_id
JOIN categories    cat ON cat.category_id     = p.category_id;

SELECT * FROM vw_order_lines ORDER BY order_id LIMIT 10;
