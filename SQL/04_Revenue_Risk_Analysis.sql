/*
PROJECT: Customer Value, Seller Performance & Revenue Risk
FILE: 04_Revenue_Risk_Analysis.sql
PLATFORM: MySQL 8.0

SCOPE: Q13 — delivered revenue associated with sellers meeting the project
At Risk criteria.

PROJECT RULES
- Delivered seller revenue = SUM(price + freight_value).
- Build seller sales, review and delivery metrics independently before joining.
- Reviews are averaged per order, then associated once with each distinct
  seller-order pair.
- Delivery rate uses delivered seller-orders with both delivery dates present.
- Late = DATE(actual delivery) > DATE(estimated delivery).
- At Risk criteria: rounded average review score <= 3.98 (lower quartile of
  eligible sellers), rounded late-delivery rate >= 9.68% (upper quartile of
  eligible sellers), and at least 8 qualifying delivered seller-orders.
- Report revenue as ASSOCIATED revenue, not revenue caused by sellers.
*/

USE olist_customer_360;

/* --------------------------------------------------------------------------
   Q13. How much delivered revenue is associated with At Risk sellers?
   Business purpose: Estimate the scale of revenue linked to sellers meeting
   both customer-feedback and delivery-risk thresholds.
   -------------------------------------------------------------------------- */
WITH seller_sales AS (
    SELECT
        oi.seller_id,
        SUM(oi.price + oi.freight_value) AS Total_Sales
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
seller_orders AS (
    SELECT DISTINCT seller_id, order_id
    FROM order_items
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
    JOIN order_review_scores ors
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
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.Total_Sales,
        sr.Reviewed_Order_Count,
        ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
        sd.Valid_Delivery_Orders,
        sd.Late_Order_Count,
        ROUND(
            100.0 * sd.Late_Order_Count / sd.Valid_Delivery_Orders,
            2
        ) AS Late_Delivery_Rate
    FROM seller_sales ss
    JOIN seller_reviews sr
        ON ss.seller_id = sr.seller_id
    JOIN seller_delivery sd
        ON ss.seller_id = sd.seller_id
    WHERE sd.Valid_Delivery_Orders >= 8
),
at_risk_sellers AS (
    SELECT *
    FROM seller_metrics
    WHERE Average_Review_Score <= 3.98
      AND Late_Delivery_Rate >= 9.68
)
SELECT
    COUNT(*) AS At_Risk_Seller_Count,
    ROUND(SUM(Total_Sales), 2) AS Associated_Revenue,
    ROUND(
        100.0 * SUM(Total_Sales)
        / (SELECT SUM(Total_Sales) FROM seller_sales),
        2
    ) AS Revenue_Percentage
FROM at_risk_sellers;

/*
VALIDATION STATUS
Q13 was executed in MySQL and reconciled against the Power BI seller-category
output. Both returned 176 At Risk sellers and R$1,437,481.36 in associated
delivered revenue: 9.32% of all delivered seller revenue.

This is revenue associated with At Risk sellers, not revenue they caused.
*/
