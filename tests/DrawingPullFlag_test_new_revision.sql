/* DrawingPullFlag_test_new_revision.sql - inject a fake revision 1 of order 114392 PR03 into PB6TestTransfer
   so GenieDev's Hangfire AnalyzeWorksheets job receives it and DrawingPullRules.ApplyDefaults sets its pull bits.

   Source (baseline): 114392 PR03 rev 0, TransactionID F26CED43-0EC1-4F3C-824A-AD0432ED69DB (AuthorID __, project 11120,
   worksheet 20; released 2026-11-04). It has a successful WKSHT run in GenieDev.dbo.Wish, so it is the baseline the
   rules compare against. Its order is in E10Test (restored 2026-12-14), so the new revision shows in vwActiveWorksheet.

   New revision: TransactionID D4C2D1CF-6F5F-4AFA-862E-1894963A0C23, RevisionLevel 1, released now, unprocessed,
   AnalysisComplete = 0, every PullDrawing = 0 (as Project Builder inserts them). Same parts, materials and worksheet
   hardware as rev 0, plus these test edits:

     PartID  Edit                                             Expected PullDrawing  Why
     4       PartDescription prefixed with 'TEST '            1                     part field changed
     23      piece 1 CutLength 37.25 -> 38.25                 1                     material changed
     24      ReleasedQty 104 -> 120                           0                     quantity is not a trigger
     107     ReleasedQty 0 -> 12 (never released to Epicor)   1                     new to Epicor
     108     unchanged, ReleasedQty 0                         0                     unchanged
     9001    NEW part, a copy of 105 (bubble 1099,            1                     not in the baseline
             drawing A-114392-F01099, qty 8)
     others  unchanged (15 parts)                             0                     unchanged and released

   Part 9001's drawing doesn't exist, so the Worksheet Received checks should also report it as a missing drawing.
   No part on this worksheet is hardware, so the hardware rule isn't exercised here.

   After the insert: wait for AnalyzeWorksheets (every 15 min on geniedev) or trigger it from
   https://geniedev.frazier.com/hangfire -> Recurring jobs -> AnalyzeWorksheets -> Trigger now.
   The job waits 20 s for same-day releases, then analyses. Analysis may send the Worksheet Received email.
   Then check with DrawingPullFlag_test_new_revision_check.sql; remove with DrawingPullFlag_test_new_revision_cleanup.sql. */
USE [PB6TestTransfer];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @Src uniqueidentifier = 'F26CED43-0EC1-4F3C-824A-AD0432ED69DB';
DECLARE @New uniqueidentifier = 'D4C2D1CF-6F5F-4AFA-862E-1894963A0C23';
DECLARE @Now datetime = GETDATE();

IF EXISTS (SELECT 1 FROM dbo.tblProjectWorksheet WHERE TransactionID = @New)
BEGIN
    RAISERROR('The test revision is already inserted. Run the cleanup script first to insert it again.', 16, 1);
    RETURN;
END;

IF NOT EXISTS (SELECT 1 FROM dbo.tblProjectWorksheet WHERE TransactionID = @Src AND RevisionLevel = 0)
   OR EXISTS (SELECT 1 FROM dbo.tblProjectWorksheet o
              JOIN dbo.tblProjectWorksheet s ON s.TransactionID = @Src
              WHERE o.AuthorID = s.AuthorID AND o.ProjectID = s.ProjectID AND o.WorksheetID = s.WorksheetID AND o.TransactionID <> @Src)
BEGIN
    RAISERROR('The source worksheet is missing or no longer the only revision; pick another source.', 16, 1);
    RETURN;
END;

BEGIN TRANSACTION;

INSERT INTO dbo.tblProjectWorksheet
    (TransactionID, AuthorID, ProjectID, WorksheetID, CCN, OrderNumber, WorksheetNumber, WorksheetName, ProductID,
     RevisionLevel, ReleasedBy, ReleasedDate, IsFullyReleased, Notes, QuickNote, AnalysisComplete, QuickNoteTo,
     ProcessedBy, ErrorLog, IsProcessing, IsProcessed, AllPartsIsProcessed, OverridePullQuery, Hidden, ReceivedDate,
     ForceIncludeHardware, ReleaseReason)
SELECT @New, AuthorID, ProjectID, WorksheetID, CCN, OrderNumber, WorksheetNumber, WorksheetName, ProductID,
       RevisionLevel + 1, ReleasedBy, @Now, IsFullyReleased, Notes, N'', 0, N'',
       NULL, N'', 0, 0, 0, 0, 0, @Now,
       ForceIncludeHardware, N'Drawing pull flag test revision (not a real release)'
FROM dbo.tblProjectWorksheet
WHERE TransactionID = @Src;

INSERT INTO dbo.tblProjectWorksheetPart
    (TransactionID, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PartNumber, PartName, PartDescription,
     ColorID, ProductID, ShopID, UnitWeight, FromStock, IsPhantom, CatalogPartNumber, ReleasedQty, DrawingNumber,
     PartProductionCode1, PartProductionCode2, MaterialCost, LaborCost, IsProcessed, SetupCost, IsProcessing,
     ShortDescriptionOverride, LongDescriptionOverride, UnitWeightOverride, MaterialCostOverride, SetupCostOverride,
     RunCostOverride, PaintMaterialCostOverride, PaintLaborCostOverride, MaterialDetailOverride, LaborDetailOverride,
     PartProperties, PullDrawing, SyncStatus, IsOverridden, OverrideReason)
