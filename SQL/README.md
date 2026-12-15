# SQL execution guide

All numbered scripts use Microsoft SQL Server T-SQL. The documented execution target is SQL Server 2017+ on Windows; the import uses UTF-8 `CODEPAGE = '65001'`. Check the platform note in the root README and setup guide before using SQL Server on Linux. Run the scripts in order after configuring the CSV path in script `02`.

## Execution order

| Script | Purpose | Changes data? |
|---|---|---|
| `00_run_all.sql` | SQLCMD runner for the full pipeline | Runs every script below |
| `01_create_database_and_tables.sql` | Creates the database, staging tables, relational tables and indexes | Creates missing objects; safe to rerun |
| `02_import_and_clean_data.sql` | Bulk-loads CSV, normalizes and deduplicates rows, and loads dimensions/facts | Yes; staging refreshes separately, relational rebuild is atomic |
| `03_data_quality_checks.sql` | Nulls, duplicates, orphans, business exceptions and source patterns | No |
| `04_create_views.sql` | Creates sales, cancellation and net-sales views | Creates/alters views |
| `05_basic_queries.sql` | Filtering, sorting, NULLs, calculated columns and basic SELECTs | No |
| `06_group_by_and_aggregates.sql` | Aggregation, time trends, customer/product/country summaries | No |
| `07_joins.sql` | Relational joins and multi-table analysis | No |
| `08_business_insights.sql` | Monthly performance, RFM, cohort, Pareto and seasonality analysis | No |
| `09_final_validation.sql` | Final row counts, integrity, view reconciliation and country ranking | No |

## CSV import configuration

Edit the `@csv_path` variable near the top of `02_import_and_clean_data.sql`:

```sql
-- Set the CSV path as seen by SQL Server.
-- The database engine needs this location to read the source file.
DECLARE @csv_path NVARCHAR(4000) = N'C:\SQLData\online_retail.csv';
```

`BULK INSERT` reads the CSV from the SQL Server host, not from the editor computer. With SQL Server authentication, the Database Engine process account reads the file; with Windows authentication, the Windows security context and delegation requirements affect access. Make sure the effective identity can read the file. The script uses `FORMAT = 'CSV'`, skips the header row, reads UTF-8, and supports quoted comma-containing descriptions. It accepts blank `CustomerID` values but rejects nonblank IDs that cannot be converted to integers, and it rejects invoices whose lines disagree on customer ID or country.

## Running the complete pipeline

- **SSMS:** open `00_run_all.sql`, enable **Query → SQLCMD Mode**, and execute it.
- **Terminal:** from the project root, run `sqlcmd -S localhost -E -C -b -i "SQL\00_run_all.sql"`.
- **VS Code:** execute scripts `01` through `09` individually. The normal `mssql` Execute Query command does not process SQLCMD `:r` directives.

Each staging table retains its last committed load. For example, a malformed customer ID stops the import before typed staging is refreshed. If the final relational rebuild fails, that transaction rolls back and preserves the previously committed relational data. The runner stops at the first SQL error. Check the Messages pane and the final validation output; do not treat a query window opening as proof that the data loaded successfully.

## Data model

- `stg_online_retail`: raw CSV values as text.
- `stg_unique`: typed and deduplicated transaction lines.
- `customers`: one row per non-NULL customer ID; latest observed country retained.
- `products`: one row per case-sensitive stock code, including non-merchandise codes; common description retained.
- `orders`: one row per invoice; cancellation and adjustment invoice types are identified by prefix.
- `order_items`: transaction line facts; `line_total` is a persisted computed column.
- `price_error_lines`: audit flags for extreme positive-price product lines; original fact rows remain unchanged.

## Analytical view rules

- `dbo.v_sales_lines` includes positive-quantity, positive-price merchandise lines on ordinary sale invoices, excluding flagged price outliers.
- `dbo.v_cancellation_lines` includes merchandise lines on cancellation invoices with positive unit price. Source quantities/line totals are normally negative.
- `dbo.v_net_lines` is the `UNION ALL` of the two views. Net sales are sales plus cancellation values.
- Adjustment invoices, zero-price lines, non-merchandise codes and flagged outliers remain in base tables but are not included in the primary sales views.

## Expected counts for the supplied CSV

| Object / metric | Rows |
|---|---:|
| `stg_online_retail` | 541,909 |
| `stg_unique` | 536,641 |
| `customers` | 4,372 |
| `products` (all stock codes) | 4,070 |
| `products` where `is_product = 1` | 4,037 |
| `products` where `is_product = 0` | 33 |
| `orders` | 25,900 |
| `order_items` | 536,641 |
| `price_error_lines` | 2 |

Script `09` compares actual counts and sales values to the supplied CSV. On success it prints `PASS - all enabled validation checks succeeded.` A failed check raises an error. The checks run after the load commits. To use another dataset, review the reference settings and date-specific queries in the [setup guide](../docs/SETUP_GUIDE.md).

Stock-code columns use `Latin1_General_100_BIN2` to preserve case. Larger joins and aggregations use `MAXDOP 1` and `MAX_GRANT_PERCENT = 1` to limit memory requests on small SQL Server installations. These options apply only to the individual statements. They can increase temporary disk activity.

## Diagnostics

- `diagnostics/01_import_diagnostics.sql` — inspect raw/typed staging and rows with invalid required values.
- `diagnostics/02_row_count_summary.sql` — read-only object counts and date range.

See [`../docs/SETUP_GUIDE.md`](../docs/SETUP_GUIDE.md) for service-account permissions and common connection/import errors.
