-- =====================================================================
-- 06_group_by_and_aggregates.sql         (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : COUNT, SUM, AVG, MIN, MAX with GROUP BY, HAVING and CASE
--            to find the sales trends and the performance numbers
-- v_sales_lines = real sales (gross, before the cancellations)
-- v_net_lines   = sales + cancellations (net)
-- Amounts are in pounds. December 2011 has only 9 days of data.
-- T-SQL note: GROUP BY can not use a column alias, so the alias is made first with CROSS APPLY.
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: Summarize invoices, customers, products, units and gross sales.
-- These totals provide a baseline for the detailed reports.
SELECT COUNT(DISTINCT invoice_no)  AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       COUNT(DISTINCT stock_code)  AS products_sold,
       SUM(quantity)               AS units_sold,
       ROUND(SUM(line_total), 2)   AS gross_sales,
       ROUND(AVG(line_total), 2)   AS avg_line_value
FROM dbo.v_sales_lines
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q02: Show gross sales, signed cancellations and net sales together.
-- This makes the effect of cancellations easy to verify.
SELECT ROUND((SELECT SUM(line_total) FROM dbo.v_sales_lines), 2)        AS gross_sales,
       ROUND((SELECT SUM(line_total) FROM dbo.v_cancellation_lines), 2) AS cancellations,
       ROUND((SELECT SUM(line_total) FROM dbo.v_net_lines), 2)          AS net_sales
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q03: Group invoice counts and sales values by month.
-- Monthly totals show when cancellations had the greatest impact.
SELECT m.sales_month,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(CASE WHEN n.line_type = 'Sale'         THEN n.line_total ELSE 0 END), 2) AS gross_sales,
       ROUND(SUM(CASE WHEN n.line_type = 'Cancellation' THEN n.line_total ELSE 0 END), 2) AS cancellations,
       ROUND(SUM(n.line_total), 2)                                          AS net_sales
FROM dbo.v_net_lines n
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), n.invoice_date, 23), 7) AS sales_month) m
GROUP BY m.sales_month
ORDER BY m.sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q04: Group gross sales and invoice counts by year and quarter.
-- Keeping the year prevents different years from sharing a quarter.
SELECT CONCAT(YEAR(invoice_date), ' Q', DATEPART(QUARTER, invoice_date)) AS quarter_name,
       ROUND(SUM(line_total), 2)                                         AS gross_sales,
       COUNT(DISTINCT invoice_no)                                        AS invoices
FROM dbo.v_sales_lines
GROUP BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date)
ORDER BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date)
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q05: Compare invoice counts and average values by weekday.
-- This separates busy days from days with larger purchases.
SELECT w.weekday_number,
       DATENAME(WEEKDAY, s.invoice_date) AS weekday_name,
       COUNT(DISTINCT s.invoice_no)      AS invoices,
       ROUND(SUM(s.line_total), 2)       AS gross_sales,
       ROUND(SUM(s.line_total) / COUNT(DISTINCT s.invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines s
CROSS APPLY (SELECT (DATEDIFF(DAY, '19000107', CAST(s.invoice_date AS DATE)) % 7) + 1 AS weekday_number) w
GROUP BY w.weekday_number, DATENAME(WEEKDAY, s.invoice_date)
ORDER BY w.weekday_number
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q06: Group sale invoices and gross sales by hour.
-- This identifies when customers place the most orders.
SELECT DATEPART(HOUR, invoice_date)  AS hour_of_day,
       COUNT(DISTINCT invoice_no)    AS invoices,
       ROUND(SUM(line_total), 2)     AS gross_sales
FROM dbo.v_sales_lines
GROUP BY DATEPART(HOUR, invoice_date)
ORDER BY hour_of_day
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q07: Rank ten countries by net sales and count their invoices and customers.
-- These counts show how many buyers support each market.
SELECT TOP (10) country,
       COUNT(DISTINCT CASE WHEN line_type = 'Sale' THEN invoice_no END) AS invoices,
       COUNT(DISTINCT customer_id)  AS customers,
       ROUND(SUM(line_total), 2)    AS net_sales
FROM dbo.v_net_lines
GROUP BY country
ORDER BY net_sales DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q08: Compare average invoice values for countries with at least 50 invoices.
-- The cutoff limits the influence of very small samples.
SELECT country,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total) / COUNT(DISTINCT invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines
GROUP BY country
HAVING COUNT(DISTINCT invoice_no) >= 50
ORDER BY avg_invoice_value DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q09: Rank the ten products with the highest net sales.
-- Including cancellations shows how much revenue each product retained.
SELECT TOP (10) stock_code, description,
       SUM(quantity)             AS net_units,
       ROUND(SUM(line_total), 2) AS net_sales
FROM dbo.v_net_lines
GROUP BY stock_code, description
ORDER BY net_sales DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q10: Rank the ten products with the most units sold after cancellations.
-- This prevents reversed bulk purchases from inflating demand.
SELECT TOP (10) stock_code, description, SUM(quantity) AS net_units
FROM dbo.v_net_lines
GROUP BY stock_code, description
ORDER BY net_units DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q11: Group line counts, units and sales into five price bands.
-- This shows which price ranges contribute the most revenue.
SELECT b.price_band,
       COUNT(*)                        AS line_count,
       SUM(s.quantity)                 AS units,
       ROUND(SUM(s.line_total), 2)     AS gross_sales
FROM dbo.v_sales_lines s
CROSS APPLY (SELECT CASE WHEN s.unit_price < 1  THEN '1: under 1'
                         WHEN s.unit_price < 3  THEN '2: 1 to 2.99'
                         WHEN s.unit_price < 5  THEN '3: 3 to 4.99'
                         WHEN s.unit_price < 10 THEN '4: 5 to 9.99'
                         ELSE '5: 10 and above' END AS price_band) b
GROUP BY b.price_band
ORDER BY b.price_band
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q12: Count cancelled lines and sum their signed values each month.
-- This helps distinguish frequent cancellations from expensive ones.
SELECT m.cancel_month,
       COUNT(*)                   AS cancelled_lines,
       ROUND(SUM(c.line_total), 2) AS cancelled_value
FROM dbo.v_cancellation_lines c
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), c.invoice_date, 23), 7) AS cancel_month) m
GROUP BY m.cancel_month
ORDER BY m.cancel_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q13: Count customers by the number of distinct sale invoices they placed.
-- The first ten groups show how common repeat purchases are.
SELECT TOP (10) invoices_per_customer, COUNT(*) AS customers
FROM (SELECT customer_id, COUNT(DISTINCT invoice_no) AS invoices_per_customer
      FROM dbo.v_sales_lines
      WHERE customer_id IS NOT NULL
      GROUP BY customer_id) t
GROUP BY invoices_per_customer
ORDER BY invoices_per_customer
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Q14: List the eight countries with the most registered customers.
-- This shows where the customer base is concentrated.
SELECT TOP (8) country, COUNT(*) AS customers
FROM dbo.customers
GROUP BY country
ORDER BY customers DESC, country;

-- Q15: Calculate the range and average of line quantities and the average price.
-- Casting quantities to decimals preserves fractional averages.
SELECT MIN(quantity) AS min_units, MAX(quantity) AS max_units,
       ROUND(AVG(CAST(quantity AS DECIMAL(18,2))), 2) AS avg_units, ROUND(AVG(unit_price), 2) AS avg_price
FROM dbo.v_sales_lines
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
GO
