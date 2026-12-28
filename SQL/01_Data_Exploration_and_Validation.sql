/*
Project: Customer Value, Seller Performance & Revenue Risk
File: 01_Data_Exploration_and_Validation.sql
Database: Olist marketplace dataset | MySQL 8.0+

Purpose
-------
Document the source tables and run non-destructive checks before analysis:
1. Inspect the available tables and their structures.
2. Confirm row counts.
3. Check key fields for NULLs and duplicate key combinations.
4. Review order status and delivery-date coverage.
5. Check the completeness of fields used in revenue and review analysis.

Important methodology notes
---------------------------
- This file contains SELECT / SHOW statements only. It does not import, update,
  truncate, drop, or otherwise modify source data.
- Revenue analysis later in the project uses delivered orders and
  price + freight_value, unless a question explicitly states otherwise.
- order_items is at item level. Use DISTINCT seller_id + order_id when counting
  seller-associated orders so multiple items from the same seller in one order
  are not counted as multiple seller orders.
- customer_unique_id identifies a customer across customer records; customer_id
  is the key used to connect an individual customers row to orders.
*/

/* --------------------------------------------------------------------------
   1. DATABASE STRUCTURE
   -------------------------------------------------------------------------- */

SHOW TABLES;

DESCRIBE customers;
DESCRIBE orders;
DESCRIBE order_items;
DESCRIBE products;
DESCRIBE sellers;
DESCRIBE order_reviews;
DESCRIBE order_payments;
DESCRIBE category_translation;

/* --------------------------------------------------------------------------
   2. ROW COUNTS
   Expected source-data counts from the completed project validation are
   recorded in the README; rerun this query against your own database.
   -------------------------------------------------------------------------- */

SELECT 'customers' AS table_name, COUNT(*) AS total_rows FROM customers
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews
UNION ALL
SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL
SELECT 'category_translation', COUNT(*) FROM category_translation
ORDER BY table_name;

/* --------------------------------------------------------------------------
   3. KEY NULL AND DUPLICATE CHECKS
   A zero in both result columns indicates that the tested key is complete
   and unique in that table. For order_items and order_payments, uniqueness is
   checked using the relevant composite key. Review records are assessed
   separately in Section 7 because review_id alone may repeat.
   -------------------------------------------------------------------------- */

SELECT
    'customers' AS table_name,
    SUM(customer_id IS NULL) AS null_key_rows,
    COUNT(*) - COUNT(DISTINCT customer_id) AS duplicate_key_rows
FROM customers

UNION ALL

SELECT
    'orders',
    SUM(order_id IS NULL),
    COUNT(*) - COUNT(DISTINCT order_id)
FROM orders

UNION ALL

SELECT
    'order_items',
    SUM(order_id IS NULL OR order_item_id IS NULL),
    COUNT(*) - COUNT(DISTINCT order_id, order_item_id)
FROM order_items

UNION ALL

SELECT
    'products',
    SUM(product_id IS NULL),
    COUNT(*) - COUNT(DISTINCT product_id)
FROM products

UNION ALL

SELECT
    'sellers',
    SUM(seller_id IS NULL),
    COUNT(*) - COUNT(DISTINCT seller_id)
FROM sellers

UNION ALL

SELECT
    'order_payments',
    SUM(order_id IS NULL OR payment_sequential IS NULL),
    COUNT(*) - COUNT(DISTINCT order_id, payment_sequential)
FROM order_payments

UNION ALL

SELECT
    'category_translation',
    SUM(product_category_name IS NULL OR TRIM(product_category_name) = ''),
    COUNT(*) - COUNT(DISTINCT product_category_name)
FROM category_translation
ORDER BY table_name;

/* --------------------------------------------------------------------------
   4. ORDER STATUS PROFILE
   Shows the distribution of order statuses. Delivered-order analysis in the
   later project scripts filters order_status = 'delivered'.
   -------------------------------------------------------------------------- */

SELECT
    order_status,
    COUNT(*) AS order_count,
    ROUND(
        COUNT(*) * 100.0 / (SELECT COUNT(*) FROM orders),
        2
    ) AS percentage_of_orders
FROM orders
GROUP BY order_status
ORDER BY order_count DESC;

SELECT
    COUNT(*) AS total_orders,
    SUM(order_status = 'delivered') AS delivered_orders,
    SUM(order_status = 'delivered'
        AND order_delivered_customer_date IS NOT NULL) AS delivered_with_actual_date,
    SUM(order_status = 'delivered'
        AND order_estimated_delivery_date IS NOT NULL) AS delivered_with_estimated_date,
    SUM(order_status = 'delivered'
        AND order_delivered_customer_date IS NOT NULL
        AND order_estimated_delivery_date IS NOT NULL) AS delivered_with_both_dates
