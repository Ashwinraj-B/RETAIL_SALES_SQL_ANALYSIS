# Basic queries

All 14 queries from [05_basic_queries.sql](../SQL/05_basic_queries.sql) ran on SQL Server 2025 against the supplied CSV. Monetary amounts are in GBP.

## Q01 · How does the orders table look? (first 10 invoices)

~~~sql
-- Q01: Show the first ten invoices in time order.
-- This sample helps check the invoice fields and starting dates.
SELECT TOP (10) * FROM dbo.orders ORDER BY invoice_date, invoice_no;
~~~

| invoice_no | customer_id | invoice_date | country | order_type |
| ---: | ---: | --- | --- | --- |
| 536365 | 17850 | 2010-12-01 08:26:00 | United Kingdom | Sale |
| 536366 | 17850 | 2010-12-01 08:28:00 | United Kingdom | Sale |
| 536367 | 13047 | 2010-12-01 08:34:00 | United Kingdom | Sale |
| 536368 | 13047 | 2010-12-01 08:34:00 | United Kingdom | Sale |
| 536369 | 13047 | 2010-12-01 08:35:00 | United Kingdom | Sale |
| 536370 | 12583 | 2010-12-01 08:45:00 | France | Sale |
| 536371 | 13748 | 2010-12-01 09:00:00 | United Kingdom | Sale |
| 536372 | 17850 | 2010-12-01 09:01:00 | United Kingdom | Sale |
| 536373 | 17850 | 2010-12-01 09:02:00 | United Kingdom | Sale |
| 536374 | 15100 | 2010-12-01 09:09:00 | United Kingdom | Sale |

## Q02 · How many different countries are the invoices from?

~~~sql
-- Q02: Count distinct countries across all invoices.
-- This measures the geographic reach of the dataset.
SELECT COUNT(DISTINCT country) AS countries FROM dbo.orders;
~~~

| countries |
| ---: |
| 38 |

## Q03 · The 10 biggest sales lines by value (ORDER BY ... DESC + TOP)

~~~sql
-- Q03: Rank the ten highest-value sale lines.
-- Large transactions can explain sudden increases in gross sales.
SELECT TOP (10) invoice_no, invoice_date, customer_id, description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
ORDER BY line_total DESC, invoice_no, stock_code, quantity
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_no | invoice_date | customer_id | description | quantity | unit_price | line_total |
| ---: | --- | ---: | --- | ---: | ---: | ---: |
| 581483 | 2011-12-09 09:15:00 | 16446 | PAPER CRAFT , LITTLE BIRDIE | 80995 | 2.08 | 168469.60 |
| 541431 | 2011-01-18 10:01:00 | 12346 | MEDIUM CERAMIC TOP STORAGE JAR | 74215 | 1.04 | 77183.60 |
| 567423 | 2011-09-20 11:05:00 | 17450 | SET OF TEA COFFEE SUGAR TINS PANTRY | 1412 | 5.06 | 7144.72 |
| 540815 | 2011-01-11 12:55:00 | 15749 | FAIRY CAKE FLANNEL ASSORTED COLOUR | 3114 | 2.10 | 6539.40 |
| 550461 | 2011-04-18 13:20:00 | 15749 | FAIRY CAKE FLANNEL ASSORTED COLOUR | 3114 | 2.10 | 6539.40 |
| 573003 | 2011-10-27 12:11:00 | 14646 | RABBIT NIGHT LIGHT | 2400 | 2.08 | 4992.00 |
| 540815 | 2011-01-11 12:55:00 | 15749 | WHITE HANGING HEART T-LIGHT HOLDER | 1930 | 2.55 | 4921.50 |
| 576365 | 2011-11-14 17:55:00 | NULL | PAPER CHAIN KIT 50'S CHRISTMAS | 688 | 6.95 | 4781.60 |
| 550461 | 2011-04-18 13:20:00 | 15749 | WHITE HANGING HEART T-LIGHT HOLDER | 1930 | 2.40 | 4632.00 |
| 540818 | 2011-01-11 12:57:00 | 15749 | DOORMAT FAIRY CAKE | 670 | 6.75 | 4522.50 |

## Q04 · The 10 biggest quantities sold to Germany in one line, quantity 100 or more (WHERE with AND)

