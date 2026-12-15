-- =====================================================================
-- 07_joins.sql                           (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : INNER JOIN, LEFT JOIN, joins of many tables, a self join and joins with
--            CTEs, to connect customers, orders, order lines and products
-- Tables   : customers - orders - order_items - products
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: Join orders, items, customers and products for ten recent sale lines from registered buyers.
-- This shows how each purchase links to its buyer and product.
SELECT TOP (10) o.invoice_no, o.invoice_date, c.customer_id, c.country AS customer_country,
       p.description, oi.quantity, oi.unit_price, oi.line_total
FROM dbo.order_items oi
INNER JOIN dbo.orders    o ON o.invoice_no  = oi.invoice_no
INNER JOIN dbo.customers c ON c.customer_id = o.customer_id
INNER JOIN dbo.products  p ON p.stock_code  = oi.stock_code
LEFT JOIN dbo.price_error_lines pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale' AND p.is_product = 1
  AND oi.quantity > 0 AND oi.unit_price > 0 AND pe.item_id IS NULL
ORDER BY o.invoice_date DESC, o.invoice_no DESC, oi.stock_code, oi.quantity, oi.unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q02: Compare invoice counts and gross sales for registered and guest buyers.
-- A left join keeps purchases without a customer ID in the comparison.
SELECT b.buyer_type,
       COUNT(DISTINCT l.invoice_no) AS invoices,
       ROUND(SUM(l.line_total), 2)  AS gross_sales,
       ROUND(SUM(l.line_total) / COUNT(DISTINCT l.invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines l
LEFT JOIN dbo.customers c ON c.customer_id = l.customer_id
CROSS APPLY (SELECT CASE WHEN c.customer_id IS NULL THEN 'Guest (no customer id)' ELSE 'Registered customer' END AS buyer_type) b
GROUP BY b.buyer_type
ORDER BY b.buyer_type
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q03: Count merchandise codes with no matching sale line.
-- This identifies products with no recorded sales during the period.
SELECT COUNT(*) AS products_never_sold
FROM dbo.products p
LEFT JOIN dbo.v_sales_lines l ON l.stock_code = p.stock_code
WHERE p.is_product = 1 AND l.item_id IS NULL
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q04: Rank the ten registered customers with the highest net spending.
-- Deducting cancellations gives a clearer measure of retained revenue.
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(n.line_total), 2) AS net_spend
FROM dbo.customers c
INNER JOIN dbo.v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.customer_id, c.country
ORDER BY net_spend DESC, c.customer_id
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q05: Rank ten customers by the value of cancelled merchandise.
-- This highlights where cancellations have the largest financial impact.
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT l.invoice_no) AS cancelled_invoices,
       ROUND(-SUM(l.line_total), 2) AS cancelled_value
FROM dbo.customers c
INNER JOIN dbo.v_cancellation_lines l ON l.customer_id = c.customer_id
GROUP BY c.customer_id, c.country
ORDER BY cancelled_value DESC, c.customer_id
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q06: Rank cancellation rates for products with at least 500 units sold.
-- The sales threshold reduces the influence of low-volume products.
WITH sold AS (
    SELECT stock_code, description, SUM(quantity) AS units_sold
    FROM dbo.v_sales_lines
    GROUP BY stock_code, description
),
cancelled AS (
    SELECT stock_code, SUM(-quantity) AS units_cancelled
    FROM dbo.v_cancellation_lines
    GROUP BY stock_code
)
SELECT TOP (10) s.stock_code, s.description, s.units_sold,
       COALESCE(c.units_cancelled, 0) AS units_cancelled,
       ROUND(100.0 * COALESCE(c.units_cancelled, 0) / s.units_sold, 1) AS cancel_rate_percentage
FROM sold s
LEFT JOIN cancelled c ON c.stock_code = s.stock_code
WHERE s.units_sold >= 500
ORDER BY cancel_rate_percentage DESC, s.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q07: Compare invoice countries with each customer's saved country.
-- Differences explain why country totals can vary between reports.
SELECT o.customer_id, c.country AS saved_country, o.country AS invoice_country, COUNT(*) AS invoices
FROM dbo.orders o
INNER JOIN dbo.customers c ON c.customer_id = o.customer_id
WHERE o.country <> c.country
GROUP BY o.customer_id, c.country, o.country
ORDER BY invoices DESC, o.customer_id, o.country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q08: Count registered customers with no qualifying merchandise sale.
-- This explains the gap between registered customers and active buyers.
SELECT COUNT(*) AS customers_with_no_sale
FROM dbo.customers c
LEFT JOIN (SELECT DISTINCT customer_id FROM dbo.v_sales_lines WHERE customer_id IS NOT NULL) s
       ON s.customer_id = c.customer_id
WHERE s.customer_id IS NULL
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q09: Count how often pairs of the 30 top-selling products share an invoice.
-- Frequent combinations suggest products to offer together.
WITH top_products AS (
    SELECT TOP (30) stock_code
    FROM dbo.v_sales_lines
    GROUP BY stock_code
    ORDER BY SUM(quantity) DESC, stock_code
),
basket AS (
    SELECT DISTINCT l.invoice_no, l.stock_code
    FROM dbo.v_sales_lines l
    INNER JOIN top_products t ON t.stock_code = l.stock_code
)
SELECT TOP (10) a.stock_code AS product_1, p1.description AS description_1,
       b.stock_code AS product_2, p2.description AS description_2,
       COUNT(*)     AS invoices_together
FROM basket a
INNER JOIN basket   b  ON b.invoice_no = a.invoice_no AND a.stock_code < b.stock_code
INNER JOIN dbo.products p1 ON p1.stock_code = a.stock_code
INNER JOIN dbo.products p2 ON p2.stock_code = b.stock_code
GROUP BY a.stock_code, p1.description, b.stock_code, p2.description
ORDER BY invoices_together DESC, a.stock_code, b.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q10: Rank countries by net sales per customer for groups of ten or more.
-- This allows comparison across customer bases of different sizes.
SELECT TOP (10) c.country,
       COUNT(DISTINCT c.customer_id) AS customers,
       ROUND(SUM(n.line_total), 2)   AS net_sales,
       ROUND(SUM(n.line_total) / COUNT(DISTINCT c.customer_id), 2) AS net_sales_per_customer
FROM dbo.customers c
INNER JOIN dbo.v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.country
HAVING COUNT(DISTINCT c.customer_id) >= 10
ORDER BY net_sales_per_customer DESC, c.country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q11: Match sale lines above GBP 5,000 to equal cancellations within an hour.
-- Matching buyer, product, quantity and value helps identify likely reversals.
SELECT s.invoice_no AS sale_invoice, c.invoice_no AS cancel_invoice, s.customer_id,
       s.description, s.quantity, s.line_total,
       DATEDIFF(MINUTE, s.invoice_date, c.invoice_date) AS minutes_to_cancel
FROM dbo.v_sales_lines s
INNER JOIN dbo.v_cancellation_lines c
        ON c.customer_id = s.customer_id
       AND c.stock_code  = s.stock_code
       AND c.quantity    = -s.quantity
       AND c.line_total  = -s.line_total
       AND c.invoice_date BETWEEN s.invoice_date AND DATEADD(HOUR, 1, s.invoice_date)
WHERE s.line_total > 5000
ORDER BY s.line_total DESC, s.invoice_no, c.invoice_no
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
GO
