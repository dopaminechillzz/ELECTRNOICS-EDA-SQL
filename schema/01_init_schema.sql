-- =========================================================================
-- Step 1: Database & Table Schema Initialization
-- Purpose: Creates the base ElectronicsData table if it does not already exist.
--          Enables a safe start for data ingestion.
-- =========================================================================

-- Create Table check (Idempotent schema generation)
IF NOT EXISTS (SELECT * FROM sys.objects WHERE object_id = OBJECT_ID(N'[dbo].[ElectronicsData]') AND type in (N'U'))
BEGIN
    CREATE TABLE [dbo].[ElectronicsData] (
        [Title] NVARCHAR(500) NULL,
        [Price] NVARCHAR(250) NULL,
        [MRP] NVARCHAR(250) NULL, -- Raw initial MRP (will be converted later)
        [Discount] NVARCHAR(500) NULL,
        [Rating] NVARCHAR(500) NULL,
        [Sub_Category] NVARCHAR(250) NULL,
        [Currency] NVARCHAR(50) NULL
    );

    PRINT 'Table [ElectronicsData] created successfully.';
END
ELSE
BEGIN
    PRINT 'Table [ElectronicsData] already exists. Skipping creation.';
END
GO
