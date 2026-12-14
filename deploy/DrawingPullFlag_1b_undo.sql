/* DrawingPullFlag_1b_undo.sql - undo deploy/DrawingPullFlag_1b_backfill_history.sql.
   Clears PullDrawing on exactly the rows the backfill raised (dbo.DrawingPullFlagBackfill) and removes
   them from that table. A row a user deliberately ticked AFTER the backfill can't be told apart and is
   cleared too; narrow the WHERE (e.g. by ReleasedYear or BackfilledAt) if that matters.
   Default is a DRY RUN; set @DryRun = 0 to write. */
USE [GenieDev];   -- change to [Genie] for production
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @DryRun bit = 1;

IF OBJECT_ID('dbo.DrawingPullFlagBackfill') IS NULL
BEGIN
    RAISERROR('dbo.DrawingPullFlagBackfill does not exist - nothing to undo.', 16, 1);
    RETURN;
END;

SELECT b.ReleasedYear, COUNT(*) AS rows_recorded, SUM(CASE WHEN t.PullDrawing = 1 THEN 1 ELSE 0 END) AS rows_still_set
FROM dbo.DrawingPullFlagBackfill AS b
    LEFT OUTER JOIN transfer.tblProjectWorksheetPart AS t
        ON t.TransactionID = b.TransactionID AND t.PartID = b.PartID AND t.RevisionLevel = b.RevisionLevel
GROUP BY b.ReleasedYear
ORDER BY b.ReleasedYear;

IF @DryRun = 1
BEGIN
    RAISERROR('Dry run: nothing written. Set @DryRun = 0 to undo.', 0, 1) WITH NOWAIT;
    RETURN;
END;

BEGIN TRANSACTION;
UPDATE t
   SET t.PullDrawing = 0
  FROM transfer.tblProjectWorksheetPart AS t
      INNER JOIN dbo.DrawingPullFlagBackfill AS b
          ON b.TransactionID = t.TransactionID AND b.PartID = t.PartID AND b.RevisionLevel = t.RevisionLevel
 WHERE t.PullDrawing = 1;
RAISERROR('Cleared PullDrawing on %d part rows.', 0, 1, @@ROWCOUNT) WITH NOWAIT;
DELETE FROM dbo.DrawingPullFlagBackfill;
COMMIT TRANSACTION;
GO
