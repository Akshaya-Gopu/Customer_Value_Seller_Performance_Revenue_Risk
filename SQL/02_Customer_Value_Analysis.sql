/*
PROJECT: Customer Value, Seller Performance & Revenue Risk
File: 02_Customer_Value_Analysis.sql
Database: Olist MySQL dataset | MySQL 8.0

Purpose
-------
Customer value analysis for the project sequence Q4-Q8:
Q4. Customer-level Recency, Frequency and Monetary (RFM) metrics
Q5. Mutually exclusive RFM customer segments
Q6. Delivered revenue contribution by customer segment
Q7. Top 10 customers by delivered spending
Q8. Inactive high-value customers for re-engagement

Project definitions
--------------------------
- Include only orders where orders.order_status = 'delivered'.
- Delivered revenue = order_items.price + order_items.freight_value.
  This is revenue, not profit.
- Customer identity = customers.customer_unique_id, NOT customers.customer_id.
- Frequency = COUNT(DISTINCT order_id).
- RFM recency reference date = latest delivered order_purchase_timestamp
  in this dataset, not the current date.
- RFM cutoffs are dataset-specific and are retained exactly as validated.
- Inactivity for Q8 = Recency > 180 days; this is the project's business rule.

Expected source row counts from the user's imported dataset
----------------------------------------------------------
customers             99,441
orders                99,441
order_items          112,650

Expected validated customer results
------------------------------------
Unique delivered customers: 93,358
Repeat customers (2+ delivered orders): 2,801 (3.00%)
RFM segments:
  Recent Customers: 41,909 (44.89%)
  Lost:             41,754 (44.72%)
  Big Spenders:      9,244 ( 9.90%)
  At Risk:             330 ( 0.35%)
  Champions:           121 ( 0.13%)
Q6 segment revenue:
  Big Spenders:      R$5,832,222.48 (37.82%)
  Recent Customers:  R$4,783,487.63 (31.02%)
  Lost:              R$4,650,828.88 (30.16%)
  At Risk:              R$79,905.72 ( 0.52%)
  Champions:            R$73,329.04 ( 0.48%)
Q7 highest-spending customer: R$13,664.08
Q8 M_Score=5 customers: 9,334
   Inactive (Recency > 180): 5,398 (57.83%)
   Active (Recency <= 180): 3,936 (42.17%)

Execution notes
---------------
1. Run this file against the schema containing customers, orders and order_items.
2. Q4 and Q5 calculate RFM from the source tables so the logic is reproducible.
3. Q6 and Q8 reuse vw_customer_segments, the validated reusable view already
   created in this project. If setting up the project in a fresh schema, create
   that view using the final definition in 06_Reusable_Views.sql first.
4. Each query is a separate result set. Execute one section/query at a time
   while validating against the expected results above.
5. No source rows are updated or deleted by this file.
*/

USE olist_customer_360;

/* ================================================================
   Q4. How recently, how frequently, and how much has each customer
       purchased?

   Business objective:
   Build one row per real customer using customer_unique_id. This gives
   the customer-level inputs needed for segmentation and retention work.

   Logical execution order (inside customer_rfm):
   FROM/JOIN -> WHERE -> GROUP BY -> SELECT aggregates.
   The reference_date CTE finds the latest delivered purchase timestamp;
   the outer SELECT calculates Recency for each customer.
   ================================================================ */

