-- Read-only acceptance checks. Run after scripts 01-08.
USE retail_sales_db;
GO
SET NOCOUNT ON;

-- Only disable the supplied-file checks when intentionally using another dataset.
DECLARE @check_reference BIT = 1;

PRINT '1. Database and execution context';
-- Show the server, database, login and validation time.
-- These details identify which environment produced the results.
SELECT DB_NAME() AS database_name, @@SERVERNAME AS server_name,
       SYSTEM_USER AS executing_login, SYSDATETIME() AS checked_at;

PRINT '2. Exact row counts';
DECLARE @counts TABLE (table_name SYSNAME, row_count BIGINT, reference_count BIGINT);

-- Collect exact row counts alongside the expected CSV counts.
-- Keeping them together makes each comparison repeatable.
INSERT INTO @counts
SELECT 'stg_online_retail', COUNT_BIG(*), 541909 FROM dbo.stg_online_retail
UNION ALL SELECT 'stg_unique', COUNT_BIG(*), 536641 FROM dbo.stg_unique
UNION ALL SELECT 'customers', COUNT_BIG(*), 4372 FROM dbo.customers
UNION ALL SELECT 'products', COUNT_BIG(*), 4070 FROM dbo.products
UNION ALL SELECT 'merchandise_codes', COUNT_BIG(*), 4037 FROM dbo.products WHERE is_product = 1
UNION ALL SELECT 'orders', COUNT_BIG(*), 25900 FROM dbo.orders
UNION ALL SELECT 'order_items', COUNT_BIG(*), 536641 FROM dbo.order_items
UNION ALL SELECT 'price_error_lines', COUNT_BIG(*), 2 FROM dbo.price_error_lines;

-- Display actual and expected counts side by side.
-- This makes it easy to locate a mismatch.
SELECT table_name, row_count, reference_count FROM @counts ORDER BY table_name;

-- Reject empty staging or inconsistent transaction counts.
-- These checks catch missing lines even when the reference check is off.
IF (SELECT row_count FROM @counts WHERE table_name = 'stg_unique') = 0
   OR (SELECT row_count FROM @counts WHERE table_name = 'stg_unique')
      <> (SELECT row_count FROM @counts WHERE table_name = 'order_items')
   OR (SELECT row_count FROM @counts WHERE table_name = 'stg_online_retail')
      < (SELECT row_count FROM @counts WHERE table_name = 'stg_unique')
    THROW 50100, 'Staging is empty or inconsistent with the loaded transaction lines.', 1;

PRINT '3. Analytical views';
-- List the three reporting views found in the database.
-- Missing views would prevent sales reconciliation.
SELECT TABLE_SCHEMA, TABLE_NAME FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'dbo' AND TABLE_NAME IN ('v_sales_lines','v_cancellation_lines','v_net_lines')
ORDER BY TABLE_NAME;

PRINT '4. Referential integrity';
DECLARE @missing_orders BIGINT, @missing_products BIGINT, @missing_customers BIGINT;

-- Count item lines missing a matching invoice or product.
-- These counts reveal which joins could lose transactions.
SELECT @missing_orders = COUNT_BIG(CASE WHEN o.invoice_no IS NULL THEN 1 END),
       @missing_products = COUNT_BIG(CASE WHEN p.stock_code IS NULL THEN 1 END)
FROM dbo.order_items AS oi
LEFT JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
LEFT JOIN dbo.products AS p ON p.stock_code = oi.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Count orders with a customer ID missing from the customer table.
-- Ignoring blank IDs keeps valid guest orders out of the error count.
SELECT @missing_customers = COUNT_BIG(*)
FROM dbo.orders AS o LEFT JOIN dbo.customers AS c ON c.customer_id = o.customer_id
WHERE o.customer_id IS NOT NULL AND c.customer_id IS NULL;

-- Show the missing order, product and customer counts together.
-- Each count identifies a relationship that may need repair.
SELECT @missing_orders AS lines_without_order, @missing_products AS lines_without_product,
       @missing_customers AS orders_without_customer;

-- Stop validation if any references are missing.
-- Broken relationships can distort totals in joined reports.
IF @missing_orders + @missing_products + @missing_customers > 0
    THROW 50101, 'An order or transaction line has a missing reference.', 1;

PRINT '5. Required fields in typed staging';
DECLARE @invalid BIGINT;

