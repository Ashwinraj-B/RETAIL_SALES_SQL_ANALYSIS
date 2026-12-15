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
-- Required for persisted computed columns and consistent SQLCMD/SSMS behavior.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

-- Set the CSV path as seen by SQL Server.
-- The database engine needs this location to read the source file.
DECLARE @csv_path NVARCHAR(4000) = N'C:\SQLData\online_retail.csv'; -- EDIT IF NEEDED
DECLARE @bulk_sql NVARCHAR(MAX);
DECLARE @raw_count BIGINT;
DECLARE @unique_count BIGINT;

-- Check that all stock codes use the required case-sensitive collation.
-- A case-insensitive comparison would merge 112 codes in this CSV.
IF EXISTS (
    SELECT 1 FROM sys.columns
    WHERE name = 'stock_code'
      AND object_id IN (OBJECT_ID('dbo.stg_online_retail'), OBJECT_ID('dbo.stg_unique'),
                        OBJECT_ID('dbo.products'), OBJECT_ID('dbo.order_items'))
      AND collation_name <> 'Latin1_General_100_BIN2'
)
    THROW 50009, 'Legacy stock_code collation. Use the case-sensitive schema in script 01. See docs/SETUP_GUIDE.md.', 1;

-- Reject an empty CSV path.
-- This catches configuration errors before staging changes.
IF NULLIF(LTRIM(RTRIM(@csv_path)), N'') IS NULL
    THROW 50001, 'Set @csv_path to the full CSV path before running this script.', 1;

