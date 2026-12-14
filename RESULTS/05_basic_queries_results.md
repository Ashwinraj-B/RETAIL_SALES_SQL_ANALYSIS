# Basic queries - results

Output of `SQL/05_basic_queries.sql`, run on the cleaned data. Every block is the query followed by its result.

## Q01: how does the orders table look? (first 10 invoices)

```sql
-- Q01: how does the orders table look? (first 10 invoices)
SELECT * FROM orders ORDER BY invoice_date LIMIT 10;
```

```text
+------------+-------------+---------------------+----------------+------------+
| invoice_no | customer_id | invoice_date        | country        | order_type |
+------------+-------------+---------------------+----------------+------------+
| 536365     |       17850 | 2010-12-01 08:26:00 | United Kingdom | Sale       |
| 536366     |       17850 | 2010-12-01 08:28:00 | United Kingdom | Sale       |
| 536367     |       13047 | 2010-12-01 08:34:00 | United Kingdom | Sale       |
| 536368     |       13047 | 2010-12-01 08:34:00 | United Kingdom | Sale       |
| 536369     |       13047 | 2010-12-01 08:35:00 | United Kingdom | Sale       |
| 536370     |       12583 | 2010-12-01 08:45:00 | France         | Sale       |
| 536371     |       13748 | 2010-12-01 09:00:00 | United Kingdom | Sale       |
| 536372     |       17850 | 2010-12-01 09:01:00 | United Kingdom | Sale       |
| 536373     |       17850 | 2010-12-01 09:02:00 | United Kingdom | Sale       |
| 536374     |       15100 | 2010-12-01 09:09:00 | United Kingdom | Sale       |
+------------+-------------+---------------------+----------------+------------+
```

## Q02: how many different countries are the invoices from?

```sql
-- Q02: how many different countries are the invoices from?
SELECT COUNT(DISTINCT country) AS countries FROM orders;
```

```text
+-----------+
| countries |
+-----------+
|        38 |
+-----------+
```

## Q03: the 10 biggest sales lines by value (ORDER BY ... DESC + LIMIT)

```sql
-- Q03: the 10 biggest sales lines by value (ORDER BY ... DESC + LIMIT)
SELECT invoice_no, invoice_date, customer_id, description, quantity, unit_price, line_total
FROM v_sales_lines
ORDER BY line_total DESC
LIMIT 10;
```

```text
+------------+---------------------+-------------+-------------------------------------+----------+------------+------------+
| invoice_no | invoice_date        | customer_id | description                         | quantity | unit_price | line_total |
+------------+---------------------+-------------+-------------------------------------+----------+------------+------------+
| 581483     | 2011-12-09 09:15:00 |       16446 | PAPER CRAFT , LITTLE BIRDIE         |    80995 |       2.08 |  168469.60 |
| 541431     | 2011-01-18 10:01:00 |       12346 | MEDIUM CERAMIC TOP STORAGE JAR      |    74215 |       1.04 |   77183.60 |
| 567423     | 2011-09-20 11:05:00 |       17450 | SET OF TEA COFFEE SUGAR TINS PANTRY |     1412 |       5.06 |    7144.72 |
| 540815     | 2011-01-11 12:55:00 |       15749 | FAIRY CAKE FLANNEL ASSORTED COLOUR  |     3114 |       2.10 |    6539.40 |
| 550461     | 2011-04-18 13:20:00 |       15749 | FAIRY CAKE FLANNEL ASSORTED COLOUR  |     3114 |       2.10 |    6539.40 |
| 573003     | 2011-10-27 12:11:00 |       14646 | RABBIT NIGHT LIGHT                  |     2400 |       2.08 |    4992.00 |
| 540815     | 2011-01-11 12:55:00 |       15749 | WHITE HANGING HEART T-LIGHT HOLDER  |     1930 |       2.55 |    4921.50 |
| 576365     | 2011-11-14 17:55:00 |        NULL | PAPER CHAIN KIT 50'S CHRISTMAS      |      688 |       6.95 |    4781.60 |
| 550461     | 2011-04-18 13:20:00 |       15749 | WHITE HANGING HEART T-LIGHT HOLDER  |     1930 |       2.40 |    4632.00 |
| 540818     | 2011-01-11 12:57:00 |       15749 | DOORMAT FAIRY CAKE                  |      670 |       6.75 |    4522.50 |
+------------+---------------------+-------------+-------------------------------------+----------+------------+------------+
```

