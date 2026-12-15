# Business insights

All 15 queries from [08_business_insights.sql](../SQL/08_business_insights.sql) ran on SQL Server 2025 against the supplied CSV. Monetary amounts are in GBP.

## Q01 · Monthly net sales with the growth against the last month (LAG)

~~~sql
-- Q01: Use LAG to calculate monthly net sales growth.
-- This highlights changes in demand, though December 2011 covers only nine days.
WITH monthly AS (
    SELECT LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month, CONVERT(DECIMAL(19,2), SUM(line_total)) AS net_sales
    FROM dbo.v_net_lines
    GROUP BY LEFT(CONVERT(CHAR(10), invoice_date, 23), 7)
), monthly_with_previous AS (
    SELECT sales_month, net_sales,
           LAG(net_sales) OVER (ORDER BY sales_month) AS previous_month_net_sales
    FROM monthly
)
SELECT sales_month,
       ROUND(net_sales, 2) AS net_sales,
       ROUND(100.0 * (net_sales - previous_month_net_sales)
             / NULLIF(previous_month_net_sales, 0), 1) AS growth_percentage
FROM monthly_with_previous
ORDER BY sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | net_sales | growth_percentage |
| --- | ---: | --- |
| 2010-12 | 758024.37 | NULL |
| 2011-01 | 578836.94 | -23.60 |
| 2011-02 | 499447.90 | -13.70 |
| 2011-03 | 679204.19 | 36.00 |
| 2011-04 | 482038.72 | -29.00 |
| 2011-05 | 730966.12 | 51.60 |
| 2011-06 | 684225.64 | -6.40 |
| 2011-07 | 676737.53 | -1.10 |
| 2011-08 | 701270.19 | 3.60 |
| 2011-09 | 1011333.16 | 44.20 |
| 2011-10 | 1061697.93 | 5.00 |
| 2011-11 | 1427121.25 | 34.40 |
| 2011-12 | 440396.27 | -69.10 |

## Q02 · Running total of the net sales (SUM OVER)

~~~sql
-- Q02: Accumulate monthly net sales in date order.
-- The running total shows how revenue built up during the period.
WITH monthly AS (
    SELECT LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month, SUM(line_total) AS net_sales
    FROM dbo.v_net_lines
    GROUP BY LEFT(CONVERT(CHAR(10), invoice_date, 23), 7)
)
SELECT sales_month,
       ROUND(net_sales, 2) AS net_sales,
       ROUND(SUM(net_sales) OVER (ORDER BY sales_month), 2) AS cumulative_net_sales
FROM monthly
ORDER BY sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | net_sales | cumulative_net_sales |
| --- | ---: | ---: |
| 2010-12 | 758024.37 | 758024.37 |
| 2011-01 | 578836.94 | 1336861.31 |
| 2011-02 | 499447.90 | 1836309.21 |
| 2011-03 | 679204.19 | 2515513.40 |
| 2011-04 | 482038.72 | 2997552.12 |
| 2011-05 | 730966.12 | 3728518.24 |
| 2011-06 | 684225.64 | 4412743.88 |
| 2011-07 | 676737.53 | 5089481.41 |
| 2011-08 | 701270.19 | 5790751.60 |
| 2011-09 | 1011333.16 | 6802084.76 |
| 2011-10 | 1061697.93 | 7863782.69 |
| 2011-11 | 1427121.25 | 9290903.94 |
| 2011-12 | 440396.27 | 9731300.21 |

## Q03 · Seasonality - how much of the net sales of Jan-Nov 2011 came in September, October and November?

~~~sql
-- Q03: Measure how much of January-November 2011 net sales came from September through November.
-- This measures seasonal concentration while excluding the partial December.
SELECT ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END), 2) AS sep_to_nov_sales,
       ROUND(SUM(line_total), 2)                                                              AS jan_to_nov_sales,
       ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END) / NULLIF(SUM(line_total), 0) * 100, 1) AS sep_to_nov_percentage
FROM dbo.v_net_lines
WHERE invoice_date >= '2011-01-01' AND invoice_date < '2011-12-01'
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sep_to_nov_sales | jan_to_nov_sales | sep_to_nov_percentage |
| ---: | ---: | ---: |
| 3500152.34 | 8532879.57 | 41.00 |

## Q04 · Average invoice value and average lines per invoice by month

~~~sql
-- Q04: Calculate monthly averages for invoice value and line count.
-- Comparing both helps explain whether larger baskets accompany higher spending.
SELECT LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month,
       COUNT(DISTINCT invoice_no)                   AS invoices,
       ROUND(SUM(line_total) / COUNT(DISTINCT invoice_no), 2)        AS avg_invoice_value,
       ROUND(1.0 * COUNT(*) / COUNT(DISTINCT invoice_no), 1)         AS avg_lines_per_invoice
