/* GenieDev.dbo.vwActiveWorksheetPart - as applied by deploy/DrawingPullFlag_1_views.sql.
   Scripted verbatim with OBJECT_DEFINITION() from FIC-SQL02 (sqlb) / GenieDev on 2026-12-10
   (claude_readonly now has VIEW DEFINITION), then changed in two places only:
     * PullDrawing is the stored tblProjectWorksheetPart.PullDrawing bit (0 when NULL). It no longer
       re-derives the decision from vwDrawingPullFlag, Hardware_c and the order line.
     * The LEFT JOIN to dbo.vwDrawingPullFlag is replaced by a GROUP BY over transfer.tblProjectWorksheetPart.
   Pre-change text: views/vwActiveWorksheetPart_rollback.sql.
   This comment sits in its own batch so it does not become part of the stored definition. */
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE VIEW [dbo].[vwActiveWorksheetPart]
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
       --CASE
       --    WHEN ISNULL(job.QtyCompleted, 0) > ISNULL(assemQty.AssembledQty, 0) THEN
       --        ISNULL(job.QtyCompleted, 0)
       --    ELSE
       --        ISNULL(assemQty.AssembledQty, 0)
       --END AS QtyCompleted,
       ISNULL(job.QtyCompleted, 0) AS QtyCompleted,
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
       CAST(ISNULL(pf.PullDrawing, 0) AS BIT) AS PullDrawing, -- the stored flag, set by Genie (DrawingPullRules) and edited by users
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
    LEFT OUTER JOIN
    (
        SELECT tpwpPull.TransactionID,
               tpwpPull.PartID,
               MAX(CAST(ISNULL(tpwpPull.PullDrawing, 0) AS INT)) AS PullDrawing
        FROM transfer.tblProjectWorksheetPart AS tpwpPull
        GROUP BY tpwpPull.TransactionID,
                 tpwpPull.PartID
    ) AS pf
        ON pf.TransactionID = rp.TransactionID
           AND pf.PartID = rp.PartID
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
