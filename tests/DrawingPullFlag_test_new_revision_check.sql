/* DrawingPullFlag_test_new_revision_check.sql - read-only. Compares the pull bits Genie set on the test revision
   (DrawingPullFlag_test_new_revision.sql) with the expected ones, and shows where Genie is in receiving it. */
USE [GenieDev];
GO
SET NOCOUNT ON;
GO
DECLARE @New uniqueidentifier = 'D4C2D1CF-6F5F-4AFA-862E-1894963A0C23';

SELECT w.OrderNumber, w.WorksheetNumber, w.RevisionLevel, w.ReleasedDate, w.AnalysisComplete, w.IsProcessing, w.IsProcessed,
       CASE WHEN a.TransactionID IS NULL THEN 'no' ELSE 'yes' END AS in_vwActiveWorksheet
FROM transfer.tblProjectWorksheet AS w
    LEFT OUTER JOIN dbo.vwActiveWorksheet AS a ON a.TransactionID = w.TransactionID
WHERE w.TransactionID = @New;

WITH expected AS
(
    SELECT v.PartID, v.ExpectedPull, v.Reason
    FROM (VALUES (4, 1, 'description changed'), (23, 1, 'material cut length changed'), (24, 0, 'quantity only'),
                 (107, 1, 'new to Epicor (qty 0 -> 12)'), (108, 0, 'unchanged, qty 0'), (9001, 1, 'new part')) AS v (PartID, ExpectedPull, Reason)
)
SELECT p.PartID, p.PartNumber AS Bubble, p.DrawingNumber, p.ReleasedQty,
       CAST(p.PullDrawing AS int) AS PullDrawing,
       ISNULL(e.ExpectedPull, 0) AS Expected,
       ISNULL(e.Reason, 'unchanged') AS Reason,
       CASE WHEN ISNULL(CAST(p.PullDrawing AS int), 0) = ISNULL(e.ExpectedPull, 0) THEN 'ok' ELSE 'MISMATCH' END AS Result
FROM transfer.tblProjectWorksheetPart AS p
    LEFT OUTER JOIN expected AS e ON e.PartID = p.PartID
WHERE p.TransactionID = @New
ORDER BY CASE WHEN ISNULL(CAST(p.PullDrawing AS int), 0) = ISNULL(e.ExpectedPull, 0) THEN 1 ELSE 0 END, p.PartID;

-- What the worksheet screen reads (vwActiveWorksheetPart -> vwReleasedPart.PullDrawing): should match the bits above.
SELECT COUNT(*) AS screen_rows, SUM(CAST(PullDrawing AS int)) AS screen_pulls
FROM dbo.vwActiveWorksheetPart
WHERE TransactionID = @New;
GO
