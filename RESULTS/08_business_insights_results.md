# Business insights - results

Output of `SQL/08_business_insights.sql`, run on the cleaned data. Every block is the query followed by its result.

## Q01: monthly net sales with the growth against the last month (LAG)

```sql
-- Q01: monthly net sales with the growth against the last month (LAG)
-- (December 2011 is only 9 days, so its fall is not a real fall)
WITH monthly AS (
    SELECT DATE_FORMAT(invoice_date, '%Y-%m') AS month, SUM(line_total) AS net_sales
    FROM v_net_lines
    GROUP BY DATE_FORMAT(invoice_date, '%Y-%m')
)
SELECT month,
       ROUND(net_sales, 2) AS net_sales,
       ROUND((net_sales - LAG(net_sales) OVER (ORDER BY month)) / LAG(net_sales) OVER (ORDER BY month) * 100, 1) AS growth_percentage
FROM monthly
ORDER BY month;
```

```text
+---------+------------+-------------------+
| month   | net_sales  | growth_percentage |
+---------+------------+-------------------+
| 2010-12 |  758024.37 |              NULL |
| 2011-01 |  578836.94 |             -23.6 |
| 2011-02 |  499447.90 |             -13.7 |
| 2011-03 |  679204.19 |              36.0 |
| 2011-04 |  482038.72 |             -29.0 |
| 2011-05 |  730966.12 |              51.6 |
| 2011-06 |  684225.64 |              -6.4 |
| 2011-07 |  676737.53 |              -1.1 |
| 2011-08 |  701270.19 |               3.6 |
| 2011-09 | 1011333.16 |              44.2 |
| 2011-10 | 1061697.93 |               5.0 |
| 2011-11 | 1427121.25 |              34.4 |
| 2011-12 |  440396.27 |             -69.1 |
+---------+------------+-------------------+
```

## Q02: running total of the net sales (SUM OVER)

```sql
-- Q02: running total of the net sales (SUM OVER)
WITH monthly AS (
    SELECT DATE_FORMAT(invoice_date, '%Y-%m') AS month, SUM(line_total) AS net_sales
    FROM v_net_lines
    GROUP BY DATE_FORMAT(invoice_date, '%Y-%m')
)
SELECT month,
       ROUND(net_sales, 2) AS net_sales,
       ROUND(SUM(net_sales) OVER (ORDER BY month), 2) AS cumulative_net_sales
FROM monthly
ORDER BY month;
```

```text
+---------+------------+----------------------+
| month   | net_sales  | cumulative_net_sales |
+---------+------------+----------------------+
| 2010-12 |  758024.37 |            758024.37 |
| 2011-01 |  578836.94 |           1336861.31 |
| 2011-02 |  499447.90 |           1836309.21 |
| 2011-03 |  679204.19 |           2515513.40 |
| 2011-04 |  482038.72 |           2997552.12 |
| 2011-05 |  730966.12 |           3728518.24 |
| 2011-06 |  684225.64 |           4412743.88 |
| 2011-07 |  676737.53 |           5089481.41 |
| 2011-08 |  701270.19 |           5790751.60 |
| 2011-09 | 1011333.16 |           6802084.76 |
| 2011-10 | 1061697.93 |           7863782.69 |
| 2011-11 | 1427121.25 |           9290903.94 |
| 2011-12 |  440396.27 |           9731300.21 |
+---------+------------+----------------------+
```

## Q03: seasonality - how much of the net sales of Jan-Nov 2011 came in September, October and November?

```sql
-- Q03: seasonality - how much of the net sales of Jan-Nov 2011 came in September, October and November?
SELECT ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END), 2) AS sep_to_nov_sales,
       ROUND(SUM(line_total), 2)                                                              AS jan_to_nov_sales,
       ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END) / SUM(line_total) * 100, 1) AS sep_to_nov_percentage
FROM v_net_lines
WHERE invoice_date >= '2011-01-01' AND invoice_date < '2011-12-01';
```

```text
+------------------+------------------+-----------------------+
| sep_to_nov_sales | jan_to_nov_sales | sep_to_nov_percentage |
+------------------+------------------+-----------------------+
|       3500152.34 |       8532879.57 |                  41.0 |
+------------------+------------------+-----------------------+
```

## Q04: average invoice value and average lines per invoice by month

