-- =========================================================================
-- Step 2: Data Cleaning & Feature Engineering
-- Purpose: Parses, cleans, and standardizes raw text fields into structured,
--          type-safe columns ready for analysis.
-- Idempotent: Can be run multiple times safely.
-- =========================================================================

-- -------------------------------------------------------------------------
-- 1. CLEANING THE PRICE COLUMN
-- Concept: Raw prices might contain currencies (e.g. '$') or commas, or represent
--          ranges (e.g., "$10 - $20"). We remove noise and average any ranges.
-- -------------------------------------------------------------------------

-- First clean up standard characters ('$' and ',') for all rows
UPDATE ElectronicsData
SET Price = REPLACE(REPLACE(Price, '$', ''), ',', '')
WHERE Price LIKE '%$%' OR Price LIKE '%,%';

-- Parse ranges: "10 - 20" -> Average is (10 + 20) / 2 = 15.00
-- Concept: We split the string around '-' and cast both sections to Decimals, then average them.
UPDATE ElectronicsData
SET Price = CAST(UniversalPrice.Price_Avg AS VARCHAR(250))
FROM ElectronicsData
CROSS APPLY (
    SELECT
        (
            CAST(LEFT(Price, CHARINDEX('-', Price) - 1) AS DECIMAL(10,2)) +
            CAST(RIGHT(Price, LEN(Price) - CHARINDEX('-', Price)) AS DECIMAL(10,2))
        ) / 2.0 AS Price_Avg
) AS UniversalPrice
WHERE Price LIKE '%-%';

-- Safely alter the column type to DECIMAL(10, 2) if it is still a VARCHAR/NVARCHAR
-- Concept: Dynamic schema changes can cause exceptions. We verify column type in catalog first.
IF EXISTS (
    SELECT * FROM sys.columns
    WHERE object_id = OBJECT_ID('ElectronicsData')
      AND name = 'Price'
      AND system_type_id IN (SELECT system_type_id FROM sys.types WHERE name LIKE '%char%')
)
BEGIN
    -- Temporary update to replace any remaining blanks with NULL or 0 to enable type alteration
    UPDATE ElectronicsData SET Price = NULL WHERE LTRIM(RTRIM(Price)) = '';

    ALTER TABLE ElectronicsData ALTER COLUMN Price DECIMAL(10,2);
    PRINT 'Column [Price] converted to DECIMAL(10,2).';
END
ELSE
BEGIN
    PRINT 'Column [Price] is already DECIMAL(10,2) or numerical.';
END;
GO


-- -------------------------------------------------------------------------
-- 2. FEATURE ENGINEERING: discount_given
-- Concept: Creates a Yes/No flag that simplifies future grouping queries.
-- -------------------------------------------------------------------------
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'discount_given')
BEGIN
    ALTER TABLE ElectronicsData ADD discount_given VARCHAR(3);
    PRINT 'Column [discount_given] added.';
END;
GO

-- Populate discount_given
UPDATE ElectronicsData
SET discount_given = CASE
    WHEN Discount LIKE '%No Discount%' THEN 'NO'
    ELSE 'YES'
END
WHERE discount_given IS NULL;
GO


-- -------------------------------------------------------------------------
-- 3. FEATURE ENGINEERING: Discount_type
-- Concept: Categorizes discounts into categorical groups for segmentation analysis.
-- -------------------------------------------------------------------------
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'Discount_type')
BEGIN
    ALTER TABLE ElectronicsData ADD Discount_type NVARCHAR(250);
    PRINT 'Column [Discount_type] added.';
END;
GO

-- Populate Discount_type classification
UPDATE ElectronicsData
SET Discount_type = CASE
    WHEN Discount LIKE '%No Discount%' THEN 'No Discount'
    WHEN Discount LIKE '%Price Valid%' THEN 'Price Valid'
    WHEN Discount LIKE 'After%' THEN 'Flat Discount Offers'
    ELSE 'Special Offers'
END
WHERE Discount_type IS NULL;
GO


-- -------------------------------------------------------------------------
-- 4. HOUSEKEEPING: Drop Unused Currency Column
-- Concept: Reducing table footprint by deleting redundant, empty, or single-value columns.
-- -------------------------------------------------------------------------
IF EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'currency')
BEGIN
    ALTER TABLE ElectronicsData DROP COLUMN currency;
    PRINT 'Column [currency] dropped.';
