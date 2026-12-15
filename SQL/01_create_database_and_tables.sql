-- ============================================================================
-- 01_create_database_and_tables.sql
-- Project : Retail Sales SQL Analysis
-- Platform: Microsoft SQL Server 2017+ (T-SQL; target environment: SQL Server 2025)
-- Purpose : Create the project database, raw/typed staging tables, dimensions,
--           fact tables, constraints, and supporting indexes.
--
-- SAFE TO RERUN: this script does not drop the database or delete project data.
-- Existing tables are left intact. To reload source data, run script 02.
-- ============================================================================

USE master;
GO

-- Create the project database only if it is missing.
-- This preserves existing data when setup runs again.
IF DB_ID(N'retail_sales_db') IS NULL
BEGIN
    CREATE DATABASE retail_sales_db;
    PRINT 'Created database retail_sales_db.';
END
ELSE
BEGIN
    PRINT 'Database retail_sales_db already exists.';
END;
GO

USE retail_sales_db;
GO
-- Required for persisted computed columns and consistent SQLCMD/SSMS behavior.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

SET NOCOUNT ON;

-- Store all eight CSV fields as text.
-- This keeps invalid source values available for inspection.
IF OBJECT_ID(N'dbo.stg_online_retail', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.stg_online_retail
    (
        invoice_no   VARCHAR(20)   NULL,
        stock_code   VARCHAR(20) COLLATE Latin1_General_100_BIN2 NULL,
        description  NVARCHAR(255) NULL,
        quantity     VARCHAR(30)   NULL,
        invoice_date VARCHAR(30)   NULL,
        unit_price   VARCHAR(30)   NULL,
        customer_id  VARCHAR(30)   NULL,
        country      VARCHAR(100)  NULL
    );
END;
GO

-- Create a staging table for cleaned, distinct lines.
-- Nullable fields let the import identify failed conversions.
IF OBJECT_ID(N'dbo.stg_unique', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.stg_unique
    (
        invoice_no   VARCHAR(20)   NULL,
        stock_code   VARCHAR(20) COLLATE Latin1_General_100_BIN2 NULL,
        description  NVARCHAR(255) NULL,
        quantity     INT           NULL,
        invoice_date DATETIME2(0)  NULL,
        unit_price   DECIMAL(10,2) NULL,
        customer_id  INT           NULL,
        country      VARCHAR(100)  NULL
    );
END;
GO

-- Store one country for each registered customer ID.
-- A unique key prevents duplicate customer matches in joins.
IF OBJECT_ID(N'dbo.customers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.customers
    (
        customer_id INT          NOT NULL,
        country     VARCHAR(100) NOT NULL,
        CONSTRAINT PK_customers PRIMARY KEY CLUSTERED (customer_id)
    );
END;
GO

-- Store one description and merchandise flag per case-sensitive stock code.
-- Case sensitivity keeps codes like M and m distinct.
IF OBJECT_ID(N'dbo.products', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.products
    (
        stock_code  VARCHAR(20) COLLATE Latin1_General_100_BIN2 NOT NULL,
        description NVARCHAR(255) NULL,
        is_product  BIT           NOT NULL,
        CONSTRAINT PK_products PRIMARY KEY CLUSTERED (stock_code),
        CONSTRAINT CK_products_is_product CHECK (is_product IN (0, 1))
    );
END;
GO

-- Store the buyer, date, country and type once per invoice.
-- This keeps invoice details consistent across all its lines.
IF OBJECT_ID(N'dbo.orders', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.orders
    (
        invoice_no   VARCHAR(20)  NOT NULL,
        customer_id  INT          NULL,
        invoice_date DATETIME2(0) NOT NULL,
        country      VARCHAR(100) NOT NULL,
        order_type   VARCHAR(12)  NOT NULL,
        CONSTRAINT PK_orders PRIMARY KEY CLUSTERED (invoice_no),
        CONSTRAINT FK_orders_customers FOREIGN KEY (customer_id)
            REFERENCES dbo.customers (customer_id),
        CONSTRAINT CK_orders_order_type CHECK
            (order_type IN ('Sale', 'Cancellation', 'Adjustment'))
    );
END;
GO

-- Store each item and calculate its value from quantity and unit price.
-- A computed total keeps all reports on the same calculation.
IF OBJECT_ID(N'dbo.order_items', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.order_items
    (
        item_id    INT IDENTITY(1,1) NOT NULL,
        invoice_no VARCHAR(20)       NOT NULL,
        stock_code VARCHAR(20) COLLATE Latin1_General_100_BIN2 NOT NULL,
        quantity   INT               NOT NULL,
        unit_price DECIMAL(10,2)     NOT NULL,
        line_total AS CONVERT(DECIMAL(14,2), quantity * unit_price) PERSISTED,
        CONSTRAINT PK_order_items PRIMARY KEY CLUSTERED (item_id),
        CONSTRAINT FK_order_items_orders FOREIGN KEY (invoice_no)
            REFERENCES dbo.orders (invoice_no),
        CONSTRAINT FK_order_items_products FOREIGN KEY (stock_code)
            REFERENCES dbo.products (stock_code)
    );
END;
GO

-- Store the average price and price ratio for each flagged line.
-- This preserves the original transaction for review.
IF OBJECT_ID(N'dbo.price_error_lines', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.price_error_lines
    (
        item_id     INT           NOT NULL,
        avg_price   DECIMAL(10,2) NOT NULL,
        price_ratio DECIMAL(10,1) NOT NULL,
        CONSTRAINT PK_price_error_lines PRIMARY KEY CLUSTERED (item_id),
        CONSTRAINT FK_price_error_lines_items FOREIGN KEY (item_id)
            REFERENCES dbo.order_items (item_id)
    );
END;
GO

-- Index orders by customer ID.
-- This helps SQL Server find a buyer's invoices during customer analysis.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_customer_id')
    CREATE INDEX IX_orders_customer_id ON dbo.orders (customer_id);
GO
-- Index orders by invoice date.
-- This helps date filters locate orders within a reporting period.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_invoice_date')
    CREATE INDEX IX_orders_invoice_date ON dbo.orders (invoice_date);
GO
-- Index orders by country.
-- This helps regional reports find invoices for a specific market.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_country')
    CREATE INDEX IX_orders_country ON dbo.orders (country);
GO
-- Index order lines by invoice number.
-- This helps joins retrieve every item in a basket.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.order_items') AND name = N'IX_order_items_invoice_no')
    CREATE INDEX IX_order_items_invoice_no ON dbo.order_items (invoice_no);
GO
-- Index order lines by stock code.
-- This helps product reports find all transactions for a code.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.order_items') AND name = N'IX_order_items_stock_code')
    CREATE INDEX IX_order_items_stock_code ON dbo.order_items (stock_code);
GO

PRINT 'Schema is ready. Next, execute SQL/02_import_and_clean_data.sql.';
-- List all tables in the dbo schema.
-- Check that the seven project tables exist before importing the CSV.
SELECT name AS table_name
FROM sys.tables
WHERE schema_id = SCHEMA_ID(N'dbo')
ORDER BY name;
GO
