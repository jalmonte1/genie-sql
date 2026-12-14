/* DrawingPullFlag_1_views.sql - make vwActiveWorksheetPart and vwWorksheetPart return the stored
   tblProjectWorksheetPart.PullDrawing bit instead of re-deriving it from dbo.vwDrawingPullFlag.
   The bit reaches them through dbo.vwReleasedPart, which gains a PullDrawing column (0 for hardware rows).
   Order: guard -> backfill (reads the OLD derived value, so it must run before the ALTERs) ->
   ALTER vwReleasedPart -> ALTER vwActiveWorksheetPart / vwWorksheetPart -> refresh vwWorksheetRevival.
   Ships WITH the genie-api / genie-vue change on claude/fix/worksheets/drawing-pull-flag: that API writes
   the bit when a worksheet is received, so the screen and the puller read the same value.
   This backfills ACTIVE worksheets only; deploy/DrawingPullFlag_1b_backfill_history.sql covers processed
   worksheets since 2022 (so revived ones pull what the old code pulled) - run it in the same window.
   Run on GenieDev first, then on production (USE [Genie]) - plain SSMS, no SQLCMD mode needed.
   Rollback, in this order: views/vwActiveWorksheetPart_rollback.sql, views/vwWorksheetPart_rollback.sql,
   then views/vwReleasedPart_rollback.sql. The backfilled bits can stay: nothing reads them after rollback
   except the old views, which OR the bit in anyway.

   GUARD: aborts unless all three views still hash to production's pre-change text, captured 2026-12-14 from
   GenieDev just after its restore from the production backup (the _rollback files hold that text).
   A mismatch means a view changed after 2026-12-14 - DIFF its definition against the _rollback files
   before overriding the guard. Do not just delete the guard. */
USE [GenieDev];   -- change to [Genie] for production
GO
IF HASHBYTES('SHA2_256', OBJECT_DEFINITION(OBJECT_ID('dbo.vwReleasedPart'))) <> 0x7399808E113C4427C2396B50EEAB4999E225570FD8F441C51F7DE385896A81CF
   OR HASHBYTES('SHA2_256', OBJECT_DEFINITION(OBJECT_ID('dbo.vwActiveWorksheetPart'))) <> 0xCE8F84E4D840A34E81B8BBF3760464AF7442ABA0AB0EB442906DFC5DC2AA25D7
   OR HASHBYTES('SHA2_256', OBJECT_DEFINITION(OBJECT_ID('dbo.vwWorksheetPart'))) <> 0x5D35F09982C2B54EA8803B9D58BF0A8FF3C5B5393F7550D3C19A81A3E3C1C950
BEGIN
    RAISERROR('A view definition differs from the captured production text - diff before applying.', 16, 1);
    SET NOEXEC ON;   -- persists across GO, so the ALTERs below never run
END
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- BACKFILL: worksheets received before the new API never had the bit written, so copy what the screen
-- shows today (the derived value, hardware excluded) into the bit. Only raises 0 -> 1; never clears a bit,
-- so it is safe to run before or after the API deploy. Size: GenieDev 2026-12-10 needed 5,442 rows on 1,323
-- worksheets; by 2026-12-14 an equivalent update had already been run on PB6TestTransfer, leaving 35 rows.
IF OBJECT_ID('tempdb..#pullBackfill') IS NOT NULL DROP TABLE #pullBackfill;
SELECT DISTINCT a.TransactionID, a.PartID
INTO #pullBackfill
FROM dbo.vwActiveWorksheetPart AS a
WHERE a.PullDrawing = 1 AND a.IsHardware = 0;
BEGIN TRANSACTION;
UPDATE tpwp
   SET tpwp.PullDrawing = 1
  FROM transfer.tblProjectWorksheetPart AS tpwp
  JOIN #pullBackfill AS b ON b.TransactionID = tpwp.TransactionID AND b.PartID = tpwp.PartID
 WHERE ISNULL(tpwp.PullDrawing, 0) = 0;
