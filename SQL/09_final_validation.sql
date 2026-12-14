-- ============================================================================
-- 09_final_validation.sql
-- Run after scripts 01-08. Read-only; does not modify the project data.
-- ============================================================================
USE retail_sales_db;
GO
SET NOCOUNT ON;

PRINT '1. Database and execution context';
SELECT DB_NAME() AS database_name, @@SERVERNAME AS server_name,
       SYSTEM_USER AS executing_login, SYSDATETIME() AS checked_at;

PRINT '2. Table row counts';
SELECT t.name AS table_name, SUM(p.rows) AS row_count
FROM sys.tables AS t
INNER JOIN sys.partitions AS p
    ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID(N'dbo')
GROUP BY t.name
ORDER BY t.name;

PRINT '3. Analytical views';
SELECT TABLE_SCHEMA, TABLE_NAME
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'dbo'
ORDER BY TABLE_NAME;

PRINT '4. Referential integrity checks (all should be zero)';
SELECT
    (SELECT COUNT_BIG(*) FROM dbo.order_items AS oi
     LEFT JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
     WHERE o.invoice_no IS NULL) AS lines_without_order,
    (SELECT COUNT_BIG(*) FROM dbo.order_items AS oi
     LEFT JOIN dbo.products AS p ON p.stock_code = oi.stock_code
     WHERE p.stock_code IS NULL) AS lines_without_product,
    (SELECT COUNT_BIG(*) FROM dbo.orders AS o
     LEFT JOIN dbo.customers AS c ON c.customer_id = o.customer_id
     WHERE o.customer_id IS NOT NULL AND c.customer_id IS NULL) AS orders_without_customer;

PRINT '5. Required-field checks in typed staging (all should be zero)';
SELECT
    SUM(CASE WHEN invoice_no IS NULL THEN 1 ELSE 0 END) AS null_invoice_no,
    SUM(CASE WHEN stock_code IS NULL THEN 1 ELSE 0 END) AS null_stock_code,
    SUM(CASE WHEN quantity IS NULL THEN 1 ELSE 0 END) AS null_quantity,
    SUM(CASE WHEN invoice_date IS NULL THEN 1 ELSE 0 END) AS null_invoice_date,
    SUM(CASE WHEN unit_price IS NULL THEN 1 ELSE 0 END) AS null_unit_price,
    SUM(CASE WHEN country IS NULL THEN 1 ELSE 0 END) AS null_country
FROM dbo.stg_unique;

PRINT '6. Sales/cancellation/net reconciliation';
SELECT
    CONVERT(DECIMAL(18,2), (SELECT SUM(line_total) FROM dbo.v_sales_lines)) AS gross_sales,
    CONVERT(DECIMAL(18,2), (SELECT SUM(line_total) FROM dbo.v_cancellation_lines)) AS cancellation_value,
    CONVERT(DECIMAL(18,2), (SELECT SUM(line_total) FROM dbo.v_net_lines)) AS net_sales,
    CONVERT(DECIMAL(18,2),
        (SELECT SUM(line_total) FROM dbo.v_sales_lines)
      + (SELECT SUM(line_total) FROM dbo.v_cancellation_lines)
      - (SELECT SUM(line_total) FROM dbo.v_net_lines)) AS reconciliation_difference;

PRINT '7. Invoice type distribution';
SELECT order_type, COUNT_BIG(*) AS invoice_count
FROM dbo.orders
GROUP BY order_type
ORDER BY order_type;

PRINT '8. Top 10 countries by net sales';
SELECT TOP (10) country,
       COUNT(DISTINCT invoice_no) AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       CONVERT(DECIMAL(18,2), SUM(line_total)) AS net_sales
FROM dbo.v_net_lines
GROUP BY country
ORDER BY net_sales DESC, country;

PRINT '9. Dataset coverage';
SELECT MIN(invoice_date) AS first_invoice_date,
       MAX(invoice_date) AS last_invoice_date,
       COUNT(DISTINCT country) AS country_count
FROM dbo.orders;
GO
