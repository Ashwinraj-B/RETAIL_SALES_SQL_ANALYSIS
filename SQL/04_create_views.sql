-- ============================================================================
-- 04_create_views.sql
-- Purpose: centralize the business rules used by the analytical queries.
-- Currency: GBP (£). Amounts are line quantity multiplied by unit price.
--
-- v_sales_lines        = ordinary positive-quantity sales of merchandise.
-- v_cancellation_lines = merchandise lines on cancellation invoices.
-- v_net_lines          = sales plus cancellations (cancellation line totals
--                        are normally negative because source quantities are
--                        negative). Adjustment invoices are retained in the
--                        base tables but excluded from these three views.
-- ============================================================================

USE retail_sales_db;
GO
-- Required for persisted computed columns and consistent SQLCMD/SSMS behavior.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- Select positive merchandise sales and exclude flagged prices.
-- This gives gross sales reports a consistent starting point.
CREATE OR ALTER VIEW dbo.v_sales_lines
AS
SELECT
    oi.item_id, o.invoice_no, o.customer_id, o.invoice_date, o.country,
    oi.stock_code, p.description, oi.quantity, oi.unit_price, oi.line_total
FROM dbo.order_items AS oi
INNER JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
INNER JOIN dbo.products AS p ON p.stock_code = oi.stock_code
LEFT JOIN dbo.price_error_lines AS pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale'
  AND p.is_product = 1
  AND oi.quantity > 0
  AND oi.unit_price > 0
  AND pe.item_id IS NULL;
GO

-- Select merchandise cancellations with positive unit prices.
-- Keeping signed quantities lets cancellations reduce net sales.
CREATE OR ALTER VIEW dbo.v_cancellation_lines
AS
SELECT
    oi.item_id, o.invoice_no, o.customer_id, o.invoice_date, o.country,
    oi.stock_code, p.description, oi.quantity, oi.unit_price, oi.line_total
FROM dbo.order_items AS oi
INNER JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
INNER JOIN dbo.products AS p ON p.stock_code = oi.stock_code
WHERE o.order_type = 'Cancellation'
  AND p.is_product = 1
  AND oi.unit_price > 0;
GO

-- Combine sales and cancellations with UNION ALL and label each line.
-- This keeps repeated transactions and their signed values intact.
CREATE OR ALTER VIEW dbo.v_net_lines
AS
SELECT
    item_id, invoice_no, customer_id, invoice_date, country,
    stock_code, description, quantity, unit_price, line_total,
    CAST('Sale' AS VARCHAR(12)) AS line_type
FROM dbo.v_sales_lines
UNION ALL
SELECT
    item_id, invoice_no, customer_id, invoice_date, country,
    stock_code, description, quantity, unit_price, line_total,
    CAST('Cancellation' AS VARCHAR(12)) AS line_type
FROM dbo.v_cancellation_lines;
GO

-- Count lines and sum values in each reporting view.
-- Compare the results to check that sales plus cancellations equal net sales.
SELECT 'v_sales_lines' AS view_name, COUNT_BIG(*) AS line_count,
       CONVERT(DECIMAL(18,2), SUM(line_total)) AS value_total
FROM dbo.v_sales_lines
UNION ALL
SELECT 'v_cancellation_lines', COUNT_BIG(*), CONVERT(DECIMAL(18,2), SUM(line_total))
FROM dbo.v_cancellation_lines
UNION ALL
SELECT 'v_net_lines', COUNT_BIG(*), CONVERT(DECIMAL(18,2), SUM(line_total))
FROM dbo.v_net_lines
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
GO
