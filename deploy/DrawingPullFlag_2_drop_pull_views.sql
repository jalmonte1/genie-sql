/* DrawingPullFlag_2_drop_pull_views.sql - drop the three retired drawing-pull views.
   Run ONLY after the genie-api build from claude/fix/worksheets/drawing-pull-flag is deployed (older API
   builds still query vwDrawingPull / vwDrawingPullByPlant) AND after DrawingPullFlag_1_views.sql.
   Rollback: views/vwDrawingPull_retired.sql (re-creates all three).
   The guard refuses while another module still references one of the views; spWorksheetLookup is
   excluded because it mentions vwDrawingPull only in commented-out code. */
USE [GenieDev];   -- change to [Genie] for production
GO
IF EXISTS (
    SELECT 1
    FROM sys.sql_modules m
    WHERE m.object_id NOT IN (OBJECT_ID('dbo.vwDrawingPull'), OBJECT_ID('dbo.vwDrawingPullByPlant'), OBJECT_ID('dbo.vwDrawingPullFlag'))
      AND OBJECT_NAME(m.object_id) <> 'spWorksheetLookup'
      AND m.definition LIKE '%vwDrawingPull%'
)
BEGIN
    RAISERROR('Another module still references a drawing-pull view - run DrawingPullFlag_1_views.sql first.', 16, 1);
    SET NOEXEC ON;
END
GO
DROP VIEW IF EXISTS dbo.vwDrawingPullByPlant;
DROP VIEW IF EXISTS dbo.vwDrawingPull;
DROP VIEW IF EXISTS dbo.vwDrawingPullFlag;
GO
SET NOEXEC OFF;
GO
