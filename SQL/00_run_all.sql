-- ============================================================================
-- 00_run_all.sql
-- Execute the complete project in SSMS SQLCMD mode or with sqlcmd.
-- Run from the project root so the relative :r paths resolve correctly.
-- Script 02 reloads the source data; it does not drop the database.
-- Set the CSV path in SQL/02_import_and_clean_data.sql before execution.
-- ============================================================================
:ON ERROR EXIT
:r SQL\01_create_database_and_tables.sql
:r SQL\02_import_and_clean_data.sql
:r SQL\03_data_quality_checks.sql
:r SQL\04_create_views.sql
:r SQL\05_basic_queries.sql
:r SQL\06_group_by_and_aggregates.sql
:r SQL\07_joins.sql
:r SQL\08_business_insights.sql
:r SQL\09_final_validation.sql
