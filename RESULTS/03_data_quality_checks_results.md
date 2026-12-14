# Data quality checks - results

Output of `SQL/03_data_quality_checks.sql`, run on the cleaned data. Every block is the query followed by its result.

## Q01: did every csv row reach the staging table?

```sql
-- Q01: did every csv row reach the staging table?
SELECT COUNT(*) AS staging_rows FROM stg_online_retail;                       -- 541909
```

```text
+--------------+
| staging_rows |
+--------------+
|       541909 |
+--------------+
```

## Q02: how many rows are exact copies of another row (removed in 02)?

```sql
-- Q02: how many rows are exact copies of another row (removed in 02)?
SELECT (SELECT COUNT(*) FROM stg_online_retail) - COUNT(*) AS duplicate_rows
FROM (SELECT DISTINCT invoice_no, stock_code, description, quantity, invoice_date, unit_price, customer_id, country
      FROM stg_online_retail) AS unique_rows;                                  -- 5268
```

```text
+----------------+
| duplicate_rows |
+----------------+
|           5268 |
+----------------+
```

## Q03: rows in order_items must be the staging rows minus the duplicates

```sql
-- Q03: rows in order_items must be the staging rows minus the duplicates
SELECT (SELECT COUNT(*) FROM stg_online_retail) - (SELECT COUNT(*) FROM order_items) AS rows_removed;   -- 5268
```

```text
+--------------+
| rows_removed |
+--------------+
|         5268 |
+--------------+
```

## Q04: missing values in the staging table

```sql
-- Q04: missing values in the staging table
SELECT SUM(customer_id IS NULL) AS missing_customer_id,
       SUM(description IS NULL) AS missing_description,
       SUM(invoice_date IS NULL) AS missing_date,
       SUM(unit_price IS NULL) AS missing_price
FROM stg_online_retail;                                                       -- 135080, 1454, 0, 0
```

```text
+---------------------+---------------------+--------------+---------------+
| missing_customer_id | missing_description | missing_date | missing_price |
+---------------------+---------------------+--------------+---------------+
|              135080 |                1454 |            0 |             0 |
+---------------------+---------------------+--------------+---------------+
```

## Q05: the missing customer ids are guest checkouts, how much of the lines is that?

```sql
-- Q05: the missing customer ids are guest checkouts, how much of the lines is that?
SELECT ROUND(SUM(customer_id IS NULL) / COUNT(*) * 100, 1) AS guest_line_percentage FROM stg_online_retail;   -- 24.9
```

```text
+-----------------------+
| guest_line_percentage |
+-----------------------+
|                  24.9 |
+-----------------------+
```

## Q06: orders with no matching customer row (only the guests are allowed)

```sql
-- Q06: orders with no matching customer row (only the guests are allowed)
SELECT COUNT(*) AS orders_without_customer_row
FROM orders o LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE o.customer_id IS NOT NULL AND c.customer_id IS NULL;                    -- 0
```

```text
+-----------------------------+
| orders_without_customer_row |
+-----------------------------+
|                           0 |
+-----------------------------+
```

## Q07: order lines with no matching order or product (orphans)

```sql
-- Q07: order lines with no matching order or product (orphans)
SELECT SUM(o.invoice_no IS NULL) AS lines_without_order,
       SUM(p.stock_code IS NULL) AS lines_without_product
FROM order_items oi
LEFT JOIN orders   o ON o.invoice_no = oi.invoice_no
LEFT JOIN products p ON p.stock_code = oi.stock_code;                         -- 0, 0
```

```text
+---------------------+-----------------------+
| lines_without_order | lines_without_product |
+---------------------+-----------------------+
|                   0 |                     0 |
+---------------------+-----------------------+
```

## Q08: period covered by the data

```sql
-- Q08: period covered by the data
SELECT MIN(invoice_date) AS first_invoice, MAX(invoice_date) AS last_invoice FROM orders;
-- 2010-12-01 08:26:00 and 2011-12-09 12:50:00  (December 2011 is NOT a full month)
```

```text
+---------------------+---------------------+
| first_invoice       | last_invoice        |
+---------------------+---------------------+
| 2010-12-01 08:26:00 | 2011-12-09 12:50:00 |
+---------------------+---------------------+
```

## Q09: invoices by type

```sql
-- Q09: invoices by type
SELECT order_type, COUNT(*) AS invoices FROM orders GROUP BY order_type;      -- Sale 22061, Cancellation 3836, Adjustment 3
```

```text
+--------------+----------+
| order_type   | invoices |
+--------------+----------+
| Sale         |    22061 |
| Cancellation |     3836 |
| Adjustment   |        3 |
+--------------+----------+
```

## Q10: lines that are not normal sales (they are kept in the tables, but left out of the sales analysis)

```sql
-- Q10: lines that are not normal sales (they are kept in the tables, but left out of the sales analysis)
SELECT 'cancellation lines (invoice starts with C)'              AS line_group, COUNT(*) AS line_count
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Cancellation'
UNION ALL
SELECT 'adjustment lines (invoice starts with A)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Adjustment'
UNION ALL
SELECT 'sale lines with zero price', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.unit_price = 0
UNION ALL
SELECT 'sale lines with negative quantity (stock write-offs)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no WHERE o.order_type = 'Sale' AND oi.quantity < 0
UNION ALL
SELECT 'sale lines of non product codes (postage, fees, vouchers ...)', COUNT(*)
FROM order_items oi JOIN orders o ON o.invoice_no = oi.invoice_no JOIN products p ON p.stock_code = oi.stock_code
WHERE o.order_type = 'Sale' AND p.is_product = 0 AND oi.unit_price > 0 AND oi.quantity > 0;
```

