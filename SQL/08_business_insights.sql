-- =====================================================================
-- 08_business_insights.sql               (SQL Server 2017+ / T-SQL; target SQL Server 2025)
-- Purpose  : the business questions - growth, seasonality, best customers, customer
--            segments, repeat buying, order size and the UK against the rest of the world
-- Uses CTEs, window functions (LAG, SUM OVER, ROW_NUMBER, NTILE), CASE and JOINs
-- Net sales = sales minus cancellations (v_net_lines). Amounts are in pounds.
-- Reference date for the recency: 2011-12-10, the day after the last invoice.
-- T-SQL notes: integer / integer gives an integer, so 100.0 * ... is used for percentages;
--              a divide by zero is an error, so NULLIF(..., 0) is used where a total can be 0.
-- =====================================================================

USE retail_sales_db;
GO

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

-- Q03: Measure how much of January-November 2011 net sales came from September through November.
-- This measures seasonal concentration while excluding the partial December.
SELECT ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END), 2) AS sep_to_nov_sales,
       ROUND(SUM(line_total), 2)                                                              AS jan_to_nov_sales,
       ROUND(SUM(CASE WHEN MONTH(invoice_date) IN (9, 10, 11) THEN line_total ELSE 0 END) / NULLIF(SUM(line_total), 0) * 100, 1) AS sep_to_nov_percentage
FROM dbo.v_net_lines
WHERE invoice_date >= '2011-01-01' AND invoice_date < '2011-12-01'
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);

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

-- Q15: Rank the five busiest weekday and hour combinations by invoice count.
-- These peak periods can guide staffing decisions.
SELECT TOP (5) DATENAME(WEEKDAY, invoice_date) AS weekday_name, DATEPART(HOUR, invoice_date) AS hour_of_day,
       COUNT(DISTINCT invoice_no) AS invoices,
       ROUND(SUM(line_total), 2)  AS gross_sales
FROM dbo.v_sales_lines
GROUP BY DATENAME(WEEKDAY, invoice_date), DATEPART(HOUR, invoice_date)
ORDER BY invoices DESC, weekday_name, hour_of_day
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
GO
