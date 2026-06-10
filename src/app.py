"""
PostgreSQL Demo Project - Python Integration
Uses psycopg2 to call all SQL functions

Install: pip install psycopg2-binary python-dotenv
Run:     python src/app.py
"""

import os
import time
import psycopg2
import psycopg2.extras
from dotenv import load_dotenv

load_dotenv()

# ──────────────────────────────────────────────
# DB Connection
# ──────────────────────────────────────────────
def get_conn():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", 5432)),
        dbname=os.getenv("DB_NAME", "demo_db"),
        user=os.getenv("DB_USER", "postgres"),
        password=os.getenv("DB_PASSWORD", "postgres"),
    )

def query(sql, params=(), fetchall=True):
    conn = get_conn()
    try:
        with conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, params)
                if fetchall:
                    return cur.fetchall()
                return cur.fetchone()
    finally:
        conn.close()

# ──────────────────────────────────────────────
# Customer Service
# ──────────────────────────────────────────────
class CustomerService:
    @staticmethod
    def create(first, last, email, phone=None, address=None):
        row = query("SELECT fn_create_customer(%s,%s,%s,%s,%s) AS id",
                    (first, last, email, phone, address), fetchall=False)
        return row["id"]

    @staticmethod
    def get_by_id(cid):
        return query("SELECT * FROM fn_get_customer(%s)", (cid,), fetchall=False)

    @staticmethod
    def search(q):
        return query("SELECT * FROM fn_search_customers(%s)", (q,))

    @staticmethod
    def deactivate(cid):
        query("SELECT fn_deactivate_customer(%s)", (cid,))

# ──────────────────────────────────────────────
# Product Service
# ──────────────────────────────────────────────
class ProductService:
    @staticmethod
    def create(name, price, stock, category_id=None, description=None, sku=None):
        row = query("SELECT fn_create_product(%s,%s,%s,%s,%s,%s) AS id",
                    (name, price, stock, category_id, description, sku), fetchall=False)
        return row["id"]

    @staticmethod
    def adjust_stock(product_id, delta):
        row = query("SELECT fn_adjust_stock(%s,%s) AS new_qty",
                    (product_id, delta), fetchall=False)
        return row["new_qty"]

    @staticmethod
    def low_stock(threshold=10):
        return query("SELECT * FROM fn_low_stock_products(%s)", (threshold,))

    @staticmethod
    def search(q=None, category_id=None, max_price=None, in_stock=True):
        return query("SELECT * FROM fn_search_products(%s,%s,%s,%s)",
                     (q, category_id, max_price, in_stock))

# ──────────────────────────────────────────────
# Order Service
# ──────────────────────────────────────────────
class OrderService:
    @staticmethod
    def create(customer_id, notes=None):
        row = query("SELECT fn_create_order(%s,%s) AS order_id",
                    (customer_id, notes), fetchall=False)
        return row["order_id"]

    @staticmethod
    def add_item(order_id, product_id, quantity):
        query("SELECT fn_add_order_item(%s,%s,%s)", (order_id, product_id, quantity))

    @staticmethod
    def update_status(order_id, new_status):
        query("SELECT fn_update_order_status(%s,%s)", (order_id, new_status))

    @staticmethod
    def get_detail(order_id):
        return query("SELECT * FROM fn_get_order_detail(%s)", (order_id,))

    @staticmethod
    def customer_history(customer_id, limit=20):
        return query("SELECT * FROM fn_customer_order_history(%s,%s)", (customer_id, limit))

    @staticmethod
    def list_orders(status=None, limit=20, offset=0):
        return query("SELECT * FROM fn_list_orders(%s,%s,%s)", (status, limit, offset))

# ──────────────────────────────────────────────
# Report Service
# ──────────────────────────────────────────────
class ReportService:
    @staticmethod
    def sales_summary(from_date=None, to_date=None):
        return query("SELECT * FROM fn_sales_summary(%s,%s)", (from_date, to_date))

    @staticmethod
    def top_products(limit=10):
        return query("SELECT * FROM fn_top_products(%s)", (limit,))

    @staticmethod
    def customer_ltv():
        return query("SELECT * FROM fn_customer_ltv()")

    @staticmethod
    def revenue_by_category():
        return query("SELECT * FROM fn_revenue_by_category()")

# ──────────────────────────────────────────────
# Demo Runner
# ──────────────────────────────────────────────
def run_demo():
    sep = "=" * 50
    print(f"\n🐘 PostgreSQL Demo — Python Integration\n{sep}")

    # 1. Create customer
    print("\n[1] Creating customer...")
    cid = CustomerService.create("Jane", "Python", f"jane_{int(time.time())}@demo.com",
                                  "+1-555-0300", "100 Python Ln")
    print(f"   ✅ Created customer id: {cid}")

    cust = CustomerService.get_by_id(cid)
    print(f"   📋 Customer: {dict(cust)}")

    # 2. Search products
    print("\n[2] Searching products 'book'...")
    books = ProductService.search(q="book")
    for b in books:
        print(f"   📚 {b['name']} — ${b['price']}")

    # 3. Place order
    print("\n[3] Placing order...")
    oid = OrderService.create(cid, "Python demo order")
    print(f"   ✅ Order id: {oid}")

    OrderService.add_item(oid, 6, 1)   # Python book
    OrderService.add_item(oid, 10, 3)  # Plant pots
    print("   ✅ Items added")

    # 4. Order detail
    detail = OrderService.get_detail(oid)
    print(f"\n[4] Order detail:")
    for row in detail:
        if row["product_name"]:
            print(f"   🛒 {row['product_name']} x{row['quantity']} = ${row['subtotal']}")
    if detail:
        print(f"   💰 Total: ${detail[0]['total_amount']}")

    # 5. Confirm order
    OrderService.update_status(oid, "confirmed")
    print("\n[5] Order confirmed ✅")

    # 6. Low stock
    print("\n[6] Low stock (threshold ≤ 30):")
    for p in ProductService.low_stock(30):
        print(f"   ⚠️  {p['name']} — qty: {p['stock_qty']}")

    # 7. Top products
    print("\n[7] Top 5 products:")
    for i, p in enumerate(ReportService.top_products(5), 1):
        print(f"   {i}. {p['product_name']} — ${p['revenue']} ({p['units_sold']} units)")

    # 8. Revenue by category
    print("\n[8] Revenue by category:")
    for c in ReportService.revenue_by_category():
        print(f"   📦 {c['category_name']}: ${c['revenue']} ({c['pct_revenue']}%)")

    print("\n✅ Demo complete!\n")

if __name__ == "__main__":
    run_demo()
