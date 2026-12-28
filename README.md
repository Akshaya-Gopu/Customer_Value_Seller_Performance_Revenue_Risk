# Customer Value, Seller Performance & Revenue Risk

## Project Overview

This project analyzes the Brazilian Olist e-commerce marketplace dataset to understand customer value, seller performance, and potential revenue risks using **Python, MySQL, and Power BI**.

The objective is to transform raw e-commerce data into meaningful business insights that can help improve customer retention, monitor seller performance, and identify areas requiring business attention.

## Business Questions

1. **Customer Value:** Which customer segments contribute the most revenue, and how can customer retention improve?
2. **Seller Performance:** Which sellers perform well, and which sellers need operational attention?
3. **Revenue Risk:** How much revenue is associated with At Risk sellers, and what actions could help address these risks?

## Dashboard

### 1. Business Performance

![Business Performance](PowerBI/Screenshots/01_Business_Performance.jpg)

### 2. Customer Value

![Customer Value](PowerBI/Screenshots/02_Customer_Value.png)

### 3. Seller Performance & Risk

![Seller Performance & Risk](PowerBI/Screenshots/03_Seller_Performance_and_Risk.png)

**Power BI Dashboard:** [Open the Power BI dashboard](PowerBI/Olist_Seller_Performance_Dashboard.pbix)

## Key Business Insights

### Customer Value

- Only **3.00% of delivered customers** made a repeat purchase.
- Big Spenders represent **9.90% of customers** but contribute **37.82% of delivered revenue**.
- Of 9,334 high-value customers, **5,398 (57.83%)** had not purchased within the previous 180 days, based on the analysis reference date.

### Seller Performance & Revenue Risk

- **176 of 1,415 eligible sellers (12.4%)** were classified as At Risk.
- These sellers are associated with **R$1,437,481.36**, representing **9.32% of all delivered seller revenue**.
- The average review score was **4.29 for on-time orders** and **2.27 for late orders**.

These findings highlight opportunities to improve customer retention and investigate seller delivery performance.

## Recommendations

- Encourage second purchases through follow-up offers and targeted campaigns for recent customers.
- Run re-engagement campaigns for inactive high-value customers.
- Investigate At Risk sellers, prioritizing those with higher associated revenue.
- Monitor delivery performance and customer feedback to identify operational improvement opportunities.

## Tools & Technologies

- **Python (Pandas, NumPy):** Data cleaning, preparation, and MySQL data loading.
- **MySQL:** Data exploration, validation, business analysis, and reusable views.
- **Power BI:** Data modeling, DAX measures, interactive dashboards, and business insights.

## Project Workflow

### 1. Data Cleaning and Preparation — Python

The Olist CSV datasets were prepared using Python.

Main activities:
- Inspected data structure and data types.
- Checked missing values and duplicate records.
- Performed data cleaning and preparation.
- Prepared datasets for MySQL analysis.

**Notebook:** `Python/Olist_Data_Cleaning.ipynb`

### 2. Data Exploration and Business Analysis — MySQL

MySQL was used to explore the data, validate important fields, analyze customer behavior, evaluate seller performance, and investigate revenue risk.

| SQL File | Purpose |
|---|---|
| `01_Data_Exploration_and_Validation.sql` | Data exploration and validation |
| `02_Customer_Value_Analysis.sql` | RFM segmentation and customer value |
| `03_Seller_Performance_Analysis.sql` | Seller sales, reviews, and delivery performance |
| `04_Revenue_Risk_Analysis.sql` | Revenue associated with At Risk sellers |
| `05_Advanced_Business_Analysis.sql` | Customer segments and seller-category analysis |
| `06_Reusable_Views.sql` | Creation of reusable SQL views |

**SQL execution order:**

`01 → 06 → 02 → 03 → 04 → 05`

The reusable views in script 06 must be created before running the analysis scripts that depend on them.

### 3. Dashboard Development — Power BI

The Power BI dashboard presents the findings across three pages:

- **Business Performance:** Sales, delivered orders, average order value, seller revenue contribution, and monthly trends.
- **Customer Value:** Customer segments, high-value customers, customer activity, and retention opportunities.
- **Seller Performance & Risk:** Review scores, delivery performance, associated revenue, and sellers requiring attention.

