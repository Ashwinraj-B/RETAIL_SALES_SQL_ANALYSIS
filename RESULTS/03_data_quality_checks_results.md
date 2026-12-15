# Data quality checks

All 16 queries from [03_data_quality_checks.sql](../SQL/03_data_quality_checks.sql) ran on SQL Server 2025 against the supplied CSV. Monetary amounts are in GBP.

## Q01 · Did every csv row reach the staging table?

~~~sql
-- Q01: Count the raw rows loaded from the CSV.
-- Compare this count with the source to catch incomplete imports.
SELECT COUNT(*) AS staging_rows FROM dbo.stg_online_retail;                       -- 541909
~~~

| staging_rows |
| ---: |
| 541909 |

## Q02 · How many rows were removed during normalization and deduplication?

~~~sql
-- Q02: Subtract the number of unique cleaned rows from the raw count.
-- The difference shows how many duplicate lines the import removed.
SELECT (SELECT COUNT_BIG(*) FROM dbo.stg_online_retail) - COUNT_BIG(*) AS duplicate_rows
FROM dbo.stg_unique;                                                             -- 5268
~~~

| duplicate_rows |
| ---: |
| 5268 |

## Q03 · Rows in order_items must be the staging rows minus the duplicates

~~~sql
-- Q03: Compare the raw row count with the final order line count.
-- Any gap beyond the duplicates suggests lost or extra lines.
SELECT (SELECT COUNT(*) FROM dbo.stg_online_retail) - (SELECT COUNT(*) FROM dbo.order_items) AS rows_removed;   -- 5268
~~~

| rows_removed |
| ---: |
| 5268 |

## Q04 · Missing values in the staging table

~~~sql
-- Q04: Count missing customer IDs, descriptions, dates and prices.
-- These counts show which fields need attention before analysis.
SELECT SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NULL THEN 1 ELSE 0 END) AS missing_customer_id,
       SUM(CASE WHEN NULLIF(LTRIM(RTRIM(description)), '') IS NULL THEN 1 ELSE 0 END) AS missing_description,
       SUM(CASE WHEN NULLIF(TRIM(invoice_date), '') IS NULL THEN 1 ELSE 0 END)                  AS missing_date,
       SUM(CASE WHEN NULLIF(TRIM(unit_price), '') IS NULL THEN 1 ELSE 0 END)                    AS missing_price
FROM dbo.stg_online_retail;                                                       -- 135080, 1454, 0, 0
~~~

| missing_customer_id | missing_description | missing_date | missing_price |
| ---: | ---: | ---: | ---: |
| 135080 | 1454 | 0 | 0 |

## Q05 · What percentage of raw lines have no customer ID?

~~~sql
-- Q05: Calculate the percentage of raw lines without a customer ID.
-- This estimates how much of the dataset buyer-level reports exclude.
SELECT ROUND(100.0 * SUM(CASE WHEN NULLIF(LTRIM(RTRIM(customer_id)), '') IS NULL THEN 1 ELSE 0 END) / COUNT(*), 1) AS guest_line_percentage
FROM dbo.stg_online_retail;                                                       -- 24.9
~~~

| guest_line_percentage |
| ---: |
| 24.90 |

## Q06 · Orders with no matching customer row (only the guests are allowed)

~~~sql
-- Q06: Find orders whose customer ID has no matching customer.
-- Excluding blank IDs keeps guest orders out of the error count.
SELECT COUNT(*) AS orders_without_customer_row
FROM dbo.orders o LEFT JOIN dbo.customers c ON c.customer_id = o.customer_id
WHERE o.customer_id IS NOT NULL AND c.customer_id IS NULL;                    -- 0
~~~

| orders_without_customer_row |
| ---: |
| 0 |

## Q07 · Order lines with no matching order or product (orphans)