PRINT CONCAT('Backfilled PullDrawing on ', @@ROWCOUNT, ' part rows.');
COMMIT TRANSACTION;
GO
ALTER VIEW [dbo].[vwReleasedPart]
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
ALTER VIEW [dbo].[vwActiveWorksheetPart]
AS
SELECT rp.TransactionID,
       rp.AuthorID,
       rp.ProjectID,
       rp.WorksheetID,
       rp.PartID,
       rp.RevisionLevel,
       ISNULL(rel.GenieSplitID_c, 0) AS GenieSplitID_c,
       rp.PartNumber AS OrigPartNumber,
       rp.PartNumber,
       --TRY_CONVERT(INT, mes.fnReplaceStockPartNumber(rp.PartNumber)) AS PartNumber,
       --mes.fnReplaceStockPartNumber(CAST((CASE
       --                                       WHEN EpiPart.PartNum IS NOT NULL
       --                                            AND LEN(EpiPart.PartNum) > 4 THEN
       --                                           EpiPart.PartNum
       --                                       WHEN rp.PartNumber
       --                                            BETWEEN 90000 AND 99999 THEN
       --                                           FORMAT(rp.PartNumber, '00000')
       --                                       WHEN rp.IsPhantom = 0
       --                                            OR tpwpm.MaterialID = '13619' THEN
       --                                           CONCAT(
       --                                                     LTRIM(RTRIM(tpw.OrderNumber)),
       --                                                     '-',
       --                                                     FORMAT(rp.PartNumber, '00000')
       --                                                 )
       --                                       ELSE
       --                                           tpwpm.MaterialID
       --                                   END
       --                                  ) AS NVARCHAR(50))
       --                            ) AS GeniePartNum,
       CASE
           WHEN LEN(rp.PartNumber) > 4 THEN
               CONVERT(NVARCHAR, rp.PartNumber)
           WHEN rp.IsPhantom = 0
                OR tpwpm.MaterialID = '13619' THEN
               CONCAT(LTRIM(RTRIM(tpw.OrderNumber)), '-', FORMAT(rp.PartNumber, '00000'))
           ELSE
               tpwpm.MaterialID
       END AS GeniePartNum,
       rp.PartName,
       rp.PartDescription,
       rp.ColorID,
       rp.ProductID,
       rp.ShopID,
       rp.UnitWeight,
       rp.FromStock,
       rp.IsPhantom,
       rp.CatalogPartNumber,
       rp.ReleasedQty,
       rp.DrawingNumber,
       rp.PartProductionCode1,
       rp.PartProductionCode2,
       rp.MaterialCost,
       rp.LaborCost,
       rp.IsProcessed,
       rp.SetupCost,
       rp.IsProcessing,
       rp.ShortDescriptionOverride,
       rp.LongDescriptionOverride,
       rp.UnitWeightOverride,
       rp.MaterialCostOverride,
       rp.SetupCostOverride,
       rp.RunCostOverride,
       rp.PaintMaterialCostOverride,
       rp.PaintLaborCostOverride,
       rp.MaterialDetailOverride,
       rp.LaborDetailOverride,
       rp.PartProperties,
       CAST((CASE
                 WHEN rp.ShortDescriptionOverride = 1
                      OR rp.LongDescriptionOverride = 1
                      OR rp.UnitWeightOverride = 1
                      OR rp.MaterialCostOverride = 1
                      OR rp.SetupCostOverride = 1
                      OR rp.RunCostOverride = 1
                      OR rp.PaintMaterialCostOverride = 1
                      OR rp.PaintLaborCostOverride = 1
                      OR rp.MaterialDetailOverride = 1
                      OR rp.LaborDetailOverride = 1 THEN
                     1
                 ELSE
                     0
             END
            ) AS BIT) AS ContainsOverride,
       tpw.CCN,
       CAST(tpw.OrderNumber AS INT) AS OrderNumber,
       tpw.WorksheetNumber,
	   rp.IsOverridden, 
	   rp.OverrideReason,
       rel.Company,
       rel.OrderNum,
       rel.OrderLine,
       rel.OrderRelNum,
       rel.Plant,
       rel.OurReqQty,
       rel.ReqDate,
       rel.NeedByDate,
       poRel.PONum,
       poRel.POLine,
       poRel.PORelNum,
       poRel.RelQty,
       poh.ICPOLocked,
       icRel.Company AS ExtCompany,
       icRel.Plant AS ExtPlant,
       ISNULL(icRel.Plant, rel.Plant) AS ProcessingPlant,
       icRel.OrderNum AS IcOrderNum,
       icRel.OrderLine AS icOrderLine,
       icRel.OrderRelNum AS IcOrderRelNum,
       icRel.OurReqQty AS ICOurReqQty,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.Company
            ELSE
                icPoRel.Company
        END
       ) AS LinkedPOCompany,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.PONum
            ELSE
                icPoRel.PONum
        END
       ) AS LinkedPONum,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.POLine
            ELSE
                icPoRel.POLine
        END
       ) AS LinkedPOLine,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.PORelNum
            ELSE
                icPoRel.PORelNum
        END
       ) AS LinkedPORelNum,
       jobPo.Company AS JobPoCompany,
       jobPo.PONum AS JobPO,
       jobPo.POLine AS JobPOLine,
       jobPo.PORelNum AS JobPORelNum,
       jobPo.Plant AS JobPOPlant,
       --CAST((CASE
       --          WHEN mes.fnReplaceStockPartNumber(EpiPart.PartNum) IS NOT NULL THEN
       --              1
       --          ELSE
       --              0
       --      END
       --     ) AS BIT) AS PartExists,
       CONVERT(BIT, IIF(EpiPart.PartNum IS NOT NULL, 1, 0)) AS PartExists,
       rp.LineType,
       ISNULL(icRel.Make, rel.Make) AS Make,
       ISNULL(icRel.BuyToOrder, rel.BuyToOrder) AS BuyToOrder,
       ISNULL(icRel.DropShip, rel.DropShip) AS DropShip,
       plnt.PlantShortName_c,
       plnt.OldPlantNumber_c,
       ISNULL(icRel.WarehouseCode, rel.WarehouseCode) AS WarehouseCode,
       job.JobNum,
       job.JobClosed,
       CASE
           WHEN ISNULL(job.QtyCompleted, 0) > ISNULL(assemQty.AssembledQty, 0) THEN
               ISNULL(job.QtyCompleted, 0)
           ELSE
               ISNULL(assemQty.AssembledQty, 0)
       END AS QtyCompleted,
       ISNULL(
                 ISNULL(icRel.OurStockShippedQty, rel.OurStockShippedQty)
                 + ISNULL(icRel.OurJobShippedQty, rel.OurJobShippedQty),
                 0
             ) AS ShippedQty,
       rel.GenieSelectedPlan_c,
       dtl.PartNum AS PartNum,
       EpiPart.PartNum AS EpiPartNum,
       EpiPart.Drawing_c AS EpiPartDrawing,
       --mes.fnReplaceStockPartNumber(dtl.PartNum) AS PartNum,
       --mes.fnReplaceStockPartNumber(EpiPart.PartNum) AS EpiPartNum,
       EpiPart.ClassID,
       EpiPart.Stocked_c,
       CAST(ISNULL(rp.PullDrawing, 0) AS BIT) AS PullDrawing, -- the stored flag via vwReleasedPart, set by Genie (DrawingPullRules) and edited by users
       CONVERT(   BIT,
                  CASE
                      WHEN tpw.AuthorID = '__' THEN
                          ISNULL(EpiPart.Hardware_c, 0)
                      ELSE
                  (CASE
                       WHEN rp.ProductID = 'HW' THEN
                           1
                       ELSE
                           0
                   END
                  )
                  END
              ) AS IsHardware,
       ISNULL(rp.SyncStatus, '') AS SyncStatus,
       job.SourceJobNum_c,
       ISNULL(assemQty.AssembledQty, 0) AS AssembledQty,
       CONCAT(rp.TransactionID, '-', rp.PartID, ISNULL(rel.GenieSplitID_c, 0)) AS PartKey
