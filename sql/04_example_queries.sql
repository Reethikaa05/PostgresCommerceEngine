-- ============================================================
-- PostgreSQL Demo Project - Example Queries
-- Run these AFTER 01_schema.sql + 02_functions.sql + 03_seed_data.sql
-- ============================================================

-- ─────────────────────────────────────────
-- CUSTOMERS
-- ─────────────────────────────────────────

-- Create a new customer
SELECT fn_create_customer('John', 'Doe', 'john.doe@demo.com', '+1-555-9999', '99 Test Ave');

-- Get customer by ID
SELECT * FROM fn_get_customer(1);

-- Search customers
SELECT * FROM fn_search_customers('ali');
SELECT * FROM fn_search_customers('example.com');

-- Deactivate customer
-- SELECT fn_deactivate_customer(8);

-- ─────────────────────────────────────────
-- PRODUCTS
-- ─────────────────────────────────────────

-- Create a product
SELECT fn_create_product('Gaming Mouse', 39.99, 45, 1, 'Wireless gaming mouse 16000 DPI', 'ELEC-005');

-- Adjust stock
SELECT fn_adjust_stock(1, 10);   -- Add 10 units to product 1
SELECT fn_adjust_stock(2, -5);   -- Remove 5 units from product 2

-- Find low-stock items (threshold = 30)
SELECT * FROM fn_low_stock_products(30);

-- Search products
SELECT * FROM fn_search_products('book');
SELECT * FROM fn_search_products(p_category_id => 1, p_max_price => 50.00);
SELECT * FROM fn_search_products(p_in_stock => TRUE);

-- ─────────────────────────────────────────
-- ORDERS
-- ─────────────────────────────────────────

-- Place a new order
DO $$
DECLARE
    v_order_id INT;
BEGIN
    v_order_id := fn_create_order(6, 'New demo order');
    PERFORM fn_add_order_item(v_order_id, 10, 2);  -- Plant pot x2
    PERFORM fn_add_order_item(v_order_id, 11, 1);  -- Tool kit x1
    RAISE NOTICE 'New order id = %', v_order_id;
END;
$$;

-- Get order detail
SELECT * FROM fn_get_order_detail(1);

-- View order history for customer 1
SELECT * FROM fn_customer_order_history(1);

-- List all pending orders
SELECT * FROM fn_list_orders('pending', 10, 0);

-- Advance an order status
-- SELECT fn_update_order_status(4, 'confirmed');

-- ─────────────────────────────────────────
-- REPORTS
-- ─────────────────────────────────────────

-- Sales summary last 30 days
SELECT * FROM fn_sales_summary();

-- Top 5 selling products
SELECT * FROM fn_top_products(5);

-- Customer lifetime value leaderboard
SELECT * FROM fn_customer_ltv() LIMIT 10;

-- Revenue breakdown by category
SELECT * FROM fn_revenue_by_category();

-- ─────────────────────────────────────────
-- AUDIT & MAINTENANCE
-- ─────────────────────────────────────────

-- View recent audit logs
SELECT log_id, table_name, operation, record_id, changed_at
FROM audit_logs
ORDER BY changed_at DESC
LIMIT 20;

-- Purge audit logs older than 90 days (returns deleted count)
SELECT fn_purge_audit_logs(90);

-- Database table statistics
SELECT * FROM vw_db_stats;