~~~sql
-- Q07: Count order lines missing a matching invoice or product.
-- Missing links can cause joins to drop transactions.
SELECT SUM(CASE WHEN o.invoice_no IS NULL THEN 1 ELSE 0 END) AS lines_without_order,
       SUM(CASE WHEN p.stock_code IS NULL THEN 1 ELSE 0 END) AS lines_without_product
FROM dbo.order_items oi
LEFT JOIN dbo.orders   o ON o.invoice_no = oi.invoice_no
LEFT JOIN dbo.products p ON p.stock_code = oi.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);                         -- 0, 0
~~~

| lines_without_order | lines_without_product |
| ---: | ---: |
| 0 | 0 |

## Q08 · Period covered by the data

~~~sql
-- Q08: Find the earliest and latest invoice timestamps.
-- These dates help identify partial months in trend reports.
SELECT MIN(invoice_date) AS first_invoice, MAX(invoice_date) AS last_invoice FROM dbo.orders;
~~~

| first_invoice | last_invoice |
| --- | --- |
| 2010-12-01 08:26:00 | 2011-12-09 12:50:00 |

## Q09 · Invoices by type

~~~sql
-- Q09: Count invoices by type.
-- Separate counts show how often cancellations and adjustments occur.
SELECT order_type, COUNT(*) AS invoices FROM dbo.orders GROUP BY order_type ORDER BY order_type;      -- Sale 22061, Cancellation 3836, Adjustment 3
~~~

| order_type | invoices |
| --- | ---: |
| Adjustment | 3 |
| Cancellation | 3836 |
| Sale | 22061 |

## Q10 · Lines that are not normal sales (they are kept in the tables, but left out of the sales analysis)

~~~sql
-- Q10: Count lines that fall outside ordinary merchandise sales.
-- Review each exclusion separately because some lines meet multiple conditions.
SELECT 'cancellation lines (invoice starts with C)'              AS line_group, COUNT(*) AS line_count
FROM dbo.order_items oi JOIN dbo.orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Cancellation'
UNION ALL
SELECT 'adjustment lines (invoice starts with A)', COUNT(*)
FROM dbo.order_items oi JOIN dbo.orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Adjustment'
UNION ALL
SELECT 'sale lines with zero price', COUNT(*)
FROM dbo.order_items oi JOIN dbo.orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.unit_price = 0
UNION ALL
SELECT 'sale lines with negative quantity (stock write-offs)', COUNT(*)
FROM dbo.order_items oi JOIN dbo.orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.quantity < 0
UNION ALL
SELECT 'sale lines of non product codes (postage, fees, vouchers ...)', COUNT(*)
FROM dbo.order_items oi JOIN dbo.orders o ON o.invoice_no = oi.invoice_no JOIN dbo.products p ON p.stock_code = oi.stock_code
WHERE o.order_type = 'Sale' AND p.is_product = 0 AND oi.unit_price > 0 AND oi.quantity > 0
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| line_group | line_count |
| --- | ---: |
| cancellation lines (invoice starts with C) | 9251 |
| adjustment lines (invoice starts with A) | 3 |
| sale lines with zero price | 2514 |
| sale lines with negative quantity (stock write-offs) | 1336 |
| sale lines of non product codes (postage, fees, vouchers ...) | 2369 |

## Q11 · Which non product codes are the biggest ones?

~~~sql
-- Q11: Show the eight most frequent non-merchandise codes and their total values.
-- Their values show how fees and other charges affect totals.
SELECT TOP (8) p.stock_code, p.description, COUNT(*) AS line_count, ROUND(SUM(oi.line_total), 2) AS total_value
FROM dbo.order_items oi JOIN dbo.products p ON p.stock_code = oi.stock_code
WHERE p.is_product = 0
GROUP BY p.stock_code, p.description
ORDER BY line_count DESC, p.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_code | description | line_count | total_value |
| --- | --- | ---: | ---: |
| POST | POSTAGE | 1256 | 66230.64 |
| DOT | DOTCOM POSTAGE | 710 | 206245.48 |
| M | Manual | 566 | -69034.19 |
| C2 | CARRIAGE | 144 | 6986.00 |
| D | Discount | 77 | -5696.22 |
| S | SAMPLES | 62 | -3039.65 |
| BANK CHARGES | Bank Charges | 37 | -7175.64 |
| AMAZONFEE | AMAZON FEE | 34 | -221520.50 |

