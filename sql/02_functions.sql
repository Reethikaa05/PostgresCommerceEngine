-- ============================================================
-- PostgreSQL Demo Project - Functions & Procedures
-- ============================================================

-- ══════════════════════════════════════════════════════════════
-- SECTION 1 ── AUTO-UPDATE updated_at TRIGGER
-- ══════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION fn_set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_customers_updated_at
    BEFORE UPDATE ON customers
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

CREATE TRIGGER trg_products_updated_at
    BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();


-- ══════════════════════════════════════════════════════════════
-- SECTION 2 ── GENERIC AUDIT TRIGGER
-- ══════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION fn_audit_trigger()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    rec_id INT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        rec_id := OLD.customer_id; -- generic; override per table if needed
        INSERT INTO audit_logs(table_name, operation, record_id, old_data)
        VALUES (TG_TABLE_NAME, TG_OP, rec_id, row_to_json(OLD)::jsonb);
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        rec_id := NEW.customer_id;
        INSERT INTO audit_logs(table_name, operation, record_id, old_data, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, rec_id,
                row_to_json(OLD)::jsonb, row_to_json(NEW)::jsonb);
        RETURN NEW;
    ELSE  -- INSERT
        INSERT INTO audit_logs(table_name, operation, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, row_to_json(NEW)::jsonb);
        RETURN NEW;
    END IF;
END;
$$;

CREATE TRIGGER trg_customers_audit
    AFTER INSERT OR UPDATE OR DELETE ON customers
    FOR EACH ROW EXECUTE FUNCTION fn_audit_trigger();


-- ══════════════════════════════════════════════════════════════
-- SECTION 3 ── CUSTOMER FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 3a. Create customer → returns new customer_id
CREATE OR REPLACE FUNCTION fn_create_customer(
    p_first_name  VARCHAR,
    p_last_name   VARCHAR,
    p_email       VARCHAR,
    p_phone       VARCHAR DEFAULT NULL,
    p_address     TEXT    DEFAULT NULL
)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_id INT;
BEGIN
    INSERT INTO customers(first_name, last_name, email, phone, address)
    VALUES (p_first_name, p_last_name, lower(trim(p_email)), p_phone, p_address)
    RETURNING customer_id INTO v_id;

    RAISE NOTICE 'Customer created with id=%', v_id;
    RETURN v_id;
EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Email % is already registered.', p_email;
END;
$$;

-- 3b. Get customer by id
CREATE OR REPLACE FUNCTION fn_get_customer(p_id INT)
RETURNS TABLE (
    customer_id INT, first_name VARCHAR, last_name VARCHAR,
    email VARCHAR, phone VARCHAR, address TEXT,
    created_at TIMESTAMPTZ, is_active BOOLEAN
) LANGUAGE sql STABLE AS $$
    SELECT customer_id, first_name, last_name, email, phone, address, created_at, is_active
    FROM   customers
    WHERE  customer_id = p_id;
$$;

-- 3c. Search customers by name or email (partial match)
CREATE OR REPLACE FUNCTION fn_search_customers(p_query VARCHAR)
RETURNS TABLE (
    customer_id INT, full_name TEXT, email VARCHAR, phone VARCHAR, is_active BOOLEAN
) LANGUAGE sql STABLE AS $$
    SELECT customer_id,
           first_name || ' ' || last_name AS full_name,
           email, phone, is_active
    FROM   customers
    WHERE  (first_name ILIKE '%' || p_query || '%'
            OR last_name  ILIKE '%' || p_query || '%'
            OR email      ILIKE '%' || p_query || '%')
    ORDER BY last_name, first_name;
$$;

