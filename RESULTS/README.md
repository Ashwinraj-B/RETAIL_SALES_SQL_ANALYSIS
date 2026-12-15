# Retail sales results

These reports pair each T-SQL query with its SQL Server 2025 output for [the supplied CSV](../DATA/online_retail.csv). All prices and sales values are in GBP. Tables omit extra trailing zeros from rounded results.

| Report | Queries | What to look for |
|---|---:|---|
| [Data quality](03_data_quality_checks_results.md) | 16 | Duplicate rows, missing values, invoice consistency and price outliers |
| [Basic queries](05_basic_queries_results.md) | 14 | Sample orders, high-value lines, product prices and guest checkouts |
| [Aggregates](06_group_by_and_aggregates_results.md) | 15 | Monthly sales, cancellations, countries and products |
| [Joins](07_joins_results.md) | 11 | Customer spending, product pairs and cancellation matches |
| [Business insights](08_business_insights_results.md) | 15 | Growth, repeat purchases, customer segments and seasonality |

## Interpreting the figures

The import retained 536,641 of 541,909 transaction lines after deduplication. The analysis excludes adjustments, non-merchandise codes, zero-price lines and two flagged sale lines. Cancellation values carry a negative sign. A stock code starting with five digits qualifies as merchandise, so the reports include some vouchers, such as `22016`.

| Measure | Lines | Amount |
|---|---:|---:|
| Gross sales | 522,502 | ?10,207,201.37 |
| Cancellations | 8,668 | ??475,901.16 |
| Net sales | 531,170 | ?9,731,300.21 |

- **November 2011** had the highest monthly net sales at ?1,427,121.25. December 2011 ends on the 9th, so its decline compares a partial month with a full month.
- **United Kingdom** invoices accounted for ?8,241,372.41 in net sales. Country rankings use invoice country. Customer-based breakdowns use each customer's most recently recorded country.
- **Repeat purchases** came from 2,828 of the 4,334 registered customers with a qualifying sale. They contributed ?8,070,705.24 in gross sales. Customer-level reports exclude transactions with unknown customer IDs.

## Reproducing the reports

Use the [setup guide](../docs/SETUP_GUIDE.md) to run the project. The question numbers in each report match the corresponding script in [SQL](../SQL/README.md). The Markdown files are snapshots. Running SQL prints fresh results without changing the files.

Run [final validation](../SQL/09_final_validation.sql) against the loaded database to check the reference totals, date range, required fields and table relationships. SQL Server may warn that aggregates ignored NULL values. For example, counting distinct registered customers excludes missing IDs. The [import diagnostics](../SQL/diagnostics/01_import_diagnostics.sql) list malformed source rows and conflicting invoice details.
