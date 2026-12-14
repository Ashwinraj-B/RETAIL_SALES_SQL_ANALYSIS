-- =====================================================================
-- 07_joins.sql                           (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : INNER JOIN, LEFT JOIN, joins of many tables, a self join and joins with
--            CTEs, to connect customers, orders, order lines and products
-- Tables   : customers - orders - order_items - products
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: INNER JOIN of all four tables - the last 10 sale lines with customer, country and product
SELECT TOP (10) o.invoice_no, o.invoice_date, c.customer_id, c.country AS customer_country,
       p.description, oi.quantity, oi.unit_price, oi.line_total
FROM order_items oi
INNER JOIN orders    o ON o.invoice_no  = oi.invoice_no
INNER JOIN customers c ON c.customer_id = o.customer_id
INNER JOIN products  p ON p.stock_code  = oi.stock_code
WHERE o.order_type = 'Sale' AND p.is_product = 1
ORDER BY o.invoice_date DESC, oi.item_id;

-- Q02: LEFT JOIN - sales of the registered customers against the guest checkouts
SELECT b.buyer_type,
       COUNT(DISTINCT l.invoice_no) AS invoices,
       ROUND(SUM(l.line_total), 2)  AS gross_sales,
       ROUND(SUM(l.line_total) / COUNT(DISTINCT l.invoice_no), 2) AS avg_invoice_value
FROM v_sales_lines l
LEFT JOIN customers c ON c.customer_id = l.customer_id
CROSS APPLY (SELECT CASE WHEN c.customer_id IS NULL THEN 'Guest (no customer id)' ELSE 'Registered customer' END AS buyer_type) b
GROUP BY b.buyer_type;

-- Q03: LEFT JOIN with IS NULL - products that never had a real sale
SELECT COUNT(*) AS products_never_sold
FROM products p
LEFT JOIN v_sales_lines l ON l.stock_code = p.stock_code
WHERE p.is_product = 1 AND l.item_id IS NULL;

-- Q04: the 10 customers with the highest net spend (sales minus cancellations)
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(n.line_total), 2) AS net_spend
FROM customers c
INNER JOIN v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.customer_id, c.country
ORDER BY net_spend DESC;

-- Q05: customers who cancelled the most (join of customers, orders and order lines)
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT o.invoice_no) AS cancelled_invoices,
       ROUND(-SUM(oi.line_total), 2) AS cancelled_value
FROM customers c
INNER JOIN orders      o  ON o.customer_id = c.customer_id AND o.order_type = 'Cancellation'
INNER JOIN order_items oi ON oi.invoice_no = o.invoice_no
GROUP BY c.customer_id, c.country
ORDER BY cancelled_value DESC;

-- Q06: LEFT JOIN of two CTEs - the products with the highest cancellation rate (at least 500 units sold)
WITH sold AS (
    SELECT stock_code, description, SUM(quantity) AS units_sold
    FROM v_sales_lines
    GROUP BY stock_code, description
),
cancelled AS (
    SELECT stock_code, SUM(-quantity) AS units_cancelled
    FROM v_cancellation_lines
    GROUP BY stock_code
)
SELECT TOP (10) s.stock_code, s.description, s.units_sold,
       COALESCE(c.units_cancelled, 0) AS units_cancelled,
       ROUND(100.0 * COALESCE(c.units_cancelled, 0) / s.units_sold, 1) AS cancel_rate_percentage
FROM sold s
LEFT JOIN cancelled c ON c.stock_code = s.stock_code
WHERE s.units_sold >= 500
ORDER BY cancel_rate_percentage DESC;

-- Q07: orders where the country of the invoice is not the country saved for the customer
SELECT o.customer_id, c.country AS saved_country, o.country AS invoice_country, COUNT(*) AS invoices
FROM orders o
INNER JOIN customers c ON c.customer_id = o.customer_id
WHERE o.country <> c.country
GROUP BY o.customer_id, c.country, o.country
ORDER BY invoices DESC;

-- Q08: customers who have no real sale at all, only cancellations or non product lines (LEFT JOIN + IS NULL)
SELECT COUNT(*) AS customers_with_no_sale
FROM customers c
LEFT JOIN (SELECT DISTINCT customer_id FROM v_sales_lines WHERE customer_id IS NOT NULL) s
       ON s.customer_id = c.customer_id
WHERE s.customer_id IS NULL;

-- Q09: SELF JOIN - which products are bought together? (pairs of products in the same invoice)
-- only the 30 best selling products are used, so that the number of pairs stays small
WITH top_products AS (
    SELECT TOP (30) stock_code
    FROM v_sales_lines
    GROUP BY stock_code
    ORDER BY SUM(quantity) DESC
),
basket AS (
    SELECT DISTINCT l.invoice_no, l.stock_code
    FROM v_sales_lines l
    INNER JOIN top_products t ON t.stock_code = l.stock_code
)
SELECT TOP (10) a.stock_code AS product_1, p1.description AS description_1,
       b.stock_code AS product_2, p2.description AS description_2,
       COUNT(*)     AS invoices_together
FROM basket a
INNER JOIN basket   b  ON b.invoice_no = a.invoice_no AND a.stock_code < b.stock_code
INNER JOIN products p1 ON p1.stock_code = a.stock_code
INNER JOIN products p2 ON p2.stock_code = b.stock_code
GROUP BY a.stock_code, p1.description, b.stock_code, p2.description
ORDER BY invoices_together DESC;

-- Q10: sales by customer country compared with the number of customers (join + group)
SELECT TOP (10) c.country,
       COUNT(DISTINCT c.customer_id) AS customers,
       ROUND(SUM(n.line_total), 2)   AS net_sales,
       ROUND(SUM(n.line_total) / COUNT(DISTINCT c.customer_id), 2) AS net_sales_per_customer
FROM customers c
INNER JOIN v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.country
HAVING COUNT(DISTINCT c.customer_id) >= 10
ORDER BY net_sales_per_customer DESC;

-- Q11: JOIN of the sales view and the cancellation view - big sale lines (over 5000 pounds)
-- that the same customer cancelled for the same product, quantity and value within one hour
SELECT s.invoice_no AS sale_invoice, c.invoice_no AS cancel_invoice, s.customer_id,
       s.description, s.quantity, s.line_total,
       DATEDIFF(MINUTE, s.invoice_date, c.invoice_date) AS minutes_to_cancel
FROM v_sales_lines s
INNER JOIN v_cancellation_lines c
        ON c.customer_id = s.customer_id
       AND c.stock_code  = s.stock_code
       AND c.quantity    = -s.quantity
       AND c.line_total  = -s.line_total
       AND c.invoice_date BETWEEN s.invoice_date AND DATEADD(HOUR, 1, s.invoice_date)
WHERE s.line_total > 5000
ORDER BY s.line_total DESC;
GO