## Q04: the 10 biggest quantities sold to Germany in one line, quantity 100 or more (WHERE with AND)

```sql
-- Q04: the 10 biggest quantities sold to Germany in one line, quantity 100 or more (WHERE with AND)
SELECT invoice_no, invoice_date, description, quantity, unit_price, line_total
FROM v_sales_lines
WHERE country = 'Germany' AND quantity >= 100
ORDER BY quantity DESC
LIMIT 10;
```

```text
+------------+---------------------+------------------------------------+----------+------------+------------+
| invoice_no | invoice_date        | description                        | quantity | unit_price | line_total |
+------------+---------------------+------------------------------------+----------+------------+------------+
| 552978     | 2011-05-12 14:46:00 | ASSORTED COLOURS SILK FAN          |      600 |       0.65 |     390.00 |
| 570082     | 2011-10-07 11:19:00 | PACK OF 12 RED APPLE TISSUES       |      432 |       0.32 |     138.24 |
| 557055     | 2011-06-16 14:45:00 | ASSORTED COLOURS SILK FAN          |      300 |       0.83 |     249.00 |
| 577135     | 2011-11-18 08:56:00 | BOYS ALPHABET IRON ON PATCHES      |      288 |       0.21 |      60.48 |
| 557466     | 2011-06-20 13:08:00 | GIRLS ALPHABET IRON ON PATCHES     |      288 |       0.21 |      60.48 |
| 550625     | 2011-04-19 14:02:00 | MINI CAKE STAND T-LIGHT HOLDER     |      288 |       0.36 |     103.68 |
| 544281     | 2011-02-17 12:23:00 | PACK OF 6 BIRDY GIFT TAGS          |      288 |       1.06 |     305.28 |
| 569893     | 2011-10-06 15:51:00 | POPART WOODEN PENCILS ASST         |      200 |       0.04 |       8.00 |
| 544933     | 2011-02-25 08:44:00 | COLOURING PENCILS BROWN TUBE       |      200 |       1.06 |     212.00 |
| 550620     | 2011-04-19 13:39:00 | MULTI COLOUR SILVER T-LIGHT HOLDER |      192 |       0.72 |     138.24 |
+------------+---------------------+------------------------------------+----------+------------+------------+
```

## Q05: products with CHRISTMAS in the name (LIKE)

```sql
-- Q05: products with CHRISTMAS in the name (LIKE)
SELECT stock_code, description
FROM products
WHERE is_product = 1 AND description LIKE '%CHRISTMAS%'
ORDER BY description
LIMIT 15;
```

```text
+------------+-------------------------------------+
| stock_code | description                         |
+------------+-------------------------------------+
| 85048      | 15CM CHRISTMAS GLASS BALL 20 LIGHTS |
| 23434      | 3 RAFFIA RIBBONS 50'S CHRISTMAS     |
| 23435      | 3 RAFFIA RIBBONS VINTAGE CHRISTMAS  |
| 72815      | 3 WICK CHRISTMAS BRIAR CANDLE       |
| 22950      | 36 DOILIES VINTAGE CHRISTMAS        |
| 22731      | 3D CHRISTMAS STAMPS STICKERS        |
| 22733      | 3D TRADITIONAL CHRISTMAS STICKERS   |
| 22732      | 3D VINTAGE CHRISTMAS STICKERS       |
| 35833G     | 4 GOLD FLOCK CHRISTMAS BALLS        |
| 35833P     | 4 PINK FLOCK CHRISTMAS BALLS        |
| 23437      | 50'S CHRISTMAS GIFT BAG LARGE       |
| 23375      | 50'S CHRISTMAS PAPER GIFT BAG       |
| 23354      | 6 GIFT TAGS 50'S CHRISTMAS          |
| 23353      | 6 GIFT TAGS VINTAGE CHRISTMAS       |
| 22075      | 6 RIBBONS ELEGANT CHRISTMAS         |
+------------+-------------------------------------+
```

## Q06: how many products have CHRISTMAS in the name?

