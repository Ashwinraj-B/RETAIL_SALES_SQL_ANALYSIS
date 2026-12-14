# Source data

`online_retail.csv` is the source transaction file used by this project. It is a UTF-8, comma-separated CSV with a header row and 541,909 transaction-line records.

**Source:** [UCI Machine Learning Repository — Online Retail](https://archive.ics.uci.edu/dataset/352/online+retail). The file in this project is a CSV conversion of the Online Retail workbook; the project does not synthesize transactions.

## Columns

| CSV column | SQL staging column | Meaning | Cleaning / interpretation |
|---|---|---|---|
| `InvoiceNo` | `invoice_no` | Invoice identifier | `C` prefix identifies cancellations; `A` prefix identifies adjustments. |
| `StockCode` | `stock_code` | Product or service code | The project classifies a code as merchandise when its first five characters are digits. |
| `Description` | `description` | Item description | Blank values become `NULL`; the most frequent nonblank description is selected for each code. |
| `Quantity` | `quantity` | Units on the line | Stored as an integer; negative values are preserved. |
| `InvoiceDate` | `invoice_date` | Transaction date and time | Source format is `yyyy-MM-dd HH:mm:ss`, converted to `DATETIME2(0)`. |
| `UnitPrice` | `unit_price` | Unit price in pounds sterling | Converted to `DECIMAL(10,2)`; zero values are retained in base tables and excluded from sales views. |
| `CustomerID` | `customer_id` | Registered customer identifier | Blank values represent guest/unknown customer records and become `NULL`. |
| `Country` | `country` | Invoice country | Leading/trailing whitespace and line-ending characters are removed. |

## Reference profile for the supplied file

These counts are the expected reference profile for the provided CSV and the cleaning rules in `SQL/02_import_and_clean_data.sql`.

| Metric | Reference value |
|---|---:|
| Raw CSV records | 541,909 |
| Unique normalized transaction lines | 536,641 |
| Exact/normalized duplicate rows removed | 5,268 |
| Registered customers | 4,372 |
| Distinct stock codes in `products` | 4,070 |
| Stock codes classified as merchandise (`is_product = 1`) | 4,037 |
| Stock codes classified as non-merchandise (`is_product = 0`) | 33 |
| Invoices | 25,900 |
| Transaction lines in `order_items` | 536,641 |
| Flagged extreme-price lines | 2 |
| Countries | 38 |
| Date range | 2010-12-01 to 2011-12-09 |

The stock-code classification is a practical heuristic, not a canonical product master. The 4,070 rows in `products` include both merchandise and non-merchandise codes so that the original transaction lines remain joinable and auditable.

## Important analytical caveats

- Customer IDs are missing on guest transactions. Customer metrics based on `customer_id` exclude those rows unless a query explicitly counts them.
- The source spans just over one year. December 2011 contains data only through 9 December and must not be compared with full months without noting the partial period.
- Some invoices contain more than one timestamp; the transformation uses the earliest timestamp. Eight customers appear with more than one country; the latest observed country is retained for each customer. The loader rejects an invoice whose lines disagree on customer ID or country.
- Extreme unit prices are flagged for review using a relative-price heuristic. The source values are not overwritten; flagged positive sale lines are excluded from the principal sales view.
- Currency values are treated as GBP because the source dataset describes the retailer's prices in pounds sterling.
