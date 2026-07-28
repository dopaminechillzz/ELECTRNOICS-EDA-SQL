-- =========================================================================
-- Step 3: Univariate Analysis
-- Purpose: Analyzes individual variables (columns) in isolation to understand
--          their type, distribution, summary statistics, and missingness.
-- =========================================================================

-- -------------------------------------------------------------------------
-- 1. IDENTIFY MISSINGNESS (NULL VALUE COUNTS)
-- Concept: Identifying missing values is a crucial first step in EDA.
--          A high percentage of nulls might require imputation or dropping rows.
-- -------------------------------------------------------------------------
SELECT
    COUNT(*) AS Total_Records,
    SUM(CASE WHEN Price IS NULL THEN 1 ELSE 0 END) AS Null_Price_Count,
    SUM(CASE WHEN Sub_Category IS NULL THEN 1 ELSE 0 END) AS Null_SubCat_Count,
    SUM(CASE WHEN Discount IS NULL THEN 1 ELSE 0 END) AS Null_Discount_Count,
    SUM(CASE WHEN Brand_Name IS NULL THEN 1 ELSE 0 END) AS Null_Brand_Count
FROM ElectronicsData;
GO


-- -------------------------------------------------------------------------
-- 2. DESCRIPTIVE SUMMARY STATISTICS FOR PRICES
-- Concept: We compute central tendency (Average) and dispersion (Minimum,
--          Maximum, Standard Deviation) to understand the spread of prices.
-- -------------------------------------------------------------------------
SELECT
    MIN(Price) AS Minimum_Price,
    MAX(Price) AS Maximum_Price,
    AVG(Price) AS Average_Price,
    STDEV(Price) AS Standard_Deviation_Price,
    (SELECT COUNT(*) FROM ElectronicsData) AS Total_Count
FROM ElectronicsData;
GO


-- -------------------------------------------------------------------------
-- 3. PERCENTILE LOOKUP (DISCRETE DISTRIBUTION)
-- Concept: Percentiles indicate how values compare to the rest of the dataset.
--          E.g., 90th percentile means 90% of the products are cheaper than that price.
--          We use the PERCENT_RANK() window function to calculate relative rank.
-- -------------------------------------------------------------------------
SELECT DISTINCT
    Price,
    ROUND((PERCENT_RANK() OVER (ORDER BY Price)), 2) AS Price_Percentile_Rank
FROM ElectronicsData
ORDER BY Price;
GO


-- -------------------------------------------------------------------------
-- 4. STORED PROCEDURE FOR DYNAMIC PERCENTILE BOUNDARIES
-- Concept: Wrapping logic in a Stored Procedure enables developers andBI tools
--          to query dynamic thresholds dynamically. We output the limit value.
-- -------------------------------------------------------------------------
IF OBJECT_ID('dbo.GetPriceByPercentile', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.GetPriceByPercentile;
    PRINT 'Dropped existing GetPriceByPercentile procedure.';
END;
GO

CREATE PROCEDURE dbo.GetPriceByPercentile
    @PercentileValue DECIMAL(3,2),            -- Input (e.g. 0.50 for median)
    @PriceLimit DECIMAL(10,2) OUTPUT         -- Output parameter to return the boundary value
AS
BEGIN
    SET NOCOUNT ON;

    -- Calculate the boundary using a subquery that computes percentiles
    SELECT @PriceLimit = MAX(Price)
    FROM (
        SELECT
            Price,
            ROUND(PERCENT_RANK() OVER (ORDER BY Price), 2) AS Percentile
        FROM ElectronicsData
    ) AS PercentileSubquery
    WHERE Percentile <= @PercentileValue;
END;
GO

PRINT 'Procedure dbo.GetPriceByPercentile created/recreated.';
GO

-- Example: Execute standard procedure to retrieve the median price threshold (50th percentile)
DECLARE @MedianPrice DECIMAL(10,2);
EXEC dbo.GetPriceByPercentile
    @PercentileValue = 0.50,
    @PriceLimit = @MedianPrice OUTPUT;

SELECT @MedianPrice AS MedianPriceLimit;
GO


-- -------------------------------------------------------------------------
-- 5. RANDOM SAMPLING (AUDITING DATA)
-- Concept: Sometimes, you need a quick representative subset to audit records manually.
--          ORDER BY NEWID() generates a unique GUID for each row, shuffling them in-memory.
-- -------------------------------------------------------------------------
SELECT TOP 5
    Title, Price, MRP, Brand_Name, Rating_Value
FROM ElectronicsData
ORDER BY NEWID();
GO
