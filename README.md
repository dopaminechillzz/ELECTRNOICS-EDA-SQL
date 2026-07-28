# 📊 Electronics Products EDA & Statistical Modeling in SQL

[![SQL Server](https://img.shields.io/badge/SQL%20Server-CC2927?style=for-the-badge&logo=microsoft-sql-server&logoColor=white)](https://www.microsoft.com/sql-server)
[![Database](https://img.shields.io/badge/Data-Cleaning%20%26%20EDA-blue?style=for-the-badge)](https://en.wikipedia.org/wiki/Exploratory_data_analysis)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=for-the-badge)](https://opensource.org/licenses/MIT)

A high-performance implementation of **Data Cleaning, Feature Engineering, and Advanced Statistics (Covariance, Pearson Correlation, and Linear Regression)** executed natively inside Microsoft SQL Server (T-SQL).

Usually, analytical tasks like regression and correlation are offloaded to python (`pandas` + `scikit-learn`) or R. This repository demonstrates how to execute the same calculations directly inside the database, bypassing data egress, minimizing network overhead, and utilizing the database's query optimizer.

---

## 📈 Pipeline Diagram & Architecture

The following diagram illustrates the data flow from raw inputs to advanced statistical models:

```mermaid
graph TD
    %% Base Data
    RawData[(Raw ElectronicsData)]
    
    %% Cleaning Phase
    subgraph Data Transformation & Cleaning
        CleanPrice[Parse Price Ranges & Strings]
        ExtractRating[Extract Rating Values & Review Counts]
        ExtractBrand[Isolate Brand Names]
        CalcMRP[Calc Estimated MRP]
        CleanPrice --> ExtractRating
        ExtractRating --> ExtractBrand
        ExtractBrand --> CalcMRP
    end
    
    RawData --> CleanPrice
    
    %% Analysis Phase
    subgraph EDA & Statistical Engine
        UniAnalysis{Univariate Analysis}
        BiAnalysis{Bivariate & Multivariate Analysis}
    end
    
    CalcMRP --> UniAnalysis
    CalcMRP --> BiAnalysis
    
    %% Output Outputs
    UniStats[Price Distributions & Percentiles]
    ProcVal[GetPriceByPercentile SP]
    StatsMatrix[Covariance & Correlation Matrices]
    RegModel[Linear Regression Model: Price vs MRP]
    
    UniAnalysis --> UniStats
    UniAnalysis --> ProcVal
    BiAnalysis --> StatsMatrix
    BiAnalysis --> RegModel

    classDef default fill:#f9f9f9,stroke:#333,stroke-width:1px;
    classDef cleaning fill:#e1f5fe,stroke:#0288d1,stroke-width:2px;
    classDef analysis fill:#efebe9,stroke:#5d4037,stroke-width:2px;
    classDef database fill:#e8f5e9,stroke:#2e7d32,stroke-width:2px;
    
    class RawData database;
    class CleanPrice,ExtractRating,ExtractBrand,CalcMRP cleaning;
    class UniAnalysis,BiAnalysis analysis;
```

---

## 📂 Project Structure

```
├── schema/
│   └── 01_init_schema.sql         # Idempotent database and table initialization
├── transform/
│   └── 02_data_cleaning.sql       # Cleaning rules, casting, and feature extraction
├── analysis/
│   ├── 03_univariate_analysis.sql # Isolated column study, percentile distribution, and stored procedures
│   └── 04_bivariate_analysis.sql  # Relationship modeling (covariance, correlation, regression)
└── README.md                      # Operational & conceptual review
```

---

## 🎓 Core Concepts & Implementations

| Operation Type | Concept | SQL Implementation Method |
| :--- | :--- | :--- |
| **Cleaning** | **Range Resolution** | `CHARINDEX`, `LEFT`, `RIGHT`, mathematical division |
| **Cleaning** | **Regex-like Extraction** | `SUBSTRING` based on boundary anchors |
| **Schema safety** | **Idempotency** | System catalog checks (`sys.columns`, `sys.objects`) |
| **Feature Eng.** | **Estimators** | Conditional logical structures (`CASE WHEN`) |
| **Univariate** | **Dynamic Percentiles** | Stored Procedure + Window Function (`PERCENT_RANK`) |
| **Bivariate** | **Linear Regression** | Matrix mathematics via mathematical aggregate calculations |

---

## 🛠️ Step-by-Step Breakdown

### 1. Robust Data Cleaning
Real-world datasets contain dirty strings that must be parsed before doing numeric computations.

#### A. Parsing Price Ranges
If a product's price is stored as a string range `"$10 - $20"`, we must find the hyphen `"-"`, split the string to extract both endpoints, cast them, and average them:
$$\text{Updated Price} = \frac{\text{Leftpart} + \text{Rightpart}}{2}$$

*Implementation:*
```sql
UPDATE ElectronicsData
SET Price = CAST(UniversalPrice.Price_Avg AS VARCHAR(250))
FROM ElectronicsData
CROSS APPLY (
    SELECT (
        CAST(LEFT(Price, CHARINDEX('-', Price) - 1) AS DECIMAL(10,2)) +
        CAST(RIGHT(Price, LEN(Price) - CHARINDEX('-', Price)) AS DECIMAL(10,2))
    ) / 2.0 AS Price_Avg
) AS UniversalPrice
WHERE Price LIKE '%-%';
```

#### B. Text Parsing & Substrings
To convert rating strings like `"Rated 4.2 out of 5 based on 154 reviews"` into numeric types, we find anchor substrings dynamically:
* **Value:** Extract characters before `" out"` $\rightarrow$ Cast to `DECIMAL(3, 1)`.
* **Count:** Extract characters between `"based on "` and `" reviews"` $\rightarrow$ Cast to `INT`.

```sql
Rating_Value AS CAST(
    CASE 
        WHEN CHARINDEX(' out', Rating) > 7 
        THEN SUBSTRING(Rating, 7, CHARINDEX(' out', Rating) - 7)
        ELSE NULL 
    END AS DECIMAL(3, 1)
)
```

---

### 2. Guarded Alterations (Idempotence)
Running a setup script multiple times should not throw errors or disrupt active transactions. We verify table structure in database definitions before attempting modifications:

```sql
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'Brand_Name')
BEGIN
    ALTER TABLE ElectronicsData ADD Brand_Name VARCHAR(50);
    PRINT 'Column [Brand_Name] successfully appended.';
END;
```

---

### 3. Advanced SQL Statistics (Natively Executed)

#### 📊 Covariance
Covariance measures the joint variability of two random variables. If they increase together, covariance is positive; if one increases while the other decreases, covariance is negative.
$$\operatorname{Cov}(X, Y) = \frac{\sum_{i=1}^{n} (X_i - \bar{X})(Y_i - \bar{Y})}{n - 1}$$

```sql
WITH OverallStats AS (
    SELECT AVG(Rating_Value) AS Avg_Rating, AVG(ReviewCount) AS Avg_Reviews, COUNT(*) AS Total_N
    FROM ElectronicsData
    WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
)
SELECT 
    ROUND(SUM((Rating_Value - Stats.Avg_Rating) * (ReviewCount - Stats.Avg_Reviews)) / (Stats.Total_N - 1), 2) AS Covariance
FROM ElectronicsData
CROSS JOIN OverallStats AS Stats;
```

#### 🔗 Pearson Correlation ($r$)
Pearson correlation standardizes covariance into a value between $-1.0$ and $+1.0$, indicating the strength and direction of the linear relationship.
$$r = \frac{\operatorname{Cov}(X, Y)}{\sigma_X \cdot \sigma_Y}$$

```sql
WITH DetailedStats AS (
    SELECT 
        AVG(Rating_Value) AS Avg_Rating, AVG(ReviewCount) AS Avg_Reviews,
        STDEV(Rating_Value) AS StdDev_Rating, STDEV(ReviewCount) AS StdDev_Reviews,
        COUNT(*) AS Total_N
    FROM ElectronicsData
)
SELECT 
    ROUND((SUM((Rating_Value - Stats.Avg_Rating) * (ReviewCount - Stats.Avg_Reviews)) / (Stats.Total_N - 1)) 
    / (Stats.StdDev_Rating * Stats.StdDev_Reviews), 4) AS Correlation
FROM ElectronicsData
CROSS JOIN DetailedStats AS Stats;
```

#### 📉 Linear Regression (Least Squares Method)
We fit a regression line representing the relationship between product `Price` ($X$, independent) and their target `MRP` ($Y$, dependent variable):
$$Y = mX + c$$

* **Slope ($m$):** Calculates the rate of change of $Y$ relative to $X$.
  $$m = \frac{\sum_{i=1}^{n} (X_i - \bar{X})(Y_i - \bar{Y})}{\sum_{i=1}^{n} (X_i - \bar{X})^2}$$
* **Intercept ($c$):** Calculates the value of $Y$ when $X = 0$.
  $$c = \bar{Y} - m\bar{X}$$

```sql
WITH RegressionStats AS (
    SELECT AVG(Price) AS Avg_Price, AVG(MRP) AS Avg_MRP
    FROM ElectronicsData
)
SELECT
    -- Slope (m)
    (SUM((Price - Stats.Avg_Price) * (MRP - Stats.Avg_MRP)) / SUM(POWER(Price - Stats.Avg_Price, 2))) AS Slope_M,
    -- Intercept (c)
    Stats.Avg_MRP - (SUM((Price - Stats.Avg_Price) * (MRP - Stats.Avg_MRP)) / SUM(POWER(Price - Stats.Avg_Price, 2))) * Stats.Avg_Price AS Intercept_C
FROM ElectronicsData
CROSS JOIN RegressionStats AS Stats
GROUP BY Stats.Avg_Price, Stats.Avg_MRP;
```

---

## 🚀 Execution & Quickstart

To run the data model or execute query investigations:

```bash
# 1. Setup the schema structure
sqlcmd -S localhost -d master -i schema/01_init_schema.sql

# 2. Clean and parse data
sqlcmd -S localhost -d master -i transform/02_data_cleaning.sql

# 3. Running EDA profiling and analysis
sqlcmd -S localhost -d master -i analysis/03_univariate_analysis.sql
sqlcmd -S localhost -d master -i analysis/04_bivariate_analysis.sql
```
*(Alternatively, copy and run code blocks inside SQL Server Management Studio (SSMS) or Azure Data Studio).*

---

## 📜 License
This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