```text
+---------------------------------------------------------------+------------+
| line_group                                                    | line_count |
+---------------------------------------------------------------+------------+
| cancellation lines (invoice starts with C)                    |       9251 |
| adjustment lines (invoice starts with A)                      |          3 |
| sale lines with zero price                                    |       2514 |
| sale lines with negative quantity (stock write-offs)          |       1336 |
| sale lines of non product codes (postage, fees, vouchers ...) |       2369 |
+---------------------------------------------------------------+------------+
```

## Q11: which non product codes are the biggest ones?

```sql
-- Q11: which non product codes are the biggest ones?
SELECT p.stock_code, p.description, COUNT(*) AS line_count, ROUND(SUM(oi.line_total), 2) AS value
FROM order_items oi JOIN products p ON p.stock_code = oi.stock_code
WHERE p.is_product = 0
GROUP BY p.stock_code, p.description
ORDER BY line_count DESC
LIMIT 8;
```

```text
+--------------+----------------+------------+------------+
| stock_code   | description    | line_count | value      |
+--------------+----------------+------------+------------+
| POST         | POSTAGE        |       1256 |   66230.64 |
| DOT          | DOTCOM POSTAGE |        710 |  206245.48 |
| M            | Manual         |        567 |  -69031.64 |
| C2           | CARRIAGE       |        144 |    6986.00 |
| D            | Discount       |         77 |   -5696.22 |
| S            | SAMPLES        |         62 |   -3039.65 |
| BANK CHARGES | Bank Charges   |         37 |   -7175.64 |
| AMAZONFEE    | AMAZON FEE     |         34 | -221520.50 |
+--------------+----------------+------------+------------+
```

## Q12: the same invoice with lines of different times (the first time was used)

```sql
-- Q12: the same invoice with lines of different times (the first time was used)
SELECT COUNT(*) AS invoices_with_more_than_one_time
FROM (SELECT invoice_no FROM stg_online_retail GROUP BY invoice_no HAVING COUNT(DISTINCT invoice_date) > 1) t;   -- 43
```

```text
+----------------------------------+
| invoices_with_more_than_one_time |
+----------------------------------+
|                               43 |
+----------------------------------+
```

## Q13: customers who appear with more than one country (the latest one was used)

```sql
-- Q13: customers who appear with more than one country (the latest one was used)
SELECT COUNT(*) AS customers_with_two_countries
FROM (SELECT customer_id FROM stg_online_retail WHERE customer_id IS NOT NULL
      GROUP BY customer_id HAVING COUNT(DISTINCT country) > 1) t;             -- 8
```

```text
+------------------------------+
| customers_with_two_countries |
+------------------------------+
|                            8 |
+------------------------------+
```

## Q14: stock codes with more than one description (the most used one was kept)

```sql
-- Q14: stock codes with more than one description (the most used one was kept)
SELECT COUNT(*) AS stock_codes_with_many_descriptions
FROM (SELECT stock_code FROM stg_online_retail GROUP BY stock_code HAVING COUNT(DISTINCT description) > 1) t;   -- 642
```

```text
+------------------------------------+
| stock_codes_with_many_descriptions |
+------------------------------------+
|                                642 |
+------------------------------------+
```

## Q15: price range of the real sales (after the 2 price typing errors are left out by the view)

```sql
-- Q15: price range of the real sales (after the 2 price typing errors are left out by the view)
SELECT MIN(oi.unit_price) AS min_price, MAX(oi.unit_price) AS max_price, ROUND(AVG(oi.unit_price), 2) AS avg_price
FROM order_items oi
INNER JOIN orders   o  ON o.invoice_no = oi.invoice_no
INNER JOIN products p  ON p.stock_code = oi.stock_code
LEFT JOIN  price_error_lines pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale' AND p.is_product = 1 AND oi.unit_price > 0 AND oi.quantity > 0 AND pe.item_id IS NULL;
-- see the result: the highest price is a real item (a kitchen cabinet), no silly prices are left
```

```text
+-----------+-----------+-----------+
| min_price | max_price | avg_price |
+-----------+-----------+-----------+
|      0.04 |    295.00 |      3.27 |
+-----------+-----------+-----------+
```

## Q16: the price typing errors found by the rule of 02 (price more than 50 times the product average)

```sql
-- Q16: the price typing errors found by the rule of 02 (price more than 50 times the product average)
SELECT pe.item_id, oi.invoice_no, oi.stock_code, p.description, oi.quantity, oi.unit_price, pe.avg_price, pe.price_ratio, oi.line_total
FROM price_error_lines pe
INNER JOIN order_items oi ON oi.item_id = pe.item_id
INNER JOIN products    p  ON p.stock_code = oi.stock_code;                    -- 2 lines of invoices 556444 and 556446
```

```text
+---------+------------+------------+----------------------------+----------+------------+-----------+-------------+------------+
| item_id | invoice_no | stock_code | description                | quantity | unit_price | avg_price | price_ratio | line_total |
+---------+------------+------------+----------------------------+----------+------------+-----------+-------------+------------+
|  220826 | 556444     | 22502      | PICNIC BASKET WICKER SMALL |       60 |     649.50 |     10.30 |        63.0 |   38970.00 |
|  220828 | 556446     | 22502      | PICNIC BASKET WICKER SMALL |        1 |     649.50 |     10.30 |        63.0 |     649.50 |
+---------+------------+------------+----------------------------+----------+------------+-----------+-------------+------------+
```