FROM dbo.v_sales_lines
GROUP BY LEFT(CONVERT(CHAR(10), invoice_date, 23), 7)
ORDER BY sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | invoices | avg_invoice_value | avg_lines_per_invoice |
| --- | ---: | ---: | ---: |
| 2010-12 | 1550 | 500.37 | 26.30 |
| 2011-01 | 1081 | 620.13 | 31.40 |
| 2011-02 | 1093 | 464.58 | 24.50 |
| 2011-03 | 1440 | 478.96 | 24.50 |
| 2011-04 | 1235 | 417.29 | 23.30 |
| 2011-05 | 1668 | 443.59 | 21.40 |
| 2011-06 | 1523 | 458.27 | 23.30 |
| 2011-07 | 1452 | 473.93 | 26.30 |
| 2011-08 | 1339 | 540.85 | 25.50 |
| 2011-09 | 1818 | 565.63 | 26.80 |
| 2011-10 | 2005 | 550.28 | 29.10 |
| 2011-11 | 2751 | 527.85 | 29.70 |
| 2011-12 | 816 | 753.05 | 30.30 |

## Q05 · The 10 best customers by net spend and their share of all the customer sales

~~~sql
-- Q05: Rank ten customers by net spending and calculate their revenue shares.
-- This measures reliance on the largest registered buyers.
WITH customer_sales AS (
    SELECT customer_id, SUM(line_total) AS net_spend
    FROM dbo.v_net_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
)
SELECT TOP (10) customer_id,
       ROUND(net_spend, 2) AS net_spend,
       ROUND(net_spend / NULLIF(SUM(net_spend) OVER (), 0) * 100, 2) AS share_percentage
FROM customer_sales
ORDER BY net_spend DESC, customer_id
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_id | net_spend | share_percentage |
| ---: | ---: | ---: |
| 14646 | 278778.02 | 3.39 |
| 18102 | 259657.30 | 3.16 |
| 17450 | 189575.53 | 2.30 |
| 14911 | 128768.24 | 1.57 |
| 12415 | 123638.18 | 1.50 |
| 14156 | 113685.77 | 1.38 |
| 17511 | 88138.20 | 1.07 |
| 16684 | 65920.12 | 0.80 |
| 13694 | 62961.54 | 0.77 |
| 16029 | 60369.93 | 0.73 |

## Q06 · Pareto - the share of the net sales of every 20% group of customers (NTILE)