FROM transfer.tblProjectWorksheet AS tpw
    INNER JOIN dbo.vwReleasedPart AS rp
        ON tpw.TransactionID = rp.TransactionID
    LEFT OUTER JOIN transfer.tblProjectWorksheetPartMaterial AS tpwpm
        ON tpwpm.TransactionID = rp.TransactionID
           AND tpwpm.PartID = rp.PartID
           AND tpwpm.RevisionLevel = rp.RevisionLevel
           AND
           (
               tpwpm.PieceNumber < 90
               OR tpwpm.PieceNumber > 99
           )
           AND rp.IsPhantom = 1
    LEFT OUTER JOIN epicor.Part AS EpiPart
        ON EpiPart.Company = 'FUS'
           AND EpiPart.PartNum = CASE
                                     WHEN LEN(rp.PartNumber) > 4 THEN
                                         CONVERT(NVARCHAR, rp.PartNumber)
                                     WHEN rp.IsPhantom = 0
                                          OR tpwpm.MaterialID = '13619' THEN
                                         CONCAT(LTRIM(RTRIM(tpw.OrderNumber)), '-', FORMAT(rp.PartNumber, '00000'))
                                     ELSE
                                         tpwpm.MaterialID
                                 END
    --AND EpiPart.PartNum = CAST(rp.PartNumber AS NVARCHAR)
    LEFT OUTER JOIN epicor.OrderRel AS rel
        ON rel.Company = tpw.CCN
           AND rel.FPBAuthorID_c = rp.AuthorID
           AND rel.FPBProjectID_c = rp.ProjectID
           AND rel.FPBWorksheetID_c = rp.WorksheetID
           AND rel.FPBPartID_c = rp.PartID
    LEFT OUTER JOIN epicor.OrderDtl AS dtl
        ON dtl.Company = rel.Company
           AND dtl.OrderNum = rel.OrderNum
           AND dtl.OrderLine = rel.OrderLine
    LEFT OUTER JOIN epicor.PORel AS poRel
        ON poRel.Company = rel.Company
           AND poRel.BTOOrderNum = rel.OrderNum
           AND poRel.BTOOrderLine = rel.OrderLine
           AND poRel.BTOOrderRelNum = rel.OrderRelNum
    LEFT OUTER JOIN epicor.POHeader AS poh
        ON poh.Company = poRel.Company
           AND poh.PONum = poRel.PONum
    LEFT OUTER JOIN epicor.OrderRel AS icRel
        ON icRel.ExtCompany = poRel.Company
           AND icRel.ICPONum = poRel.PONum
           AND icRel.ICPOLine = poRel.POLine
           AND icRel.ICPORelNum = poRel.PORelNum
    LEFT OUTER JOIN epicor.JobHead AS job
        ON job.Company = ISNULL(icRel.Company, rel.Company)
           AND job.OrderNum_c = ISNULL(icRel.OrderNum, rel.OrderNum)
           AND job.OrderLine_c = ISNULL(icRel.OrderLine, rel.OrderLine)
           AND job.OrderRelNum_c = ISNULL(icRel.OrderRelNum, rel.OrderRelNum)
    LEFT OUTER JOIN epicor.JobOper AS jobOp
        ON jobOp.Company = job.Company
           AND jobOp.JobNum = job.JobNum
           AND jobOp.PartNum = dtl.PartNum
           AND jobOp.OpCode LIKE '%WORK'
    LEFT OUTER JOIN epicor.PORel AS jobPo
        ON jobPo.Company = jobOp.Company
           AND jobPo.JobNum = jobOp.JobNum
           AND jobPo.TranType = 'PUR-SUB'
    LEFT OUTER JOIN epicor.PORel AS icPoRel
        ON icPoRel.Company = icRel.Company
           AND icPoRel.BTOOrderNum = icRel.OrderNum
           AND icPoRel.BTOOrderLine = icRel.OrderLine
           AND icPoRel.BTOOrderRelNum = icRel.OrderRelNum
    LEFT OUTER JOIN epicor.Plant AS plnt
        ON plnt.Company = ISNULL(icRel.Company, rel.Company)
           AND plnt.Plant = ISNULL(icRel.Plant, rel.Plant)
    LEFT OUTER JOIN epicor.vwIntercompanyOrderNumbers AS icon
        ON icon.OrderNum = CAST(tpw.OrderNumber AS INT)
           AND icon.ICOrderNum2 IS NOT NULL
    LEFT OUTER JOIN mes.vwAssembledQuantities AS assemQty
        ON assemQty.JobNum = job.JobNum
