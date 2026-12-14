-- =====================================================================
-- 05_basic_queries.sql                   (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : SELECT, WHERE, ORDER BY, TOP, DISTINCT, LIKE, IN, BETWEEN, IS NULL
--            and calculated columns on the retail data
-- v_sales_lines = real sales of products (see 04_create_views.sql), amounts are in pounds
-- In SSMS: select one query and press F5 to run only that query.
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: how does the orders table look? (first 10 invoices)
SELECT TOP (10) * FROM orders ORDER BY invoice_date;

-- Q02: how many different countries are the invoices from?
SELECT COUNT(DISTINCT country) AS countries FROM orders;

-- Q03: the 10 biggest sales lines by value (ORDER BY ... DESC + TOP)
SELECT TOP (10) invoice_no, invoice_date, customer_id, description, quantity, unit_price, line_total
FROM v_sales_lines
ORDER BY line_total DESC;

-- Q04: the 10 biggest quantities sold to Germany in one line, quantity 100 or more (WHERE with AND)
SELECT TOP (10) invoice_no, invoice_date, description, quantity, unit_price, line_total
FROM v_sales_lines
WHERE country = 'Germany' AND quantity >= 100
ORDER BY quantity DESC;

-- Q05: products with CHRISTMAS in the name (LIKE)
SELECT TOP (15) stock_code, description
FROM products
WHERE is_product = 1 AND description LIKE '%CHRISTMAS%'
ORDER BY description;

-- Q06: how many products have CHRISTMAS in the name?
SELECT COUNT(*) AS christmas_products FROM products WHERE is_product = 1 AND description LIKE '%CHRISTMAS%';

-- Q07: invoices of France, Germany and EIRE in November 2011 (IN and BETWEEN)
SELECT TOP (10) invoice_no, invoice_date, country, customer_id
FROM orders
WHERE order_type = 'Sale'
  AND country IN ('France', 'Germany', 'EIRE')
  AND invoice_date BETWEEN '2011-11-01T00:00:00' AND '2011-11-30T23:59:59'
ORDER BY invoice_date;

-- Q08: the 10 most expensive products sold (DISTINCT product with its price)
SELECT DISTINCT TOP (10) stock_code, description, unit_price
FROM v_sales_lines
WHERE unit_price >= 200
ORDER BY unit_price DESC;

-- Q09: how many guest invoices are there (no customer id, IS NULL)?
SELECT COUNT(*) AS guest_invoices FROM orders WHERE order_type = 'Sale' AND customer_id IS NULL;

-- Q10: customers from outside the UK, newest customer ids first
SELECT TOP (10) customer_id, country
FROM customers
WHERE country <> 'United Kingdom'
ORDER BY customer_id DESC;

-- Q11: a calculated column - the value of each line with a 20% VAT added (alias)
SELECT invoice_no, description, quantity, unit_price,
       line_total,
       ROUND(line_total * 1.20, 2) AS line_total_with_vat
FROM v_sales_lines
WHERE invoice_no = '536365';

-- Q12: sales lines that are low priced but sold in a big quantity (AND / OR with brackets)
SELECT TOP (10) description, quantity, unit_price, line_total
FROM v_sales_lines
WHERE (unit_price < 0.50 AND quantity >= 1000) OR line_total > 5000
ORDER BY line_total DESC;

-- Q13: weekday of the sales - which weekdays have invoices? (DATENAME, DISTINCT)
-- weekday_number: Sunday = 1 ... Saturday = 7 (counted from a known Sunday, so it does not depend on DATEFIRST)
SELECT DISTINCT
       DATENAME(WEEKDAY, invoice_date) AS weekday_name,
       (DATEDIFF(DAY, '19000107', CAST(invoice_date AS DATE)) % 7) + 1 AS weekday_number
FROM orders
WHERE order_type = 'Sale'
ORDER BY weekday_number;

-- Q14: the 5 latest invoices of the data
SELECT TOP (5) invoice_no, invoice_date, country FROM orders ORDER BY invoice_date DESC;
GO
