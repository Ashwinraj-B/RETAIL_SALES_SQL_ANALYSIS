-- =====================================================================
-- 05_basic_queries.sql                   (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : SELECT, WHERE, ORDER BY, TOP, DISTINCT, LIKE, IN, BETWEEN, IS NULL
--            and calculated columns on the retail data
-- v_sales_lines = real sales of products (see 04_create_views.sql), amounts are in pounds
-- In SSMS: select one query and press F5 to run only that query.
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: Show the first ten invoices in time order.
-- This sample helps check the invoice fields and starting dates.
SELECT TOP (10) * FROM dbo.orders ORDER BY invoice_date, invoice_no;

-- Q02: Count distinct countries across all invoices.
-- This measures the geographic reach of the dataset.
SELECT COUNT(DISTINCT country) AS countries FROM dbo.orders;

-- Q03: Rank the ten highest-value sale lines.
-- Large transactions can explain sudden increases in gross sales.
SELECT TOP (10) invoice_no, invoice_date, customer_id, description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
ORDER BY line_total DESC, invoice_no, stock_code, quantity
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q04: Show the ten largest German sale lines with at least 100 units.
-- This isolates bulk purchases in one market.
SELECT TOP (10) invoice_no, invoice_date, description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
WHERE country = 'Germany' AND quantity >= 100
ORDER BY quantity DESC, invoice_no, stock_code, unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q05: List up to fifteen products with CHRISTMAS in their names.
-- The sample helps check which items the keyword captures.
SELECT TOP (15) stock_code, description
FROM dbo.products
WHERE is_product = 1 AND description LIKE '%CHRISTMAS%'
ORDER BY description, stock_code;

-- Q06: Count all merchandise codes with CHRISTMAS in their names.
-- This measures the full range beyond the sample above.
SELECT COUNT(*) AS christmas_products FROM dbo.products WHERE is_product = 1 AND description LIKE '%CHRISTMAS%';

-- Q07: Show ten sale invoices from France, Germany and EIRE in November 2011.
-- This narrows the comparison to three markets in the same month.
SELECT TOP (10) invoice_no, invoice_date, country, customer_id
FROM dbo.orders
WHERE order_type = 'Sale'
  AND country IN ('France', 'Germany', 'EIRE')
  AND invoice_date BETWEEN '2011-11-01T00:00:00' AND '2011-11-30T23:59:59'
ORDER BY invoice_date, invoice_no;

-- Q08: Rank ten products by their highest recorded sale price.
-- Grouping by stock code gives each product one place in the ranking.
SELECT TOP (10) stock_code, description, MAX(unit_price) AS highest_price
FROM dbo.v_sales_lines
GROUP BY stock_code, description
ORDER BY highest_price DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q09: Count sale invoices without a customer ID.
-- This shows how many invoices cannot support individual customer analysis.
SELECT COUNT(*) AS guest_invoices FROM dbo.orders WHERE order_type = 'Sale' AND customer_id IS NULL;

-- Q10: List ten customers outside the UK by descending customer ID.
-- This sample helps check the country filter and sort order.
SELECT TOP (10) customer_id, country
FROM dbo.customers
WHERE country <> 'United Kingdom'
ORDER BY customer_id DESC;

-- Q11: Add a hypothetical 20% VAT charge to each line of invoice 536365.
-- This illustrates how tax changes the amount per line.
SELECT invoice_no, description, quantity, unit_price,
       line_total,
       ROUND(line_total * 1.20, 2) AS line_total_with_vat
FROM dbo.v_sales_lines
WHERE invoice_no = '536365'
ORDER BY stock_code, quantity, unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q12: Find low-price bulk purchases or sale lines above GBP 5,000.
-- This highlights unusually large purchases by volume or value.
SELECT TOP (10) description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
WHERE (unit_price < 0.50 AND quantity >= 1000) OR line_total > 5000
ORDER BY line_total DESC, invoice_no, stock_code, quantity
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q13: List weekdays with sale invoices and number them from Sunday.
-- A fixed starting day keeps the order consistent across SQL sessions.
SELECT DISTINCT
       DATENAME(WEEKDAY, invoice_date) AS weekday_name,
       (DATEDIFF(DAY, '19000107', CAST(invoice_date AS DATE)) % 7) + 1 AS weekday_number
FROM dbo.orders
WHERE order_type = 'Sale'
ORDER BY weekday_number;

-- Q14: Show the five most recent invoices.
-- Their timestamps help confirm where the dataset ends.
SELECT TOP (5) invoice_no, invoice_date, country FROM dbo.orders ORDER BY invoice_date DESC, invoice_no DESC;
GO