~~~sql
-- Q04: Show the ten largest German sale lines with at least 100 units.
-- This isolates bulk purchases in one market.
SELECT TOP (10) invoice_no, invoice_date, description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
WHERE country = 'Germany' AND quantity >= 100
ORDER BY quantity DESC, invoice_no, stock_code, unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_no | invoice_date | description | quantity | unit_price | line_total |
| ---: | --- | --- | ---: | ---: | ---: |
| 552978 | 2011-05-12 14:46:00 | ASSORTED COLOURS SILK FAN | 600 | 0.65 | 390.00 |
| 570082 | 2011-10-07 11:19:00 | PACK OF 12 RED APPLE TISSUES | 432 | 0.32 | 138.24 |
| 557055 | 2011-06-16 14:45:00 | ASSORTED COLOURS SILK FAN | 300 | 0.83 | 249.00 |
| 544281 | 2011-02-17 12:23:00 | PACK OF 6 BIRDY GIFT TAGS | 288 | 1.06 | 305.28 |
| 550625 | 2011-04-19 14:02:00 | MINI CAKE STAND T-LIGHT HOLDER | 288 | 0.36 | 103.68 |
| 557466 | 2011-06-20 13:08:00 | GIRLS ALPHABET IRON ON PATCHES | 288 | 0.21 | 60.48 |
| 577135 | 2011-11-18 08:56:00 | BOYS ALPHABET IRON ON PATCHES | 288 | 0.21 | 60.48 |
| 544933 | 2011-02-25 08:44:00 | COLOURING PENCILS BROWN TUBE | 200 | 1.06 | 212.00 |
| 569893 | 2011-10-06 15:51:00 | POPART WOODEN PENCILS ASST | 200 | 0.04 | 8.00 |
| 550620 | 2011-04-19 13:39:00 | MULTI COLOUR SILVER T-LIGHT HOLDER | 192 | 0.72 | 138.24 |

## Q05 · Products with CHRISTMAS in the name (LIKE)

~~~sql
-- Q05: List up to fifteen products with CHRISTMAS in their names.
-- The sample helps check which items the keyword captures.
SELECT TOP (15) stock_code, description
FROM dbo.products
WHERE is_product = 1 AND description LIKE '%CHRISTMAS%'
ORDER BY description, stock_code;
~~~

| stock_code | description |
| ---: | --- |
| 85048 | 15CM CHRISTMAS GLASS BALL 20 LIGHTS |
| 23434 | 3 RAFFIA RIBBONS 50'S CHRISTMAS |
| 23435 | 3 RAFFIA RIBBONS VINTAGE CHRISTMAS |
| 72815 | 3 WICK CHRISTMAS BRIAR CANDLE |
| 22950 | 36 DOILIES VINTAGE CHRISTMAS |
| 22731 | 3D CHRISTMAS STAMPS STICKERS |
| 22733 | 3D TRADITIONAL CHRISTMAS STICKERS |
| 22732 | 3D VINTAGE CHRISTMAS STICKERS |
| 35833G | 4 GOLD FLOCK CHRISTMAS BALLS |
| 35833P | 4 PINK FLOCK CHRISTMAS BALLS |
| 23437 | 50'S CHRISTMAS GIFT BAG LARGE |
| 23375 | 50'S CHRISTMAS PAPER GIFT BAG |
| 23354 | 6 GIFT TAGS 50'S CHRISTMAS |
| 23353 | 6 GIFT TAGS VINTAGE CHRISTMAS |
| 22075 | 6 RIBBONS ELEGANT CHRISTMAS |

## Q06 · How many products have CHRISTMAS in the name?

~~~sql
-- Q06: Count all merchandise codes with CHRISTMAS in their names.
-- This measures the full range beyond the sample above.
SELECT COUNT(*) AS christmas_products FROM dbo.products WHERE is_product = 1 AND description LIKE '%CHRISTMAS%';
~~~

| christmas_products |
| ---: |
| 148 |

## Q07 · Invoices of France, Germany and EIRE in November 2011 (IN and BETWEEN)

