-- Import diagnostics. Run after a failed or incomplete script 02 execution.
USE retail_sales_db;
GO
SET NOCOUNT ON;

SELECT DB_NAME() AS current_database;

SELECT 'stg_online_retail' AS table_name, COUNT_BIG(*) AS row_count
FROM dbo.stg_online_retail
UNION ALL
SELECT 'stg_unique', COUNT_BIG(*)
FROM dbo.stg_unique;

-- Rows with values that will fail raw/typed-stage validation in script 02.
-- If script 02 failed before committing the typed stage, stg_unique may still
-- contain the last previously successful typed load; raw-stage checks remain current.
SELECT TOP (100)
    invoice_no, stock_code, quantity, invoice_date, unit_price, customer_id, country,
    CASE WHEN NULLIF(LTRIM(RTRIM(invoice_no)), '') IS NULL THEN 1 ELSE 0 END AS invalid_invoice_no,
    CASE WHEN NULLIF(LTRIM(RTRIM(stock_code)), '') IS NULL THEN 1 ELSE 0 END AS invalid_stock_code,
    CASE WHEN TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(quantity)), '')) IS NULL THEN 1 ELSE 0 END AS invalid_quantity,
    CASE WHEN TRY_CONVERT(DATETIME2(0), LTRIM(RTRIM(invoice_date)), 120) IS NULL THEN 1 ELSE 0 END AS invalid_invoice_date,
    CASE WHEN TRY_CONVERT(DECIMAL(10,2), NULLIF(LTRIM(RTRIM(unit_price)), '')) IS NULL THEN 1 ELSE 0 END AS invalid_unit_price,
    CASE WHEN NULLIF(LTRIM(RTRIM(country)), '') IS NULL THEN 1 ELSE 0 END AS invalid_country,
    CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
              AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL THEN 1 ELSE 0 END AS invalid_customer_id
FROM dbo.stg_online_retail
WHERE NULLIF(LTRIM(RTRIM(invoice_no)), '') IS NULL
   OR NULLIF(LTRIM(RTRIM(stock_code)), '') IS NULL
   OR TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(quantity)), '')) IS NULL
   OR TRY_CONVERT(DATETIME2(0), LTRIM(RTRIM(invoice_date)), 120) IS NULL
   OR TRY_CONVERT(DECIMAL(10,2), NULLIF(LTRIM(RTRIM(unit_price)), '')) IS NULL
   OR NULLIF(LTRIM(RTRIM(country)), '') IS NULL
   OR (NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
       AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL);

-- Invoice attributes that must be consistent before dbo.orders is populated.
SELECT invoice_no,
       COUNT(DISTINCT customer_id) AS distinct_customer_ids,
       COUNT(DISTINCT country) AS distinct_countries
FROM dbo.stg_unique
GROUP BY invoice_no
HAVING COUNT(DISTINCT customer_id) > 1
    OR (COUNT(customer_id) > 0 AND COUNT(customer_id) < COUNT_BIG(*))
    OR COUNT(DISTINCT country) > 1;
GO