```sql
-- Q06: how many products have CHRISTMAS in the name?
SELECT COUNT(*) AS christmas_products FROM products WHERE is_product = 1 AND description LIKE '%CHRISTMAS%';
```

```text
+--------------------+
| christmas_products |
+--------------------+
|                147 |
+--------------------+
```

## Q07: invoices of France, Germany and EIRE in November 2011 (IN and BETWEEN)

```sql
-- Q07: invoices of France, Germany and EIRE in November 2011 (IN and BETWEEN)
SELECT invoice_no, invoice_date, country, customer_id
FROM orders
WHERE order_type = 'Sale'
  AND country IN ('France', 'Germany', 'EIRE')
  AND invoice_date BETWEEN '2011-11-01 00:00:00' AND '2011-11-30 23:59:59'
ORDER BY invoice_date
LIMIT 10;
```

```text
+------------+---------------------+---------+-------------+
| invoice_no | invoice_date        | country | customer_id |
+------------+---------------------+---------+-------------+
| 573748     | 2011-11-01 09:24:00 | EIRE    |       14911 |
| 573867     | 2011-11-01 12:12:00 | France  |       12674 |
| 573868     | 2011-11-01 12:18:00 | France  |       12491 |
| 573891     | 2011-11-01 13:56:00 | France  |       12682 |
| 573892     | 2011-11-01 13:57:00 | EIRE    |       14911 |
| 574068     | 2011-11-02 14:51:00 | France  |       12490 |
| 574071     | 2011-11-02 14:57:00 | Germany |       12654 |
| 574093     | 2011-11-03 09:43:00 | France  |       12437 |
| 574097     | 2011-11-03 09:56:00 | Germany |       12471 |
| 574104     | 2011-11-03 10:45:00 | France  |       12615 |
+------------+---------------------+---------+-------------+
```

## Q08: the 10 most expensive products sold (DISTINCT product with its highest price)

```sql
-- Q08: the 10 most expensive products sold (DISTINCT product with its highest price)
SELECT DISTINCT stock_code, description, unit_price
FROM v_sales_lines
WHERE unit_price >= 200
ORDER BY unit_price DESC
LIMIT 10;
```

```text
+------------+------------------------------+------------+
| stock_code | description                  | unit_price |
+------------+------------------------------+------------+
| 22655      | VINTAGE RED KITCHEN CABINET  |     295.00 |
| 22656      | VINTAGE BLUE KITCHEN CABINET |     295.00 |
+------------+------------------------------+------------+
```

## Q09: how many guest invoices are there (no customer id, IS NULL)?

```sql
-- Q09: how many guest invoices are there (no customer id, IS NULL)?
SELECT COUNT(*) AS guest_invoices FROM orders WHERE order_type = 'Sale' AND customer_id IS NULL;
```

```text
+----------------+
| guest_invoices |
+----------------+
|           3525 |
+----------------+
```

## Q10: customers from outside the UK, newest customer ids first

```sql
-- Q10: customers from outside the UK, newest customer ids first
SELECT customer_id, country
FROM customers
WHERE country <> 'United Kingdom'
ORDER BY customer_id DESC
LIMIT 10;
```

```text
+-------------+----------------------+
| customer_id | country              |
+-------------+----------------------+
|       17844 | Canada               |
|       17829 | United Arab Emirates |
|       17828 | Malta                |
|       17508 | Greece               |
|       17444 | Canada               |
|       17443 | Canada               |
|       17404 | Sweden               |
|       17097 | Spain                |
|       16321 | Australia            |
|       16320 | Unspecified          |
+-------------+----------------------+
```

## Q11: a calculated column - the value of each line with a 20% VAT added (alias)

```sql
-- Q11: a calculated column - the value of each line with a 20% VAT added (alias)
SELECT invoice_no, description, quantity, unit_price,
       line_total,
       ROUND(line_total * 1.20, 2) AS line_total_with_vat
FROM v_sales_lines
WHERE invoice_no = '536365';
```