END;
GO


-- -------------------------------------------------------------------------
-- 5. CALCULATED COLUMNS: Rating_Value & ReviewCount
-- Concept: Computed Columns (using AS) are evaluated dynamically when queried,
--          ensuring there is no redundant storage and the value is always in sync.
-- -------------------------------------------------------------------------

-- Safely add computed column Rating_Value
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'Rating_Value')
BEGIN
    ALTER TABLE ElectronicsData
    ADD Rating_Value AS CAST(
        CASE
            WHEN CHARINDEX(' out', Rating) > 7 THEN
                SUBSTRING(Rating, 7, CHARINDEX(' out', Rating) - 7)
            ELSE NULL
        END
    AS DECIMAL(3, 1));
    PRINT 'Computed Column [Rating_Value] added.';
END;
GO

-- Safely add computed column ReviewCount
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'ReviewCount')
BEGIN
    ALTER TABLE ElectronicsData
    ADD ReviewCount AS CAST(
        CASE
            WHEN CHARINDEX('based on ', Rating) > 0 AND CHARINDEX(' reviews', Rating) > 0 THEN
                SUBSTRING(
                    Rating,
                    CHARINDEX('based on ', Rating) + 9,
                    CHARINDEX(' reviews', Rating) - (CHARINDEX('based on ', Rating) + 9)
                )
            ELSE NULL
        END
    AS INT);
    PRINT 'Computed Column [ReviewCount] added.';
END;
GO


-- -------------------------------------------------------------------------
-- 6. FEATURE ENGINEERING: Brand_Name
-- Concept: Extract brand name as the first word of the Title, and standardize
--          sub-brands (e.g. mac, ipad, airpods) to their main brand (Apple).
-- -------------------------------------------------------------------------
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'Brand_Name')
BEGIN
    ALTER TABLE ElectronicsData ADD Brand_Name VARCHAR(50);
    PRINT 'Column [Brand_Name] added.';
END;
GO

-- Initialize Brand_Name extraction logic
UPDATE ElectronicsData
SET Brand_Name = CASE
    WHEN CHARINDEX(' ', Title) > 0 THEN LEFT(Title, CHARINDEX(' ', Title) - 1)
    ELSE Title
END
WHERE Brand_Name IS NULL;

-- Repair and consolidate Apple products
UPDATE ElectronicsData
SET Brand_Name = 'Apple'
WHERE (Brand_Name LIKE '%mac%' OR Brand_Name LIKE '%ipad%' OR Brand_Name LIKE '%airpods%')
  AND Brand_Name <> 'Apple';
GO


-- -------------------------------------------------------------------------
-- 7. CALCULATED FEATURE: Manufacturer Suggested Price / MRP
-- Concept: We estimate MRP. If 'No Discount' exists, MRP is Price.
--          If it state 'After x%', we back-calculate MRP from the price.
--          Otherwise, we assume a premium flat markdown rate (e.g., 27% difference).
-- Note: We use DECIMAL(10,2) instead of DECIMAL(5,2) to avoid Arithmetic Overflow error (max 999.99).
-- -------------------------------------------------------------------------
IF NOT EXISTS (SELECT * FROM sys.columns WHERE object_id = OBJECT_ID('ElectronicsData') AND name = 'MRP')
BEGIN
    ALTER TABLE ElectronicsData ADD MRP DECIMAL(10, 2);
    PRINT 'Column [MRP] added.';
END;
GO

UPDATE ElectronicsData
SET MRP = CASE
    WHEN Discount LIKE '%No Discount%' THEN Price
    WHEN Discount LIKE '%After%' THEN
        ROUND(
            Price + ISNULL(
                TRY_CAST(
                    TRIM(REPLACE(REPLACE(Discount, 'After', ''), '%', ''))
                    AS DECIMAL(10,2)
                ), 0)
        , 2)
    ELSE
        ROUND(Price * 1.27, 2)
END
WHERE MRP IS NULL;
GO

PRINT 'Data Cleaning and Transformation completed successfully!';
GO