```sql
-- Q04: average invoice value and average lines per invoice by month
SELECT DATE_FORMAT(invoice_date, '%Y-%m')        AS month,
       COUNT(DISTINCT invoice_no)                AS invoices,
       ROUND(SUM(line_total) / COUNT(DISTINCT invoice_no), 2) AS avg_invoice_value,
       ROUND(COUNT(*) / COUNT(DISTINCT invoice_no), 1)        AS avg_lines_per_invoice
FROM v_sales_lines
GROUP BY DATE_FORMAT(invoice_date, '%Y-%m')
ORDER BY month;
```

```text
+---------+----------+-------------------+-----------------------+
| month   | invoices | avg_invoice_value | avg_lines_per_invoice |
+---------+----------+-------------------+-----------------------+
| 2010-12 |     1550 |            500.37 |                  26.3 |
| 2011-01 |     1081 |            620.13 |                  31.4 |
| 2011-02 |     1093 |            464.58 |                  24.5 |
| 2011-03 |     1440 |            478.96 |                  24.5 |
| 2011-04 |     1235 |            417.29 |                  23.3 |
| 2011-05 |     1668 |            443.59 |                  21.4 |
| 2011-06 |     1523 |            458.27 |                  23.3 |
| 2011-07 |     1452 |            473.93 |                  26.3 |
| 2011-08 |     1339 |            540.85 |                  25.5 |
| 2011-09 |     1818 |            565.63 |                  26.8 |
| 2011-10 |     2005 |            550.28 |                  29.1 |
| 2011-11 |     2751 |            527.85 |                  29.7 |
| 2011-12 |      816 |            753.05 |                  30.3 |
+---------+----------+-------------------+-----------------------+
```

## Q05: the 10 best customers by net spend and their share of all the customer sales

```sql
-- Q05: the 10 best customers by net spend and their share of all the customer sales
WITH customer_sales AS (
    SELECT customer_id, SUM(line_total) AS net_spend
    FROM v_net_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
)
SELECT customer_id,
       ROUND(net_spend, 2) AS net_spend,
       ROUND(net_spend / (SELECT SUM(net_spend) FROM customer_sales) * 100, 2) AS share_percentage
FROM customer_sales
ORDER BY net_spend DESC
LIMIT 10;
```

```text
+-------------+-----------+------------------+
| customer_id | net_spend | share_percentage |
+-------------+-----------+------------------+
|       14646 | 278778.02 |             3.39 |
|       18102 | 259657.30 |             3.16 |
|       17450 | 189575.53 |             2.30 |
|       14911 | 128768.24 |             1.57 |
|       12415 | 123638.18 |             1.50 |
|       14156 | 113685.77 |             1.38 |
|       17511 |  88138.20 |             1.07 |
|       16684 |  65920.12 |             0.80 |
|       13694 |  62961.54 |             0.77 |
|       16029 |  60369.93 |             0.73 |
+-------------+-----------+------------------+
```

## Q06: Pareto - the share of the net sales of every 20% group of customers (NTILE)

```sql
-- Q06: Pareto - the share of the net sales of every 20% group of customers (NTILE)
WITH customer_sales AS (
    SELECT customer_id, SUM(line_total) AS net_spend
    FROM v_net_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
grouped AS (
    SELECT net_spend, NTILE(5) OVER (ORDER BY net_spend DESC) AS customer_group
    FROM customer_sales
)
SELECT customer_group,
       COUNT(*)                                                   AS customers,
       ROUND(SUM(net_spend), 2)                                   AS net_sales,
       ROUND(SUM(net_spend) / SUM(SUM(net_spend)) OVER () * 100, 1) AS share_percentage
FROM grouped
GROUP BY customer_group
ORDER BY customer_group;
```

```text
+----------------+-----------+------------+------------------+
| customer_group | customers | net_sales  | share_percentage |
+----------------+-----------+------------+------------------+
|              1 |       873 | 6079102.66 |             73.9 |
|              2 |       873 | 1165852.85 |             14.2 |
|              3 |       872 |  569140.64 |              6.9 |
|              4 |       872 |  295638.23 |              3.6 |
|              5 |       872 |  116123.05 |              1.4 |
+----------------+-----------+------------+------------------+
```

## Q07: repeat customers - one invoice against more than one invoice

```sql
-- Q07: repeat customers - one invoice against more than one invoice
WITH customer_orders AS (
    SELECT customer_id, COUNT(DISTINCT invoice_no) AS invoices, SUM(line_total) AS gross_sales
    FROM v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
)
SELECT CASE WHEN invoices = 1 THEN 'One invoice only' ELSE 'Repeat customer (2+ invoices)' END AS customer_type,
       COUNT(*)                                   AS customers,
       ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 1) AS customer_percentage,
       ROUND(SUM(gross_sales), 2)                 AS gross_sales,
       ROUND(SUM(gross_sales) / SUM(SUM(gross_sales)) OVER () * 100, 1) AS sales_percentage
FROM customer_orders
GROUP BY customer_type;
```