## Q12 · The same invoice with lines of different times (the first time was used)

~~~sql
-- Q12: Count invoices with multiple timestamps.
-- These invoices explain why the import chooses the earliest time.
SELECT COUNT(*) AS invoices_with_more_than_one_time
FROM (SELECT invoice_no FROM dbo.stg_online_retail GROUP BY invoice_no HAVING COUNT(DISTINCT invoice_date) > 1) t
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);   -- 43
~~~

| invoices_with_more_than_one_time |
| ---: |
| 43 |

## Q13 · Customers who appear with more than one country (the latest one was used)

~~~sql
-- Q13: Count customers whose invoices span multiple countries.
-- This shows how often the import needs a country selection rule.
SELECT COUNT(*) AS customers_with_two_countries
FROM (SELECT customer_id FROM dbo.stg_online_retail WHERE NULLIF(LTRIM(RTRIM(customer_id)), '') IS NOT NULL
      GROUP BY customer_id HAVING COUNT(DISTINCT LTRIM(RTRIM(REPLACE(REPLACE(country, CHAR(13), ''), CHAR(10), '')))) > 1) t
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);             -- 8
~~~

| customers_with_two_countries |
| ---: |
| 8 |

## Q14 · Stock codes with more than one description (the most used one was kept)

~~~sql
-- Q14: Count stock codes with multiple nonblank descriptions.
-- This explains why each code needs one consistent reporting name.
SELECT COUNT(*) AS stock_codes_with_many_descriptions
FROM (SELECT stock_code FROM dbo.stg_online_retail GROUP BY stock_code
      HAVING COUNT(DISTINCT NULLIF(LTRIM(RTRIM(description)), '')) > 1) t
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_codes_with_many_descriptions |
| ---: |
| 647 |

## Q15 · Price range of the real sales (after the 2 price outliers are left out by the view)

~~~sql
-- Q15: Find the lowest, highest and average sale prices after filtering.
-- These figures help check whether unusual prices still need review.
SELECT MIN(oi.unit_price) AS min_price, MAX(oi.unit_price) AS max_price, ROUND(AVG(oi.unit_price), 2) AS avg_price
FROM dbo.order_items oi
INNER JOIN dbo.orders   o  ON o.invoice_no = oi.invoice_no
INNER JOIN dbo.products p  ON p.stock_code = oi.stock_code
LEFT JOIN  dbo.price_error_lines pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale' AND p.is_product = 1 AND oi.unit_price > 0 AND oi.quantity > 0 AND pe.item_id IS NULL
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| min_price | max_price | avg_price |
| ---: | ---: | ---: |
| 0.04 | 295.00 | 3.27 |

## Q16 · The price outliers found by the rule of 02 (price more than 50 times the product average)

~~~sql
-- Q16: List lines priced above 50 times their average product price.
-- Review the invoice details before treating these prices as errors.
SELECT oi.invoice_no, oi.stock_code, p.description, oi.quantity, oi.unit_price, pe.avg_price, pe.price_ratio, oi.line_total
FROM dbo.price_error_lines pe
INNER JOIN dbo.order_items oi ON oi.item_id = pe.item_id
INNER JOIN dbo.products    p  ON p.stock_code = oi.stock_code
ORDER BY oi.invoice_no, oi.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_no | stock_code | description | quantity | unit_price | avg_price | price_ratio | line_total |
| ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 556444 | 22502 | PICNIC BASKET WICKER SMALL | 60 | 649.50 | 10.30 | 63.0 | 38970.00 |
| 556446 | 22502 | PICNIC BASKET WICKER SMALL | 1 | 649.50 | 10.30 | 63.0 | 649.50 |