## Seller Classification Methodology

Seller classification was performed using eligible sellers with at least **8 delivered seller-orders with valid delivery dates and review data**.

| Category | Classification Criteria |
|---|---|
| At Risk | Average review score ≤ 3.98 and late-delivery rate ≥ 9.68% |
| Star | Delivered seller sales > R$4,158.58, average review score ≥ 4.43, and late-delivery rate = 0% |
| Standard | All other eligible sellers |

**Threshold methodology:**

- The sales threshold of R$4,158.58 represents the upper quartile of sellers with delivered orders.
- The review score threshold of 4.43 and late-delivery threshold of 0% for Star sellers are based on the eligible seller population.
- The At Risk review score threshold of 3.98 and late-delivery threshold of 9.68% are based on the eligible seller population.
- Review scores and late-delivery rates are rounded to two decimal places before applying the classification thresholds.

## How to Run the Project

### Prerequisites

Install the following:

- Python
- MySQL Server
- MySQL Workbench
- Power BI Desktop

### Step 1: Download the Dataset

The project uses the Brazilian E-Commerce Public Dataset by Olist.

[Download the Olist dataset from Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

The raw dataset is not included in this GitHub repository.

### Step 2: Install Python Dependencies

Open a terminal in the project root directory and run:

```bash
pip install -r requirements.txt
```

### Step 3: Run the Python Notebook

Open:

`Python/Olist_Data_Cleaning.ipynb`

Update `RAW_DIR` in the notebook to point to the folder containing your downloaded CSV files.

Run the notebook cells to perform the data preparation and loading steps.

**Important:** The MySQL loading section drops and recreates tables in the `olist_customer_360` schema. Review the relevant cells before running them if you already have data in those tables.

### Step 4: Execute the SQL Scripts

Open the SQL files in MySQL Workbench and execute them in this order:

`01 → 06 → 02 → 03 → 04 → 05`

### Step 5: Open the Power BI Dashboard

Open:

`PowerBI/Olist_Seller_Performance_Dashboard.pbix`

Use Power BI Desktop to explore the three dashboard pages.

## Repository Structure

```text
Customer_Value_Seller_Performance_Revenue_Risk/
│
├── README.md
├── requirements.txt
├── .gitignore
│
├── Python/
│   └── Olist_Data_Cleaning.ipynb
│
├── SQL/
│   ├── 01_Data_Exploration_and_Validation.sql
│   ├── 02_Customer_Value_Analysis.sql
│   ├── 03_Seller_Performance_Analysis.sql
│   ├── 04_Revenue_Risk_Analysis.sql
│   ├── 05_Advanced_Business_Analysis.sql
│   └── 06_Reusable_Views.sql
│
└── PowerBI/
    ├── Olist_Seller_Performance_Dashboard.pbix
    │
    └── Screenshots/
        ├── 01_Business_Performance.jpg
        ├── 02_Customer_Value.png
        └── 03_Seller_Performance_and_Risk.png
```

## Assumptions and Limitations

- The analysis uses historical Olist marketplace data and may not reflect current marketplace performance.
- Revenue is calculated as **product price + freight value**. It is not profit.
- Relevant performance KPIs use delivered orders.
- Customer segmentation uses the RFM methodology.
- Customers are identified using `customer_unique_id` for RFM analysis.
- Reviews are recorded at the order level. When associated with sellers, they should not be interpreted as independent seller-level reviews or proof that a particular seller caused a review score.
- An order with multiple sellers appears in each seller's order count and review analysis. Item revenue is assigned only to the seller of that item.
- Seller classifications depend on the selected eligibility criteria and thresholds.
- The MySQL loading section represents a consolidated import workflow and has not been independently re-run end to end during final repository preparation.

## Conclusion

This project demonstrates an end-to-end data analytics workflow, from data cleaning and preparation to SQL business analysis and Power BI dashboard development.

It focuses not only on calculating metrics but also on interpreting customer behavior, identifying retention opportunities, evaluating seller performance, and highlighting potential revenue risks.

The goal is to support data-driven business decisions through structured analysis and clear visual communication.