-- =====================================================================
-- Script 06: Data integrity, triggers, stored procedure and transactions
-- In pgAdmin, run each numbered block on its own (select it, then F5).
-- Blocks marked "EXPECTED ERROR" are meant to fail: they prove the
-- database rejects bad data.
-- =====================================================================
SET search_path TO fb;

-- T1. Audit trigger: every change to delivery_date is recorded
CREATE OR REPLACE FUNCTION fn_audit_delivery()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.delivery_date IS DISTINCT FROM OLD.delivery_date THEN
        INSERT INTO delivery_audit (order_id, old_delivery_date, new_delivery_date)
        VALUES (OLD.order_id, OLD.delivery_date, NEW.delivery_date);
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_delivery ON orders;
CREATE TRIGGER trg_audit_delivery
AFTER UPDATE OF delivery_date ON orders
FOR EACH ROW
EXECUTE FUNCTION fn_audit_delivery();

-- T2. Stored procedure: mark an order delivered, with business-rule checks
CREATE OR REPLACE PROCEDURE sp_mark_delivered(p_order_id INTEGER, p_delivery_date DATE)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_date DATE;
BEGIN
    SELECT order_date INTO v_order_date FROM orders WHERE order_id = p_order_id;
    IF v_order_date IS NULL THEN
        RAISE EXCEPTION 'Order % does not exist', p_order_id;
    END IF;
    IF p_delivery_date < v_order_date THEN
        RAISE EXCEPTION 'Delivery date % is before order date %', p_delivery_date, v_order_date;
    END IF;
    UPDATE orders SET delivery_date = p_delivery_date WHERE order_id = p_order_id;
END;
$$;

-- T3. Successful transaction: a new order and its two order lines are saved together
BEGIN;

INSERT INTO customers (customer_name, phone)
VALUES ('Aditi Sharma', '9876543210');

INSERT INTO orders (order_id, order_date, customer_id, city_id, payment_mode_id, delivery_date)
VALUES (9001, '2026-09-29',
        (SELECT customer_id FROM customers WHERE customer_name = 'Aditi Sharma' AND phone = '9876543210'),
        (SELECT city_id FROM cities WHERE city_name = 'Delhi'),
        (SELECT payment_mode_id FROM payment_modes WHERE mode_name = 'UPI'),
        NULL);

INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
VALUES (9001, (SELECT product_id FROM products WHERE product_name = 'Air Fryer'), 1, 5499.00, 10),
       (9001, (SELECT product_id FROM products WHERE product_name = 'Organic Tea 500g'), 3, 399.00, 0);

COMMIT;

SELECT order_id, product_name, quantity, net_value, delivery_status
FROM vw_order_lines WHERE order_id = 9001;

-- T4. Atomicity (EXPECTED ERROR): the second line breaks a CHECK rule,
--     so the whole order is rolled back and nothing is half-saved
BEGIN;

INSERT INTO orders (order_id, order_date, customer_id, city_id, payment_mode_id)
VALUES (9002, '2026-09-30', 1,
        (SELECT city_id FROM cities WHERE city_name = 'Mumbai'),
        (SELECT payment_mode_id FROM payment_modes WHERE mode_name = 'CARD'));

INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
VALUES (9002, 1, 0, 2500.00, 5);

ROLLBACK;

SELECT COUNT(*) AS order_9002_rows FROM orders WHERE order_id = 9002;

-- T5. SAVEPOINT: keep the good update, undo only the mistaken one
BEGIN;

CALL sp_mark_delivered(9001, '2026-10-02');

SAVEPOINT after_first_delivery;

UPDATE order_items SET discount_pct = 50 WHERE order_id = 9001;

ROLLBACK TO SAVEPOINT after_first_delivery;

COMMIT;

SELECT o.order_id, o.delivery_date, oi.discount_pct
FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_id = 9001;

SELECT * FROM delivery_audit;

-- T6. Procedure business rule (EXPECTED ERROR): delivery before order date
CALL sp_mark_delivered(1001, '2026-08-01');

-- T7. Referential integrity (EXPECTED ERROR): customer 99999 does not exist
INSERT INTO orders (order_id, order_date, customer_id, city_id, payment_mode_id)
VALUES (9003, '2026-09-30', 99999, 1, 1);

-- T8. Entity integrity (EXPECTED ERROR): duplicate primary key
INSERT INTO orders (order_id, order_date, customer_id, city_id, payment_mode_id)
VALUES (1001, '2026-09-30', 1, 1, 1);

-- T9. Domain integrity (EXPECTED ERROR): invalid 10-digit mobile number
INSERT INTO customers (customer_name, phone) VALUES ('Test User', '12345');

-- T10. Domain integrity (EXPECTED ERROR): discount above 100 percent
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
VALUES (9001, 5, 1, 100.00, 150);

-- T11. Cascading delete: removing an order removes its lines and audit rows
DELETE FROM orders WHERE order_id = 9001;

SELECT (SELECT COUNT(*) FROM order_items    WHERE order_id = 9001) AS remaining_lines,
       (SELECT COUNT(*) FROM delivery_audit WHERE order_id = 9001) AS remaining_audit_rows;
