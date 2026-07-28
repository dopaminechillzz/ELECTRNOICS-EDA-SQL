-- =========================================================================
-- Step 4: Bivariate & Multivariate Analysis
-- Purpose: Analyzes relationships and interactions between multiple variables
--          including categorization, covariance, correlation, and regression.
-- =========================================================================

-- -------------------------------------------------------------------------
-- 1. CATEGORICAL VS CATEGORICAL: Contingency count
-- Concept: We analyze how categories are distributed across brands.
--          This shows brand diversity and product breadth.
-- -------------------------------------------------------------------------
SELECT
    Brand_Name,
    COUNT(DISTINCT Sub_Category) AS Unique_Sectors_Covered,
    COUNT(*) AS Total_Products
FROM ElectronicsData
GROUP BY Brand_Name
ORDER BY Unique_Sectors_Covered DESC, Total_Products DESC;
GO


-- -------------------------------------------------------------------------
-- 2. NUMERICAL VS CATEGORICAL: Grouped Summary Statistics
-- Concept: Compares the price distributions (mean, min, max, stddev) across different brands.
--          Low standard deviation specifies price consistency (e.g. commodity brands),
--          whereas high standard deviation signals luxury brands with entry-level items.
-- -------------------------------------------------------------------------
SELECT
    Brand_Name,
    ROUND(AVG(Price), 2) AS Mean_Price,
    ROUND(MIN(Price), 2) AS Minimum_Price,
    ROUND(MAX(Price), 2) AS Maximum_Price,
    ROUND(STDEV(Price), 2) AS StdDev_Price,
    COUNT(*) AS Product_Count
FROM ElectronicsData
GROUP BY Brand_Name
HAVING COUNT(*) > 1 -- Standard deviation requires at least 2 samples
ORDER BY Mean_Price DESC;
GO


-- -------------------------------------------------------------------------
-- 3. NUMERICAL VS NUMERICAL: Scatter Plot Prep (Rating vs Review Count)
-- Concept: Preparing data to check if an increase in reviews relates to
--          higher ratings (representing social validation / popular buy-in).
-- -------------------------------------------------------------------------
SELECT
    Rating_Value,
    ReviewCount
FROM ElectronicsData
WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
ORDER BY ReviewCount DESC;
GO


-- -------------------------------------------------------------------------
-- 4. NUMERICAL RELATIONSHIPS: Covariance
-- Concept: Covariance reveals the directional relationship of two variables.
--          Positive value: they move together. Negative value: they move oppositely.
--          We calculate this manually by finding deviation from mean for each record.
-- Formula: Cov(X,Y) = Sum((x - mean_x) * (y - mean_y)) / (n - 1)
-- -------------------------------------------------------------------------
WITH OverallStats AS (
    SELECT
        AVG(Rating_Value) AS Avg_Rating,
        AVG(ReviewCount) AS Avg_Reviews,
        COUNT(*) AS Total_N
    FROM ElectronicsData
    WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
)
SELECT
    ROUND(
        SUM((Rating_Value - Stats.Avg_Rating) * (ReviewCount - Stats.Avg_Reviews)) / (Stats.Total_N - 1),
        2
    ) AS Covariance_Rating_Reviews
FROM ElectronicsData
CROSS JOIN OverallStats AS Stats
WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
GROUP BY Stats.Avg_Rating, Stats.Avg_Reviews, Stats.Total_N;
GO


-- -------------------------------------------------------------------------
-- 5. NUMERICAL RELATIONSHIPS: Pearson Correlation ($r$)
-- Concept: Correlation standardizes covariance into a score from -1.0 to 1.0.
--          It indicates strength and direction of the linear correlation.
-- Formula: r = Covariance(X, Y) / (StdDev(X) * StdDev(Y))
-- -------------------------------------------------------------------------
WITH DetailedStats AS (
    SELECT
        AVG(Rating_Value) AS Avg_Rating,
        AVG(ReviewCount) AS Avg_Reviews,
        STDEV(Rating_Value) AS StdDev_Rating,
        STDEV(ReviewCount) AS StdDev_Reviews,
        COUNT(*) AS Total_N
    FROM ElectronicsData
    WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
)
SELECT
    ROUND(
        (SUM((Rating_Value - Stats.Avg_Rating) * (ReviewCount - Stats.Avg_Reviews)) / (Stats.Total_N - 1))
        / (Stats.StdDev_Rating * Stats.StdDev_Reviews),
        4
    ) AS Pearson_Correlation_Coefficient
FROM ElectronicsData
CROSS JOIN DetailedStats AS Stats
WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
GROUP BY Stats.Avg_Rating, Stats.Avg_Reviews, Stats.StdDev_Rating, Stats.StdDev_Reviews, Stats.Total_N;
GO


-- -------------------------------------------------------------------------
-- 6. PREDICTIVE RELATIONSHIPS: Linear Regression (MRP vs Price)
-- Concept: We fit a straight line Y = mX + c where X = Price & Y = MRP.
--          We solve for the slope (m) and intercept (c) using Least Squares.
-- Formulas:
--   Slope (m) = Sum((x - mean_x) * (y - mean_y)) / Sum((x - mean_x)^2)
--   Intercept (c) = mean_y - (m * mean_x)
-- -------------------------------------------------------------------------
WITH RegressionStats AS (
    SELECT
        AVG(Price) AS Avg_Price,
        AVG(MRP) AS Avg_MRP
    FROM ElectronicsData
    WHERE Price IS NOT NULL AND MRP IS NOT NULL
)
SELECT
    -- Slope (m)
    (
        SUM((Price - Stats.Avg_Price) * (MRP - Stats.Avg_MRP)) /
        SUM(POWER(Price - Stats.Avg_Price, 2))
    ) AS Regression_Slope_M,

    -- Intercept (c)
    (
        Stats.Avg_MRP -
        (
            SUM((Price - Stats.Avg_Price) * (MRP - Stats.Avg_MRP)) /
            SUM(POWER(Price - Stats.Avg_Price, 2))
        ) * Stats.Avg_Price
    ) AS Regression_Intercept_C
FROM ElectronicsData
CROSS JOIN RegressionStats AS Stats
WHERE Price IS NOT NULL AND MRP IS NOT NULL
GROUP BY Stats.Avg_Price, Stats.Avg_MRP;
GO


-- -------------------------------------------------------------------------
-- 7. MULTIVARIATE ANALYSIS: Covariance Grouped by Sub_Category
-- Concept: Investigates whether rating values and review counts have different
--          co-movements when sliced by individual product categories.
-- -------------------------------------------------------------------------
WITH CategoryStats AS (
    SELECT
        Sub_Category,
        Rating_Value,
        ReviewCount,
        -- Use Window Functions to compute category-level averages
        AVG(CAST(Rating_Value AS FLOAT)) OVER(PARTITION BY Sub_Category) AS Cat_Avg_Rating,
        AVG(CAST(ReviewCount AS FLOAT)) OVER(PARTITION BY Sub_Category) AS Cat_Avg_Reviews
    FROM ElectronicsData
    WHERE Rating_Value IS NOT NULL AND ReviewCount IS NOT NULL
)
SELECT
    Sub_Category,
    ROUND(
        SUM((Rating_Value - Cat_Avg_Rating) * (ReviewCount - Cat_Avg_Reviews))
        / (COUNT(*) - 1)
    , 2) AS Covariance_Rating_Reviews,
    COUNT(*) AS Category_Record_Count
FROM CategoryStats
GROUP BY Sub_Category
HAVING COUNT(*) > 1 -- Covariance mathematically requires n > 1
ORDER BY Covariance_Rating_Reviews DESC;
GO
