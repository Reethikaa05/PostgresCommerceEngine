-- ============================================================
-- PostgreSQL Demo Project - Seed Data
-- ============================================================

-- Categories
INSERT INTO categories (name, description) VALUES
    ('Electronics',  'Gadgets, phones, laptops, accessories'),
    ('Clothing',     'Apparel for all ages'),
    ('Books',        'Fiction, non-fiction, tech'),
    ('Home & Garden','Furniture, tools, plants'),
    ('Sports',       'Equipment and gear');

-- Customers
INSERT INTO customers (first_name, last_name, email, phone, address) VALUES
    ('Alice',   'Smith',    'alice@example.com',   '+1-555-0101', '10 Elm St, NY'),
    ('Bob',     'Johnson',  'bob@example.com',     '+1-555-0102', '20 Oak Ave, CA'),
    ('Carol',   'Williams', 'carol@example.com',   '+1-555-0103', '30 Pine Rd, TX'),
    ('David',   'Brown',    'david@example.com',   '+1-555-0104', '40 Maple Dr, FL'),
    ('Eve',     'Davis',    'eve@example.com',     '+1-555-0105', '50 Cedar Ln, WA'),
    ('Frank',   'Miller',   'frank@example.com',   '+1-555-0106', '60 Birch Blvd, OR'),
    ('Grace',   'Wilson',   'grace@example.com',   '+1-555-0107', '70 Walnut St, IL'),
    ('Henry',   'Moore',    'henry@example.com',   '+1-555-0108', '80 Chestnut Ct, OH');

-- Products
INSERT INTO products (name, price, stock_qty, category_id, sku, description) VALUES
    ('Wireless Headphones',   89.99,  50, 1, 'ELEC-001', 'Noise-cancelling BT headphones'),
    ('Mechanical Keyboard',   59.99,  30, 1, 'ELEC-002', 'TKL mechanical keyboard RGB'),
    ('USB-C Hub 7-in-1',      34.99,  75, 1, 'ELEC-003', 'Multi-port USB-C hub'),
    ('Running Shoes',         49.99,  40, 5, 'SPRT-001', 'Lightweight training shoes'),
    ('Yoga Mat',              24.99,  60, 5, 'SPRT-002', 'Non-slip 6mm yoga mat'),
    ('Python Crash Course',   29.99,  90, 3, 'BOOK-001', 'Best-seller Python guide'),
    ('Design Patterns',       39.99,  25, 3, 'BOOK-002', 'Gang of Four classic'),
    ('Cotton T-Shirt',        15.99, 120, 2, 'CLTH-001', 'Unisex 100% cotton'),
    ('Denim Jeans',           44.99,  55, 2, 'CLTH-002', 'Slim-fit stretch denim'),
    ('Indoor Plant Pot',       9.99,  80, 4, 'HOME-001', 'Ceramic 6-inch pot'),
    ('Tool Kit 32-piece',     29.99,  35, 4, 'HOME-002', 'Home repair essential kit'),
    ('Smartwatch Band',       12.99, 200, 1, 'ELEC-004', 'Silicone 22mm sport band');

-- Orders & items (using functions)
DO $$
DECLARE
    o1 INT; o2 INT; o3 INT; o4 INT; o5 INT;
BEGIN
    -- Order 1: Alice buys headphones + keyboard
    o1 := fn_create_order(1, 'Please gift-wrap');
    PERFORM fn_add_order_item(o1, 1, 1);  -- Headphones x1
    PERFORM fn_add_order_item(o1, 2, 1);  -- Keyboard x1
    PERFORM fn_update_order_status(o1, 'confirmed');
    PERFORM fn_update_order_status(o1, 'shipped');
    PERFORM fn_update_order_status(o1, 'delivered');

    -- Order 2: Bob buys books
    o2 := fn_create_order(2);
    PERFORM fn_add_order_item(o2, 6, 2);  -- Python book x2
    PERFORM fn_add_order_item(o2, 7, 1);  -- Design Patterns x1
    PERFORM fn_update_order_status(o2, 'confirmed');

    -- Order 3: Carol buys sports gear
    o3 := fn_create_order(3, 'Leave at door');
    PERFORM fn_add_order_item(o3, 4, 1);  -- Running shoes x1
    PERFORM fn_add_order_item(o3, 5, 2);  -- Yoga mat x2
    PERFORM fn_update_order_status(o3, 'confirmed');
    PERFORM fn_update_order_status(o3, 'shipped');

    -- Order 4: David buys clothing
    o4 := fn_create_order(4);
    PERFORM fn_add_order_item(o4, 8, 3);  -- T-shirts x3
    PERFORM fn_add_order_item(o4, 9, 1);  -- Jeans x1

    -- Order 5: Eve buys tech accessories (will be cancelled)
    o5 := fn_create_order(5);
    PERFORM fn_add_order_item(o5, 3, 2);  -- USB hub x2
    PERFORM fn_add_order_item(o5, 12, 1); -- Watch band x1
    PERFORM fn_update_order_status(o5, 'cancelled');
END;
$$;
