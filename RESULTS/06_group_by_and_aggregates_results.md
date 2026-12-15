# Group by and aggregates

All 15 queries from [06_group_by_and_aggregates.sql](../SQL/06_group_by_and_aggregates.sql) ran on SQL Server 2025 against the supplied CSV. Monetary amounts are in GBP.

## Q01 · The headline numbers of the business (aggregate functions without GROUP BY)

~~~sql
-- Q01: Summarize invoices, customers, products, units and gross sales.
-- These totals provide a baseline for the detailed reports.
SELECT COUNT(DISTINCT invoice_no)  AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       COUNT(DISTINCT stock_code)  AS products_sold,
       SUM(quantity)               AS units_sold,
       ROUND(SUM(line_total), 2)   AS gross_sales,
       ROUND(AVG(line_total), 2)   AS avg_line_value
FROM dbo.v_sales_lines
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoices | customers | products_sold | units_sold | gross_sales | avg_line_value |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 19771 | 4334 | 3900 | 5561219 | 10207201.37 | 19.54 |

## Q02 · Gross sales, cancellations and net sales

~~~sql
-- Q02: Show gross sales, signed cancellations and net sales together.
-- This makes the effect of cancellations easy to verify.
SELECT ROUND((SELECT SUM(line_total) FROM dbo.v_sales_lines), 2)        AS gross_sales,
       ROUND((SELECT SUM(line_total) FROM dbo.v_cancellation_lines), 2) AS cancellations,
       ROUND((SELECT SUM(line_total) FROM dbo.v_net_lines), 2)          AS net_sales
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| gross_sales | cancellations | net_sales |
| ---: | ---: | ---: |
| 10207201.37 | -475901.16 | 9731300.21 |

## Q03 · Sales by month - gross sales, cancellations and net sales (GROUP BY a date part, conditional SUM)

~~~sql
-- Q03: Group invoice counts and sales values by month.
-- Monthly totals show when cancellations had the greatest impact.
SELECT m.sales_month,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       ROUND(SUM(CASE WHEN n.line_type = 'Sale'         THEN n.line_total ELSE 0 END), 2) AS gross_sales,
       ROUND(SUM(CASE WHEN n.line_type = 'Cancellation' THEN n.line_total ELSE 0 END), 2) AS cancellations,
       ROUND(SUM(n.line_total), 2)                                          AS net_sales
FROM dbo.v_net_lines n
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), n.invoice_date, 23), 7) AS sales_month) m
GROUP BY m.sales_month
ORDER BY m.sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | invoices | gross_sales | cancellations | net_sales |
| --- | ---: | ---: | ---: | ---: |
| 2010-12 | 1550 | 775572.23 | -17547.86 | 758024.37 |
| 2011-01 | 1081 | 670361.99 | -91525.05 | 578836.94 |
| 2011-02 | 1093 | 507783.42 | -8335.52 | 499447.90 |
| 2011-03 | 1440 | 689708.49 | -10504.30 | 679204.19 |
| 2011-04 | 1235 | 515354.78 | -33316.06 | 482038.72 |
| 2011-05 | 1668 | 739914.35 | -8948.23 | 730966.12 |
| 2011-06 | 1523 | 697939.48 | -13713.84 | 684225.64 |
| 2011-07 | 1452 | 688144.79 | -11407.26 | 676737.53 |
| 2011-08 | 1339 | 724196.76 | -22926.57 | 701270.19 |
| 2011-09 | 1818 | 1028313.80 | -16980.64 | 1011333.16 |
| 2011-10 | 2005 | 1103310.96 | -41613.03 | 1061697.93 |
| 2011-11 | 2751 | 1452112.69 | -24991.44 | 1427121.25 |
| 2011-12 | 816 | 614487.63 | -174091.36 | 440396.27 |

## Q04 · Sales by quarter (YEAR and DATEPART quarter)

~~~sql
-- Q04: Group gross sales and invoice counts by year and quarter.
-- Keeping the year prevents different years from sharing a quarter.
SELECT CONCAT(YEAR(invoice_date), ' Q', DATEPART(QUARTER, invoice_date)) AS quarter_name,
       ROUND(SUM(line_total), 2)                                         AS gross_sales,
       COUNT(DISTINCT invoice_no)                                        AS invoices
