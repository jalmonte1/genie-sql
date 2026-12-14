/* GenieDev.dbo.vwReleasedPart - as applied by deploy/DrawingPullFlag_1_views.sql.
   Scripted verbatim with OBJECT_DEFINITION() from GenieDev on 2026-12-14, right after its restore from the production Genie backup, then changed
   in one place: both UNION branches gain PullDrawing just before LineType - the stored
   tblProjectWorksheetPart.PullDrawing bit for BUILD rows, always 0 for HARDWARE rows.
   vwActiveWorksheetPart and vwWorksheetPart read it as rp.PullDrawing.
   Pre-change text: views/vwReleasedPart_rollback.sql.
   This comment sits in its own batch so it does not become part of the stored definition. */
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE VIEW [dbo].[vwReleasedPart]
AS
SELECT tpwp.TransactionID,
       tpwp.AuthorID,
       tpwp.ProjectID,
       tpwp.WorksheetID,
       tpwp.PartID,
       tpwp.RevisionLevel,
       tpwp.PartNumber,
       tpwp.PartName,
       tpwp.PartDescription,
       tpwp.ColorID,
       tpwp.ProductID,
       tpwp.ShopID,
       tpwp.UnitWeight,
       tpwp.FromStock,
       tpwp.IsPhantom,
       tpwp.CatalogPartNumber,
       tpwp.ReleasedQty,
       tpwp.DrawingNumber,
       tpwp.PartProductionCode1,
       tpwp.PartProductionCode2,
       tpwp.MaterialCost,
       tpwp.LaborCost,
       tpwp.IsProcessed,
       tpwp.SetupCost,
       tpwp.IsProcessing,
       tpwp.ShortDescriptionOverride,
       tpwp.LongDescriptionOverride,
       tpwp.UnitWeightOverride,
       tpwp.MaterialCostOverride,
       tpwp.SetupCostOverride,
       tpwp.RunCostOverride,
       tpwp.PaintMaterialCostOverride,
       tpwp.PaintLaborCostOverride,
       tpwp.MaterialDetailOverride,
       tpwp.LaborDetailOverride,
       tpwp.PartProperties,
       tpwp.SyncStatus,
	   tpwp.IsOverridden,
	   tpwp.OverrideReason,
       tpwp.PullDrawing,
       'BUILD' AS LineType
FROM transfer.tblProjectWorksheetPart AS tpwp
WHERE tpwp.AuthorID = '__'
      OR
      (
          tpwp.AuthorID <> '__'
          AND tpwp.ProductID <> 'HW'
      )
UNION
SELECT hw.TransactionID,
       hw.AuthorID,
       hw.ProjectID,
       hw.WorksheetID,
       hw.MaterialID AS PartID,
       0 AS RevisionLevel,
       hw.MaterialID AS PartNumber,
       'xxhardware' AS PartName,
       part.PartDescription,
       hw.ColorID,
       'HW' AS ProductID,
       '' AS ShopID,
       part.NetWeight AS UnitWeight,
       CAST(1 AS BIT) AS FromStock,
       CAST(0 AS BIT) AS IsPhantom,
       '' AS CatalogPartNumber,
       hw.Qty AS ReleasedQty,
       '' AS DrawingNumber,
       '' AS PartProductionCode1,
       '' AS PartProductionCode2,
       hw.UnitCost AS MaterialCost,
       0 AS LaborCost,
       hw.IsProcessed,
       0 AS SetupCost,
       hw.IsProcessing,
       CAST(0 AS BIT) AS ShortDescriptionOverride,
       CAST(0 AS BIT) AS LongDescriptionOverride,
       CAST(0 AS BIT) AS UnitWeightOverride,
       CAST(0 AS BIT) AS MaterialCostOverride,
       CAST(0 AS BIT) AS SetupCostOverride,
       CAST(0 AS BIT) AS RunCostOverride,
       CAST(0 AS BIT) AS PaintMaterialCostOverride,
       CAST(0 AS BIT) AS PaintLaborCostOverride,
       CAST(0 AS BIT) AS MaterialDetailOverride,
       CAST(0 AS BIT) AS LaborDetailOverride,
       '' AS PartProperties,
       '' AS SyncStatus,
	   CAST(0 AS bit) AS IsOverridden,
	   NULL AS OverrideReason,
       CAST(0 AS BIT) AS PullDrawing,
       'HARDWARE' AS LineType
FROM transfer.tblProjectWorksheetHardware AS hw
    LEFT OUTER JOIN epicor.Part AS part
        ON part.Company = 'FUS'
           AND part.PartNum = hw.MaterialID;
GO