~~~sql
-- Q06: Split customers into five nearly equal groups by net spending.
-- Each group's sales share shows how concentrated customer revenue is.
WITH customer_sales AS (
    SELECT customer_id, SUM(line_total) AS net_spend
    FROM dbo.v_net_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
grouped AS (
    SELECT net_spend, NTILE(5) OVER (ORDER BY net_spend DESC, customer_id) AS customer_group
    FROM customer_sales
)
SELECT customer_group,
       COUNT(*)                                                     AS customers,
       ROUND(SUM(net_spend), 2)                                     AS net_sales,
       ROUND(SUM(net_spend) / NULLIF(SUM(SUM(net_spend)) OVER (), 0) * 100, 1) AS share_percentage
FROM grouped
GROUP BY customer_group
ORDER BY customer_group
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_group | customers | net_sales | share_percentage |
| ---: | ---: | ---: | ---: |
| 1 | 873 | 6079102.66 | 73.90 |
| 2 | 873 | 1165852.85 | 14.20 |
| 3 | 872 | 569140.64 | 6.90 |
| 4 | 872 | 295638.23 | 3.60 |
| 5 | 872 | 116123.05 | 1.40 |

## Q07 · Repeat customers - one invoice against more than one invoice

~~~sql
-- Q07: Compare customers with one invoice against those with repeat purchases.
-- Their sales shares show how much revenue comes from returning buyers.
WITH customer_orders AS (
    SELECT customer_id, COUNT(DISTINCT invoice_no) AS invoices, SUM(line_total) AS gross_sales
    FROM dbo.v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
typed AS (
    SELECT CASE WHEN invoices = 1 THEN 'One invoice only' ELSE 'Repeat customer (2+ invoices)' END AS customer_type,
           gross_sales
    FROM customer_orders
)
SELECT customer_type,
       COUNT(*)                                                   AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS customer_percentage,
       ROUND(SUM(gross_sales), 2)                                 AS gross_sales,
       ROUND(SUM(gross_sales) / NULLIF(SUM(SUM(gross_sales)) OVER (), 0) * 100, 1) AS sales_percentage
FROM typed
GROUP BY customer_type
ORDER BY customer_type
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| customer_type | customers | customer_percentage | gross_sales | sales_percentage |
| --- | ---: | ---: | ---: | ---: |
| One invoice only | 1506 | 34.70 | 626902.90 | 7.20 |
| Repeat customer (2+ invoices) | 2828 | 65.30 | 8070705.24 | 92.80 |

## Q08 · Customer segments with recency, frequency and money (RFM)

~~~sql
-- Q08: Group buyers by purchase recency and frequency, then total their spending.
-- This helps identify loyal customers and those at risk of leaving.
WITH rfm AS (
    SELECT customer_id,
           DATEDIFF(DAY, MAX(invoice_date), '2011-12-10') AS recency_days,
           COUNT(DISTINCT invoice_no)                     AS frequency,
           SUM(line_total)                                AS monetary
    FROM dbo.v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
segments AS (
    SELECT customer_id, recency_days, frequency, monetary,
           CASE WHEN recency_days <= 30  AND frequency >= 5 THEN '1 Champions'
                WHEN recency_days <= 90  AND frequency >= 4 THEN '2 Loyal'
                WHEN recency_days <= 90  AND frequency = 1  THEN '3 New'
                WHEN recency_days >  180                    THEN '5 Lost'
                WHEN recency_days >  90  AND frequency >= 3 THEN '4 At risk'
                ELSE '6 Others' END AS segment
    FROM rfm
)
SELECT segment,
       COUNT(*)                                   AS customers,
       ROUND(AVG(CAST(recency_days AS DECIMAL(18,2))), 0) AS avg_recency_days,
       ROUND(AVG(CAST(frequency AS DECIMAL(18,2))), 1)    AS avg_invoices,
       ROUND(SUM(monetary), 2)                    AS gross_sales,
       ROUND(SUM(monetary) / NULLIF(SUM(SUM(monetary)) OVER (), 0) * 100, 1) AS sales_percentage
FROM segments
GROUP BY segment
ORDER BY segment
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| segment | customers | avg_recency_days | avg_invoices | gross_sales | sales_percentage |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 Champions | 780 | 12.00 | 12.50 | 5256581.37 | 60.40 |
| 2 Loyal | 576 | 40.00 | 5.50 | 1271086.52 | 14.60 |
| 3 New | 651 | 46.00 | 1.00 | 258914.97 | 3.00 |
| 4 At risk | 195 | 126.00 | 4.20 | 269218.18 | 3.10 |
| 5 Lost | 863 | 270.00 | 1.50 | 514505.41 | 5.90 |
| 6 Others | 1269 | 67.00 | 2.10 | 1127301.69 | 13.00 |

## Q09 · New and returning customers by month (first invoice month of every customer)

~~~sql
-- Q09: Count first-time and returning buyers in each month.
-- This shows whether activity comes from new or existing customers.
WITH first_month AS (
    SELECT customer_id, LEFT(CONVERT(CHAR(10), MIN(invoice_date), 23), 7) AS first_month
    FROM dbo.v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
monthly_customers AS (
    SELECT DISTINCT customer_id, LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month
    FROM dbo.v_sales_lines
    WHERE customer_id IS NOT NULL
)
SELECT m.sales_month,
       SUM(CASE WHEN m.sales_month =  f.first_month THEN 1 ELSE 0 END) AS new_customers,
       SUM(CASE WHEN m.sales_month <> f.first_month THEN 1 ELSE 0 END) AS returning_customers
FROM monthly_customers m
INNER JOIN first_month f ON f.customer_id = m.customer_id
GROUP BY m.sales_month
ORDER BY m.sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | new_customers | returning_customers |
| --- | ---: | ---: |
| 2010-12 | 884 | 0 |
| 2011-01 | 416 | 323 |
| 2011-02 | 380 | 377 |
| 2011-03 | 452 | 521 |
| 2011-04 | 300 | 553 |
| 2011-05 | 284 | 770 |
| 2011-06 | 242 | 748 |
| 2011-07 | 187 | 759 |
| 2011-08 | 169 | 764 |
| 2011-09 | 299 | 960 |
| 2011-10 | 357 | 1004 |
| 2011-11 | 323 | 1337 |
| 2011-12 | 41 | 573 |

## Q10 · Best selling product of every month by net sales (ROW_NUMBER)

~~~sql
-- Q10: Rank products by net sales within each month and select the leader.
-- Monthly winners reveal how demand shifts across seasons.
WITH product_month AS (
    SELECT LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month, stock_code, description, SUM(line_total) AS net_sales
    FROM dbo.v_net_lines
    GROUP BY LEFT(CONVERT(CHAR(10), invoice_date, 23), 7), stock_code, description
),
ranked AS (
    SELECT sales_month, stock_code, description, net_sales,
           ROW_NUMBER() OVER (PARTITION BY sales_month ORDER BY net_sales DESC, stock_code) AS rank_in_month
    FROM product_month
)
SELECT sales_month, stock_code, description, ROUND(net_sales, 2) AS net_sales
FROM ranked
WHERE rank_in_month = 1
ORDER BY sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | stock_code | description | net_sales |
| --- | ---: | --- | ---: |
| 2010-12 | 22423 | REGENCY CAKESTAND 3 TIER | 26722.16 |
| 2011-01 | 85123A | WHITE HANGING HEART T-LIGHT HOLDER | 15174.26 |
| 2011-02 | 22423 | REGENCY CAKESTAND 3 TIER | 10491.54 |
| 2011-03 | 22423 | REGENCY CAKESTAND 3 TIER | 16817.85 |
| 2011-04 | 22423 | REGENCY CAKESTAND 3 TIER | 14280.90 |
| 2011-05 | 47566 | PARTY BUNTING | 19093.30 |
| 2011-06 | 47566 | PARTY BUNTING | 12452.17 |
| 2011-07 | 47566 | PARTY BUNTING | 14576.50 |
| 2011-08 | 85099B | JUMBO BAG RED RETROSPOT | 10441.77 |
| 2011-09 | 23243 | SET OF TEA COFFEE SUGAR TINS PANTRY | 9971.51 |
| 2011-10 | 22423 | REGENCY CAKESTAND 3 TIER | 12635.34 |
| 2011-11 | 23084 | RABBIT NIGHT LIGHT | 34343.77 |
| 2011-12 | 23084 | RABBIT NIGHT LIGHT | 9603.45 |

## Q11 · The United Kingdom against the other countries

~~~sql
-- Q11: Compare UK invoices and net sales with all other countries combined.
-- This measures how much the business depends on its home market.
SELECT k.market,
       COUNT(DISTINCT CASE WHEN n.line_type = 'Sale' THEN n.invoice_no END) AS invoices,
       COUNT(DISTINCT n.customer_id)                                        AS customers,
       ROUND(SUM(n.line_total), 2)                                          AS net_sales,
       ROUND(SUM(n.line_total) / NULLIF(SUM(SUM(n.line_total)) OVER (), 0) * 100, 1) AS sales_percentage
FROM dbo.v_net_lines n
CROSS APPLY (SELECT CASE WHEN n.country = 'United Kingdom' THEN 'United Kingdom' ELSE 'Other countries' END AS market) k
GROUP BY k.market
ORDER BY k.market
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| market | invoices | customers | net_sales | sales_percentage |
| --- | ---: | ---: | ---: | ---: |
| Other countries | 1872 | 420 | 1489927.80 | 15.30 |
| United Kingdom | 17899 | 3942 | 8241372.41 | 84.70 |

## Q12 · How big are the invoices? invoices grouped by the number of units

~~~sql
-- Q12: Group invoices by total units and calculate each group's sales share.
-- This shows how much revenue comes from large orders.
WITH invoice_size AS (
    SELECT invoice_no, SUM(quantity) AS units, SUM(line_total) AS invoice_value
    FROM dbo.v_sales_lines
    GROUP BY invoice_no
),
banded AS (
    SELECT invoice_value,
           CASE WHEN units < 50   THEN '1: under 50 units'
                WHEN units < 200  THEN '2: 50 to 199 units'
                WHEN units < 500  THEN '3: 200 to 499 units'
                ELSE '4: 500 units and more' END AS invoice_size
    FROM invoice_size
)
SELECT invoice_size,
       COUNT(*)                                                             AS invoices,
       ROUND(AVG(invoice_value), 2)                                         AS avg_invoice_value,
       ROUND(SUM(invoice_value) / NULLIF(SUM(SUM(invoice_value)) OVER (), 0) * 100, 1) AS sales_percentage
FROM banded
GROUP BY invoice_size
ORDER BY invoice_size
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_size | invoices | avg_invoice_value | sales_percentage |
| --- | ---: | ---: | ---: |
| 1: under 50 units | 3502 | 81.63 | 2.80 |
| 2: 50 to 199 units | 8405 | 258.28 | 21.30 |
| 3: 200 to 499 units | 5665 | 528.51 | 29.30 |
| 4: 500 units and more | 2199 | 2163.02 | 46.60 |

## Q13 · The cancellation rate (cancelled value as a percentage of the gross sales) of the 8 biggest countries

~~~sql
-- Q13: Calculate cancellation value as a percentage of gross sales in eight leading markets.
-- Rates make cancellation patterns comparable across markets of different sizes.
SELECT TOP (8) country,
       ROUND(SUM(CASE WHEN line_type = 'Sale' THEN line_total ELSE 0 END), 2)         AS gross_sales,
       ROUND(-SUM(CASE WHEN line_type = 'Cancellation' THEN line_total ELSE 0 END), 2) AS cancelled_value,
       ROUND(-SUM(CASE WHEN line_type = 'Cancellation' THEN line_total ELSE 0 END)
             / NULLIF(SUM(CASE WHEN line_type = 'Sale' THEN line_total ELSE 0 END), 0) * 100, 1)  AS cancel_percentage
FROM dbo.v_net_lines
GROUP BY country
ORDER BY gross_sales DESC, country
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| country | gross_sales | cancelled_value | cancel_percentage |
| --- | ---: | ---: | ---: |
| United Kingdom | 8684425.72 | 443053.31 | 5.10 |
| Netherlands | 283889.34 | 409.80 | 0.10 |
| EIRE | 270850.86 | 11470.84 | 4.20 |
| Germany | 205381.15 | 4761.49 | 2.30 |
| France | 184493.00 | 2416.40 | 1.30 |
| Australia | 138103.81 | 1181.31 | 0.90 |
| Spain | 55706.56 | 3959.91 | 7.10 |
| Switzerland | 53065.60 | 582.55 | 1.10 |

## Q14 · What share of the gross sales is made by the products of the Christmas season?

~~~sql
-- Q14: Measure monthly sales of products named with CHRISTMAS, XMAS or SNOW.
-- Their share of gross sales highlights seasonal buying patterns.
SELECT LEFT(CONVERT(CHAR(10), invoice_date, 23), 7) AS sales_month,
       ROUND(SUM(CASE WHEN description LIKE '%CHRISTMAS%' OR description LIKE '%XMAS%' OR description LIKE '%SNOW%'
                      THEN line_total ELSE 0 END), 2) AS christmas_sales,
       ROUND(SUM(CASE WHEN description LIKE '%CHRISTMAS%' OR description LIKE '%XMAS%' OR description LIKE '%SNOW%'
                      THEN line_total ELSE 0 END) / NULLIF(SUM(line_total), 0) * 100, 1) AS christmas_percentage
FROM dbo.v_sales_lines
GROUP BY LEFT(CONVERT(CHAR(10), invoice_date, 23), 7)
ORDER BY sales_month
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| sales_month | christmas_sales | christmas_percentage |
| --- | ---: | ---: |
| 2010-12 | 41328.26 | 5.30 |
| 2011-01 | 1966.41 | 0.30 |
| 2011-02 | 716.05 | 0.10 |
| 2011-03 | 856.87 | 0.10 |
| 2011-04 | 597.82 | 0.10 |
| 2011-05 | 1616.59 | 0.20 |
| 2011-06 | 3557.62 | 0.50 |
| 2011-07 | 12776.54 | 1.90 |
| 2011-08 | 24854.56 | 3.40 |
| 2011-09 | 82903.81 | 8.10 |
| 2011-10 | 103605.16 | 9.40 |
| 2011-11 | 162117.78 | 11.20 |
| 2011-12 | 37051.44 | 6.00 |

## Q15 · The busiest weekday and hour together (top 5 slots by invoices)

~~~sql
-- Q15: Rank the five busiest weekday and hour combinations by invoice count.
-- These peak periods can guide staffing decisions.
SELECT TOP (5) DATENAME(WEEKDAY, invoice_date) AS weekday_name, DATEPART(HOUR, invoice_date) AS hour_of_day,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total), 2)  AS gross_sales
FROM dbo.v_sales_lines
GROUP BY DATENAME(WEEKDAY, invoice_date), DATEPART(HOUR, invoice_date)
ORDER BY invoices DESC, weekday_name, hour_of_day
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| weekday_name | hour_of_day | invoices | gross_sales |
| --- | ---: | ---: | ---: |
| Wednesday | 12 | 626 | 288091.95 |
| Thursday | 12 | 591 | 283816.08 |
| Tuesday | 12 | 552 | 260270.72 |
| Wednesday | 13 | 508 | 229951.49 |
| Tuesday | 13 | 499 | 231156.34 |
