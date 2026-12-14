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

SET NOCOUNT ON;

-- 1. Raw landing table. Keep source values as text so one bad value does not
--    prevent the CSV from loading. Empty CSV fields are cleaned in script 02.
IF OBJECT_ID(N'dbo.stg_online_retail', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.stg_online_retail
    (
        invoice_no   VARCHAR(20)   NULL,
        stock_code   VARCHAR(20)   NULL,
        description  NVARCHAR(255) NULL,
        quantity     VARCHAR(30)   NULL,
        invoice_date VARCHAR(30)   NULL,
        unit_price   VARCHAR(30)   NULL,
        customer_id  VARCHAR(30)   NULL,
        country      VARCHAR(100)  NULL
    );
END;
GO

-- 2. Typed, deduplicated staging table. Nullable columns are intentional:
--    script 02 checks required values before loading the relational tables.
IF OBJECT_ID(N'dbo.stg_unique', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.stg_unique
    (
        invoice_no   VARCHAR(20)   NULL,
        stock_code   VARCHAR(20)   NULL,
        description  NVARCHAR(255) NULL,
        quantity     INT           NULL,
        invoice_date DATETIME2(0)  NULL,
        unit_price   DECIMAL(10,2) NULL,
        customer_id  INT           NULL,
        country      VARCHAR(100)  NULL
    );
END;
GO

-- 3. Dimension tables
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

IF OBJECT_ID(N'dbo.products', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.products
    (
        stock_code  VARCHAR(20)   NOT NULL,
        description NVARCHAR(255) NULL,
        is_product  BIT           NOT NULL,
        CONSTRAINT PK_products PRIMARY KEY CLUSTERED (stock_code),
        CONSTRAINT CK_products_is_product CHECK (is_product IN (0, 1))
    );
END;
GO

-- 4. Fact tables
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

IF OBJECT_ID(N'dbo.order_items', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.order_items
    (
        item_id    INT IDENTITY(1,1) NOT NULL,
        invoice_no VARCHAR(20)       NOT NULL,
        stock_code VARCHAR(20)       NOT NULL,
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

-- Flags extreme positive-price outliers for review; rows remain in order_items.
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

-- 5. Supporting indexes used by joins, date filters and customer analysis
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_customer_id')
    CREATE INDEX IX_orders_customer_id ON dbo.orders (customer_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_invoice_date')
    CREATE INDEX IX_orders_invoice_date ON dbo.orders (invoice_date);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.orders') AND name = N'IX_orders_country')
    CREATE INDEX IX_orders_country ON dbo.orders (country);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.order_items') AND name = N'IX_order_items_invoice_no')
    CREATE INDEX IX_order_items_invoice_no ON dbo.order_items (invoice_no);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.order_items') AND name = N'IX_order_items_stock_code')
    CREATE INDEX IX_order_items_stock_code ON dbo.order_items (stock_code);
GO

PRINT 'Schema is ready. Next, execute SQL/02_import_and_clean_data.sql.';
SELECT name AS table_name
FROM sys.tables
WHERE schema_id = SCHEMA_ID(N'dbo')
ORDER BY name;
GO
