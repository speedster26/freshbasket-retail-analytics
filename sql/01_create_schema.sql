-- =====================================================================
-- FreshBasket Retail Analytics: End-to-End PostgreSQL Project
-- Script 01: Normalised database schema (3NF) with integrity constraints
-- Requires PostgreSQL 15 or later (uses UNIQUE NULLS NOT DISTINCT)
-- =====================================================================

DROP SCHEMA IF EXISTS fb CASCADE;
CREATE SCHEMA fb;
SET search_path TO fb;

-- ---------------------------------------------------------------------
-- Master (dimension) tables
-- ---------------------------------------------------------------------
CREATE TABLE zones (
    zone_id     SERIAL       PRIMARY KEY,
    zone_name   VARCHAR(10)  NOT NULL UNIQUE
                CHECK (zone_name IN ('North', 'South', 'East', 'West'))
);

CREATE TABLE cities (
    city_id     SERIAL       PRIMARY KEY,
    city_name   VARCHAR(50)  NOT NULL UNIQUE,
    zone_id     INTEGER      NOT NULL REFERENCES zones (zone_id)
);

CREATE TABLE categories (
    category_id    SERIAL       PRIMARY KEY,
    category_name  VARCHAR(50)  NOT NULL UNIQUE
);

CREATE TABLE products (
    product_id     SERIAL        PRIMARY KEY,
    product_name   VARCHAR(100)  NOT NULL UNIQUE,
    category_id    INTEGER       NOT NULL REFERENCES categories (category_id)
);

CREATE TABLE customers (
    customer_id    SERIAL        PRIMARY KEY,
    customer_name  VARCHAR(100)  NOT NULL,
    phone          VARCHAR(10)   CHECK (phone ~ '^[6-9][0-9]{9}$'),
    UNIQUE NULLS NOT DISTINCT (customer_name, phone)
);

CREATE TABLE payment_modes (
    payment_mode_id  SERIAL       PRIMARY KEY,
    mode_name        VARCHAR(20)  NOT NULL UNIQUE
);

-- ---------------------------------------------------------------------
-- Transaction (fact) tables
-- ---------------------------------------------------------------------
CREATE TABLE orders (
    order_id         INTEGER  PRIMARY KEY,
    order_date       DATE     NOT NULL,
    customer_id      INTEGER  NOT NULL REFERENCES customers (customer_id),
    city_id          INTEGER  NOT NULL REFERENCES cities (city_id),
    payment_mode_id  INTEGER  NOT NULL REFERENCES payment_modes (payment_mode_id),
    delivery_date    DATE,
    CONSTRAINT chk_delivery_after_order
        CHECK (delivery_date IS NULL OR delivery_date >= order_date)
);

CREATE TABLE order_items (
    order_item_id  SERIAL         PRIMARY KEY,
    order_id       INTEGER        NOT NULL REFERENCES orders (order_id) ON DELETE CASCADE,
    product_id     INTEGER        NOT NULL REFERENCES products (product_id),
    quantity       INTEGER        NOT NULL CHECK (quantity > 0),
    unit_price     NUMERIC(10,2)  NOT NULL CHECK (unit_price > 0),
    discount_pct   NUMERIC(5,2)   NOT NULL DEFAULT 0 CHECK (discount_pct BETWEEN 0 AND 100),
    price_imputed  BOOLEAN        NOT NULL DEFAULT FALSE,
    UNIQUE (order_id, product_id)
);

-- ---------------------------------------------------------------------
-- Governance tables: data-quality log and delivery audit trail
-- ---------------------------------------------------------------------
CREATE TABLE data_quality_log (
    log_id        SERIAL        PRIMARY KEY,
    order_id      INTEGER       NOT NULL,
    column_name   VARCHAR(30)   NOT NULL,
    issue         VARCHAR(100)  NOT NULL,
    action_taken  VARCHAR(150)  NOT NULL,
    logged_at     TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE delivery_audit (
    audit_id           SERIAL     PRIMARY KEY,
    order_id           INTEGER    NOT NULL REFERENCES orders (order_id) ON DELETE CASCADE,
    old_delivery_date  DATE,
    new_delivery_date  DATE,
    changed_by         TEXT       NOT NULL DEFAULT CURRENT_USER,
    changed_at         TIMESTAMP  NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Indexes on foreign keys and filter columns used by reports
CREATE INDEX idx_orders_date      ON orders (order_date);
CREATE INDEX idx_orders_customer  ON orders (customer_id);
CREATE INDEX idx_orders_city      ON orders (city_id);
CREATE INDEX idx_items_order      ON order_items (order_id);
CREATE INDEX idx_items_product    ON order_items (product_id);
