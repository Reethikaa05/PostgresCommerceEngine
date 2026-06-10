/**
 * PostgreSQL Demo Project - Advanced Node.js Services
 * Covers: Window functions, CTEs, JSONB, Materialized Views, Procedures
 *
 * Requires: npm install pg dotenv
 */

require('dotenv').config();
const { Pool } = require('pg');

const pool = new Pool({
  host:     process.env.DB_HOST     || 'localhost',
  port:     parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME     || 'demo_db',
  user:     process.env.DB_USER     || 'postgres',
  password: process.env.DB_PASSWORD || 'postgres',
});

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
// ANALYTICS SERVICE (Window Functions)
// ──────────────────────────────────────────────
const AnalyticsService = {

  /** Running cumulative revenue day-by-day */
  async runningRevenue(from, to) {
    return query('SELECT * FROM fn_running_revenue($1, $2)', [from, to]);
  },

  /** Customer tier ranking (Gold / Silver / Bronze) */
  async customerRank() {
    return query('SELECT * FROM fn_customer_rank()');
  },

  /** Month-over-month growth percentage */
  async momGrowth() {
    return query('SELECT * FROM fn_mom_growth()');
  },

  /** Where each product sits in the revenue percentile */
  async productPercentile() {
    return query('SELECT * FROM fn_product_percentile()');
  },
};

// ──────────────────────────────────────────────
// CATEGORY SERVICE (Recursive CTE)
// ──────────────────────────────────────────────
const CategoryService = {

  /** Full category tree starting from a root (null = all roots) */
  async getTree(rootId = null) {
    return query('SELECT * FROM fn_category_tree($1)', [rootId]);
  },
};

// ──────────────────────────────────────────────
// DASHBOARD SERVICE (Materialized View)
// ──────────────────────────────────────────────
const DashboardService = {

  /** Return cached dashboard snapshot */
  async getSnapshot() {
    const rows = await query('SELECT * FROM mv_dashboard');
    return rows[0] || null;
  },

  /** Refresh the materialized view */
  async refresh() {
    await query('SELECT fn_refresh_dashboard()');
  },
};

// ──────────────────────────────────────────────
// JSONB SERVICE
// ──────────────────────────────────────────────
const MetadataService = {

  /** Find products that have a given tag in their JSONB metadata */
  async byTag(tag) {
    return query('SELECT * FROM fn_products_by_tag($1)', [tag]);
  },

  /** Update a single JSONB key on a product */
  async setMeta(productId, key, value) {
    return query(
      `UPDATE products
       SET metadata = jsonb_set(COALESCE(metadata,'{}'), $2::text[], $3::jsonb)
       WHERE product_id = $1 RETURNING product_id, name, metadata`,
      [productId, `{${key}}`, JSON.stringify(value)]
    );
  },

  /** Get audit trail with field-level diffs for a customer */
  async customerAuditTrail(customerId) {
    return query('SELECT * FROM fn_customer_audit_trail($1)', [customerId]);
  },
};

// ──────────────────────────────────────────────
// BATCH PROCEDURES
// ──────────────────────────────────────────────
const BatchService = {

  /** Raise/lower prices for an entire category by a percentage */
  async bulkPriceUpdate(categoryId, pctChange) {
    await query('CALL proc_bulk_price_update($1, $2)', [categoryId, pctChange]);
  },

  /** Archive orders older than N months */
  async archiveOldOrders(months = 12) {
    await query('CALL proc_archive_old_orders($1)', [months]);
  },
};

// ──────────────────────────────────────────────
// ADVANCED DEMO RUNNER
// ──────────────────────────────────────────────
async function runAdvancedDemo() {
  console.log('\n🔬 PostgreSQL Advanced Features Demo\n' + '='.repeat(50));

  try {
    // 1. Dashboard snapshot
    console.log('\n[1] Refreshing dashboard...');
    await DashboardService.refresh();
    const dash = await DashboardService.getSnapshot();
    console.log('   📊 Dashboard:');
    console.log(`      Total Revenue  : $${dash.total_revenue}`);
    console.log(`      Today Revenue  : $${dash.today_revenue}`);
    console.log(`      Active Customers: ${dash.active_customers}`);
    console.log(`      Active Products : ${dash.active_products}`);
    console.log(`      Out of Stock   : ${dash.out_of_stock}`);
    console.log(`      Pending Orders : ${dash.pending_orders}`);

    // 2. Customer rankings
    console.log('\n[2] Customer tier rankings:');
    const ranks = await AnalyticsService.customerRank();
    ranks.slice(0, 5).forEach(r =>
      console.log(`   #${r.rank} [${r.tier}] ${r.full_name} — $${r.total_spent}`)
    );

    // 3. Month-over-month growth
    console.log('\n[3] Month-over-month revenue growth:');
    const mom = await AnalyticsService.momGrowth();
    mom.forEach(m =>
      console.log(`   ${m.month}: $${m.revenue}  (${m.growth_pct ?? 'N/A'}% vs prior month)`)
    );

    // 4. Running revenue
    console.log('\n[4] Running revenue (last 30 days):');
    const running = await AnalyticsService.runningRevenue(
      new Date(Date.now() - 30 * 86400000).toISOString().slice(0, 10),
      new Date().toISOString().slice(0, 10)
    );
    running.slice(-5).forEach(r =>
      console.log(`   ${r.period}: daily=$${r.daily_revenue}  cumulative=$${r.running_total}`)
    );

    // 5. Product percentile
    console.log('\n[5] Product revenue percentile:');
    const pctiles = await AnalyticsService.productPercentile();
    pctiles.slice(0, 5).forEach(p =>
      console.log(`   ${p.product_name}: $${p.revenue} (P${p.percentile})`)
    );

    // 6. Category tree
    console.log('\n[6] Category tree:');
    const tree = await CategoryService.getTree();
    tree.forEach(c =>
      console.log(`   ${'  '.repeat(c.depth)}└─ ${c.name}`)
    );

    // 7. JSONB tag search
    console.log('\n[7] Products tagged "wireless":');
    const tagged = await MetadataService.byTag('wireless');
    tagged.forEach(p => console.log(`   🏷️  ${p.name} — $${p.price}`));

    // 8. Set metadata
    console.log('\n[8] Setting metadata on product 2...');
    const updated = await MetadataService.setMeta(2, 'color', 'Silver');
    if (updated.length) {
      console.log(`   ✅ Updated: ${updated[0].name}`, updated[0].metadata);
    }

    // 9. Bulk price update (Electronics +5%)
    console.log('\n[9] Bulk price update: Electronics +5%...');
    await BatchService.bulkPriceUpdate(1, 5);
    console.log('   ✅ Done');

    console.log('\n✅ Advanced demo complete!\n');
  } catch (err) {
    console.error('❌ Error:', err.message);
  } finally {
    await pool.end();
  }
}

runAdvancedDemo();
