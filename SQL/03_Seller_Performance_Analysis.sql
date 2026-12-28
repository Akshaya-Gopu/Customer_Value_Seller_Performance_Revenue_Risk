/*
PROJECT: Customer Value, Seller Performance & Revenue Risk
FILE: 03_Seller_Performance_Analysis.sql
PLATFORM: MySQL 8.0

SCOPE: Q9-Q12 — seller scorecard, revenue concentration, delivery performance,
and high-sales / low-review sellers.

PROJECT RULES
- Use delivered orders for sales and order-count metrics.
- Seller revenue = SUM(order_items.price + order_items.freight_value).
- Count distinct orders; an order may contain multiple item rows for a seller.
- Reviews are order-level. Aggregate reviews to one row per order before
  associating them with distinct seller-order pairs.
- A review associated with a seller's order is not proof the seller caused it.
- Late = DATE(actual delivery) > DATE(estimated delivery). Include only delivered
  orders with both dates present for delivery-rate denominators.
- Q11 minimum sample: 8 qualifying delivered seller-orders.
*/

USE olist_customer_360;

/* --------------------------------------------------------------------------
   Q9. Seller performance scorecard
   Business purpose: Compare seller sales and order volume with associated
   customer feedback and delivery reliability.
   The project reusable view contains the seller-level metrics used in this analysis.
   -------------------------------------------------------------------------- */
SELECT
    seller_id,
    Order_Count,
    Total_Sales,
    Reviewed_Order_Count,
    Average_Review_Score,
    Valid_Delivery_Orders,
    Late_Order_Count,
    Late_Delivery_Rate
FROM vw_seller_performance
ORDER BY Total_Sales DESC;

/* --------------------------------------------------------------------------
   Q10. Revenue concentration among the top 10% of active sellers
   Business purpose: Measure dependence on the highest-revenue sellers.
   The seller revenue CTE first aggregates at seller level, so item rows do
   not inflate seller counts or the ranking population.
   -------------------------------------------------------------------------- */
WITH seller_revenue AS (
    SELECT
        oi.seller_id,
        SUM(oi.price + oi.freight_value) AS Total_Revenue
    FROM order_items oi
    JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
ranked_sellers AS (
    SELECT
        seller_id,
        Total_Revenue,
        ROW_NUMBER() OVER (
            ORDER BY Total_Revenue DESC, seller_id
        ) AS Seller_Rank,
        COUNT(*) OVER () AS Active_Seller_Count
    FROM seller_revenue
),
top_sellers AS (
    SELECT *
    FROM ranked_sellers
    WHERE Seller_Rank <= CEIL(Active_Seller_Count * 0.10)
)
SELECT
    (SELECT COUNT(*) FROM seller_revenue) AS Active_Seller_Count,
    COUNT(*) AS Top_10_Percent_Seller_Count,
    ROUND(SUM(Total_Revenue), 2) AS Top_Seller_Revenue,
    ROUND(
        100.0 * SUM(Total_Revenue)
        / (SELECT SUM(Total_Revenue) FROM seller_revenue),
        2
    ) AS Revenue_Contribution_Percentage
FROM top_sellers;

/* --------------------------------------------------------------------------
   Q11. Sellers with the highest late-delivery rates
   Business purpose: Identify delivery-risk sellers without overreacting to
   percentages based on tiny order samples.
   -------------------------------------------------------------------------- */
WITH seller_orders AS (
    SELECT DISTINCT seller_id, order_id
    FROM order_items
),
seller_delivery AS (
    SELECT
        so.seller_id,
        COUNT(*) AS Qualifying_Delivered_Orders,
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
eligible_sellers AS (
    SELECT
        seller_id,
        Qualifying_Delivered_Orders,
        Late_Order_Count,
        100.0 * Late_Order_Count / Qualifying_Delivered_Orders
            AS Late_Delivery_Rate
    FROM seller_delivery
    WHERE Qualifying_Delivered_Orders >= 8
)
SELECT
    seller_id,
    Qualifying_Delivered_Orders,
    Late_Order_Count,
    ROUND(Late_Delivery_Rate, 2) AS Late_Delivery_Rate
FROM eligible_sellers
ORDER BY Late_Delivery_Rate DESC, Late_Order_Count DESC, seller_id
LIMIT 10;

/* --------------------------------------------------------------------------
   Q12. Sellers with high sales and low associated review scores
   Business purpose: Find commercially important sellers whose associated
   customer feedback merits investigation.
   Q12 uses a stricter low-review screening threshold than the broader At Risk
   seller category: sales > R$4,158.58 and average review score <= 3.97.
   Reviews are averaged per order first, then associated once per seller-order.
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
    LEFT JOIN order_review_scores ors
        ON so.order_id = ors.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY so.seller_id
)
SELECT
    ss.seller_id,
    ROUND(ss.Total_Sales, 2) AS Total_Sales,
    ROUND(sr.Average_Review_Score, 2) AS Average_Review_Score,
    sr.Reviewed_Order_Count
FROM seller_sales ss
JOIN seller_reviews sr
    ON ss.seller_id = sr.seller_id
WHERE ss.Total_Sales > 4158.58
  AND ROUND(sr.Average_Review_Score, 2) <= 3.97
ORDER BY ss.Total_Sales DESC, ss.seller_id;

/*
INTERPRETATION NOTES
- Revenue concentration is a dependency signal, not proof of seller unreliability.
- Read late-delivery percentages together with qualifying order counts.
- Review scores are associated with seller-containing orders, not causal seller
  ratings, especially when an order contains more than one seller.

SQL logical order: FROM/JOIN -> WHERE -> GROUP BY -> HAVING -> SELECT ->
ORDER BY -> LIMIT. CTEs are evaluated as named query expressions within the
statement; each final SELECT follows the same logical processing principles.
*/