FROM orders;

/* --------------------------------------------------------------------------
   5. DATE COVERAGE
   Review the available purchase-date range and delivery-date completeness.
   -------------------------------------------------------------------------- */

SELECT
    MIN(order_purchase_timestamp) AS first_purchase_timestamp,
    MAX(order_purchase_timestamp) AS last_purchase_timestamp,
    MIN(order_delivered_customer_date) AS first_customer_delivery,
    MAX(order_delivered_customer_date) AS last_customer_delivery
FROM orders;

SELECT
    order_status,
    COUNT(*) AS order_count,
    SUM(order_purchase_timestamp IS NULL) AS null_purchase_timestamps,
    SUM(order_delivered_customer_date IS NULL) AS null_actual_delivery_dates,
    SUM(order_estimated_delivery_date IS NULL) AS null_estimated_delivery_dates
FROM orders
GROUP BY order_status
ORDER BY order_count DESC;

/* --------------------------------------------------------------------------
   6. ORDER-ITEM FIELD COMPLETENESS
   Revenue calculations use both price and freight_value.
   -------------------------------------------------------------------------- */

SELECT
    COUNT(*) AS total_item_rows,
    SUM(order_id IS NULL) AS null_order_ids,
    SUM(order_item_id IS NULL) AS null_order_item_ids,
    SUM(product_id IS NULL) AS null_product_ids,
    SUM(seller_id IS NULL) AS null_seller_ids,
    SUM(price IS NULL) AS null_prices,
    SUM(freight_value IS NULL) AS null_freight_values
FROM order_items;

SELECT
    MIN(price) AS minimum_item_price,
    MAX(price) AS maximum_item_price,
    ROUND(SUM(price), 2) AS item_price_total,
    ROUND(SUM(freight_value), 2) AS freight_total,
    ROUND(SUM(price + freight_value), 2) AS item_value_plus_freight
FROM order_items;

/* --------------------------------------------------------------------------
   7. REVIEW DATA PROFILE
   Reviews are recorded at order level. Later seller analysis associates an
   order's review with each seller present in that order; this is an association,
   not proof that an individual seller caused the review score.
   -------------------------------------------------------------------------- */

SELECT
    COUNT(*) AS review_rows,
    COUNT(DISTINCT review_id) AS distinct_review_ids,
    COUNT(DISTINCT order_id) AS distinct_reviewed_orders,
    SUM(order_id IS NULL) AS null_order_ids,
    SUM(review_score IS NULL) AS null_review_scores,
    SUM(NULLIF(TRIM(review_comment_title), '') IS NULL) AS null_comment_titles,
    SUM(NULLIF(TRIM(review_comment_message), '') IS NULL) AS null_comment_messages
FROM order_reviews;

/* Review identity and order-level cardinality checks.
   A repeated review_id is not automatically a duplicate order review.
   Check the (review_id, order_id) pair, then identify orders with multiple
   review rows. The second result can be non-zero and should be documented,
   not automatically treated as an error. */

SELECT
    COUNT(*) - COUNT(DISTINCT review_id, order_id) AS duplicate_review_order_pairs
FROM order_reviews;

SELECT
    COUNT(*) AS orders_with_multiple_reviews
FROM (
    SELECT order_id
    FROM order_reviews
    WHERE order_id IS NOT NULL
    GROUP BY order_id
    HAVING COUNT(*) > 1
) AS multiple_reviews;

/* Safe join pattern for later seller analysis:
   reduce reviews to one row per order before joining to order_items or sellers.
   This prevents multiple review rows from multiplying item/seller rows. */

SELECT
    order_id,
    AVG(review_score) AS average_order_review_score,
    COUNT(*) AS review_rows_for_order
FROM order_reviews
WHERE order_id IS NOT NULL
GROUP BY order_id;

SELECT
    review_score,
    COUNT(*) AS review_count,
    ROUND(
        COUNT(*) * 100.0 / (SELECT COUNT(*) FROM order_reviews),
        2
    ) AS percentage_of_reviews
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

/* --------------------------------------------------------------------------
   8. SOURCE AND PAYMENT TABLE SPOT CHECKS
   These are small samples for understanding source values, not analysis
   outputs. This section does not define or claim a category-translation join
   in the downstream analysis scripts.
   -------------------------------------------------------------------------- */

SELECT *
FROM category_translation
LIMIT 10;

SELECT *
FROM order_payments
LIMIT 10;

/* --------------------------------------------------------------------------
   END OF FILE
   Continue with 02_Customer_Value_Analysis.sql after the source tables and
   key checks have been reviewed.
   -------------------------------------------------------------------------- */
