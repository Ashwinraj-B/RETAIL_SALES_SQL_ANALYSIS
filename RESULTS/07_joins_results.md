# Joins

All 11 queries from [07_joins.sql](../SQL/07_joins.sql) ran on SQL Server 2025 against the supplied CSV. Monetary amounts are in GBP.

## Q01 · INNER JOIN of all four tables - the last 10 sale lines with customer, country and product

~~~sql
-- Q01: Join orders, items, customers and products for ten recent sale lines from registered buyers.
-- This shows how each purchase links to its buyer and product.
SELECT TOP (10) o.invoice_no, o.invoice_date, c.customer_id, c.country AS customer_country,
       p.description, oi.quantity, oi.unit_price, oi.line_total
FROM dbo.order_items oi
INNER JOIN dbo.orders    o ON o.invoice_no  = oi.invoice_no
INNER JOIN dbo.customers c ON c.customer_id = o.customer_id
INNER JOIN dbo.products  p ON p.stock_code  = oi.stock_code
LEFT JOIN dbo.price_error_lines pe ON pe.item_id = oi.item_id
WHERE o.order_type = 'Sale' AND p.is_product = 1
  AND oi.quantity > 0 AND oi.unit_price > 0 AND pe.item_id IS NULL
ORDER BY o.invoice_date DESC, o.invoice_no DESC, oi.stock_code, oi.quantity, oi.unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_no | invoice_date | customer_id | customer_country | description | quantity | unit_price | line_total |
| ---: | --- | ---: | --- | --- | ---: | ---: | ---: |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | BAKING SET 9 PIECE RETROSPOT | 3 | 4.95 | 14.85 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | CHILDRENS APRON SPACEBOY DESIGN | 8 | 1.95 | 15.60 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | PLASTERS IN TIN STRONGMAN | 12 | 1.65 | 19.80 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | PLASTERS IN TIN CIRCUS PARADE | 12 | 1.65 | 19.80 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | PACK OF 20 SPACEBOY NAPKINS | 12 | 0.85 | 10.20 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | SPACEBOY LUNCH BOX | 12 | 1.95 | 23.40 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | CIRCUS PARADE LUNCH BOX | 12 | 1.95 | 23.40 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | ALARM CLOCK BAKELIKE GREEN | 4 | 3.75 | 15.00 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | ALARM CLOCK BAKELIKE RED | 4 | 3.75 | 15.00 |
| 581587 | 2011-12-09 12:50:00 | 12680 | France | ALARM CLOCK BAKELIKE PINK | 4 | 3.75 | 15.00 |

## Q02 · LEFT JOIN - sales of the registered customers against the guest checkouts