```text
+------------+-------------------------------------+----------+------------+------------+---------------------+
| invoice_no | description                         | quantity | unit_price | line_total | line_total_with_vat |
+------------+-------------------------------------+----------+------------+------------+---------------------+
| 536365     | WHITE HANGING HEART T-LIGHT HOLDER  |        6 |       2.55 |      15.30 |               18.36 |
| 536365     | WHITE METAL LANTERN                 |        6 |       3.39 |      20.34 |               24.41 |
| 536365     | CREAM CUPID HEARTS COAT HANGER      |        8 |       2.75 |      22.00 |               26.40 |
| 536365     | KNITTED UNION FLAG HOT WATER BOTTLE |        6 |       3.39 |      20.34 |               24.41 |
| 536365     | RED WOOLLY HOTTIE WHITE HEART.      |        6 |       3.39 |      20.34 |               24.41 |
| 536365     | SET 7 BABUSHKA NESTING BOXES        |        2 |       7.65 |      15.30 |               18.36 |
| 536365     | GLASS STAR FROSTED T-LIGHT HOLDER   |        6 |       4.25 |      25.50 |               30.60 |
+------------+-------------------------------------+----------+------------+------------+---------------------+
```

## Q12: sales lines that are low priced but sold in a big quantity (AND / OR with brackets)

```sql
-- Q12: sales lines that are low priced but sold in a big quantity (AND / OR with brackets)
SELECT description, quantity, unit_price, line_total
FROM v_sales_lines
WHERE (unit_price < 0.50 AND quantity >= 1000) OR line_total > 5000
ORDER BY line_total DESC
LIMIT 10;
```

```text
+-------------------------------------+----------+------------+------------+
| description                         | quantity | unit_price | line_total |
+-------------------------------------+----------+------------+------------+
| PAPER CRAFT , LITTLE BIRDIE         |    80995 |       2.08 |  168469.60 |
| MEDIUM CERAMIC TOP STORAGE JAR      |    74215 |       1.04 |   77183.60 |
| SET OF TEA COFFEE SUGAR TINS PANTRY |     1412 |       5.06 |    7144.72 |
| FAIRY CAKE FLANNEL ASSORTED COLOUR  |     3114 |       2.10 |    6539.40 |
| FAIRY CAKE FLANNEL ASSORTED COLOUR  |     3114 |       2.10 |    6539.40 |
| PACK OF 60 PINK PAISLEY CAKE CASES  |     2700 |       0.42 |    1134.00 |
| WORLD WAR 2 GLIDERS ASSTD DESIGNS   |     4800 |       0.21 |    1008.00 |
| SMALL CHINESE STYLE SCISSOR         |     3000 |       0.32 |     960.00 |
| SMALL CHINESE STYLE SCISSOR         |     2000 |       0.32 |     640.00 |
| SMALL CHINESE STYLE SCISSOR         |     2000 |       0.32 |     640.00 |
+-------------------------------------+----------+------------+------------+
```

## Q13: weekday of the sales - which weekdays have invoices? (DAYNAME, DISTINCT)

```sql
-- Q13: weekday of the sales - which weekdays have invoices? (DAYNAME, DISTINCT)
SELECT DISTINCT DAYNAME(invoice_date) AS weekday_name, DAYOFWEEK(invoice_date) AS weekday_number
FROM orders
WHERE order_type = 'Sale'
ORDER BY weekday_number;
```

```text
+--------------+----------------+
| weekday_name | weekday_number |
+--------------+----------------+
| Sunday       |              1 |
| Monday       |              2 |
| Tuesday      |              3 |
| Wednesday    |              4 |
| Thursday     |              5 |
| Friday       |              6 |
+--------------+----------------+
```

## Q14: the 5 latest invoices of the data

```sql
-- Q14: the 5 latest invoices of the data
SELECT invoice_no, invoice_date, country FROM orders ORDER BY invoice_date DESC LIMIT 5;
```

```text
+------------+---------------------+----------------+
| invoice_no | invoice_date        | country        |
+------------+---------------------+----------------+
| 581587     | 2011-12-09 12:50:00 | France         |
| 581586     | 2011-12-09 12:49:00 | United Kingdom |
| 581585     | 2011-12-09 12:31:00 | United Kingdom |
| 581584     | 2011-12-09 12:25:00 | United Kingdom |
| 581583     | 2011-12-09 12:23:00 | United Kingdom |
+------------+---------------------+----------------+
```