~~~sql
-- Q07: Show ten sale invoices from France, Germany and EIRE in November 2011.
-- This narrows the comparison to three markets in the same month.
SELECT TOP (10) invoice_no, invoice_date, country, customer_id
FROM dbo.orders
WHERE order_type = 'Sale'
  AND country IN ('France', 'Germany', 'EIRE')
  AND invoice_date BETWEEN '2011-11-01T00:00:00' AND '2011-11-30T23:59:59'
ORDER BY invoice_date, invoice_no;
~~~

| invoice_no | invoice_date | country | customer_id |
| ---: | --- | --- | ---: |
| 573748 | 2011-11-01 09:24:00 | EIRE | 14911 |
| 573867 | 2011-11-01 12:12:00 | France | 12674 |
| 573868 | 2011-11-01 12:18:00 | France | 12491 |
| 573891 | 2011-11-01 13:56:00 | France | 12682 |
| 573892 | 2011-11-01 13:57:00 | EIRE | 14911 |
| 574068 | 2011-11-02 14:51:00 | France | 12490 |
| 574071 | 2011-11-02 14:57:00 | Germany | 12654 |
| 574093 | 2011-11-03 09:43:00 | France | 12437 |
| 574097 | 2011-11-03 09:56:00 | Germany | 12471 |
| 574104 | 2011-11-03 10:45:00 | France | 12615 |

## Q08 · The 10 most expensive products sold (highest unit price per product)

~~~sql
-- Q08: Rank ten products by their highest recorded sale price.
-- Grouping by stock code gives each product one place in the ranking.
SELECT TOP (10) stock_code, description, MAX(unit_price) AS highest_price
FROM dbo.v_sales_lines
GROUP BY stock_code, description
ORDER BY highest_price DESC, stock_code
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| stock_code | description | highest_price |
| ---: | --- | ---: |
| 22655 | VINTAGE RED KITCHEN CABINET | 295.00 |
| 22656 | VINTAGE BLUE KITCHEN CABINET | 295.00 |
| 22826 | LOVE SEAT ANTIQUE WHITE METAL | 195.00 |
| 22827 | RUSTIC  SEVENTEEN DRAWER SIDEBOARD | 165.00 |
| 22828 | REGENCY MIRROR WITH SHUTTERS | 165.00 |
| 22823 | CHEST NATURAL WOOD 20 DRAWERS | 125.00 |
| 22833 | HALL CABINET WITH 3 DRAWERS | 100.00 |
| 21473 | SWEETHEART CREAM STEEL TABLE RECT | 99.96 |
| 23064 | CINDERELLA CHANDELIER | 99.96 |
| 22016 | Dotcomgiftshop Gift Voucher £100.00 | 83.33 |

## Q09 · How many guest invoices are there (no customer id, IS NULL)?

~~~sql
-- Q09: Count sale invoices without a customer ID.
-- This shows how many invoices cannot support individual customer analysis.
SELECT COUNT(*) AS guest_invoices FROM dbo.orders WHERE order_type = 'Sale' AND customer_id IS NULL;
~~~

| guest_invoices |
| ---: |
| 3525 |

## Q10 · Customers from outside the UK, highest customer IDs first

~~~sql
-- Q10: List ten customers outside the UK by descending customer ID.
-- This sample helps check the country filter and sort order.
SELECT TOP (10) customer_id, country
FROM dbo.customers
WHERE country <> 'United Kingdom'
ORDER BY customer_id DESC;
~~~

| customer_id | country |
| ---: | --- |
| 17844 | Canada |
| 17829 | United Arab Emirates |
| 17828 | Malta |
| 17508 | Greece |
| 17444 | Canada |
| 17443 | Canada |
| 17404 | Sweden |
| 17097 | Spain |
| 16321 | Australia |
| 16320 | Unspecified |

## Q11 · A calculated column - the value of each line with a 20% VAT added (alias)

~~~sql
-- Q11: Add a hypothetical 20% VAT charge to each line of invoice 536365.
-- This illustrates how tax changes the amount per line.
SELECT invoice_no, description, quantity, unit_price,
       line_total,
       ROUND(line_total * 1.20, 2) AS line_total_with_vat