```text
+-------------------------------+-----------+---------------------+-------------+------------------+
| customer_type                 | customers | customer_percentage | gross_sales | sales_percentage |
+-------------------------------+-----------+---------------------+-------------+------------------+
| One invoice only              |      1506 |                34.7 |   626902.90 |              7.2 |
| Repeat customer (2+ invoices) |      2828 |                65.3 |  8070705.24 |             92.8 |
+-------------------------------+-----------+---------------------+-------------+------------------+
```

## Q08: customer segments with recency, frequency and money (RFM)

```sql
-- Q08: customer segments with recency, frequency and money (RFM)
--   Champions : last invoice in the last 30 days and 5 or more invoices
--   Loyal     : 4 or more invoices and the last invoice in the last 90 days
--   New       : only 1 invoice and the last invoice in the last 90 days
--   At risk   : 3 or more invoices but no invoice for more than 90 days
--   Lost      : no invoice for more than 180 days
--   Others    : all the rest
WITH rfm AS (
    SELECT customer_id,
           DATEDIFF('2011-12-10', MAX(invoice_date)) AS recency_days,
           COUNT(DISTINCT invoice_no)                AS frequency,
           SUM(line_total)                           AS monetary
    FROM v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
segments AS (
    SELECT *,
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
       ROUND(AVG(recency_days), 0)                AS avg_recency_days,
       ROUND(AVG(frequency), 1)                   AS avg_invoices,
       ROUND(SUM(monetary), 2)                    AS gross_sales,
       ROUND(SUM(monetary) / SUM(SUM(monetary)) OVER () * 100, 1) AS sales_percentage
FROM segments
GROUP BY segment
ORDER BY segment;
```

```text
+-------------+-----------+------------------+--------------+-------------+------------------+
| segment     | customers | avg_recency_days | avg_invoices | gross_sales | sales_percentage |
+-------------+-----------+------------------+--------------+-------------+------------------+
| 1 Champions |       780 |               12 |         12.5 |  5256581.37 |             60.4 |
| 2 Loyal     |       576 |               40 |          5.5 |  1271086.52 |             14.6 |
| 3 New       |       651 |               46 |          1.0 |   258914.97 |              3.0 |
| 4 At risk   |       195 |              126 |          4.2 |   269218.18 |              3.1 |
| 5 Lost      |       863 |              270 |          1.5 |   514505.41 |              5.9 |
| 6 Others    |      1269 |               67 |          2.1 |  1127301.69 |             13.0 |
+-------------+-----------+------------------+--------------+-------------+------------------+
```

## Q09: new and returning customers by month (first invoice month of every customer)

```sql
-- Q09: new and returning customers by month (first invoice month of every customer)
WITH first_month AS (
    SELECT customer_id, DATE_FORMAT(MIN(invoice_date), '%Y-%m') AS first_month
    FROM v_sales_lines
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
),
monthly_customers AS (
    SELECT DISTINCT customer_id, DATE_FORMAT(invoice_date, '%Y-%m') AS month
    FROM v_sales_lines
    WHERE customer_id IS NOT NULL
)
SELECT m.month,
       SUM(m.month = f.first_month)  AS new_customers,
       SUM(m.month <> f.first_month) AS returning_customers
FROM monthly_customers m
INNER JOIN first_month f ON f.customer_id = m.customer_id
GROUP BY m.month
ORDER BY m.month;
```

```text
+---------+---------------+---------------------+
| month   | new_customers | returning_customers |
+---------+---------------+---------------------+
| 2010-12 |           884 |                   0 |
| 2011-01 |           416 |                 323 |
| 2011-02 |           380 |                 377 |
| 2011-03 |           452 |                 521 |
| 2011-04 |           300 |                 553 |
| 2011-05 |           284 |                 770 |
| 2011-06 |           242 |                 748 |
| 2011-07 |           187 |                 759 |
| 2011-08 |           169 |                 764 |
| 2011-09 |           299 |                 960 |
| 2011-10 |           357 |                1004 |
| 2011-11 |           323 |                1337 |
| 2011-12 |            41 |                 573 |
+---------+---------------+---------------------+
```

## Q10: best selling product of every month by net sales (ROW_NUMBER)