-- 3d. Deactivate customer
CREATE OR REPLACE FUNCTION fn_deactivate_customer(p_id INT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    UPDATE customers SET is_active = FALSE WHERE customer_id = p_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer % not found', p_id;
    END IF;
END;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 4 ── PRODUCT FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 4a. Create product
CREATE OR REPLACE FUNCTION fn_create_product(
    p_name        VARCHAR,
    p_price       NUMERIC,
    p_stock       INT,
    p_category_id INT     DEFAULT NULL,
    p_description TEXT    DEFAULT NULL,
    p_sku         VARCHAR DEFAULT NULL
)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_id INT;
BEGIN
    INSERT INTO products(name, price, stock_qty, category_id, description, sku)
    VALUES (p_name, p_price, p_stock, p_category_id, p_description,
            COALESCE(p_sku, 'SKU-' || gen_random_uuid()::text))
    RETURNING product_id INTO v_id;
    RETURN v_id;
END;
$$;

-- 4b. Adjust stock (positive = restock, negative = deduct)
CREATE OR REPLACE FUNCTION fn_adjust_stock(p_product_id INT, p_delta INT)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_new_qty INT;
BEGIN
    UPDATE products
    SET    stock_qty = stock_qty + p_delta
    WHERE  product_id = p_product_id
    RETURNING stock_qty INTO v_new_qty;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % not found', p_product_id;
    END IF;
    IF v_new_qty < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for product %. Available: %', p_product_id, v_new_qty - p_delta;
    END IF;

    RETURN v_new_qty;
END;
$$;

-- 4c. List products with low stock
CREATE OR REPLACE FUNCTION fn_low_stock_products(p_threshold INT DEFAULT 10)
RETURNS TABLE (
    product_id INT, name VARCHAR, sku VARCHAR, stock_qty INT, price NUMERIC
) LANGUAGE sql STABLE AS $$
    SELECT product_id, name, sku, stock_qty, price
    FROM   products
    WHERE  stock_qty <= p_threshold AND is_active = TRUE
    ORDER BY stock_qty ASC;
$$;

-- 4d. Search products
CREATE OR REPLACE FUNCTION fn_search_products(
    p_query       VARCHAR  DEFAULT NULL,
    p_category_id INT      DEFAULT NULL,
    p_max_price   NUMERIC  DEFAULT NULL,
    p_in_stock    BOOLEAN  DEFAULT TRUE
)
RETURNS TABLE (
    product_id INT, name VARCHAR, price NUMERIC, stock_qty INT,
    category_name VARCHAR, sku VARCHAR
) LANGUAGE sql STABLE AS $$
    SELECT p.product_id, p.name, p.price, p.stock_qty,
           c.name AS category_name, p.sku
    FROM   products p
    LEFT   JOIN categories c USING (category_id)
    WHERE  p.is_active = TRUE
      AND  (p_query IS NULL       OR p.name ILIKE '%' || p_query || '%')
      AND  (p_category_id IS NULL OR p.category_id = p_category_id)
      AND  (p_max_price IS NULL   OR p.price <= p_max_price)
      AND  (NOT p_in_stock        OR p.stock_qty > 0)
    ORDER BY p.name;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 5 ── ORDER FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 5a. Create order (returns order_id)
CREATE OR REPLACE FUNCTION fn_create_order(
    p_customer_id INT,
    p_notes       TEXT DEFAULT NULL
)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_id INT;
BEGIN
    -- Ensure customer exists and is active
    IF NOT EXISTS (SELECT 1 FROM customers WHERE customer_id = p_customer_id AND is_active) THEN
        RAISE EXCEPTION 'Active customer % not found', p_customer_id;
    END IF;

    INSERT INTO orders(customer_id, notes)
    VALUES (p_customer_id, p_notes)
    RETURNING order_id INTO v_id;

    RETURN v_id;
END;
$$;

-- 5b. Add item to order (checks stock, adjusts inventory)
CREATE OR REPLACE FUNCTION fn_add_order_item(
    p_order_id   INT,
    p_product_id INT,
    p_quantity   INT
)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_price     NUMERIC;
    v_status    VARCHAR;
BEGIN
    -- Only allow editing pending orders
    SELECT status INTO v_status FROM orders WHERE order_id = p_order_id;
    IF v_status IS NULL THEN
        RAISE EXCEPTION 'Order % not found', p_order_id;
    END IF;
    IF v_status <> 'pending' THEN
        RAISE EXCEPTION 'Cannot modify order % with status "%"', p_order_id, v_status;
    END IF;

    -- Get product price
    SELECT price INTO v_price FROM products WHERE product_id = p_product_id AND is_active;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active product % not found', p_product_id;
    END IF;

    -- Deduct stock (raises exception if insufficient)
    PERFORM fn_adjust_stock(p_product_id, -p_quantity);

    -- Insert order item
    INSERT INTO order_items(order_id, product_id, quantity, unit_price)
    VALUES (p_order_id, p_product_id, p_quantity, v_price)
    ON CONFLICT DO NOTHING;

    -- Recalculate order total
    PERFORM fn_recalculate_order_total(p_order_id);
END;
$$;

-- 5c. Recalculate order total
CREATE OR REPLACE FUNCTION fn_recalculate_order_total(p_order_id INT)
RETURNS NUMERIC LANGUAGE plpgsql AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT COALESCE(SUM(subtotal), 0)
    INTO   v_total
    FROM   order_items
    WHERE  order_id = p_order_id;

    UPDATE orders SET total_amount = v_total WHERE order_id = p_order_id;
    RETURN v_total;
END;
$$;

-- 5d. Update order status (with validation)
CREATE OR REPLACE FUNCTION fn_update_order_status(
    p_order_id  INT,
    p_new_status VARCHAR
)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_current VARCHAR;
    v_allowed  VARCHAR[][] := ARRAY[
        ['pending',   'confirmed'],
        ['pending',   'cancelled'],
        ['confirmed', 'shipped'],
        ['confirmed', 'cancelled'],
        ['shipped',   'delivered']
    ];
    v_pair   VARCHAR[];
    v_ok     BOOLEAN := FALSE;
BEGIN
    SELECT status INTO v_current FROM orders WHERE order_id = p_order_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % not found', p_order_id;
    END IF;

    FOREACH v_pair SLICE 1 IN ARRAY v_allowed LOOP
        IF v_pair[1] = v_current AND v_pair[2] = p_new_status THEN
            v_ok := TRUE;
            EXIT;
        END IF;
    END LOOP;

    IF NOT v_ok THEN
        RAISE EXCEPTION 'Invalid transition: % → %', v_current, p_new_status;
    END IF;

    UPDATE orders SET status = p_new_status WHERE order_id = p_order_id;

    -- If cancelled, restore stock
    IF p_new_status = 'cancelled' THEN
        PERFORM fn_adjust_stock(oi.product_id, oi.quantity)
        FROM order_items oi WHERE oi.order_id = p_order_id;
    END IF;
END;
$$;

-- 5e. Get full order details
CREATE OR REPLACE FUNCTION fn_get_order_detail(p_order_id INT)
RETURNS TABLE (
    order_id     INT,
    status       VARCHAR,
    total_amount NUMERIC,
    created_at   TIMESTAMPTZ,
    customer     TEXT,
    email        VARCHAR,
    item_id      INT,
    product_name VARCHAR,
    quantity     INT,
    unit_price   NUMERIC,
    subtotal     NUMERIC
) LANGUAGE sql STABLE AS $$
    SELECT
        o.order_id,
        o.status,
        o.total_amount,
        o.created_at,
        c.first_name || ' ' || c.last_name AS customer,
        c.email,
        oi.item_id,
        p.name   AS product_name,
        oi.quantity,
        oi.unit_price,
        oi.subtotal
    FROM   orders      o
    JOIN   customers   c  USING (customer_id)
    LEFT   JOIN order_items oi ON oi.order_id = o.order_id
    LEFT   JOIN products    p  ON p.product_id = oi.product_id
    WHERE  o.order_id = p_order_id
    ORDER  BY oi.item_id;
$$;

-- 5f. Customer order history
CREATE OR REPLACE FUNCTION fn_customer_order_history(
    p_customer_id INT,
    p_limit       INT DEFAULT 20
)
RETURNS TABLE (
    order_id INT, status VARCHAR, total_amount NUMERIC,
    item_count BIGINT, created_at TIMESTAMPTZ
) LANGUAGE sql STABLE AS $$
    SELECT
        o.order_id,
        o.status,
        o.total_amount,
        COUNT(oi.item_id) AS item_count,
        o.created_at
    FROM   orders      o
    LEFT   JOIN order_items oi USING (order_id)
    WHERE  o.customer_id = p_customer_id
    GROUP  BY o.order_id
    ORDER  BY o.created_at DESC
    LIMIT  p_limit;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 6 ── REPORTING FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 6a. Sales summary by date range
CREATE OR REPLACE FUNCTION fn_sales_summary(
    p_from DATE DEFAULT CURRENT_DATE - INTERVAL '30 days',
    p_to   DATE DEFAULT CURRENT_DATE
)
RETURNS TABLE (
    period       DATE,
    orders_count BIGINT,
    revenue      NUMERIC,
    avg_order    NUMERIC
) LANGUAGE sql STABLE AS $$
    SELECT
        DATE(o.created_at)        AS period,
        COUNT(*)                  AS orders_count,
        SUM(o.total_amount)       AS revenue,
        ROUND(AVG(o.total_amount), 2) AS avg_order
    FROM   orders o
    WHERE  o.status NOT IN ('cancelled')
      AND  DATE(o.created_at) BETWEEN p_from AND p_to
    GROUP  BY DATE(o.created_at)
    ORDER  BY period;
$$;

-- 6b. Top selling products
CREATE OR REPLACE FUNCTION fn_top_products(p_limit INT DEFAULT 10)
RETURNS TABLE (
    product_id   INT,
    product_name VARCHAR,
    units_sold   BIGINT,
    revenue      NUMERIC
) LANGUAGE sql STABLE AS $$
    SELECT
        p.product_id,
        p.name,
        SUM(oi.quantity)  AS units_sold,
        SUM(oi.subtotal)  AS revenue
    FROM   order_items oi
    JOIN   products    p  USING (product_id)
    JOIN   orders      o  USING (order_id)
    WHERE  o.status NOT IN ('cancelled')
    GROUP  BY p.product_id, p.name
    ORDER  BY revenue DESC
    LIMIT  p_limit;
$$;

-- 6c. Customer lifetime value
CREATE OR REPLACE FUNCTION fn_customer_ltv()
RETURNS TABLE (
    customer_id  INT,
    full_name    TEXT,
    email        VARCHAR,
    total_orders BIGINT,
    total_spent  NUMERIC,
    avg_order    NUMERIC,
    first_order  TIMESTAMPTZ,
    last_order   TIMESTAMPTZ
) LANGUAGE sql STABLE AS $$
    SELECT
        c.customer_id,
        c.first_name || ' ' || c.last_name AS full_name,
        c.email,
        COUNT(o.order_id)             AS total_orders,
        COALESCE(SUM(o.total_amount), 0) AS total_spent,
        ROUND(AVG(o.total_amount), 2) AS avg_order,
        MIN(o.created_at)             AS first_order,
        MAX(o.created_at)             AS last_order
    FROM   customers c
    LEFT   JOIN orders o ON o.customer_id = c.customer_id
                        AND o.status NOT IN ('cancelled')
    GROUP  BY c.customer_id
    ORDER  BY total_spent DESC;
$$;

-- 6d. Revenue by category
CREATE OR REPLACE FUNCTION fn_revenue_by_category()
RETURNS TABLE (
    category_name VARCHAR,
    units_sold    BIGINT,
    revenue       NUMERIC,
    pct_revenue   NUMERIC
) LANGUAGE sql STABLE AS $$
    WITH cat_rev AS (
        SELECT
            COALESCE(cat.name, 'Uncategorized') AS category_name,
            SUM(oi.quantity)                    AS units_sold,
            SUM(oi.subtotal)                    AS revenue
        FROM   order_items oi
        JOIN   products    p   USING (product_id)
        JOIN   orders      o   USING (order_id)
        LEFT   JOIN categories cat ON cat.category_id = p.category_id
        WHERE  o.status NOT IN ('cancelled')
        GROUP  BY COALESCE(cat.name, 'Uncategorized')
    )
    SELECT
        category_name,
        units_sold,
        revenue,
        ROUND(revenue * 100.0 / NULLIF(SUM(revenue) OVER (), 0), 2) AS pct_revenue
    FROM   cat_rev
    ORDER  BY revenue DESC;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 7 ── UTILITY FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 7a. Paginate any order list
CREATE OR REPLACE FUNCTION fn_list_orders(
    p_status  VARCHAR DEFAULT NULL,
    p_limit   INT     DEFAULT 20,
    p_offset  INT     DEFAULT 0
)
RETURNS TABLE (
    order_id     INT,
    customer     TEXT,
    status       VARCHAR,
    total_amount NUMERIC,
    created_at   TIMESTAMPTZ
) LANGUAGE sql STABLE AS $$
    SELECT
        o.order_id,
        c.first_name || ' ' || c.last_name,
        o.status,
        o.total_amount,
        o.created_at
    FROM   orders    o
    JOIN   customers c USING (customer_id)
    WHERE  (p_status IS NULL OR o.status = p_status)
    ORDER  BY o.created_at DESC
    LIMIT  p_limit OFFSET p_offset;
$$;

-- 7b. Purge old audit logs older than N days
CREATE OR REPLACE FUNCTION fn_purge_audit_logs(p_days INT DEFAULT 90)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_count INT;
BEGIN
    DELETE FROM audit_logs
    WHERE changed_at < NOW() - (p_days || ' days')::INTERVAL;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RAISE NOTICE 'Purged % audit log rows older than % days', v_count, p_days;
    RETURN v_count;
END;
$$;

-- 7c. Database stats view
CREATE OR REPLACE VIEW vw_db_stats AS
SELECT
    schemaname,
    relname AS tablename,
    n_live_tup  AS row_estimate,
    n_dead_tup  AS dead_rows,
    last_vacuum,
    last_autovacuum,
    last_analyze
FROM pg_stat_user_tables
ORDER BY n_live_tup DESC;
