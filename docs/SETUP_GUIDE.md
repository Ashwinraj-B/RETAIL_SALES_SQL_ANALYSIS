# Setup guide

This project uses Microsoft SQL Server and T-SQL. SQL Server Management Studio (SSMS) or Visual Studio Code with Microsoft's SQL Server (`mssql`) extension can be used as the query editor.

## 1. Prerequisites

- Microsoft SQL Server 2017 or later on Windows (the project targets SQL Server 2025). The import uses UTF-8 `CODEPAGE = '65001'`.
- A SQL Server login with permission to create a database and tables in the instance. The bulk-load step also requires `INSERT` on the target staging table and the server permission `ADMINISTER BULK OPERATIONS` (or an appropriately privileged role such as `bulkadmin` / `sysadmin`).
- SSMS, or VS Code with the Microsoft SQL Server extension.
- The supplied `DATA/online_retail.csv` file.
- Read permission for the SQL Server Database Engine service account on the CSV file's directory.

The editor and the database engine are separate components. Installing SSMS or the VS Code extension does not install SQL Server Database Engine Services.

For a least-privilege login, a server administrator can grant the bulk-operation permission once (replace the placeholder with the SQL Server login):

```sql
-- Allow the specified login to run bulk imports.
-- The CSV load requires this permission on the server.
GRANT ADMINISTER BULK OPERATIONS TO [YourLogin];
```

