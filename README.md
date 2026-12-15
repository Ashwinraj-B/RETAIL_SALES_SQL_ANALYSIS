# Retail Sales SQL Analysis

A reproducible, end-to-end retail transaction analysis project built with **Microsoft SQL Server and T-SQL**. It takes the Online Retail transaction CSV from raw ingestion through data cleaning, relational modelling, quality checks, reusable analytical views, and business-focused SQL queries.

> **Database:** Microsoft SQL Server 2017+ (targeted and documented for SQL Server 2025)  
> **Language:** T-SQL  
> **Dataset:** UCI Online Retail, 2010-12-01 to 2011-12-09  
> **Currency:** GBP (£)

## Contents

- [Project overview](#project-overview)
- [What is included](#what-is-included)
- [Quick start](#quick-start)
- [Expected source-data profile](#expected-source-data-profile)
- [Database design](#database-design)
- [Analysis topics](#analysis-topics)
- [Methodology and assumptions](#methodology-and-assumptions)
- [Project structure](#project-structure)
- [Re-running and data safety](#re-running-and-data-safety)
- [Validation status and results](#validation-status-and-results)
- [Troubleshooting](#troubleshooting)

## Project overview

The project analyses transaction-line data from a UK-based online retailer. It is designed both as a practical SQL portfolio project and as a learning reference for relational database design, data preparation, analytical SQL and retail business questions.

The pipeline is:

```text
online_retail.csv
       │
       ▼
01  Create database and tables
       │
       ▼
02  BULK INSERT → raw staging → typed/deduplicated staging
       │
       ▼
    Customers + Products + Orders + Order Items
       │
       ▼
    Price-outlier review flags
       │
       ▼
03  Data quality checks
       │
       ▼
04  Analytical views
       │
       ▼
05–08  SQL analysis and business insights
       │
       ▼
09  Final validation
```

## What is included

- **CSV ingestion:** a working `BULK INSERT` step with UTF-8 and CSV quoting support.
- **Data cleaning:** type conversion, whitespace/empty-value normalization and exact/normalized duplicate removal.
- **Relational model:** customers, products, orders and order-item fact tables with primary keys, foreign keys, checks and useful indexes.
- **Auditability:** raw source rows are retained; non-merchandise codes, adjustments, cancellations and price-outlier flags are not silently deleted.
- **Reusable views:** consistent definitions for ordinary sales, cancellations and net transaction value.
- **Analysis:** foundational SELECT statements, filters, joins, aggregates, trends, top products/countries, RFM segmentation, customer cohorts, Pareto-style groups and seasonality.
- **Validation:** row counts, null checks, referential-integrity checks, date coverage and sales/cancellation reconciliation.

## Quick start

### Requirements

1. Microsoft SQL Server 2017 or later on Windows (SQL Server 2025 is the documented target). The import uses UTF-8 `CODEPAGE = '65001'`; see the platform note below before using SQL Server on Linux.
2. A login allowed to create a database and project tables, plus `INSERT` and `ADMINISTER BULK OPERATIONS` permissions for the CSV load (or an appropriately privileged administrative role).
3. The `sqlcmd` utility for the terminal runner, SQL Server Management Studio (SSMS), or VS Code with the `mssql` extension.
4. The supplied `DATA/online_retail.csv` file.
5. Read access for the effective SQL Server-side security identity used by `BULK INSERT` to the CSV path (see below).

### Step 1 — Make the source CSV available

Copy the CSV to a location readable by the SQL Server Database Engine. For a local Windows instance, a simple path is:

```text
C:\SQLData\online_retail.csv
```

Open `SQL/02_import_and_clean_data.sql` and edit `@csv_path` if you use another location:

```sql
-- Set the CSV path as seen by SQL Server.
-- The database engine needs this location to read the source file.
DECLARE @csv_path NVARCHAR(4000) = N'C:\SQLData\online_retail.csv';
```

**File access** depends on the identity reading the CSV on the SQL Server host. With SQL Server authentication, the Database Engine process account reads it; with Windows authentication, the Windows security context and any delegation requirements affect file access. The executing SQL principal also needs `INSERT` on the staging table and `ADMINISTER BULK OPERATIONS` for the bulk load. This project is documented for Windows SQL Server. SQL Server on Linux has version-specific bulk-import restrictions: Microsoft documents that `CODEPAGE` is unsupported on SQL Server 2017 for Linux and that SQL Server 2019 for Linux only supports `CODEPAGE = 'RAW'`. See [`docs/SETUP_GUIDE.md`](docs/SETUP_GUIDE.md) and the [Microsoft `BULK INSERT` documentation](https://learn.microsoft.com/en-us/sql/t-sql/statements/bulk-insert-transact-sql?view=sql-server-ver17) before using a Linux instance.

### Step 2 — Run the project

**Terminal with SQL Server command-line tools**

From the project root, run the following command. Script `02` replaces the project data in `retail_sales_db`. Use script `09` alone to verify an existing load.

```powershell
sqlcmd -S localhost -E -C -b -i "SQL\00_run_all.sql"
```

Change `localhost` to your SQL Server host or named instance if needed. The runner resolves its `:r` paths relative to the working directory. In SSMS, use SQLCMD mode with absolute include paths or run the scripts individually.

**VS Code — run individually**

The standard VS Code `mssql` Execute Query command does not interpret SQLCMD `:r` include directives. Open and execute scripts `01` through `09` individually, in numerical order.

### Step 3 — Confirm success

The final script, `SQL/09_final_validation.sql`, reports table counts, view names, referential-integrity checks, gross/cancellation/net reconciliation, invoice types, top countries and date coverage.

For the supplied CSV, the core load should match the reference profile below. Look for `PASS - all enabled validation checks succeeded.` A failed check raises a SQL error and stops the runner.

## Expected source-data profile

| Metric | Reference value |
|---|---:|
| Raw CSV records | 541,909 |
| Unique normalized transaction lines | 536,641 |
| Duplicate/normalized rows removed | 5,268 |
| Registered customers | 4,372 |
| Distinct stock codes (`products`) | 4,070 |
| Merchandise codes (`is_product = 1`) | 4,037 |
| Non-merchandise codes (`is_product = 0`) | 33 |
| Invoices | 25,900 |
| Order-item rows | 536,641 |
| Flagged extreme-price lines | 2 |
| Countries | 38 |
| Data period | 1 Dec 2010 – 9 Dec 2011 |

The `products` table keeps all stock codes. The `is_product` flag identifies likely merchandise using a stock-code rule. Codes beginning with five digits count as merchandise. This rule includes some gift vouchers, such as stock code `22016`. Stock codes use case-sensitive comparisons throughout the pipeline. A case-insensitive comparison would combine 4,070 codes into 3,958.

## Database design

| Table | Grain | Purpose |
|---|---|---|
| `dbo.stg_online_retail` | One raw CSV line | Text-only landing table; preserves source values before conversion. |
| `dbo.stg_unique` | One normalized unique transaction line | Typed staging table used to populate the relational model. |
| `dbo.customers` | One registered customer ID | Stores the most recently observed country for each non-NULL customer. |
| `dbo.products` | One stock code | Stores the most frequent nonblank description and a merchandise flag. |
| `dbo.orders` | One invoice | Stores customer, invoice timestamp, country and invoice type. |
| `dbo.order_items` | One invoice line | Transaction fact table with a computed `line_total`. |
| `dbo.price_error_lines` | One flagged order-item ID | Records unusual price outliers for review without changing source facts. |

### Analytical views

| View | Definition |
|---|---|
| `dbo.v_sales_lines` | Positive-quantity, positive-price merchandise lines on ordinary sale invoices, excluding flagged price outliers. |
| `dbo.v_cancellation_lines` | Merchandise lines with a positive unit price from cancellation invoices. The source quantity and line value are normally negative. |
| `dbo.v_net_lines` | `UNION ALL` of sales and cancellation lines; net value is sales plus cancellation values. |

Adjustment invoices (`A` prefix), zero-price rows, non-merchandise codes and flagged outliers remain in the base tables but are excluded from the primary sales views. This makes the reporting rules explicit and leaves the source transactions available for audit.

## Analysis topics

| Script | Topics and SQL techniques |
|---|---|
| `05_basic_queries.sql` | SELECT, WHERE, ORDER BY, TOP, DISTINCT, LIKE, IN, BETWEEN, NULL handling, calculated columns and date functions. |
| `06_group_by_and_aggregates.sql` | COUNT, SUM, AVG, MIN, MAX, GROUP BY, HAVING, CASE, monthly/quarterly trends and window functions. |
| `07_joins.sql` | INNER/LEFT joins, CTEs, product/customer/order relationships and basket-level analysis. |
| `08_business_insights.sql` | Monthly growth, running totals, top customers/products, Pareto groups, repeat customers, RFM, new/returning customers, cancellation rates and seasonality. |

## Methodology and assumptions

1. **Duplicates:** the import removes repeated rows after trimming text and converting the eight source fields to their target types. Unit prices are rounded to pennies. Four non-merchandise lines priced at ?0.001 become ?0.00 in typed staging. The raw staging table is kept unchanged for traceability.
2. **Customers:** rows with a blank `CustomerID` are treated as guest/unknown customer transactions. One country is retained per registered customer: the country from the most recently dated source row.
3. **Products:** one description is retained per stock code using the most frequently occurring nonblank description. Stock-code classification is a documented heuristic, not an externally verified product catalogue.
4. **Orders:** invoice numbers beginning with `C` are cancellations; invoice numbers beginning with `A` are adjustments; other invoices are sales. The earliest timestamp is used when an invoice contains more than one timestamp. The load rejects invoices whose lines disagree on customer ID (including a mix of NULL and non-NULL IDs) or country.
5. **Price outliers:** positive product lines priced at more than 50 times the average positive price for that stock code (with at least five positive observations) are flagged. The heuristic is for review, not proof of an incorrect price.
6. **Sales reporting:** the principal sales view includes merchandise, positive quantities and positive prices from ordinary sale invoices. Cancellation lines are separately exposed and included in the net view.
7. **Reporting period:** the dataset ends on 9 December 2011. December 2011 is incomplete and should not be treated as a full month.
8. **RFM date:** the RFM query uses 10 December 2011 as its fixed analysis date, one day after the final source date, so recency values are repeatable.

## Project structure

```text
RETAIL_SALES_SQL_ANALYSIS/
├── DATA/
│   ├── online_retail.csv
│   └── README.md
├── docs/
│   └── SETUP_GUIDE.md
├── RESULTS/
│   ├── README.md
│   └── *_results.md
├── SQL/
│   ├── 00_run_all.sql
│   ├── 01_create_database_and_tables.sql
│   ├── 02_import_and_clean_data.sql
│   ├── 03_data_quality_checks.sql
│   ├── 04_create_views.sql
│   ├── 05_basic_queries.sql
│   ├── 06_group_by_and_aggregates.sql
│   ├── 07_joins.sql
│   ├── 08_business_insights.sql
│   ├── 09_final_validation.sql
│   ├── diagnostics/
│   └── README.md
├── .gitignore
└── README.md
```

## Re-running and data safety

- `SQL/01_create_database_and_tables.sql` is safe to rerun: it creates the project database and any missing project tables/indexes. It does **not** drop the database.
- `SQL/02_import_and_clean_data.sql` refreshes raw and typed staging, validates the source, and then rebuilds the customer/product/order tables in one transaction. If import validation fails, inspect the last committed version of each staging table. The previous relational dataset is preserved. If the relational rebuild fails, that rebuild is rolled back.
- Back up project data before changing the CSV path to a different source file or reloading data you need to preserve.

## Validation status and results

**Verified on 15 December 2026** with SQL Server 2025 on Windows. The full `sqlcmd` run and both diagnostic scripts completed successfully. The database contained zero invalid required fields, zero orphaned records and a ?0.00 reconciliation difference. All 13 monthly net totals matched an independent calculation from the CSV.

The [saved reports](RESULTS/README.md) cover all 71 numbered questions in scripts `03` and `05` through `08`. The reference amounts below come from an independent calculation using the CSV, normalized transaction lines and the merchandise rules above.

| Measure | Lines | Value in GBP |
|---|---:|---:|
| Gross merchandise sales | 522,502 | ?10,207,201.37 |
| Cancellations | 8,668 | ??475,901.16 |
| Net sales | 531,170 | ?9,731,300.21 |

To check the existing database without reloading the file, run this from the project root.

```powershell
sqlcmd -S localhost -E -C -b -i "SQL\09_final_validation.sql"
```

Validation checks row counts, required fields, joins, date coverage, and both the number and value of sales and cancellations. It checks the supplied file's reference values by default. For another dataset, see the [setup guide](docs/SETUP_GUIDE.md).

## Troubleshooting

- **Bulk-load file error:** check the path and file permissions for the identity performing the import on the server.
- **Invalid conversion error:** inspect `dbo.stg_online_retail` and run `SQL/diagnostics/01_import_diagnostics.sql`.
- **SQLCMD directive error:** run `00_run_all.sql` in SSMS SQLCMD mode or with `sqlcmd`; in VS Code, run the numbered scripts separately.
- **Different row counts:** confirm that the supplied CSV was used and compare the import summary with the reference source-data profile above.

See [`docs/SETUP_GUIDE.md`](docs/SETUP_GUIDE.md) for detailed setup and connection troubleshooting.

## Dataset acknowledgement

Source data: [UCI Machine Learning Repository — Online Retail](https://archive.ics.uci.edu/dataset/352/online+retail). The dataset is used here for SQL practice and retail analysis; refer to the source repository for dataset citation and licensing information.
