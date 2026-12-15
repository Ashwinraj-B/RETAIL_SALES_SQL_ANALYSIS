-- Read-only row-count and date-range summary.
USE retail_sales_db;
GO
SET NOCOUNT ON;

-- Count rows in staging and reporting tables, including both kinds of stock code.
-- Compare these counts with the reference profile to spot incomplete loads.
SELECT 'stg_online_retail' AS table_name, COUNT_BIG(*) AS row_count FROM dbo.stg_online_retail
UNION ALL SELECT 'stg_unique', COUNT_BIG(*) FROM dbo.stg_unique
UNION ALL SELECT 'customers', COUNT_BIG(*) FROM dbo.customers
UNION ALL SELECT 'products', COUNT_BIG(*) FROM dbo.products
UNION ALL SELECT 'saleable_products', COUNT_BIG(*) FROM dbo.products WHERE is_product = 1
UNION ALL SELECT 'non_product_codes', COUNT_BIG(*) FROM dbo.products WHERE is_product = 0
UNION ALL SELECT 'orders', COUNT_BIG(*) FROM dbo.orders
UNION ALL SELECT 'order_items', COUNT_BIG(*) FROM dbo.order_items
UNION ALL SELECT 'price_error_lines', COUNT_BIG(*) FROM dbo.price_error_lines;

-- Show the earliest and latest invoice timestamps.
-- These boundaries help detect missing dates at either end of the import.
SELECT MIN(invoice_date) AS first_invoice_date, MAX(invoice_date) AS last_invoice_date
FROM dbo.orders;
GO
