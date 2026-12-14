-- ============================================================================
-- 02_import_and_clean_data.sql
-- Purpose : Import the supplied CSV, normalize/deduplicate it, and populate
--           customers, products, orders, order_items and price_error_lines.
--
-- BEFORE RUNNING:
--   1. Copy DATA/online_retail.csv to C:\SQLData\online_retail.csv, OR edit
--      @csv_path below to the file's full path as seen by the SQL Server host.
--   2. Grant file read access to the effective SQL Server-side identity. SQL
--      authentication uses the Database Engine process account; Windows
--      authentication uses the Windows security context (delegation may apply).
--
-- RE-RUN BEHAVIOUR: raw and typed staging are refreshed in separate
--   transactions so the latest source can be inspected after validation fails.
--   The relational tables are rebuilt in one transaction; if that rebuild
--   fails, the previous complete dimensional/fact dataset is preserved.
-- ============================================================================

USE retail_sales_db;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @csv_path NVARCHAR(4000) = N'C:\SQLData\online_retail.csv'; -- EDIT IF NEEDED
DECLARE @bulk_sql NVARCHAR(MAX);
DECLARE @raw_count BIGINT;
DECLARE @unique_count BIGINT;

IF NULLIF(LTRIM(RTRIM(@csv_path)), N'') IS NULL
    THROW 50001, 'Set @csv_path to the full CSV path before running this script.', 1;