The login also needs permissions to insert, delete and truncate project data and create or alter the project objects. The login that creates and owns the project tables typically already has that permission. Microsoft documents the required bulk-load permissions in the [BULK INSERT security guidance](https://learn.microsoft.com/en-us/sql/t-sql/statements/bulk-insert-transact-sql?view=sql-server-ver17).

## 2. Make the CSV available to SQL Server

The `BULK INSERT` command reads the file from the database server's filesystem, not from the computer running SSMS or VS Code. With SQL Server authentication, the Database Engine process account reads the file. With Windows authentication, the Windows security context and any delegation requirements affect file access. For a simple local setup, granting the Database Engine service account read access to the CSV directory is a dependable starting point.

A simple Windows setup is:

1. Create `C:\SQLData` on the computer running SQL Server.
2. Copy `DATA/online_retail.csv` to `C:\SQLData\online_retail.csv`.
3. Grant read access to the identity that will perform the bulk file read. For SQL Server authentication, this is the Database Engine service account; for Windows authentication, check the Windows login context and delegation.
4. Confirm the configured path is visible to the SQL Server host.

For a default SQL Server instance using SQL Server authentication, an administrator may grant the Database Engine service account read access with:

```cmd
icacls "C:\SQLData" /grant "NT SERVICE\MSSQLSERVER:(OI)(CI)R"
```

For a named instance, grant access to the actual service account shown in SQL Server Configuration Manager under **SQL Server Services → Log On As**. If SQL Server runs on another Windows computer, use a path and permissions that are valid on that server host. **Linux note:** Microsoft documents that `CODEPAGE` is unsupported on SQL Server 2017 for Linux and that SQL Server 2019 for Linux only supports `CODEPAGE = 'RAW'`. This project explicitly uses UTF-8 `CODEPAGE = '65001'`, so do not assume this import script will run unchanged on those Linux versions. Check the [Microsoft `BULK INSERT` documentation](https://learn.microsoft.com/en-us/sql/t-sql/statements/bulk-insert-transact-sql?view=sql-server-ver17) for your exact SQL Server platform and release.

## 3. Configure the CSV path

Open `SQL/02_import_and_clean_data.sql` and edit this declaration if the file is not at the default location:

```sql
-- Set the CSV path as seen by SQL Server.
-- The database engine needs this location to read the source file.
DECLARE @csv_path NVARCHAR(4000) = N'C:\SQLData\online_retail.csv';
```

Use the absolute path as seen by the SQL Server Database Engine host. The script uses SQL Server's CSV bulk-import parser, so quoted descriptions containing commas are handled as CSV fields.

## 4. Create the database and load the data

### Option A — Run one file (SSMS SQLCMD mode)

1. Open SSMS and connect to the intended SQL Server instance.
2. Open `SQL/00_run_all.sql`.
3. Select **Query → SQLCMD Mode**.
4. Execute the file.
5. Review the Results and Messages tabs, especially the data-load summary and final validation checks.

### Option B — Run from a terminal with `sqlcmd`

Open a terminal in the project root and run:

```powershell
sqlcmd -S localhost -E -C -b -i "SQL\00_run_all.sql"
```

Change `localhost` to your server or named instance, for example `localhost\SQLEXPRESS`. `-E` uses Windows integrated authentication, `-C` trusts the server certificate for a local development connection, and `-b` returns a failure exit code when SQL errors occur.

### Option C — Run scripts individually (VS Code / SSMS)

Execute the numbered scripts in this order:

1. `SQL/01_create_database_and_tables.sql`
2. `SQL/02_import_and_clean_data.sql`
3. `SQL/03_data_quality_checks.sql`
4. `SQL/04_create_views.sql`
5. `SQL/05_basic_queries.sql`
6. `SQL/06_group_by_and_aggregates.sql`
7. `SQL/07_joins.sql`
8. `SQL/08_business_insights.sql`
9. `SQL/09_final_validation.sql`

Ordinary VS Code query execution does not process SQLCMD `:r` include directives, so run the files individually in VS Code. Make sure each query window is connected to the intended SQL Server instance.

## 5. Re-running the project

- Script `01` is safe to rerun. It creates the database and missing project tables/indexes; it does not drop the database.
- Script `02` refreshes raw and typed staging in separate transactions, then validates the source and rebuilds the relational tables in one transaction. Each staging table keeps its last committed rows. A nonblank invalid customer ID stops the load after raw staging commits, before typed staging is refreshed. The previous relational dataset is preserved on an import validation error. If the relational rebuild fails, its transaction rolls back.
- Scripts `03` through `09` are checks, views, and analysis queries. They can be rerun as needed.

Do not point the import script at an untrusted or unrelated CSV. Back up any project data that you want to preserve before reloading a different source file.

### Check a completed load

Run `sqlcmd -S localhost -E -C -b -i "SQL\09_final_validation.sql"` from the project root. Script `09` is read-only and raises an error on failed checks. It runs after the load commits, so a final validation error does not roll back the import.

The default `@check_reference = 1` checks counts, totals and dates against the bundled CSV. For an intentionally different dataset, set this variable to `0` in script `09` to retain the integrity and reconciliation checks alone. Review the fixed date windows, invoice numbers and RFM reference date in scripts `05` and `08` as well.

## 6. Troubleshooting

### Legacy stock-code collation (error 50009)

All four `stock_code` columns must use `Latin1_General_100_BIN2`. Script `01` creates missing tables and preserves existing ones. To test a new installation alongside an older database, use a separate instance or replace `retail_sales_db` consistently in a working copy of all SQL scripts with an unused database name. Run the full pipeline there. Back up any populated legacy database before migrating its keys and related indexes.

### Slow queries on a low-memory machine

The import and larger analyses limit query parallelism and memory grants. They may use disk space in `tempdb`. Allow several minutes for the complete run. To review results after a successful import, run only the analysis or diagnostic script you need.



### `Cannot bulk load because the file could not be opened`

Check the path from the SQL Server host (not just the workstation running SSMS), confirm the file exists, and grant read access to the SQL Server Database Engine service account.

### Access is denied

Check the authentication mode and the effective Windows security context. For SQL Server authentication, inspect the SQL Server service identity in SQL Server Configuration Manager and grant it read access to the file and parent folder. For Windows authentication to a remote SQL Server host, check Windows delegation and share permissions as well.

### The CSV loads zero rows or fewer rows than expected

Confirm that the path points to the supplied CSV, that the header row is present, and that the file was not truncated. The supplied file contains 541,909 records after the header. Check the SQL Server error output for CSV parsing issues.

### A conversion validation error is raised

The transformation deliberately stops if a required invoice number, stock code, quantity, invoice date, unit price or country cannot be converted or is missing, if a nonblank customer ID is invalid, or if one invoice contains inconsistent customer/country values. Inspect `dbo.stg_online_retail`, then use `SQL/diagnostics/01_import_diagnostics.sql` to identify source rows that need attention.

### SQLCMD `:r` directives are reported as syntax errors

Run the runner in SSMS SQLCMD mode or use the `sqlcmd` utility. With ordinary VS Code query execution, run the numbered files one at a time.

### Certificate / encryption warning on a local instance

For a local development instance, `-C` or the client's **Trust server certificate** setting can be used when appropriate. For shared or production environments, install and use a certificate trusted by clients instead of relying on trust-server-certificate bypasses.

## 7. Useful connection checks

```sql
-- Display the connected server, database, login and SQL Server version.
-- These details help diagnose connection or version issues.
SELECT
    @@SERVERNAME AS server_name,
    DB_NAME() AS current_database,
    SYSTEM_USER AS current_login,
    @@VERSION AS sql_server_version;

-- List visible databases and their current states.
-- This confirms whether the project database is online.
SELECT name, state_desc
FROM sys.databases
ORDER BY name;
```