```sql
-- Q10: best selling product of every month by net sales (ROW_NUMBER)
WITH product_month AS (
    SELECT DATE_FORMAT(invoice_date, '%Y-%m') AS month, stock_code, description, SUM(line_total) AS net_sales
    FROM v_net_lines
    GROUP BY DATE_FORMAT(invoice_date, '%Y-%m'), stock_code, description
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY month ORDER BY net_sales DESC) AS rank_in_month
    FROM product_month
)
SELECT month, stock_code, description, ROUND(net_sales, 2) AS net_sales
FROM ranked
WHERE rank_in_month = 1
ORDER BY month;
```

```text
+---------+------------+-------------------------------------+-----------+
| month   | stock_code | description                         | net_sales |
+---------+------------+-------------------------------------+-----------+
| 2010-12 | 22423      | REGENCY CAKESTAND 3 TIER            |  26722.16 |
| 2011-01 | 85123A     | WHITE HANGING HEART T-LIGHT HOLDER  |  15227.30 |
| 2011-02 | 22423      | REGENCY CAKESTAND 3 TIER            |  10491.54 |
| 2011-03 | 22423      | REGENCY CAKESTAND 3 TIER            |  16817.85 |
| 2011-04 | 22423      | REGENCY CAKESTAND 3 TIER            |  14280.90 |
| 2011-05 | 47566      | PARTY BUNTING                       |  19093.30 |
| 2011-06 | 47566      | PARTY BUNTING                       |  12452.17 |
| 2011-07 | 47566      | PARTY BUNTING                       |  14576.50 |
| 2011-08 | 85099B     | JUMBO BAG RED RETROSPOT             |  10441.77 |
| 2011-09 | 23243      | SET OF TEA COFFEE SUGAR TINS PANTRY |   9971.51 |
| 2011-10 | 22423      | REGENCY CAKESTAND 3 TIER            |  12635.34 |
| 2011-11 | 23084      | RABBIT NIGHT LIGHT                  |  34343.77 |
| 2011-12 | 23084      | RABBIT NIGHT LIGHT                  |   9603.45 |
+---------+------------+-------------------------------------+-----------+
```

## Q11: the United Kingdom against the other countries

```sql
-- Q11: the United Kingdom against the other countries
SELECT CASE WHEN country = 'United Kingdom' THEN 'United Kingdom' ELSE 'Other countries' END AS market,
       COUNT(DISTINCT CASE WHEN line_type = 'Sale' THEN invoice_no END) AS invoices,
       COUNT(DISTINCT customer_id)                                      AS customers,
       ROUND(SUM(line_total), 2)                                        AS net_sales,
       ROUND(SUM(line_total) / SUM(SUM(line_total)) OVER () * 100, 1)   AS sales_percentage
FROM v_net_lines
GROUP BY market;
```

```text
+-----------------+----------+-----------+------------+------------------+
| market          | invoices | customers | net_sales  | sales_percentage |
+-----------------+----------+-----------+------------+------------------+
| United Kingdom  |    17899 |      3942 | 8241372.41 |             84.7 |
| Other countries |     1872 |       420 | 1489927.80 |             15.3 |
+-----------------+----------+-----------+------------+------------------+
```

## Q12: how big are the invoices? invoices grouped by the number of units

```sql
-- Q12: how big are the invoices? invoices grouped by the number of units
WITH invoice_size AS (
    SELECT invoice_no, SUM(quantity) AS units, SUM(line_total) AS invoice_value
    FROM v_sales_lines
    GROUP BY invoice_no
)
SELECT CASE WHEN units < 50   THEN '1: under 50 units'
            WHEN units < 200  THEN '2: 50 to 199 units'
            WHEN units < 500  THEN '3: 200 to 499 units'
            ELSE '4: 500 units and more' END AS invoice_size,
       COUNT(*)                                                       AS invoices,
       ROUND(AVG(invoice_value), 2)                                   AS avg_invoice_value,
       ROUND(SUM(invoice_value) / SUM(SUM(invoice_value)) OVER () * 100, 1) AS sales_percentage
FROM invoice_size
GROUP BY invoice_size
ORDER BY invoice_size;
```

```text
+-----------------------+----------+-------------------+------------------+
| invoice_size          | invoices | avg_invoice_value | sales_percentage |
+-----------------------+----------+-------------------+------------------+
| 1: under 50 units     |     3502 |             81.63 |              2.8 |
| 2: 50 to 199 units    |     8405 |            258.28 |             21.3 |
| 3: 200 to 499 units   |     5665 |            528.51 |             29.3 |
| 4: 500 units and more |     2199 |           2163.02 |             46.6 |
+-----------------------+----------+-------------------+------------------+
```