WITH customer_rfm AS (
    SELECT
        c.customer_unique_id AS Customer_ID,
        MAX(o.order_purchase_timestamp) AS Last_Purchase_Date,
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
reference_date AS (
    SELECT
        MAX(order_purchase_timestamp) AS Max_Purchase_Date
    FROM orders
    WHERE order_status = 'delivered'
)
SELECT
    r.Customer_ID,
    r.Last_Purchase_Date,
    DATEDIFF(d.Max_Purchase_Date, r.Last_Purchase_Date) AS Recency,
    r.Frequency,
    ROUND(r.Monetary, 2) AS Monetary
FROM customer_rfm r
CROSS JOIN reference_date d
ORDER BY r.Customer_ID;

/* Q4 validation: repeat-customer count and rate. */
WITH customer_frequency AS (
    SELECT
        c.customer_unique_id AS Customer_ID,
        COUNT(DISTINCT o.order_id) AS Frequency
    FROM customers c
    JOIN orders o
        ON c.customer_id = o.customer_id
    JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS Unique_Delivered_Customers,
    SUM(Frequency >= 2) AS Repeat_Customers,
    ROUND(
        100.0 * SUM(Frequency >= 2) / COUNT(*),
        2
    ) AS Repeat_Customer_Rate
FROM customer_frequency;

/* Q4 supporting frequency distribution. */
WITH customer_frequency AS (
    SELECT
        c.customer_unique_id AS Customer_ID,
        COUNT(DISTINCT o.order_id) AS Frequency
    FROM customers c
    JOIN orders o
        ON c.customer_id = o.customer_id
    JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    Frequency AS Delivered_Orders_Per_Customer,
    COUNT(*) AS Customer_Count
FROM customer_frequency
GROUP BY Frequency
ORDER BY Frequency;

/* ================================================================
   Q5. How many customers fall into each RFM segment?

   Business objective:
   Convert customer-level RFM metrics into mutually exclusive groups
   that can support retention and marketing prioritisation.

   Validated dataset-specific scoring rules:
   Recency:  <=114 days = 5; <=218 = 4; <=346 = 3; <=465 = 2; else 1
   Frequency: 1 order = 1; 2 orders = 2; 3+ orders = 3
   Monetary: <=63.01 = 1; <=107.78 = 2; <=182.51 = 3;
             <=318.00 = 4; else 5

   CASE priority is intentional:
   Champions -> Big Spenders -> Recent Customers -> At Risk -> Lost.
   This ensures every customer is assigned to exactly one segment.
   ================================================================ */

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
        Monetary,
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
    Customer_Segment,
    COUNT(*) AS Customer_Count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (),
        2
    ) AS Customer_Percentage
FROM segmented
GROUP BY Customer_Segment
ORDER BY Customer_Count DESC;

/* ================================================================
   Q6. How much delivered revenue does each customer segment contribute?

   Business objective:
   Compare customer-segment size with its delivered revenue contribution.

   Reusable view:
   vw_customer_segments contains one row per Customer_ID, where
   Customer_ID = customers.customer_unique_id.

   Join path:
   vw_customer_segments -> customers -> orders -> order_items.
   Revenue is summed at item level; customer counts use DISTINCT.
   No seller or review table is joined here, avoiding unrelated row
   multiplication.

   Logical execution order:
   FROM/JOIN -> WHERE -> GROUP BY -> SELECT/window calculation -> ORDER BY.
   ================================================================ */

SELECT
    cs.Customer_Segment,
    COUNT(DISTINCT cs.Customer_ID) AS Customer_Count,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS Segment_Revenue,
    ROUND(
        100.0 * SUM(oi.price + oi.freight_value)
        / SUM(SUM(oi.price + oi.freight_value)) OVER (),
        2
    ) AS Revenue_Percentage
FROM vw_customer_segments cs
JOIN customers c
    ON c.customer_unique_id = cs.Customer_ID
JOIN orders o
    ON c.customer_id = o.customer_id
JOIN order_items oi
    ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY cs.Customer_Segment
ORDER BY Segment_Revenue DESC;

/* ================================================================
   Q7. Who are the top customers by delivered spending?

   Business objective:
   Identify the highest-spending real customers for possible retention
   and customer-care prioritisation.

   Customer key = customer_unique_id.
   Order count = distinct order_id.
   Revenue = price + freight_value for delivered orders.

   Logical execution order:
   FROM/JOIN -> WHERE -> GROUP BY -> SELECT aggregates -> ORDER BY -> LIMIT.
   ================================================================ */

SELECT
    c.customer_unique_id AS Customer_ID,
    COUNT(DISTINCT o.order_id) AS Order_Count,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS Total_Spending
FROM customers c
JOIN orders o
    ON c.customer_id = o.customer_id
JOIN order_items oi
    ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_unique_id
ORDER BY Total_Spending DESC, Customer_ID
LIMIT 10;

/* ================================================================
   Q8. Which high-value customers are inactive and may be worth
       re-engaging?

   Business objective:
   Identify high-monetary-score customers whose last delivered purchase
   was more than 180 days before the dataset's RFM reference date.

   Project rules:
   High value = M_Score = 5.
   Inactive = Recency > 180 days.
   The 180-day threshold is a project rule, not a universal standard.

   First output: counts and inactive share.
   Second output: customer-level list for investigation.
   Reuse vw_customer_segments; do not recalculate RFM.
   ================================================================ */

SELECT
    COUNT(*) AS Total_High_Value_Customers,
    SUM(Recency > 180) AS Inactive_High_Value_Customers,
    SUM(Recency <= 180) AS Active_High_Value_Customers,
    ROUND(
        100.0 * SUM(Recency > 180) / COUNT(*),
        2
    ) AS Inactive_Percentage
FROM vw_customer_segments
WHERE M_Score = 5;

SELECT
    Customer_ID,
    Recency,
    Frequency,
    ROUND(Monetary, 2) AS Monetary,
    R_Score,
    F_Score,
    M_Score,
    Customer_Segment
FROM vw_customer_segments
WHERE Recency > 180
  AND M_Score = 5
ORDER BY Monetary DESC;

/* End of 02_Customer_Value_Analysis.sql */