FROM dbo.v_sales_lines
WHERE invoice_no = '536365'
ORDER BY stock_code, quantity, unit_price
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| invoice_no | description | quantity | unit_price | line_total | line_total_with_vat |
| ---: | --- | ---: | ---: | ---: | ---: |
| 536365 | GLASS STAR FROSTED T-LIGHT HOLDER | 6 | 4.25 | 25.50 | 30.60 |
| 536365 | SET 7 BABUSHKA NESTING BOXES | 2 | 7.65 | 15.30 | 18.36 |
| 536365 | WHITE METAL LANTERN | 6 | 3.39 | 20.34 | 24.41 |
| 536365 | RED WOOLLY HOTTIE WHITE HEART. | 6 | 3.39 | 20.34 | 24.41 |
| 536365 | KNITTED UNION FLAG HOT WATER BOTTLE | 6 | 3.39 | 20.34 | 24.41 |
| 536365 | CREAM CUPID HEARTS COAT HANGER | 8 | 2.75 | 22.00 | 26.40 |
| 536365 | WHITE HANGING HEART T-LIGHT HOLDER | 6 | 2.55 | 15.30 | 18.36 |

## Q12 · Sales lines that are low priced but sold in a big quantity (AND / OR with brackets)

~~~sql
-- Q12: Find low-price bulk purchases or sale lines above GBP 5,000.
-- This highlights unusually large purchases by volume or value.
SELECT TOP (10) description, quantity, unit_price, line_total
FROM dbo.v_sales_lines
WHERE (unit_price < 0.50 AND quantity >= 1000) OR line_total > 5000
ORDER BY line_total DESC, invoice_no, stock_code, quantity
OPTION (MAXDOP 1, MAX_GRANT_PERCENT = 1);
~~~

| description | quantity | unit_price | line_total |
| --- | ---: | ---: | ---: |
| PAPER CRAFT , LITTLE BIRDIE | 80995 | 2.08 | 168469.60 |
| MEDIUM CERAMIC TOP STORAGE JAR | 74215 | 1.04 | 77183.60 |
| SET OF TEA COFFEE SUGAR TINS PANTRY | 1412 | 5.06 | 7144.72 |
| FAIRY CAKE FLANNEL ASSORTED COLOUR | 3114 | 2.10 | 6539.40 |
| FAIRY CAKE FLANNEL ASSORTED COLOUR | 3114 | 2.10 | 6539.40 |
| PACK OF 60 PINK PAISLEY CAKE CASES | 2700 | 0.42 | 1134.00 |
| WORLD WAR 2 GLIDERS ASSTD DESIGNS | 4800 | 0.21 | 1008.00 |
| SMALL CHINESE STYLE SCISSOR | 3000 | 0.32 | 960.00 |
| SMALL CHINESE STYLE SCISSOR | 2000 | 0.32 | 640.00 |
| SMALL CHINESE STYLE SCISSOR | 2000 | 0.32 | 640.00 |

## Q13 · Weekday of the sales - which weekdays have invoices? (DATENAME, DISTINCT)

~~~sql
-- Q13: List weekdays with sale invoices and number them from Sunday.
-- A fixed starting day keeps the order consistent across SQL sessions.
SELECT DISTINCT
       DATENAME(WEEKDAY, invoice_date) AS weekday_name,
       (DATEDIFF(DAY, '19000107', CAST(invoice_date AS DATE)) % 7) + 1 AS weekday_number
FROM dbo.orders
WHERE order_type = 'Sale'
ORDER BY weekday_number;
~~~

| weekday_name | weekday_number |
| --- | ---: |
| Sunday | 1 |
| Monday | 2 |
| Tuesday | 3 |
| Wednesday | 4 |
| Thursday | 5 |
| Friday | 6 |

## Q14 · The 5 latest invoices of the data

~~~sql
-- Q14: Show the five most recent invoices.
-- Their timestamps help confirm where the dataset ends.
SELECT TOP (5) invoice_no, invoice_date, country FROM dbo.orders ORDER BY invoice_date DESC, invoice_no DESC;
~~~

| invoice_no | invoice_date | country |
| ---: | --- | --- |
| 581587 | 2011-12-09 12:50:00 | France |
| 581586 | 2011-12-09 12:49:00 | United Kingdom |
| 581585 | 2011-12-09 12:31:00 | United Kingdom |
| 581584 | 2011-12-09 12:25:00 | United Kingdom |
| 581583 | 2011-12-09 12:23:00 | United Kingdom |