BEGIN TRY
    PRINT '1/8 - Importing CSV into dbo.stg_online_retail...';
    BEGIN TRANSACTION;
    TRUNCATE TABLE dbo.stg_online_retail;

    -- FORMAT = CSV handles quoted fields containing commas and escaped quotes.
    -- The dynamic statement is required because BULK INSERT does not accept a
    -- local T-SQL variable directly as its file path.
    SET @bulk_sql =
        N'BULK INSERT dbo.stg_online_retail FROM ' + N'''' +
        REPLACE(@csv_path, N'''', N'''''') + N'''' +
        N' WITH (
            FORMAT = ''CSV'',
            FIRSTROW = 2,
            FIELDQUOTE = ''"'',
            CODEPAGE = ''65001'',
            ROWTERMINATOR = ''0x0a'',
            TABLOCK,
            KEEPNULLS
        );';

    EXEC sys.sp_executesql @bulk_sql;

    SELECT @raw_count = COUNT_BIG(*)
    FROM dbo.stg_online_retail;

    IF @raw_count = 0
        THROW 50002, 'The CSV import returned zero rows. Check the file path and SQL Server service permissions.', 1;

    PRINT CONCAT('   Raw CSV rows loaded: ', @raw_count);

    COMMIT TRANSACTION; -- keep the imported source available for diagnostics

    -- Blank CustomerID values are valid guest transactions. A nonblank value
    -- that cannot be converted to INT is a source-data error and must not be
    -- silently reclassified as a guest checkout.
    IF EXISTS
    (
        SELECT 1
        FROM dbo.stg_online_retail
        WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
          AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL
    )
    BEGIN
        SELECT COUNT_BIG(*) AS invalid_customer_id_rows
        FROM dbo.stg_online_retail
        WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
          AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL;

        THROW 50005, 'A nonblank CustomerID could not be converted to INT. Review dbo.stg_online_retail before loading.', 1;
    END;

    PRINT '2/8 - Normalizing and removing exact duplicate transaction rows...';

    BEGIN TRANSACTION;
    TRUNCATE TABLE dbo.stg_unique;

    INSERT INTO dbo.stg_unique
    (
        invoice_no, stock_code, description, quantity,
        invoice_date, unit_price, customer_id, country
    )
    SELECT DISTINCT
        NULLIF(LTRIM(RTRIM(invoice_no)), '') AS invoice_no,
        NULLIF(LTRIM(RTRIM(stock_code)), '') AS stock_code,
        NULLIF(LTRIM(RTRIM(description)), '') AS description,
        TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(quantity)), '')) AS quantity,
        TRY_CONVERT(DATETIME2(0), LTRIM(RTRIM(invoice_date)), 120) AS invoice_date,
        TRY_CONVERT(DECIMAL(10,2), NULLIF(LTRIM(RTRIM(unit_price)), '')) AS unit_price,
        TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(customer_id)), '')) AS customer_id,
        NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(country, CHAR(13), ''), CHAR(10), ''))), '') AS country
    FROM dbo.stg_online_retail;

    SELECT @unique_count = COUNT_BIG(*)
    FROM dbo.stg_unique;

    COMMIT TRANSACTION; -- keep typed staging available when validations fail

    PRINT CONCAT('   Unique normalized rows: ', @unique_count);
    PRINT CONCAT('   Duplicate/normalized rows removed: ', @raw_count - @unique_count);
    PRINT '3/8 - Validating required fields and data conversions...';

    IF EXISTS
    (
        SELECT 1
        FROM dbo.stg_unique
        WHERE invoice_no IS NULL
           OR stock_code IS NULL
           OR quantity IS NULL
           OR invoice_date IS NULL
           OR unit_price IS NULL
           OR country IS NULL
    )
    BEGIN
        SELECT
            COUNT_BIG(*) AS invalid_rows,
            SUM(CASE WHEN invoice_no IS NULL THEN 1 ELSE 0 END) AS missing_invoice_no,
            SUM(CASE WHEN stock_code IS NULL THEN 1 ELSE 0 END) AS missing_stock_code,
            SUM(CASE WHEN quantity IS NULL THEN 1 ELSE 0 END) AS invalid_quantity,
            SUM(CASE WHEN invoice_date IS NULL THEN 1 ELSE 0 END) AS invalid_invoice_date,
            SUM(CASE WHEN unit_price IS NULL THEN 1 ELSE 0 END) AS invalid_unit_price,
            SUM(CASE WHEN country IS NULL THEN 1 ELSE 0 END) AS missing_country
        FROM dbo.stg_unique
        WHERE invoice_no IS NULL
           OR stock_code IS NULL
           OR quantity IS NULL
           OR invoice_date IS NULL
           OR unit_price IS NULL
           OR country IS NULL;

        THROW 50003, 'Required source values could not be converted. Review dbo.stg_online_retail and the invalid-row summary.', 1;
    END;

    -- Every line on an invoice should identify the same customer and country.
    -- Reject inconsistent invoice attributes rather than silently selecting
    -- MAX(customer_id) or MAX(country) while building dbo.orders.
    IF EXISTS
    (
        SELECT invoice_no
        FROM dbo.stg_unique
        GROUP BY invoice_no
        HAVING COUNT(DISTINCT customer_id) > 1
            OR (COUNT(customer_id) > 0 AND COUNT(customer_id) < COUNT_BIG(*))
            OR COUNT(DISTINCT country) > 1
    )
    BEGIN
        SELECT COUNT_BIG(*) AS invoices_with_inconsistent_customer_or_country
        FROM
        (
            SELECT invoice_no
            FROM dbo.stg_unique
            GROUP BY invoice_no
            HAVING COUNT(DISTINCT customer_id) > 1
                OR (COUNT(customer_id) > 0 AND COUNT(customer_id) < COUNT_BIG(*))
                OR COUNT(DISTINCT country) > 1
        ) AS inconsistent_invoices;

        THROW 50006, 'At least one invoice contains inconsistent customer or country values. Review dbo.stg_unique before loading.', 1;
    END;

    PRINT '4/8 - Rebuilding the relational tables...';

    BEGIN TRANSACTION;

    -- Delete in foreign-key dependency order. Raw and typed staging are retained.
    DELETE FROM dbo.price_error_lines;
    DELETE FROM dbo.order_items;
    DELETE FROM dbo.orders;
    DELETE FROM dbo.products;
    DELETE FROM dbo.customers;

    PRINT '5/8 - Loading customers and products...';

    -- Keep the most recently observed country for each registered customer.
    -- Guest checkouts (NULL CustomerID) remain on orders but not in customers.
    ;WITH ranked_customers AS
    (
        SELECT
            customer_id,
            country,
            ROW_NUMBER() OVER
            (
                PARTITION BY customer_id
                ORDER BY invoice_date DESC, invoice_no DESC, country ASC
            ) AS row_num
        FROM dbo.stg_unique
        WHERE customer_id IS NOT NULL
    )
    INSERT INTO dbo.customers (customer_id, country)
    SELECT customer_id, country
    FROM ranked_customers
    WHERE row_num = 1;

    -- The first five stock-code characters determine the merchandise flag.
    -- Non-merchandise codes remain in products for traceability and joins.
    ;WITH description_frequency AS
    (
        SELECT
            stock_code,
            description,
            ROW_NUMBER() OVER
            (
                PARTITION BY stock_code
                ORDER BY COUNT_BIG(*) DESC, description ASC
            ) AS row_num
        FROM dbo.stg_unique
        WHERE description IS NOT NULL
        GROUP BY stock_code, description
    )
    INSERT INTO dbo.products (stock_code, description, is_product)
    SELECT
        s.stock_code,
        d.description,
        CASE
            WHEN s.stock_code LIKE '[0-9][0-9][0-9][0-9][0-9]%' THEN CONVERT(BIT, 1)
            ELSE CONVERT(BIT, 0)
        END
    FROM (SELECT DISTINCT stock_code FROM dbo.stg_unique) AS s
    LEFT JOIN description_frequency AS d
        ON d.stock_code = s.stock_code
       AND d.row_num = 1;

    PRINT '6/8 - Loading orders and order lines...';

    INSERT INTO dbo.orders
    (
        invoice_no, customer_id, invoice_date, country, order_type
    )
    SELECT
        invoice_no,
        MAX(customer_id) AS customer_id,
        MIN(invoice_date) AS invoice_date,
        MAX(country) AS country,
        CASE
            WHEN invoice_no LIKE 'C%' THEN 'Cancellation'
            WHEN invoice_no LIKE 'A%' THEN 'Adjustment'
            ELSE 'Sale'
        END AS order_type
    FROM dbo.stg_unique
    GROUP BY invoice_no;

    INSERT INTO dbo.order_items
    (
        invoice_no, stock_code, quantity, unit_price
    )
    SELECT invoice_no, stock_code, quantity, unit_price
    FROM dbo.stg_unique;

    PRINT '7/8 - Flagging unusually high product prices for review...';

    -- This is a review heuristic, not an automatic correction. Source values
    -- remain in order_items; flagged positive sale lines are excluded in views.
    ;WITH product_average AS
    (
        SELECT stock_code, AVG(unit_price) AS avg_price
        FROM dbo.order_items
        WHERE unit_price > 0 AND quantity > 0
        GROUP BY stock_code
        HAVING COUNT_BIG(*) >= 5
    )
    INSERT INTO dbo.price_error_lines (item_id, avg_price, price_ratio)
    SELECT
        oi.item_id,
        CONVERT(DECIMAL(10,2), ROUND(pa.avg_price, 2)),
        CONVERT(DECIMAL(10,1), ROUND(oi.unit_price / NULLIF(pa.avg_price, 0), 1))
    FROM dbo.order_items AS oi
    INNER JOIN dbo.products AS p
        ON p.stock_code = oi.stock_code
       AND p.is_product = 1
    INNER JOIN product_average AS pa
        ON pa.stock_code = oi.stock_code
    WHERE oi.quantity > 0
      AND oi.unit_price > 50 * pa.avg_price;

    PRINT '8/8 - Validating referential integrity before commit...';

    IF EXISTS
    (
        SELECT 1
        FROM dbo.order_items AS oi
        LEFT JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
        LEFT JOIN dbo.products AS p ON p.stock_code = oi.stock_code
        WHERE o.invoice_no IS NULL OR p.stock_code IS NULL
    )
        THROW 50007, 'Referential integrity validation failed. The relational rebuild has been rolled back.', 1;

    COMMIT TRANSACTION;
    PRINT 'Data import and transformation completed successfully.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
    PRINT CONCAT('Data load failed: ', @error_message);
    THROW;
END CATCH;
GO

-- Load summary. Reference values are documented in README.md.
SELECT 'stg_online_retail' AS table_name, COUNT_BIG(*) AS row_count FROM dbo.stg_online_retail
UNION ALL SELECT 'stg_unique', COUNT_BIG(*) FROM dbo.stg_unique
UNION ALL SELECT 'customers', COUNT_BIG(*) FROM dbo.customers
UNION ALL SELECT 'products', COUNT_BIG(*) FROM dbo.products
UNION ALL SELECT 'saleable_products', COUNT_BIG(*) FROM dbo.products WHERE is_product = 1
UNION ALL SELECT 'non_product_codes', COUNT_BIG(*) FROM dbo.products WHERE is_product = 0
UNION ALL SELECT 'orders', COUNT_BIG(*) FROM dbo.orders
UNION ALL SELECT 'order_items', COUNT_BIG(*) FROM dbo.order_items
UNION ALL SELECT 'price_error_lines', COUNT_BIG(*) FROM dbo.price_error_lines;
GO