-- Count cleaned lines with any missing required field.
-- This catches incomplete records before verifying revenue.
SELECT @invalid = COUNT_BIG(*) FROM dbo.stg_unique
WHERE invoice_no IS NULL OR stock_code IS NULL OR quantity IS NULL
   OR invoice_date IS NULL OR unit_price IS NULL OR country IS NULL;

-- Show how many cleaned lines failed the required-field check.
-- A zero count confirms every required field is present.
SELECT @invalid AS invalid_staging_rows;

-- Raise an error if any required field is missing.
-- This prevents incomplete data from passing validation.
IF @invalid > 0
    THROW 50102, 'Missing required values in staging. Run the import diagnostics.', 1;

PRINT '6. Sales, cancellations and net sales';
-- Narrow SUM results before arithmetic to keep both decimal places in SQL Server.
DECLARE @gross DECIMAL(19,2), @cancel DECIMAL(19,2), @net DECIMAL(19,2),
        @sales_count BIGINT, @cancel_count BIGINT, @net_count BIGINT;

-- Sum gross sales and count qualifying sale lines.
-- These values establish the baseline before cancellations.
SELECT @gross = COALESCE(SUM(line_total),0), @sales_count = COUNT_BIG(*)
FROM dbo.v_sales_lines OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Sum signed cancellation values and count cancelled lines.
-- These figures explain the difference between gross and net sales.
SELECT @cancel = COALESCE(SUM(line_total),0), @cancel_count = COUNT_BIG(*)
FROM dbo.v_cancellation_lines OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Sum the net view and count its lines.
-- Both measures can then be checked against the two source views.
SELECT @net = COALESCE(SUM(line_total),0), @net_count = COUNT_BIG(*)
FROM dbo.v_net_lines OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Display all three totals, line counts and the reconciliation difference.
-- A nonzero difference signals a mismatch in sales values.
SELECT @gross AS gross_sales, @cancel AS cancellation_value, @net AS net_sales,
       @gross + @cancel - @net AS reconciliation_difference,
       @sales_count AS sales_lines, @cancel_count AS cancellation_lines, @net_count AS net_lines;

-- Reject a mismatch in either total value or line count.
-- Checking both catches missing lines even when their values cancel out.
IF @gross + @cancel <> @net OR @sales_count + @cancel_count <> @net_count
    THROW 50103, 'Net sales or line counts do not reconcile.', 1;

PRINT '7. Invoice type distribution';
-- Count invoices for each transaction type.
-- This helps check how the import classified sales, cancellations and adjustments.
SELECT order_type, COUNT_BIG(*) AS invoice_count
FROM dbo.orders GROUP BY order_type ORDER BY order_type;

PRINT '8. Top 10 countries by net sales';
-- Rank the ten highest net sales markets with invoice and customer counts.
-- These figures provide a cross-check against the country report.
SELECT TOP (10) country,
       COUNT(DISTINCT CASE WHEN line_type = 'Sale' THEN invoice_no END) AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       CONVERT(DECIMAL(18,2), SUM(line_total)) AS net_sales
FROM dbo.v_net_lines
GROUP BY country
ORDER BY net_sales DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

PRINT '9. Dataset coverage';
DECLARE @first DATETIME2(0), @last DATETIME2(0), @countries INT;

-- Find the first and last invoice times and count distinct countries.
-- These measures help detect gaps in date or market coverage.
SELECT @first = MIN(invoice_date), @last = MAX(invoice_date), @countries = COUNT(DISTINCT country)
FROM dbo.orders OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

-- Display the date range and country count.
-- Compare them with the source profile to check coverage.
SELECT @first AS first_invoice_date, @last AS last_invoice_date, @countries AS country_count;

-- Compare counts, amounts and coverage with the supplied CSV when enabled.
-- This catches incorrect results even when the views agree with each other.
IF @check_reference = 1 AND (
       EXISTS (SELECT 1 FROM @counts WHERE row_count <> reference_count)
       OR @sales_count <> 522502 OR @cancel_count <> 8668
       OR @gross <> 10207201.37 OR @cancel <> -475901.16 OR @net <> 9731300.21
       OR @countries <> 38 OR @first <> '2010-12-01T08:26:00' OR @last <> '2011-12-09T12:50:00'
   )
    THROW 50104, 'Results differ from the supplied CSV. Check the source, schema and view rules.', 1;
PRINT 'PASS - all enabled validation checks succeeded.';
GO