~~~sql
-- Q02: Compare invoice counts and gross sales for registered and guest buyers.
-- A left join keeps purchases without a customer ID in the comparison.
SELECT b.buyer_type,
       COUNT(DISTINCT l.invoice_no) AS invoices,
       ROUND(SUM(l.line_total), 2)  AS gross_sales,
       ROUND(SUM(l.line_total) / COUNT(DISTINCT l.invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines l
LEFT JOIN dbo.customers c ON c.customer_id = l.customer_id
CROSS APPLY (SELECT CASE WHEN c.customer_id IS NULL THEN 'Guest (no customer id)' ELSE 'Registered customer' END AS buyer_type) b
GROUP BY b.buyer_type
ORDER BY b.buyer_type
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| buyer_type | invoices | gross_sales | avg_invoice_value |
| --- | ---: | ---: | ---: |
| Guest (no customer id) | 1371 | 1509593.23 | 1101.09 |
| Registered customer | 18400 | 8697608.14 | 472.70 |

## Q03 · LEFT JOIN with IS NULL - products that never had a real sale

~~~sql
-- Q03: Count merchandise codes with no matching sale line.
-- This identifies products with no recorded sales during the period.
SELECT COUNT(*) AS products_never_sold
FROM dbo.products p
LEFT JOIN dbo.v_sales_lines l ON l.stock_code = p.stock_code
WHERE p.is_product = 1 AND l.item_id IS NULL
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| products_never_sold |
| ---: |
| 137 |

## Q04 · The 10 customers with the highest net spend (sales minus cancellations)

~~~sql
-- Q04: Rank the ten registered customers with the highest net spending.
-- Deducting cancellations gives a clearer measure of retained revenue.
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(n.line_total), 2) AS net_spend
FROM dbo.customers c
INNER JOIN dbo.v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.customer_id, c.country
ORDER BY net_spend DESC, c.customer_id
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_id | country | invoices | net_spend |
| ---: | --- | ---: | ---: |
| 14646 | Netherlands | 72 | 278778.02 |
| 18102 | United Kingdom | 60 | 259657.30 |
| 17450 | United Kingdom | 46 | 189575.53 |
| 14911 | EIRE | 198 | 128768.24 |
| 12415 | Australia | 20 | 123638.18 |
| 14156 | EIRE | 54 | 113685.77 |
| 17511 | United Kingdom | 31 | 88138.20 |
| 16684 | United Kingdom | 28 | 65920.12 |
| 13694 | United Kingdom | 50 | 62961.54 |
| 16029 | United Kingdom | 62 | 60369.93 |

## Q05 · Customers with the largest merchandise cancellations by value

~~~sql
-- Q05: Rank ten customers by the value of cancelled merchandise.
-- This highlights where cancellations have the largest financial impact.
SELECT TOP (10) c.customer_id, c.country,
       COUNT(DISTINCT l.invoice_no) AS cancelled_invoices,
       ROUND(-SUM(l.line_total), 2) AS cancelled_value
FROM dbo.customers c
INNER JOIN dbo.v_cancellation_lines l ON l.customer_id = c.customer_id
GROUP BY c.customer_id, c.country
ORDER BY cancelled_value DESC, c.customer_id
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_id | country | cancelled_invoices | cancelled_value |
| ---: | --- | ---: | ---: |
| 16446 | United Kingdom | 1 | 168469.60 |
| 12346 | United Kingdom | 1 | 77183.60 |
| 15749 | United Kingdom | 1 | 22998.40 |
| 16029 | United Kingdom | 4 | 12338.16 |
| 12931 | United Kingdom | 4 | 8511.15 |
| 14911 | EIRE | 44 | 7393.59 |
| 14607 | United Kingdom | 3 | 5228.40 |
| 17450 | United Kingdom | 3 | 4815.26 |
| 17949 | United Kingdom | 5 | 4814.74 |
| 15482 | United Kingdom | 4 | 4486.24 |

## Q06 · LEFT JOIN of two CTEs - the products with the highest cancellation rate (at least 500 units sold)

~~~sql
-- Q06: Rank cancellation rates for products with at least 500 units sold.
-- The sales threshold reduces the influence of low-volume products.
WITH sold AS (
    SELECT stock_code, description, SUM(quantity) AS units_sold
    FROM dbo.v_sales_lines
    GROUP BY stock_code, description
),
cancelled AS (
    SELECT stock_code, SUM(-quantity) AS units_cancelled
    FROM dbo.v_cancellation_lines
    GROUP BY stock_code
)
SELECT TOP (10) s.stock_code, s.description, s.units_sold,
       COALESCE(c.units_cancelled, 0) AS units_cancelled,
       ROUND(100.0 * COALESCE(c.units_cancelled, 0) / s.units_sold, 1) AS cancel_rate_percentage
FROM sold s
LEFT JOIN cancelled c ON c.stock_code = s.stock_code
WHERE s.units_sold >= 500
ORDER BY cancel_rate_percentage DESC, s.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_code | description | units_sold | units_cancelled | cancel_rate_percentage |
| ---: | --- | ---: | ---: | ---: |
| 23843 | PAPER CRAFT , LITTLE BIRDIE | 80995 | 80995 | 100.00 |
| 84347 | ROTATING SILVER ANGELS T-LIGHT HLDR | 9461 | 9376 | 99.10 |
| 23166 | MEDIUM CERAMIC TOP STORAGE JAR | 78033 | 74494 | 95.50 |
| 23113 | PANTRY CHOPPING BOARD | 1154 | 946 | 82.00 |
| 23055 | IVORY CHANDELIER T-LIGHT HOLDER | 657 | 432 | 65.80 |
| 23056 | FLOWERS CHANDELIER T-LIGHT HOLDER | 963 | 579 | 60.10 |
| 47566B | TEA TIME PARTY BUNTING | 2379 | 1424 | 59.90 |
| 23057 | BEADED CHANDELIER T-LIGHT HOLDER | 773 | 433 | 56.00 |
| 22920 | HERB MARKER BASIL | 3423 | 1527 | 44.60 |
| 22102 | MIRROR MOSAIC T-LIGHT HOLDER | 1622 | 720 | 44.40 |

## Q07 · Orders where the country of the invoice is not the country saved for the customer

~~~sql
-- Q07: Compare invoice countries with each customer's saved country.
-- Differences explain why country totals can vary between reports.
SELECT o.customer_id, c.country AS saved_country, o.country AS invoice_country, COUNT(*) AS invoices
FROM dbo.orders o
INNER JOIN dbo.customers c ON c.customer_id = o.customer_id
WHERE o.country <> c.country
GROUP BY o.customer_id, c.country, o.country
ORDER BY invoices DESC, o.customer_id, o.country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_id | saved_country | invoice_country | invoices |
| ---: | --- | --- | ---: |
| 12457 | Switzerland | Cyprus | 3 |
| 12431 | Australia | Belgium | 2 |
| 12455 | Spain | Cyprus | 2 |
| 12370 | Cyprus | Austria | 1 |
| 12394 | Denmark | Belgium | 1 |
| 12417 | Belgium | Spain | 1 |
| 12422 | Australia | Switzerland | 1 |
| 12429 | Denmark | Austria | 1 |

## Q08 · Customers who have no real sale at all, only cancellations or non product lines (LEFT JOIN + IS NULL)

~~~sql
-- Q08: Count registered customers with no qualifying merchandise sale.
-- This explains the gap between registered customers and active buyers.
SELECT COUNT(*) AS customers_with_no_sale
FROM dbo.customers c
LEFT JOIN (SELECT DISTINCT customer_id FROM dbo.v_sales_lines WHERE customer_id IS NOT NULL) s
       ON s.customer_id = c.customer_id
WHERE s.customer_id IS NULL
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customers_with_no_sale |
| ---: |
| 38 |

## Q09 · SELF JOIN - which products are bought together? (pairs of products in the same invoice)

~~~sql
-- Q09: Count how often pairs of the 30 top-selling products share an invoice.
-- Frequent combinations suggest products to offer together.
WITH top_products AS (
    SELECT TOP (30) stock_code
    FROM dbo.v_sales_lines
    GROUP BY stock_code
    ORDER BY SUM(quantity) DESC, stock_code
),
basket AS (
    SELECT DISTINCT l.invoice_no, l.stock_code
    FROM dbo.v_sales_lines l
    INNER JOIN top_products t ON t.stock_code = l.stock_code
)
SELECT TOP (10) a.stock_code AS product_1, p1.description AS description_1,
       b.stock_code AS product_2, p2.description AS description_2,
       COUNT(*)     AS invoices_together
FROM basket a
INNER JOIN basket   b  ON b.invoice_no = a.invoice_no AND a.stock_code < b.stock_code
INNER JOIN dbo.products p1 ON p1.stock_code = a.stock_code
INNER JOIN dbo.products p2 ON p2.stock_code = b.stock_code
GROUP BY a.stock_code, p1.description, b.stock_code, p2.description
ORDER BY invoices_together DESC, a.stock_code, b.stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| product_1 | description_1 | product_2 | description_2 | invoices_together |
| ---: | --- | --- | --- | ---: |
| 22386 | JUMBO BAG PINK POLKADOT | 85099B | JUMBO BAG RED RETROSPOT | 825 |
| 20725 | LUNCH BAG RED RETROSPOT | 85099B | JUMBO BAG RED RETROSPOT | 579 |
| 23203 | JUMBO BAG VINTAGE DOILY | 85099B | JUMBO BAG RED RETROSPOT | 577 |
| 85099B | JUMBO BAG RED RETROSPOT | 85099F | JUMBO BAG STRAWBERRY | 536 |
| 20724 | RED RETROSPOT CHARLOTTE BAG | 22355 | CHARLOTTE BAG SUKI DESIGN | 507 |
| 21212 | PACK OF 72 RETROSPOT CAKE CASES | 84991 | 60 TEATIME FAIRY CAKE CASES | 453 |
| 21212 | PACK OF 72 RETROSPOT CAKE CASES | 21977 | PACK OF 60 PINK PAISLEY CAKE CASES | 430 |
| 20724 | RED RETROSPOT CHARLOTTE BAG | 85099B | JUMBO BAG RED RETROSPOT | 425 |
| 22197 | POPCORN HOLDER | 85099B | JUMBO BAG RED RETROSPOT | 400 |
| 85099B | JUMBO BAG RED RETROSPOT | 85123A | WHITE HANGING HEART T-LIGHT HOLDER | 398 |

## Q10 · Sales by customer country compared with the number of customers (join + group)

~~~sql
-- Q10: Rank countries by net sales per customer for groups of ten or more.
-- This allows comparison across customer bases of different sizes.
SELECT TOP (10) c.country,
       COUNT(DISTINCT c.customer_id) AS customers,
       ROUND(SUM(n.line_total), 2)   AS net_sales,
       ROUND(SUM(n.line_total) / COUNT(DISTINCT c.customer_id), 2) AS net_sales_per_customer
FROM dbo.customers c
INNER JOIN dbo.v_net_lines n ON n.customer_id = c.customer_id
GROUP BY c.country
HAVING COUNT(DISTINCT c.customer_id) >= 10
ORDER BY net_sales_per_customer DESC, c.country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| country | customers | net_sales | net_sales_per_customer |
| --- | ---: | ---: | ---: |
| Norway | 10 | 32292.96 | 3229.30 |
| Switzerland | 20 | 51758.39 | 2587.92 |
| Germany | 95 | 200619.66 | 2111.79 |
| France | 87 | 181385.54 | 2084.89 |
| Spain | 29 | 53078.25 | 1830.28 |
| United Kingdom | 3942 | 6762926.08 | 1715.61 |
| Belgium | 23 | 35796.40 | 1556.37 |
| Finland | 12 | 18303.54 | 1525.30 |
| Portugal | 19 | 26500.26 | 1394.75 |
| Italy | 14 | 15276.34 | 1091.17 |

## Q11 · JOIN of the sales view and the cancellation view - big sale lines (over 5000 pounds)

~~~sql
-- Q11: Match sale lines above GBP 5,000 to equal cancellations within an hour.
-- Matching buyer, product, quantity and value helps identify likely reversals.
SELECT s.invoice_no AS sale_invoice, c.invoice_no AS cancel_invoice, s.customer_id,
       s.description, s.quantity, s.line_total,
       DATEDIFF(MINUTE, s.invoice_date, c.invoice_date) AS minutes_to_cancel
FROM dbo.v_sales_lines s
INNER JOIN dbo.v_cancellation_lines c
        ON c.customer_id = s.customer_id
       AND c.stock_code  = s.stock_code
       AND c.quantity    = -s.quantity
       AND c.line_total  = -s.line_total
       AND c.invoice_date BETWEEN s.invoice_date AND DATEADD(HOUR, 1, s.invoice_date)
WHERE s.line_total > 5000
ORDER BY s.line_total DESC, s.invoice_no, c.invoice_no
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sale_invoice | cancel_invoice | customer_id | description | quantity | line_total | minutes_to_cancel |
| ---: | --- | ---: | --- | ---: | ---: | ---: |
| 581483 | C581484 | 16446 | PAPER CRAFT , LITTLE BIRDIE | 80995 | 168469.60 | 12 |
| 541431 | C541433 | 12346 | MEDIUM CERAMIC TOP STORAGE JAR | 74215 | 77183.60 | 16 |