WHERE (
          rp.RevisionLevel =
      (
          SELECT MAX(tpwp2.RevisionLevel) AS Expr1
          FROM transfer.tblProjectWorksheetPart AS tpwp2
          WHERE (tpwp2.TransactionID = rp.TransactionID)
                AND (tpwp2.PartID = rp.PartID)
      )
          --OR rp.ProductID = 'HW'
          OR rp.LineType = 'HARDWARE'
      )
      AND tpw.IsProcessed = 0;
GO
ALTER VIEW [dbo].[vwWorksheetPart]
AS
SELECT rp.TransactionID,
       rp.AuthorID,
       rp.ProjectID,
       rp.WorksheetID,
       rp.PartID,
       rp.RevisionLevel,
       ISNULL(rel.GenieSplitID_c, 0) AS GenieSplitID_c,
       rp.PartNumber AS OrigPartNumber,
       rp.PartNumber,
       --TRY_CONVERT(INT, mes.fnReplaceStockPartNumber(rp.PartNumber)) AS PartNumber,
       --mes.fnReplaceStockPartNumber(CAST((CASE
       --                                       WHEN EpiPart.PartNum IS NOT NULL
       --                                            AND LEN(EpiPart.PartNum) > 4 THEN
       --                                           EpiPart.PartNum
       --                                       WHEN rp.PartNumber
       --                                            BETWEEN 90000 AND 99999 THEN
       --                                           FORMAT(rp.PartNumber, '00000')
       --                                       WHEN rp.IsPhantom = 0
       --                                            OR tpwpm.MaterialID = '13619' THEN
       --                                           CONCAT(
       --                                                     LTRIM(RTRIM(tpw.OrderNumber)),
       --                                                     '-',
       --                                                     FORMAT(rp.PartNumber, '00000')
       --                                                 )
       --                                       ELSE
       --                                           tpwpm.MaterialID
       --                                   END
       --                                  ) AS NVARCHAR(50))
       --                            ) AS GeniePartNum,
       CASE
           WHEN LEN(rp.PartNumber) > 4 THEN
               CONVERT(NVARCHAR, rp.PartNumber)
           WHEN rp.IsPhantom = 0
                OR tpwpm.MaterialID = '13619' THEN
               CONCAT(LTRIM(RTRIM(tpw.OrderNumber)), '-', FORMAT(rp.PartNumber, '00000'))
           ELSE
               tpwpm.MaterialID
       END AS GeniePartNum,
       rp.PartName,
       rp.PartDescription,
       rp.ColorID,
       rp.ProductID,
       rp.ShopID,
       rp.UnitWeight,
       rp.FromStock,
       rp.IsPhantom,
       rp.CatalogPartNumber,
       rp.ReleasedQty,
       rp.DrawingNumber,
       rp.PartProductionCode1,
       rp.PartProductionCode2,
       rp.MaterialCost,
       rp.LaborCost,
       rp.IsProcessed,
       rp.SetupCost,
       rp.IsProcessing,
       rp.ShortDescriptionOverride,
       rp.LongDescriptionOverride,
       rp.UnitWeightOverride,
       rp.MaterialCostOverride,
       rp.SetupCostOverride,
       rp.RunCostOverride,
       rp.PaintMaterialCostOverride,
       rp.PaintLaborCostOverride,
       rp.MaterialDetailOverride,
       rp.LaborDetailOverride,
       rp.PartProperties,
       CAST((CASE
                 WHEN rp.ShortDescriptionOverride = 1
                      OR rp.LongDescriptionOverride = 1
                      OR rp.UnitWeightOverride = 1
                      OR rp.MaterialCostOverride = 1
                      OR rp.SetupCostOverride = 1
                      OR rp.RunCostOverride = 1
                      OR rp.PaintMaterialCostOverride = 1
                      OR rp.PaintLaborCostOverride = 1
                      OR rp.MaterialDetailOverride = 1
                      OR rp.LaborDetailOverride = 1 THEN
                     1
                 ELSE
                     0
             END
            ) AS BIT) AS ContainsOverride,
       tpw.CCN,
       CAST(tpw.OrderNumber AS INT) AS OrderNumber,
       tpw.WorksheetNumber,
       rel.Company,
       rel.OrderNum,
       rel.OrderLine,
       rel.OrderRelNum,
       rel.Plant,
       rel.OurReqQty,
       rel.ReqDate,
       rel.NeedByDate,
       poRel.PONum,
       poRel.POLine,
       poRel.PORelNum,
       poRel.RelQty,
       poh.ICPOLocked,
       icRel.Company AS ExtCompany,
       icRel.Plant AS ExtPlant,
       ISNULL(icRel.Plant, rel.Plant) AS ProcessingPlant,
       icRel.OrderNum AS IcOrderNum,
       icRel.OrderLine AS icOrderLine,
       icRel.OrderRelNum AS IcOrderRelNum,
       icRel.OurReqQty AS ICOurReqQty,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.Company
            ELSE
                icPoRel.Company
        END
       ) AS LinkedPOCompany,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.PONum
            ELSE
                icPoRel.PONum
        END
       ) AS LinkedPONum,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.POLine
            ELSE
                icPoRel.POLine
        END
       ) AS LinkedPOLine,
       (CASE
            WHEN poRel.Linked = 0 THEN
                poRel.PORelNum
            ELSE
                icPoRel.PORelNum
        END
       ) AS LinkedPORelNum,
       jobPo.Company AS JobPoCompany,
       jobPo.PONum AS JobPO,
       jobPo.POLine AS JobPOLine,
       jobPo.PORelNum AS JobPORelNum,
       jobPo.Plant AS JobPOPlant,
       --CAST((CASE
       --          WHEN mes.fnReplaceStockPartNumber(EpiPart.PartNum) IS NOT NULL THEN
       --              1
       --          ELSE
       --              0
       --      END
       --     ) AS BIT) AS PartExists,
       CONVERT(BIT, IIF(EpiPart.PartNum IS NOT NULL, 1, 0)) AS PartExists,
       rp.LineType,
       ISNULL(icRel.Make, rel.Make) AS Make,
       ISNULL(icRel.BuyToOrder, rel.BuyToOrder) AS BuyToOrder,
       ISNULL(icRel.DropShip, rel.DropShip) AS DropShip,
       plnt.PlantShortName_c,
       plnt.OldPlantNumber_c,
       ISNULL(icRel.WarehouseCode, rel.WarehouseCode) AS WarehouseCode,
       job.JobNum,
       job.JobClosed,
       CASE
           WHEN ISNULL(job.QtyCompleted, 0) > ISNULL(assemQty.AssembledQty, 0) THEN
               ISNULL(job.QtyCompleted, 0)
           ELSE
               ISNULL(assemQty.AssembledQty, 0)
       END AS QtyCompleted,
       ISNULL(
                 ISNULL(icRel.OurStockShippedQty, rel.OurStockShippedQty)
                 + ISNULL(icRel.OurJobShippedQty, rel.OurJobShippedQty),
                 0
             ) AS ShippedQty,
       rel.GenieSelectedPlan_c,
       dtl.PartNum AS PartNum,
       EpiPart.PartNum AS EpiPartNum,
       EpiPart.Drawing_c AS EpiPartDrawing,
       --mes.fnReplaceStockPartNumber(dtl.PartNum) AS PartNum,
       --mes.fnReplaceStockPartNumber(EpiPart.PartNum) AS EpiPartNum,
       EpiPart.ClassID,
       EpiPart.Stocked_c,
       CAST(ISNULL(rp.PullDrawing, 0) AS BIT) AS PullDrawing, -- the stored flag via vwReleasedPart, set by Genie (DrawingPullRules) and edited by users
       CONVERT(   BIT,
                  CASE
                      WHEN tpw.AuthorID = '__' THEN
                          ISNULL(EpiPart.Hardware_c, 0)
                      ELSE
                  (CASE
                       WHEN rp.ProductID = 'HW' THEN
                           1
                       ELSE
                           0
                   END
                  )
                  END
              ) AS IsHardware,
       ISNULL(rp.SyncStatus, '') AS SyncStatus,
       job.SourceJobNum_c,
       ISNULL(assemQty.AssembledQty, 0) AS AssembledQty,
       CONCAT(rp.TransactionID, '-', rp.PartID, ISNULL(rel.GenieSplitID_c, 0)) AS PartKey
