/**
 * PostgreSQL Demo Project - Node.js App
 * Uses the pg library to call all SQL functions
 *
 * Install: npm install pg dotenv
 * Run:     node src/app.js
 */

require('dotenv').config();
const { Pool } = require('pg');

// ──────────────────────────────────────────────
// DB Connection
// ──────────────────────────────────────────────
const pool = new Pool({
  host:     process.env.DB_HOST     || 'localhost',
  port:     parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME     || 'demo_db',
  user:     process.env.DB_USER     || 'postgres',
  password: process.env.DB_PASSWORD || 'postgres',
  ssl:      process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false,
});

/** Generic query helper */
async function query(sql, params = []) {
  const client = await pool.connect();
  try {
    const result = await client.query(sql, params);
    return result.rows;
  } finally {
    client.release();
  }
}

// ──────────────────────────────────────────────
// CUSTOMER API
// ──────────────────────────────────────────────
const CustomerService = {
  async create(firstName, lastName, email, phone = null, address = null) {
    const rows = await query(
      'SELECT fn_create_customer($1,$2,$3,$4,$5) AS id',
      [firstName, lastName, email, phone, address]
    );
    return rows[0].id;
  },

  async getById(customerId) {
    const rows = await query('SELECT * FROM fn_get_customer($1)', [customerId]);
    return rows[0] || null;
  },

  async search(queryStr) {
    return query('SELECT * FROM fn_search_customers($1)', [queryStr]);
  },

  async deactivate(customerId) {
    await query('SELECT fn_deactivate_customer($1)', [customerId]);
  },
};

// ──────────────────────────────────────────────
// PRODUCT API
// ──────────────────────────────────────────────
const ProductService = {
  async create({ name, price, stock, categoryId = null, description = null, sku = null }) {
    const rows = await query(
      'SELECT fn_create_product($1,$2,$3,$4,$5,$6) AS id',
      [name, price, stock, categoryId, description, sku]
    );
    return rows[0].id;
  },

  async adjustStock(productId, delta) {
    const rows = await query(
      'SELECT fn_adjust_stock($1,$2) AS new_qty',
      [productId, delta]
    );
    return rows[0].new_qty;
  },

  async lowStock(threshold = 10) {
    return query('SELECT * FROM fn_low_stock_products($1)', [threshold]);
  },

  async search({ queryStr = null, categoryId = null, maxPrice = null, inStock = true } = {}) {
    return query(
      'SELECT * FROM fn_search_products($1,$2,$3,$4)',
      [queryStr, categoryId, maxPrice, inStock]
    );
  },
};

// ──────────────────────────────────────────────
// ORDER API
// ──────────────────────────────────────────────
const OrderService = {
  async create(customerId, notes = null) {
    const rows = await query(
      'SELECT fn_create_order($1,$2) AS order_id',
      [customerId, notes]
    );
    return rows[0].order_id;
  },

  async addItem(orderId, productId, quantity) {
    await query(
      'SELECT fn_add_order_item($1,$2,$3)',
      [orderId, productId, quantity]
    );
  },

  async updateStatus(orderId, newStatus) {
    await query(
      'SELECT fn_update_order_status($1,$2)',
      [orderId, newStatus]
    );
  },

  async getDetail(orderId) {
    return query('SELECT * FROM fn_get_order_detail($1)', [orderId]);
  },

  async customerHistory(customerId, limit = 20) {
    return query(
      'SELECT * FROM fn_customer_order_history($1,$2)',
      [customerId, limit]
    );
  },

  async list({ status = null, limit = 20, offset = 0 } = {}) {
    return query(
      'SELECT * FROM fn_list_orders($1,$2,$3)',
      [status, limit, offset]
    );
  },
};

// ──────────────────────────────────────────────
// REPORTS API
// ──────────────────────────────────────────────
const ReportService = {
  async salesSummary(from, to) {
    return query('SELECT * FROM fn_sales_summary($1,$2)', [from, to]);
  },

  async topProducts(limit = 10) {
    return query('SELECT * FROM fn_top_products($1)', [limit]);
  },

  async customerLtv() {
    return query('SELECT * FROM fn_customer_ltv()');
  },

  async revenueByCategory() {
    return query('SELECT * FROM fn_revenue_by_category()');
  },
};

// ──────────────────────────────────────────────
// DEMO RUNNER
// ──────────────────────────────────────────────
async function runDemo() {
  console.log('\n🐘 PostgreSQL Demo — Node.js Integration\n' + '='.repeat(50));

  try {
    // 1. Create a customer
    console.log('\n[1] Creating customer...');
    const custId = await CustomerService.create('Jane', 'Doe', `jane${Date.now()}@demo.com`, '+1-555-0200');
    console.log('   ✅ Created customer id:', custId);

    // 2. Fetch customer
    const cust = await CustomerService.getById(custId);
    console.log('   📋 Customer:', cust);

    // 3. Search products
    console.log('\n[2] Searching products "book"...');
    const books = await ProductService.search({ queryStr: 'book' });
    books.forEach(b => console.log(`   📚 ${b.name} — $${b.price}`));

    // 4. Place an order
    console.log('\n[3] Placing order...');
    const orderId = await OrderService.create(custId, 'Demo order');
    console.log('   ✅ Order id:', orderId);

    // 5. Add items (use real product IDs from seed)
    await OrderService.addItem(orderId, 6, 1);  // Python book
    await OrderService.addItem(orderId, 10, 2); // Plant pot
    console.log('   ✅ Items added');

    // 6. Get order detail
    const detail = await OrderService.getDetail(orderId);
    console.log('\n[4] Order detail:');
    detail.forEach(row => {
      if (row.product_name) {
        console.log(`   🛒 ${row.product_name} x${row.quantity} = $${row.subtotal}`);
      }
    });
    console.log('   💰 Total: $' + detail[0]?.total_amount);

    // 7. Confirm the order
    await OrderService.updateStatus(orderId, 'confirmed');
    console.log('\n[5] Order confirmed ✅');

    // 8. Low stock report
    console.log('\n[6] Low stock (threshold ≤ 30):');
    const ls = await ProductService.lowStock(30);
    ls.forEach(p => console.log(`   ⚠️  ${p.name} — qty: ${p.stock_qty}`));

    // 9. Top products
    console.log('\n[7] Top 5 products by revenue:');
    const top = await ReportService.topProducts(5);
    top.forEach((p, i) =>
      console.log(`   ${i + 1}. ${p.product_name} — $${p.revenue} (${p.units_sold} units)`)
    );

    // 10. Revenue by category
    console.log('\n[8] Revenue by category:');
    const cats = await ReportService.revenueByCategory();
    cats.forEach(c =>
      console.log(`   📦 ${c.category_name}: $${c.revenue} (${c.pct_revenue}%)`)
    );

    console.log('\n✅ Demo complete!\n');
  } catch (err) {
    console.error('❌ Error:', err.message);
  } finally {
    await pool.end();
  }
}

runDemo();