FROM dbo.v_sales_lines
GROUP BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date)
ORDER BY YEAR(invoice_date), DATEPART(QUARTER, invoice_date)
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| quarter_name | gross_sales | invoices |
| --- | ---: | ---: |
| 2010 Q4 | 775572.23 | 1550 |
| 2011 Q1 | 1867853.90 | 3614 |
| 2011 Q2 | 1953208.61 | 4426 |
| 2011 Q3 | 2440655.35 | 4609 |
| 2011 Q4 | 3169911.28 | 5572 |

## Q05 · Sales by weekday (Saturday has no invoices at all)

~~~sql
-- Q05: Compare invoice counts and average values by weekday.
-- This separates busy days from days with larger purchases.
SELECT w.weekday_number,
       DATENAME(WEEKDAY, s.invoice_date) AS weekday_name,
       COUNT(DISTINCT s.invoice_no)      AS invoices,
       ROUND(SUM(s.line_total), 2)       AS gross_sales,
       ROUND(SUM(s.line_total) / COUNT(DISTINCT s.invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines s
CROSS APPLY (SELECT (DATEDIFF(DAY, '19000107', CAST(s.invoice_date AS DATE)) % 7) + 1 AS weekday_number) w
GROUP BY w.weekday_number, DATENAME(WEEKDAY, s.invoice_date)
ORDER BY w.weekday_number
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| weekday_number | weekday_name | invoices | gross_sales | avg_invoice_value |
| ---: | --- | ---: | ---: | ---: |
| 1 | Sunday | 2203 | 798311.50 | 362.37 |
| 2 | Monday | 3076 | 1682764.41 | 547.06 |
| 3 | Tuesday | 3509 | 2084917.06 | 594.16 |
| 4 | Wednesday | 3667 | 1782236.30 | 486.02 |
| 5 | Thursday | 4209 | 2131558.05 | 506.43 |
| 6 | Friday | 3107 | 1727414.05 | 555.97 |

## Q06 · Sales by hour of the day

~~~sql
-- Q06: Group sale invoices and gross sales by hour.
-- This identifies when customers place the most orders.
SELECT DATEPART(HOUR, invoice_date)  AS hour_of_day,
       COUNT(DISTINCT invoice_no)    AS invoices,
       ROUND(SUM(line_total), 2)     AS gross_sales
FROM dbo.v_sales_lines
GROUP BY DATEPART(HOUR, invoice_date)
ORDER BY hour_of_day
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| hour_of_day | invoices | gross_sales |
| ---: | ---: | ---: |
| 6 | 1 | 4.25 |
| 7 | 29 | 30469.21 |
| 8 | 565 | 279297.68 |
| 9 | 1471 | 955625.45 |
| 10 | 2339 | 1401724.03 |
| 11 | 2373 | 1196814.90 |
| 12 | 3204 | 1412890.68 |
| 13 | 2730 | 1220334.17 |
| 14 | 2419 | 1119610.53 |
| 15 | 2308 | 1234064.27 |
| 16 | 1315 | 708470.33 |
| 17 | 662 | 440890.35 |
| 18 | 192 | 139075.83 |
| 19 | 145 | 49098.66 |
| 20 | 18 | 18831.03 |

## Q07 · Top 10 countries by net sales (with the invoice count and the number of customers)

~~~sql
-- Q07: Rank ten countries by net sales and count their invoices and customers.
-- These counts show how many buyers support each market.
SELECT TOP (10) country,
       COUNT(DISTINCT CASE WHEN line_type = 'Sale' THEN invoice_no END) AS invoices,
       COUNT(DISTINCT customer_id)  AS customers,
       ROUND(SUM(line_total), 2)    AS net_sales
FROM dbo.v_net_lines
GROUP BY country
ORDER BY net_sales DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| country | invoices | customers | net_sales |
| --- | ---: | ---: | ---: |
| United Kingdom | 17899 | 3942 | 8241372.41 |
| Netherlands | 93 | 9 | 283479.54 |
| EIRE | 282 | 3 | 259380.02 |
| Germany | 443 | 95 | 200619.66 |
| France | 382 | 87 | 182076.60 |
| Australia | 56 | 9 | 136922.50 |
| Switzerland | 50 | 21 | 52483.05 |
| Spain | 88 | 30 | 51746.65 |
| Belgium | 98 | 25 | 36662.96 |
| Japan | 19 | 8 | 35419.79 |

## Q08 · Average invoice value by country, only countries with 50 or more invoices (HAVING)

~~~sql
-- Q08: Compare average invoice values for countries with at least 50 invoices.
-- The cutoff limits the influence of very small samples.
SELECT country,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total) / COUNT(DISTINCT invoice_no), 2) AS avg_invoice_value
FROM dbo.v_sales_lines
GROUP BY country
HAVING COUNT(DISTINCT invoice_no) >= 50
ORDER BY avg_invoice_value DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| country | invoices | avg_invoice_value |
| --- | ---: | ---: |
| Netherlands | 93 | 3052.57 |
| Australia | 56 | 2466.14 |
| Switzerland | 50 | 1061.31 |
| EIRE | 282 | 960.46 |
| Spain | 88 | 633.03 |
| Portugal | 50 | 539.02 |
| United Kingdom | 17899 | 485.19 |
| France | 382 | 482.97 |
| Germany | 443 | 463.61 |
| Belgium | 98 | 376.81 |