FROM transfer.tblProjectWorksheet AS tpw
    INNER JOIN dbo.vwReleasedPart AS rp
        ON tpw.TransactionID = rp.TransactionID
    LEFT OUTER JOIN transfer.tblProjectWorksheetPartMaterial AS tpwpm
        ON tpwpm.TransactionID = rp.TransactionID
           AND tpwpm.PartID = rp.PartID
           AND tpwpm.RevisionLevel = rp.RevisionLevel
           AND
           (
               tpwpm.PieceNumber < 90
               OR tpwpm.PieceNumber > 99
           )
           AND rp.IsPhantom = 1
    LEFT OUTER JOIN epicor.Part AS EpiPart
        ON EpiPart.Company = 'FUS'
           AND EpiPart.PartNum = CASE
                                     WHEN LEN(rp.PartNumber) > 4 THEN
                                         CONVERT(NVARCHAR, rp.PartNumber)
                                     WHEN rp.IsPhantom = 0
                                          OR tpwpm.MaterialID = '13619' THEN
                                         CONCAT(LTRIM(RTRIM(tpw.OrderNumber)), '-', FORMAT(rp.PartNumber, '00000'))
                                     ELSE
                                         tpwpm.MaterialID
                                 END
    --AND EpiPart.PartNum = CAST(rp.PartNumber AS NVARCHAR)
    LEFT OUTER JOIN epicor.OrderRel AS rel
        ON rel.Company = tpw.CCN
           AND rel.FPBAuthorID_c = rp.AuthorID
           AND rel.FPBProjectID_c = rp.ProjectID
           AND rel.FPBWorksheetID_c = rp.WorksheetID
           AND rel.FPBPartID_c = rp.PartID
    LEFT OUTER JOIN epicor.OrderDtl AS dtl
        ON dtl.Company = rel.Company
           AND dtl.OrderNum = rel.OrderNum
           AND dtl.OrderLine = rel.OrderLine
    LEFT OUTER JOIN epicor.PORel AS poRel
        ON poRel.Company = rel.Company
           AND poRel.BTOOrderNum = rel.OrderNum
           AND poRel.BTOOrderLine = rel.OrderLine
           AND poRel.BTOOrderRelNum = rel.OrderRelNum
    LEFT OUTER JOIN epicor.POHeader AS poh
        ON poh.Company = poRel.Company
           AND poh.PONum = poRel.PONum
    LEFT OUTER JOIN epicor.OrderRel AS icRel
        ON icRel.ExtCompany = poRel.Company
           AND icRel.ICPONum = poRel.PONum
           AND icRel.ICPOLine = poRel.POLine
           AND icRel.ICPORelNum = poRel.PORelNum
    LEFT OUTER JOIN epicor.JobHead AS job
        ON job.Company = ISNULL(icRel.Company, rel.Company)
           AND job.OrderNum_c = ISNULL(icRel.OrderNum, rel.OrderNum)
           AND job.OrderLine_c = ISNULL(icRel.OrderLine, rel.OrderLine)
           AND job.OrderRelNum_c = ISNULL(icRel.OrderRelNum, rel.OrderRelNum)
    LEFT OUTER JOIN epicor.JobOper AS jobOp
        ON jobOp.Company = job.Company
           AND jobOp.JobNum = job.JobNum
           AND jobOp.PartNum = dtl.PartNum
           AND jobOp.OpCode LIKE '%WORK'
    LEFT OUTER JOIN epicor.PORel AS jobPo
        ON jobPo.Company = jobOp.Company
           AND jobPo.JobNum = jobOp.JobNum
           AND jobPo.TranType = 'PUR-SUB'
    LEFT OUTER JOIN epicor.PORel AS icPoRel
        ON icPoRel.Company = icRel.Company
           AND icPoRel.BTOOrderNum = icRel.OrderNum
           AND icPoRel.BTOOrderLine = icRel.OrderLine
           AND icPoRel.BTOOrderRelNum = icRel.OrderRelNum
    LEFT OUTER JOIN epicor.Plant AS plnt
        ON plnt.Company = ISNULL(icRel.Company, rel.Company)
           AND plnt.Plant = ISNULL(icRel.Plant, rel.Plant)
    LEFT OUTER JOIN epicor.vwIntercompanyOrderNumbers AS icon
        ON icon.OrderNum = CAST(tpw.OrderNumber AS INT)
           AND icon.ICOrderNum2 IS NOT NULL
    LEFT OUTER JOIN mes.vwAssembledQuantities AS assemQty
        ON assemQty.JobNum = job.JobNum
WHERE (
          rp.RevisionLevel =
      (
          SELECT MAX(tpwp2.RevisionLevel) AS Expr1
          FROM transfer.tblProjectWorksheetPart AS tpwp2
          WHERE (tpwp2.TransactionID = rp.TransactionID)
                AND (tpwp2.PartID = rp.PartID)
      )
          --OR rp.ProductID = 'HW'
          OR rp.LineType = 'HARDWARE'
      );
GO
-- vwWorksheetRevival also reads vwReleasedPart (named columns, unaffected); refresh its metadata anyway.
EXEC sys.sp_refreshview N'dbo.vwWorksheetRevival';
GO
SET NOEXEC OFF;
GO
-- Expect no rows: only the flag view itself may still mention vwDrawingPullFlag.
SELECT OBJECT_NAME(object_id) AS still_references_vwDrawingPullFlag FROM sys.sql_modules WHERE definition LIKE '%vwDrawingPullFlag%' AND object_id <> OBJECT_ID('dbo.vwDrawingPullFlag');
