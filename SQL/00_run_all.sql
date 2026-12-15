-- ============================================================================
-- 00_run_all.sql
-- Execute the complete project in SSMS SQLCMD mode or with sqlcmd.
-- Run from the project root so the relative :r paths resolve correctly.
-- Script 02 reloads the source data; it does not drop the database.
-- Set the CSV path in SQL/02_import_and_clean_data.sql before execution.
-- ============================================================================
-- Stop the runner when a script reports an error.
-- This prevents later reports from using an incomplete load.
:ON ERROR EXIT

-- Create the database, tables and indexes if needed.
-- The import depends on these objects.
:r SQL\01_create_database_and_tables.sql

-- Load the CSV and rebuild the reporting tables.
-- This gives every analysis the same cleaned transactions.
:r SQL\02_import_and_clean_data.sql

-- Check for duplicates, missing fields and unusual transactions.
-- These checks explain which rows need special treatment.
:r SQL\03_data_quality_checks.sql

-- Define the sales, cancellation and net sales views.
-- Shared rules keep totals consistent across reports.
:r SQL\04_create_views.sql

-- Run simple filters and ordering examples.
-- Small samples make the loaded data easier to inspect.
:r SQL\05_basic_queries.sql

-- Summarize sales by time, product and country.
-- These totals provide a baseline for comparisons.
:r SQL\06_group_by_and_aggregates.sql

-- Join customers, products and invoices.
-- These joins reveal which products customers often buy together.
:r SQL\07_joins.sql

-- Analyze growth, repeat purchases and seasonal demand.
-- These measures help explain the sales trends.
:r SQL\08_business_insights.sql

-- Check row counts, relationships and sales totals.
-- Failed checks flag a run that needs investigation.
:r SQL\09_final_validation.sql