## Q13: the cancellation rate (cancelled value as a percentage of the gross sales) of the 8 biggest countries

```sql
-- Q13: the cancellation rate (cancelled value as a percentage of the gross sales) of the 8 biggest countries
SELECT country,
       ROUND(SUM(CASE WHEN line_type = 'Sale' THEN line_total ELSE 0 END), 2)         AS gross_sales,
       ROUND(-SUM(CASE WHEN line_type = 'Cancellation' THEN line_total ELSE 0 END), 2) AS cancelled_value,
       ROUND(-SUM(CASE WHEN line_type = 'Cancellation' THEN line_total ELSE 0 END)
             / SUM(CASE WHEN line_type = 'Sale' THEN line_total ELSE 0 END) * 100, 1)  AS cancel_percentage
FROM v_net_lines
GROUP BY country
ORDER BY gross_sales DESC
LIMIT 8;
```

```text
+----------------+-------------+-----------------+-------------------+
| country        | gross_sales | cancelled_value | cancel_percentage |
+----------------+-------------+-----------------+-------------------+
| United Kingdom |  8684425.72 |       443053.31 |               5.1 |
| Netherlands    |   283889.34 |          409.80 |               0.1 |
| EIRE           |   270850.86 |        11470.84 |               4.2 |
| Germany        |   205381.15 |         4761.49 |               2.3 |
| France         |   184493.00 |         2416.40 |               1.3 |
| Australia      |   138103.81 |         1181.31 |               0.9 |
| Spain          |    55706.56 |         3959.91 |               7.1 |
| Switzerland    |    53065.60 |          582.55 |               1.1 |
+----------------+-------------+-----------------+-------------------+
```

## Q14: what share of the gross sales is made by the products of the Christmas season?

```sql
-- Q14: what share of the gross sales is made by the products of the Christmas season?
-- (product name with CHRISTMAS, XMAS or SNOW) - the monthly share shows the season
SELECT DATE_FORMAT(invoice_date, '%Y-%m') AS month,
       ROUND(SUM(CASE WHEN description REGEXP 'CHRISTMAS|XMAS|SNOW' THEN line_total ELSE 0 END), 2) AS christmas_sales,
       ROUND(SUM(CASE WHEN description REGEXP 'CHRISTMAS|XMAS|SNOW' THEN line_total ELSE 0 END) / SUM(line_total) * 100, 1) AS christmas_percentage
FROM v_sales_lines
GROUP BY DATE_FORMAT(invoice_date, '%Y-%m')
ORDER BY month;
```

```text
+---------+-----------------+----------------------+
| month   | christmas_sales | christmas_percentage |
+---------+-----------------+----------------------+
| 2010-12 |        41328.26 |                  5.3 |
| 2011-01 |         1966.41 |                  0.3 |
| 2011-02 |          716.05 |                  0.1 |
| 2011-03 |          856.87 |                  0.1 |
| 2011-04 |          597.82 |                  0.1 |
| 2011-05 |         1616.59 |                  0.2 |
| 2011-06 |         3557.62 |                  0.5 |
| 2011-07 |        12776.54 |                  1.9 |
| 2011-08 |        24854.56 |                  3.4 |
| 2011-09 |        82903.81 |                  8.1 |
| 2011-10 |       103605.16 |                  9.4 |
| 2011-11 |       162117.78 |                 11.2 |
| 2011-12 |        37051.44 |                  6.0 |
+---------+-----------------+----------------------+
```

## Q15: the busiest weekday and hour together (top 5 slots by invoices)

```sql
-- Q15: the busiest weekday and hour together (top 5 slots by invoices)
SELECT DAYNAME(invoice_date) AS weekday_name, HOUR(invoice_date) AS hour_of_day,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total), 2)  AS gross_sales
FROM v_sales_lines
GROUP BY DAYNAME(invoice_date), HOUR(invoice_date)
ORDER BY invoices DESC
LIMIT 5;
```

```text
+--------------+-------------+----------+-------------+
| weekday_name | hour_of_day | invoices | gross_sales |
+--------------+-------------+----------+-------------+
| Wednesday    |          12 |      626 |   288091.95 |
| Thursday     |          12 |      591 |   283816.08 |
| Tuesday      |          12 |      552 |   260270.72 |
| Wednesday    |          13 |      508 |   229951.49 |
| Tuesday      |          13 |      499 |   231156.34 |
+--------------+-------------+----------+-------------+
```