## Q09 · Top 10 products by net sales (net = after the cancellations)

~~~sql
-- Q09: Rank the ten products with the highest net sales.
-- Including cancellations shows how much revenue each product retained.
SELECT TOP (10) stock_code, description,
       SUM(quantity)             AS net_units,
       ROUND(SUM(line_total), 2) AS net_sales
FROM dbo.v_net_lines
GROUP BY stock_code, description
ORDER BY net_sales DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_code | description | net_units | net_sales |
| ---: | --- | ---: | ---: |
| 22423 | REGENCY CAKESTAND 3 TIER | 12996 | 164459.49 |
| 47566 | PARTY BUNTING | 18006 | 98243.88 |
| 85123A | WHITE HANGING HEART T-LIGHT HOLDER | 35063 | 97838.45 |
| 85099B | JUMBO BAG RED RETROSPOT | 47256 | 92175.79 |
| 23084 | RABBIT NIGHT LIGHT | 30631 | 66661.63 |
| 22086 | PAPER CHAIN KIT 50'S CHRISTMAS | 18876 | 63715.24 |
| 84879 | ASSORTED COLOUR BIRD ORNAMENT | 36282 | 58792.42 |
| 79321 | CHILLI LIGHTS | 10222 | 53746.66 |
| 22197 | POPCORN HOLDER | 56427 | 50967.92 |
| 23298 | SPOTTY BUNTING | 8356 | 42665.37 |

## Q10 · Top 10 products by net units sold

~~~sql
-- Q10: Rank the ten products with the most units sold after cancellations.
-- This prevents reversed bulk purchases from inflating demand.
SELECT TOP (10) stock_code, description, SUM(quantity) AS net_units
FROM dbo.v_net_lines
GROUP BY stock_code, description
ORDER BY net_units DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_code | description | net_units |
| ---: | --- | ---: |
| 22197 | POPCORN HOLDER | 56427 |
| 84077 | WORLD WAR 2 GLIDERS ASSTD DESIGNS | 53751 |
| 85099B | JUMBO BAG RED RETROSPOT | 47256 |
| 84879 | ASSORTED COLOUR BIRD ORNAMENT | 36282 |
| 21212 | PACK OF 72 RETROSPOT CAKE CASES | 36016 |
| 85123A | WHITE HANGING HEART T-LIGHT HOLDER | 35063 |
| 23084 | RABBIT NIGHT LIGHT | 30631 |
| 22492 | MINI PAINT SET VINTAGE | 26437 |
| 22616 | PACK OF 12 LONDON TISSUES | 26095 |
| 21977 | PACK OF 60 PINK PAISLEY CAKE CASES | 24719 |

## Q11 · Sales lines in price bands (CASE made once with CROSS APPLY, then GROUP BY)

~~~sql
-- Q11: Group line counts, units and sales into five price bands.
-- This shows which price ranges contribute the most revenue.
SELECT b.price_band,
       COUNT(*)                        AS line_count,
       SUM(s.quantity)                 AS units,
       ROUND(SUM(s.line_total), 2)     AS gross_sales