BEGIN TRY
    PRINT '1/8 - Importing CSV into dbo.stg_online_retail...';
    BEGIN TRANSACTION;
    -- Clear the previous raw rows inside the import transaction.
    -- This prevents repeated loads from appending the same CSV twice.
    TRUNCATE TABLE dbo.stg_online_retail;

    -- Build the CSV import statement with an escaped file path.
    -- BULK INSERT needs a literal path and must handle quoted commas.
    SET @bulk_sql =
        N'BULK INSERT dbo.stg_online_retail FROM ' + N'''' +
        REPLACE(@csv_path, N'''', N'''''') + N'''' +
        N' WITH (
            FORMAT = ''CSV'',
            FIRSTROW = 2,
            FIELDQUOTE = ''"'',
            CODEPAGE = ''65001'',
            ROWTERMINATOR = ''0x0a'',
            MAXERRORS = 0,
            TABLOCK,
            KEEPNULLS
        );';

    -- Run the bulk import after skipping the header.
    -- Raw staging preserves the source fields for validation.
    EXEC sys.sp_executesql @bulk_sql;

    -- Count all records in raw staging.
    -- This gives the starting count for measuring duplicate removal.
    SELECT @raw_count = COUNT_BIG(*)
    FROM dbo.stg_online_retail;

    -- Stop the load if raw staging is empty.
    -- This protects the existing dataset from an empty replacement.
    IF @raw_count = 0
        THROW 50002, 'The CSV import returned zero rows. Check the file path and SQL Server service permissions.', 1;

    PRINT CONCAT('   Raw CSV rows loaded: ', @raw_count);

    COMMIT TRANSACTION; -- keep the imported source available for diagnostics

    -- Check whether any nonblank customer ID fails integer conversion.
    -- Invalid IDs would otherwise look like guest purchases.
    IF EXISTS
    (
        SELECT 1
        FROM dbo.stg_online_retail
        WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
          AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL
    )
    BEGIN
        -- Count raw lines with invalid customer IDs.
        -- This shows the scale of the problem before the import stops.
        SELECT COUNT_BIG(*) AS invalid_customer_id_rows
        FROM dbo.stg_online_retail
        WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
          AND TRY_CONVERT(INT, LTRIM(RTRIM(customer_id))) IS NULL;

        THROW 50005, 'A nonblank CustomerID could not be converted to INT. Review dbo.stg_online_retail before loading.', 1;
    END;

    PRINT '2/8 - Normalizing and removing exact duplicate transaction rows...';

    BEGIN TRANSACTION;
    -- Clear the previous typed rows.
    -- This keeps the new cleaned data separate from earlier imports.
    TRUNCATE TABLE dbo.stg_unique;

    -- Trim fields, convert data types and select distinct transaction lines.
    -- Cleaning before comparison catches duplicates that differ only in formatting.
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
        TRY_CONVERT(DATETIME2(0), NULLIF(LTRIM(RTRIM(invoice_date)), ''), 120) AS invoice_date,
        TRY_CONVERT(DECIMAL(10,2), NULLIF(LTRIM(RTRIM(unit_price)), '')) AS unit_price,
        TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(customer_id)), '')) AS customer_id,
        NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(country, CHAR(13), ''), CHAR(10), ''))), '') AS country
    FROM dbo.stg_online_retail
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Count the cleaned lines after duplicate removal.
    -- This establishes how many order items the rebuild should produce.
    SELECT @unique_count = COUNT_BIG(*)
    FROM dbo.stg_unique;

    COMMIT TRANSACTION; -- keep typed staging available when validations fail

    PRINT CONCAT('   Unique normalized rows: ', @unique_count);
    PRINT CONCAT('   Duplicate/normalized rows removed: ', @raw_count - @unique_count);
    PRINT '3/8 - Validating required fields and data conversions...';

    -- Check the six required fields for missing values after conversion.
    -- Incomplete lines would make invoice and sales totals unreliable.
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
        -- Count invalid lines and group the errors by field.
        -- These totals help locate the source columns that need correction.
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
    DECLARE @bad_invoices BIGINT;

    -- Count invoices with conflicting customer IDs or countries.
    -- A single order record cannot represent conflicting invoice details.
    SELECT @bad_invoices = COUNT_BIG(*)
    FROM
    (
        SELECT invoice_no
        FROM dbo.stg_unique
        GROUP BY invoice_no
        HAVING COUNT(DISTINCT customer_id) > 1
            OR (COUNT(customer_id) > 0 AND COUNT(customer_id) < COUNT_BIG(*))
            OR COUNT(DISTINCT country) > 1
    ) AS inconsistent_invoices
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Stop the rebuild if any invoice has conflicting details.
    -- This prevents the load from choosing an arbitrary buyer or country.
    IF @bad_invoices > 0
    BEGIN
        -- Display the number of affected invoices.
        -- This helps estimate how many invoices need investigation.
        SELECT @bad_invoices AS invoices_with_inconsistent_customer_or_country;
        THROW 50006, 'At least one invoice contains inconsistent customer or country values. Review dbo.stg_unique before loading.', 1;
    END;

    PRINT '4/8 - Rebuilding the relational tables...';

    BEGIN TRANSACTION;

    -- Remove price flags from the previous load.
    -- Their item references must be cleared before deleting order lines.
    DELETE FROM dbo.price_error_lines;

    -- Remove the old order lines.
    -- This frees their parent invoices and products for replacement.
    DELETE FROM dbo.order_items OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Clear the old invoice records.
    -- This removes their references to customers before the customer reload.
    DELETE FROM dbo.orders;

    -- Clear the previous product list.
    -- The new load can then rebuild descriptions from current transactions.
    DELETE FROM dbo.products;

    -- Remove the previous customer records.
    -- This keeps customers absent from the new source out of the refreshed totals.
    DELETE FROM dbo.customers;

    PRINT '5/8 - Loading customers and products...';

    -- Rank each registered customer's transactions and keep the latest country.
    -- This gives each customer one country for customer-level reports.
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
    WHERE row_num = 1
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Choose the most frequent nonblank description and flag codes starting with five digits.
    -- This gives each stock code one reporting name and a merchandise classification.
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
       AND d.row_num = 1
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    PRINT '6/8 - Loading orders and order lines...';

    -- Group lines by invoice and assign the earliest time and invoice type.
    -- This gives each invoice one date and distinguishes sales from reversals.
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
    GROUP BY invoice_no
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Copy each cleaned line into order items with its original quantity sign.
    -- Negative quantities must reduce the value of cancelled purchases.
    INSERT INTO dbo.order_items
    (
        invoice_no, stock_code, quantity, unit_price
    )
    SELECT invoice_no, stock_code, quantity, unit_price
    FROM dbo.stg_unique
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    PRINT '7/8 - Flagging unusually high product prices for review...';

    -- Flag merchandise prices above 50 times the average across at least five positive purchases.
    -- This isolates unusual prices for review without changing the transactions.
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
      AND oi.unit_price > 50 * pa.avg_price
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    PRINT '8/8 - Validating referential integrity before commit...';

    -- Compare the inserted item count with the cleaned line count.
    -- A mismatch stops the transaction before incomplete data is saved.
    IF (SELECT COUNT_BIG(*) FROM dbo.order_items) <> @unique_count
        THROW 50008, 'Order item count does not match typed staging.', 1;

    DECLARE @orphan_count BIGINT;

    -- Count items without a matching order or product.
    -- These missing links could hide transactions in joined reports.
    SELECT @orphan_count = COUNT_BIG(*)
    FROM dbo.order_items AS oi
    LEFT JOIN dbo.orders AS o ON o.invoice_no = oi.invoice_no
    LEFT JOIN dbo.products AS p ON p.stock_code = oi.stock_code
    WHERE o.invoice_no IS NULL OR p.stock_code IS NULL
    OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

    -- Reject the rebuild if any item lacks a valid reference.
    -- Rolling back preserves the last complete set of reporting tables.
    IF @orphan_count > 0
        THROW 50007, 'Referential integrity validation failed. The relational rebuild has been rolled back.', 1;

    COMMIT TRANSACTION;
    PRINT 'Data import and transformation completed successfully.';
END TRY
BEGIN CATCH
    -- Roll back any active transaction when the import fails.
    -- This prevents a partially completed stage from being saved.
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    DECLARE @error_message NVARCHAR(4000) = ERROR_MESSAGE();
    PRINT CONCAT('Data load failed: ', @error_message);
    THROW;
END CATCH;
GO

-- Report row counts for each load stage and product category.
-- Compare them with the reference counts to verify the import.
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
