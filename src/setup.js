/**
 * setup.js — Runs all SQL files against Neon (or any PostgreSQL)
 * Run: node src/setup.js
 */

require('dotenv').config();
const { Pool } = require('pg');
const fs = require('fs');
const path = require('path');

const pool = new Pool({
  host:     process.env.DB_HOST,
  port:     parseInt(process.env.DB_PORT || '5432'),
  database: process.env.DB_NAME,
  user:     process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  ssl:      { rejectUnauthorized: false },
});

const SQL_FILES = [
  '01_schema.sql',
  '02_functions.sql',
  '03_seed_data.sql',
];

async function runSetup() {
  console.log('\n🐘 PostgreSQL Demo — Database Setup');
  console.log('='.repeat(50));
  console.log(`🔗 Connecting to: ${process.env.DB_HOST}`);

  const client = await pool.connect();

  try {
    for (const file of SQL_FILES) {
      const filePath = path.join(__dirname, '..', 'sql', file);
      const sql = fs.readFileSync(filePath, 'utf8');
      console.log(`\n⏳ Running ${file}...`);
      await client.query(sql);
      console.log(`✅ ${file} — done!`);
    }

    console.log('\n🎉 Database setup complete! All tables, functions & seed data loaded.');
    console.log('👉 Now run: npm start\n');
  } catch (err) {
    console.error('\n❌ Setup failed:', err.message);
  } finally {
    client.release();
    await pool.end();
  }
}

runSetup();
