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

-- Q01: the headline numbers of the business (aggregate functions without GROUP BY)
SELECT COUNT(DISTINCT invoice_no)  AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       COUNT(DISTINCT stock_code)  AS products_sold,
       SUM(quantity)               AS units_sold,
       ROUND(SUM(line_total), 2)   AS gross_sales,
       ROUND(AVG(line_total), 2)   AS avg_line_value
FROM v_sales_lines;

-- Q02: gross sales, cancellations and net sales
SELECT ROUND((SELECT SUM(line_total) FROM v_sales_lines), 2)        AS gross_sales,
       ROUND((SELECT SUM(line_total) FROM v_cancellation_lines), 2) AS cancellations,
       ROUND((SELECT SUM(line_total) FROM v_net_lines), 2)          AS net_sales;

-- Q03: sales by month - gross sales, cancellations and net sales (GROUP BY a date part, conditional SUM)
SELECT m.sales_month,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(CASE WHEN n.line_type = 'Sale'         THEN n.line_total ELSE 0 END), 2) AS gross_sales,
       ROUND(SUM(CASE WHEN n.line_type = 'Cancellation' THEN n.line_total ELSE 0 END), 2) AS cancellations,
       ROUND(SUM(n.line_total), 2)                                          AS net_sales
FROM v_net_lines n
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), n.invoice_date, 23), 7) AS sales_month) m
GROUP BY m.sales_month
ORDER BY m.sales_month;

-- Q04: sales by quarter (YEAR and DATEPART quarter)
SELECT CONCAT(YEAR(invoice_date), ' Q', DATEPART(QUARTER, invoice_date)) AS quarter_name,
       ROUND(SUM(line_total), 2)                                         AS gross_sales,
       COUNT(DISTINCT invoice_no)                                        AS invoices
FROM v_sales_lines
GROUP BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date)
ORDER BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date);

-- Q05: sales by weekday (Saturday has no invoices at all)
-- weekday_number: Sunday = 1 ... Saturday = 7 (does not depend on DATEFIRST)
SELECT w.weekday_number,
       DATENAME(WEEKDAY, s.invoice_date) AS weekday_name,
       COUNT(DISTINCT s.invoice_no)      AS invoices,
       ROUND(SUM(s.line_total), 2)       AS gross_sales,
       ROUND(SUM(s.line_total) / COUNT(DISTINCT s.invoice_no), 2) AS avg_invoice_value
FROM v_sales_lines s
CROSS APPLY (SELECT (DATEDIFF(DAY, '19000107', CAST(s.invoice_date AS DATE)) % 7) + 1 AS weekday_number) w
GROUP BY w.weekday_number, DATENAME(WEEKDAY, s.invoice_date)
ORDER BY w.weekday_number;

-- Q06: sales by hour of the day
SELECT DATEPART(HOUR, invoice_date)  AS hour_of_day,
       COUNT(DISTINCT invoice_no)    AS invoices,
       ROUND(SUM(line_total), 2)     AS gross_sales
FROM v_sales_lines
GROUP BY DATEPART(HOUR, invoice_date)
ORDER BY hour_of_day;

-- Q07: top 10 countries by net sales (with the invoice count and the number of customers)
SELECT TOP (10) country,
       COUNT(DISTINCT CASE WHEN line_type = 'Sale' THEN invoice_no END) AS invoices,
       COUNT(DISTINCT customer_id)  AS customers,
       ROUND(SUM(line_total), 2)    AS net_sales
FROM v_net_lines
GROUP BY country
ORDER BY net_sales DESC;

-- Q08: average invoice value by country, only countries with 50 or more invoices (HAVING)
SELECT country,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total) / COUNT(DISTINCT invoice_no), 2) AS avg_invoice_value
FROM v_sales_lines
GROUP BY country
HAVING COUNT(DISTINCT invoice_no) >= 50
ORDER BY avg_invoice_value DESC;

-- Q09: top 10 products by net sales (net = after the cancellations)
SELECT TOP (10) stock_code, description,
       SUM(quantity)             AS net_units,
       ROUND(SUM(line_total), 2) AS net_sales
FROM v_net_lines
GROUP BY stock_code, description
ORDER BY net_sales DESC;

-- Q10: top 10 products by net units sold
-- (two products that were top by gross units are gone from this list, because their two huge orders were cancelled)
SELECT TOP (10) stock_code, description, SUM(quantity) AS net_units
FROM v_net_lines
GROUP BY stock_code, description
ORDER BY net_units DESC;

-- Q11: sales lines in price bands (CASE made once with CROSS APPLY, then GROUP BY)
SELECT b.price_band,
       COUNT(*)                        AS line_count,
       SUM(s.quantity)                 AS units,
       ROUND(SUM(s.line_total), 2)     AS gross_sales
FROM v_sales_lines s
CROSS APPLY (SELECT CASE WHEN s.unit_price < 1  THEN '1: under 1'
                         WHEN s.unit_price < 3  THEN '2: 1 to 2.99'
                         WHEN s.unit_price < 5  THEN '3: 3 to 4.99'
                         WHEN s.unit_price < 10 THEN '4: 5 to 9.99'
                         ELSE '5: 10 and above' END AS price_band) b
GROUP BY b.price_band
ORDER BY b.price_band;

-- Q12: the cancellations by month (value and number of lines)
SELECT m.cancel_month,
       COUNT(*)                   AS cancelled_lines,
       ROUND(SUM(c.line_total), 2) AS cancelled_value
FROM v_cancellation_lines c
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), c.invoice_date, 23), 7) AS cancel_month) m
GROUP BY m.cancel_month
ORDER BY m.cancel_month;

-- Q13: how many invoices does a customer have? (distribution with a sub query)
SELECT TOP (10) invoices_per_customer, COUNT(*) AS customers
FROM (SELECT customer_id, COUNT(DISTINCT invoice_no) AS invoices_per_customer
      FROM v_sales_lines
      WHERE customer_id IS NOT NULL
      GROUP BY customer_id) t
GROUP BY invoices_per_customer
ORDER BY invoices_per_customer;

-- Q14: the customers by country (from the customers table)
SELECT TOP (8) country, COUNT(*) AS customers
FROM customers
GROUP BY country
ORDER BY customers DESC;

-- Q15: units per invoice line - how big are the orders? (MIN, MAX, AVG)
-- quantity is a whole number, so it is cast to a decimal first (AVG of an int would be rounded down)
SELECT MIN(quantity) AS min_units, MAX(quantity) AS max_units,
       ROUND(AVG(CAST(quantity AS DECIMAL(18,2))), 2) AS avg_units, ROUND(AVG(unit_price), 2) AS avg_price
FROM v_sales_lines;
GO
