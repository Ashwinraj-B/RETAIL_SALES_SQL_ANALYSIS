-- =====================================================================
-- 03_data_quality_checks.sql             (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : check the imported data before the analysis (nulls, duplicates,
--            orphans, wrong values) and show why the cleaning rules in 02 were needed
-- Selected reference results are included as comments.
-- In SSMS: select one query and press F5 to run only that query.
-- =====================================================================

USE retail_sales_db;
GO

-- Q01: did every csv row reach the staging table?
SELECT COUNT(*) AS staging_rows FROM stg_online_retail;                       -- 541909

-- Q02: how many rows are exact copies of another row (removed in 02)?
SELECT (SELECT COUNT(*) FROM stg_online_retail) - COUNT(*) AS duplicate_rows
FROM (SELECT DISTINCT invoice_no, stock_code,
             NULLIF(LTRIM(RTRIM(description)), '') AS description,
             quantity, invoice_date, unit_price,
             NULLIF(LTRIM(RTRIM(customer_id)), '') AS customer_id,
             LTRIM(RTRIM(REPLACE(REPLACE(country, CHAR(13), ''), CHAR(10), ''))) AS country
      FROM stg_online_retail) AS unique_rows;                                  -- 5268

-- Q03: rows in order_items must be the staging rows minus the duplicates
SELECT (SELECT COUNT(*) FROM stg_online_retail) - (SELECT COUNT(*) FROM order_items) AS rows_removed;   -- 5268

-- Q04: missing values in the staging table
SELECT SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NULL THEN 1 ELSE 0 END) AS missing_customer_id,
       SUM(CASE WHEN NULLIF(LTRIM(RTRIM(description)), '') IS NULL THEN 1 ELSE 0 END) AS missing_description,
       SUM(CASE WHEN invoice_date IS NULL THEN 1 ELSE 0 END)                  AS missing_date,
       SUM(CASE WHEN unit_price IS NULL THEN 1 ELSE 0 END)                    AS missing_price
FROM stg_online_retail;                                                       -- 135080, 1454, 0, 0

-- Q05: the missing customer ids are guest checkouts, how much of the lines is that?
SELECT ROUND(100.0 * SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NULL THEN 1 ELSE 0 END) / COUNT(*), 1) AS guest_line_percentage
FROM stg_online_retail;                                                       -- 24.9

-- Q06: orders with no matching customer row (only the guests are allowed)
SELECT COUNT(*) AS orders_without_customer_row
FROM orders o LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE o.customer_id IS NOT NULL AND c.customer_id IS NULL;                    -- 0

-- Q07: order lines with no matching order or product (orphans)
SELECT SUM(CASE WHEN o.invoice_no IS NULL THEN 1 ELSE 0 END) AS lines_without_order,
       SUM(CASE WHEN p.stock_code IS NULL THEN 1 ELSE 0 END) AS lines_without_product
FROM order_items oi
LEFT JOIN orders   o ON o.invoice_no = oi.invoice_no
LEFT JOIN products p ON p.stock_code = oi.stock_code;                         -- 0, 0

-- Q08: period covered by the data
SELECT MIN(invoice_date) AS first_invoice, MAX(invoice_date) AS last_invoice FROM orders;
-- 2010-12-01 08:26:00 and 2011-12-09 12:50:00  (December 2011 is NOT a full month)

-- Q09: invoices by type
SELECT order_type, COUNT(*) AS invoices FROM orders GROUP BY order_type;      -- Sale 22061, Cancellation 3836, Adjustment 3

-- Q10: lines that are not normal sales (they are kept in the tables, but left out of the sales analysis)
SELECT 'cancellation lines (invoice starts with C)'              AS line_group, COUNT(*) AS line_count
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Cancellation'
UNION ALL
SELECT 'adjustment lines (invoice starts with A)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Adjustment'
UNION ALL
SELECT 'sale lines with zero price', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.unit_price = 0
UNION ALL
SELECT 'sale lines with negative quantity (stock write-offs)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.quantity < 0
UNION ALL
SELECT 'sale lines of non product codes (postage, fees, vouchers ...)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no JOIN products p ON p.stock_code = oi.stock_code
WHERE o.order_type = 'Sale' AND p.is_product = 0 AND oi.unit_price > 0 AND oi.quantity > 0;

-- Q11: which non product codes are the biggest ones?
SELECT TOP (8) p.stock_code, p.description, COUNT(*) AS line_count, ROUND(SUM(oi.line_total), 2) AS total_value
FROM order_items oi JOIN products p ON p.stock_code = oi.stock_code
WHERE p.is_product = 0
GROUP BY p.stock_code, p.description
ORDER BY line_count DESC;

-- Q12: the same invoice with lines of different times (the first time was used)
SELECT COUNT(*) AS invoices_with_more_than_one_time
FROM (SELECT invoice_no FROM stg_online_retail GROUP BY invoice_no HAVING COUNT(DISTINCT invoice_date) > 1) t;   -- 43

-- Q13: customers who appear with more than one country (the latest one was used)
SELECT COUNT(*) AS customers_with_two_countries
FROM (SELECT customer_id FROM stg_online_retail WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
      GROUP BY customer_id HAVING COUNT(DISTINCT LTRIM(RTRIM(REPLACE(REPLACE(country, CHAR(13), ''), CHAR(10), '')))) > 1) t;             -- 8

-- Q14: stock codes with more than one description (the most used one was kept)
SELECT COUNT(*) AS stock_codes_with_many_descriptions
FROM (SELECT stock_code FROM stg_online_retail GROUP BY stock_code
      HAVING COUNT(DISTINCT NULLIF(LTRIM(RTRIM(description)), '')) > 1) t;
-- Note: this count can differ with the database collation used for text comparisons.

-- Q15: price range of the real sales (after the 2 price typing errors are left out by the view)
SELECT MIN(oi.unit_price) AS min_price, MAX(oi.unit_price) AS max_price, ROUND(AVG(oi.unit_price), 2) AS avg_price
FROM order_items oi
INNER JOIN orders   o  ON o.invoice_no = oi.invoice_no
INNER JOIN products p  ON p.stock_code = oi.stock_code
LEFT JOIN  price_error_lines pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale' AND p.is_product = 1 AND oi.unit_price > 0 AND oi.quantity > 0 AND pe.item_id IS NULL;
-- see the result: the highest price is a real item (a kitchen cabinet), no silly prices are left

-- Q16: the price typing errors found by the rule of 02 (price more than 50 times the product average)
SELECT pe.item_id, oi.invoice_no, oi.stock_code, p.description, oi.quantity, oi.unit_price, pe.avg_price, pe.price_ratio, oi.line_total
FROM price_error_lines pe
INNER JOIN order_items oi ON oi.item_id = pe.item_id
INNER JOIN products    p  ON p.stock_code = oi.stock_code;                    -- 2 lines of invoices 556444 and 556446
GO