FROM dbo.v_sales_lines s
CROSS APPLY (SELECT CASE WHEN s.unit_price < 1  THEN '1: under 1'
                         WHEN s.unit_price < 3  THEN '2: 1 to 2.99'
                         WHEN s.unit_price < 5  THEN '3: 3 to 4.99'
                         WHEN s.unit_price < 10 THEN '4: 5 to 9.99'
                         ELSE '5: 10 and above' END AS price_band) b
GROUP BY b.price_band
ORDER BY b.price_band
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| price_band | line_count | units | gross_sales |
| --- | ---: | ---: | ---: |
| 1: under 1 | 109474 | 2104348 | 1096786.07 |
| 2: 1 to 2.99 | 236539 | 2677747 | 4708147.11 |
| 3: 3 to 4.99 | 93430 | 511833 | 2079311.52 |
| 4: 5 to 9.99 | 61244 | 209743 | 1504318.66 |
| 5: 10 and above | 21815 | 57548 | 818638.01 |

## Q12 · The cancellations by month (value and number of lines)

~~~sql
-- Q12: Count cancelled lines and sum their signed values each month.
-- This helps distinguish frequent cancellations from expensive ones.
SELECT m.cancel_month,
       COUNT(*)                   AS cancelled_lines,
       ROUND(SUM(c.line_total), 2) AS cancelled_value
FROM dbo.v_cancellation_lines c
CROSS APPLY (SELECT LEFT(CONVERT(CHAR(10), c.invoice_date, 23), 7) AS cancel_month) m
GROUP BY m.cancel_month
ORDER BY m.cancel_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| cancel_month | cancelled_lines | cancelled_value |
| --- | ---: | ---: |
| 2010-12 | 689 | -17547.86 |
| 2011-01 | 678 | -91525.05 |
| 2011-02 | 414 | -8335.52 |
| 2011-03 | 639 | -10504.30 |
| 2011-04 | 530 | -33316.06 |
| 2011-05 | 558 | -8948.23 |
| 2011-06 | 667 | -13713.84 |
| 2011-07 | 641 | -11407.26 |
| 2011-08 | 616 | -22926.57 |
| 2011-09 | 756 | -16980.64 |
| 2011-10 | 1120 | -41613.03 |
| 2011-11 | 1013 | -24991.44 |
| 2011-12 | 347 | -174091.36 |

## Q13 · How many invoices does a customer have? (distribution with a sub query)

~~~sql
-- Q13: Count customers by the number of distinct sale invoices they placed.
-- The first ten groups show how common repeat purchases are.
SELECT TOP (10) invoices_per_customer, COUNT(*) AS customers
FROM (SELECT customer_id, COUNT(DISTINCT invoice_no) AS invoices_per_customer
      FROM dbo.v_sales_lines
      WHERE customer_id IS NOT NULL
      GROUP BY customer_id) t
GROUP BY invoices_per_customer
ORDER BY invoices_per_customer
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoices_per_customer | customers |
| ---: | ---: |
| 1 | 1506 |
| 2 | 831 |
| 3 | 501 |
| 4 | 395 |
| 5 | 236 |
| 6 | 173 |
| 7 | 139 |
| 8 | 98 |
| 9 | 69 |
| 10 | 54 |

## Q14 · The customers by country (from the customers table)

~~~sql
-- Q14: List the eight countries with the most registered customers.
-- This shows where the customer base is concentrated.
SELECT TOP (8) country, COUNT(*) AS customers
FROM dbo.customers
GROUP BY country
ORDER BY customers DESC, country;
~~~

| country | customers |
| --- | ---: |
| United Kingdom | 3950 |
| Germany | 95 |
| France | 87 |
| Spain | 30 |
| Belgium | 23 |
| Switzerland | 20 |
| Portugal | 19 |
| Italy | 15 |

## Q15 · Units per invoice line - how big are the orders? (MIN, MAX, AVG)

~~~sql
-- Q15: Calculate the range and average of line quantities and the average price.
-- Casting quantities to decimals preserves fractional averages.
SELECT MIN(quantity) AS min_units, MAX(quantity) AS max_units,
       ROUND(AVG(CAST(quantity AS DECIMAL(18,2))), 2) AS avg_units, ROUND(AVG(unit_price), 2) AS avg_price
FROM dbo.v_sales_lines
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| min_units | max_units | avg_units | avg_price |
| ---: | ---: | ---: | ---: |
| 1 | 80995 | 10.64 | 3.27 |