SELECT @New, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PartNumber, PartName, PartDescription,
       ColorID, ProductID, ShopID, UnitWeight, FromStock, IsPhantom, CatalogPartNumber, ReleasedQty, DrawingNumber,
       PartProductionCode1, PartProductionCode2, MaterialCost, LaborCost, 0, SetupCost, 0,
       ShortDescriptionOverride, LongDescriptionOverride, UnitWeightOverride, MaterialCostOverride, SetupCostOverride,
       RunCostOverride, PaintMaterialCostOverride, PaintLaborCostOverride, MaterialDetailOverride, LaborDetailOverride,
       PartProperties, 0, NULL, NULL, NULL
FROM dbo.tblProjectWorksheetPart
WHERE TransactionID = @Src;

-- New part 9001: a copy of part 105 with its own bubble and drawing number.
INSERT INTO dbo.tblProjectWorksheetPart
    (TransactionID, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PartNumber, PartName, PartDescription,
     ColorID, ProductID, ShopID, UnitWeight, FromStock, IsPhantom, CatalogPartNumber, ReleasedQty, DrawingNumber,
     PartProductionCode1, PartProductionCode2, MaterialCost, LaborCost, IsProcessed, SetupCost, IsProcessing,
     ShortDescriptionOverride, LongDescriptionOverride, UnitWeightOverride, MaterialCostOverride, SetupCostOverride,
     RunCostOverride, PaintMaterialCostOverride, PaintLaborCostOverride, MaterialDetailOverride, LaborDetailOverride,
     PartProperties, PullDrawing, SyncStatus, IsOverridden, OverrideReason)
SELECT @New, AuthorID, ProjectID, WorksheetID, 9001, RevisionLevel, 1099, PartName, LEFT(N'TEST NEW ' + PartDescription, 255),
       ColorID, ProductID, ShopID, UnitWeight, FromStock, IsPhantom, CatalogPartNumber, 8, N'A-114392-F01099',
       PartProductionCode1, PartProductionCode2, MaterialCost, LaborCost, 0, SetupCost, 0,
       ShortDescriptionOverride, LongDescriptionOverride, UnitWeightOverride, MaterialCostOverride, SetupCostOverride,
       RunCostOverride, PaintMaterialCostOverride, PaintLaborCostOverride, MaterialDetailOverride, LaborDetailOverride,
       NULL, 0, NULL, NULL, NULL
FROM dbo.tblProjectWorksheetPart
WHERE TransactionID = @Src AND PartID = 105;

INSERT INTO dbo.tblProjectWorksheetPartMaterial
    (TransactionID, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PieceID, PieceNumber, PieceName, MaterialID,
     CutLength, PieceQty, Reference1, Reference2, Note, Reference, PieceCost, IsProcessed)
SELECT @New, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PieceID, PieceNumber, PieceName, MaterialID,
       CutLength, PieceQty, Reference1, Reference2, Note, Reference, PieceCost, 0
FROM dbo.tblProjectWorksheetPartMaterial
WHERE TransactionID = @Src;

INSERT INTO dbo.tblProjectWorksheetPartMaterial
    (TransactionID, AuthorID, ProjectID, WorksheetID, PartID, RevisionLevel, PieceID, PieceNumber, PieceName, MaterialID,
     CutLength, PieceQty, Reference1, Reference2, Note, Reference, PieceCost, IsProcessed)
SELECT @New, AuthorID, ProjectID, WorksheetID, 9001, RevisionLevel, PieceID, PieceNumber, PieceName, MaterialID,
       CutLength, PieceQty, Reference1, Reference2, Note, Reference, PieceCost, 0
FROM dbo.tblProjectWorksheetPartMaterial
WHERE TransactionID = @Src AND PartID = 105;

INSERT INTO dbo.tblProjectWorksheetHardware
    (TransactionID, AuthorID, ProjectID, WorksheetID, MaterialID, ColorID, Qty, UnitCost, IsProcessed, IsProcessing)
SELECT @New, AuthorID, ProjectID, WorksheetID, MaterialID, ColorID, Qty, UnitCost, 0, 0
FROM dbo.tblProjectWorksheetHardware
WHERE TransactionID = @Src;

-- The test edits.
UPDATE dbo.tblProjectWorksheetPart SET PartDescription = LEFT(N'TEST ' + PartDescription, 255) WHERE TransactionID = @New AND PartID = 4;
UPDATE dbo.tblProjectWorksheetPartMaterial SET CutLength = CutLength + 1 WHERE TransactionID = @New AND PartID = 23 AND PieceNumber = 1;
UPDATE dbo.tblProjectWorksheetPart SET ReleasedQty = 120 WHERE TransactionID = @New AND PartID = 24;
UPDATE dbo.tblProjectWorksheetPart SET ReleasedQty = 12 WHERE TransactionID = @New AND PartID = 107;

COMMIT TRANSACTION;

SELECT (SELECT COUNT(*) FROM dbo.tblProjectWorksheet WHERE TransactionID = @New) AS worksheet_rows,
       (SELECT COUNT(*) FROM dbo.tblProjectWorksheetPart WHERE TransactionID = @New) AS part_rows,          -- expect 21
       (SELECT COUNT(*) FROM dbo.tblProjectWorksheetPartMaterial WHERE TransactionID = @New) AS material_rows,
       (SELECT COUNT(*) FROM dbo.tblProjectWorksheetHardware WHERE TransactionID = @New) AS hardware_rows;  -- expect 7
GO
