/*
PROJECT: Customer Value, Seller Performance & Revenue Risk
FILE: 06_Reusable_Views.sql
PLATFORM: MySQL 8.0

PURPOSE: Reproducible definitions for the two reusable analytical views used
throughout the project.

IMPORTANT
- Run this file only after confirming the database and source tables are loaded.
- CREATE OR REPLACE VIEW replaces an existing view with the same name.
- The customer view uses customer_unique_id as Customer_ID.
- Seller reviews are order-level scores associated with distinct seller-order
  pairs. They do not establish seller-level causation.
- Delivery lateness compares calendar dates, not timestamps, because estimated
  delivery timestamps can be stored at midnight.
*/

USE olist_customer_360;

/* --------------------------------------------------------------------------
   View 1: vw_customer_segments
   Grain: one row per unique customer with at least one delivered order.
   RFM reference date: latest delivered purchase date in this dataset.
   Monetary: delivered item price plus freight.
   -------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW vw_customer_segments AS
WITH customer_rfm AS (
    SELECT
        c.customer_unique_id AS Customer_ID,
        DATEDIFF(
            (SELECT MAX(order_purchase_timestamp)
             FROM orders
             WHERE order_status = 'delivered'),
            MAX(o.order_purchase_timestamp)
        ) AS Recency,
        COUNT(DISTINCT o.order_id) AS Frequency,
        SUM(oi.price + oi.freight_value) AS Monetary
    FROM customers c
    JOIN orders o
        ON c.customer_id = o.customer_id
    JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
rfm_scores AS (
    SELECT
        Customer_ID,
        Recency,
        Frequency,
        ROUND(Monetary, 2) AS Monetary,
        CASE
            WHEN Recency <= 114 THEN 5
            WHEN Recency <= 218 THEN 4
            WHEN Recency <= 346 THEN 3
            WHEN Recency <= 465 THEN 2
            ELSE 1
        END AS R_Score,
        CASE
            WHEN Frequency = 1 THEN 1
            WHEN Frequency = 2 THEN 2
            ELSE 3
        END AS F_Score,
        CASE
            WHEN Monetary <= 63.01 THEN 1
            WHEN Monetary <= 107.78 THEN 2
            WHEN Monetary <= 182.51 THEN 3
            WHEN Monetary <= 318.00 THEN 4
            ELSE 5
        END AS M_Score
    FROM customer_rfm
),
segmented AS (
    SELECT
        Customer_ID,
        Recency,
        Frequency,
        Monetary,
        R_Score,
        F_Score,
        M_Score,
        CASE
            WHEN R_Score IN (4, 5)
             AND F_Score = 3
             AND M_Score IN (4, 5)
                THEN 'Champions'
            WHEN M_Score = 5
                THEN 'Big Spenders'
            WHEN R_Score IN (4, 5)
                THEN 'Recent Customers'
            WHEN R_Score IN (2, 3)
             AND F_Score IN (2, 3)
             AND M_Score IN (4, 5)
                THEN 'At Risk'
            ELSE 'Lost'
        END AS Customer_Segment
    FROM rfm_scores
)
SELECT
    Customer_ID,
    Recency,
    Frequency,
    Monetary,
    R_Score,
    F_Score,
    M_Score,
    Customer_Segment
FROM segmented;

/* --------------------------------------------------------------------------
   View 2: vw_seller_performance
   Grain: one row per seller with at least one delivered item/order.
   Sales and order counts are aggregated independently of review rows.
   Review scores are averaged per order, then once per distinct seller-order.
   -------------------------------------------------------------------------- */
CREATE OR REPLACE VIEW vw_seller_performance AS
WITH seller_orders AS (
    SELECT DISTINCT
        oi.seller_id,
        oi.order_id
    FROM order_items oi
),
seller_sales AS (
    SELECT
        oi.seller_id,
        COUNT(DISTINCT oi.order_id) AS Order_Count,
        SUM(oi.price + oi.freight_value) AS Total_Sales
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
order_review_scores AS (
    SELECT
        order_id,
        AVG(review_score) AS Order_Review_Score
    FROM order_reviews
    GROUP BY order_id
),
seller_reviews AS (
    SELECT
        so.seller_id,
        COUNT(ors.Order_Review_Score) AS Reviewed_Order_Count,
        AVG(ors.Order_Review_Score) AS Average_Review_Score
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    LEFT JOIN order_review_scores ors
        ON so.order_id = ors.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY so.seller_id
),
seller_delivery AS (
    SELECT
        so.seller_id,
        COUNT(*) AS Valid_Delivery_Orders,
        SUM(
            CASE
                WHEN DATE(o.order_delivered_customer_date)
                     > DATE(o.order_estimated_delivery_date)
                THEN 1 ELSE 0
            END
        ) AS Late_Order_Count
    FROM seller_orders so
    JOIN orders o
        ON so.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
    GROUP BY so.seller_id
)
SELECT
    ss.seller_id,
    ss.Order_Count,
    ROUND(ss.Total_Sales, 2) AS Total_Sales,
    COALESCE(sr.Reviewed_Order_Count, 0) AS Reviewed_Order_Count,
    ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
    COALESCE(sd.Valid_Delivery_Orders, 0) AS Valid_Delivery_Orders,
    COALESCE(sd.Late_Order_Count, 0) AS Late_Order_Count,
    CASE
        WHEN COALESCE(sd.Valid_Delivery_Orders, 0) > 0
        THEN ROUND(
            100.0 * sd.Late_Order_Count / sd.Valid_Delivery_Orders,
            2
        )
        ELSE NULL
    END AS Late_Delivery_Rate
FROM seller_sales ss
LEFT JOIN seller_reviews sr
    ON ss.seller_id = sr.seller_id
LEFT JOIN seller_delivery sd
    ON ss.seller_id = sd.seller_id;

/* --------------------------------------------------------------------------
   Basic validation after creating/replacing the views
   -------------------------------------------------------------------------- */
SELECT
    COUNT(*) AS Customer_Segment_Rows,
    COUNT(DISTINCT Customer_ID) AS Distinct_Customers
FROM vw_customer_segments;

SELECT
    COUNT(*) AS Seller_View_Rows,
    COUNT(DISTINCT seller_id) AS Distinct_Sellers
FROM vw_seller_performance;

/*
Expected historical customer view baseline: 93,358 rows / distinct customers.
Historical seller dataset: 3,095 sellers in the source table. The seller view
includes sellers with delivered orders; therefore, its row count is expected
to be the number of sellers with at least one delivered order, not necessarily
all 3,095 source sellers.

Re-run the validation SELECTs after execution. Do not treat these historical
reference counts as proof that the current view build succeeded.
*/
