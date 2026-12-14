/* DrawingPullFlag_1b_backfill_history.sql - write the OLD drawing-pull decision into
   tblProjectWorksheetPart.PullDrawing for processed worksheets released since @From (2022-01-01).

   Why: before the drawing-pull-flag change the bit was only an override; the pull came from a query
   (vwWorksheetPart -> vwDrawingPullFlag). DrawingPullFlag_1_views.sql backfilled ACTIVE worksheets only,
   so a processed worksheet that is revived later has no bits and would pull no drawings. With this
   backfill a revived worksheet pulls what the old code pulled, and revive needs no special logic.

   What it touches: worksheets released in [@From, @Until) that are NOT active now (active worksheets
   belong to script 1 and to users), non-hardware parts only, and it only ever raises 0 -> 1.
   @Until defaults to the moment script 1 altered dbo.vwReleasedPart (so worksheets received under the
   new API are never touched); before script 1 has run it is now.
   Run it in the same deploy window as script 1, before users edit pulls on the new screens.

   Old rule, verbatim: the pre-change production vwWorksheetPart (views/vwWorksheetPart_rollback.sql)
   with the retired dbo.vwDrawingPullFlag (views/vwDrawingPull_retired.sql) written in. Needs the
   helper views dbo.vwTpwpChanges, dbo.vwTpwpmChanges and dbo.vwDrawings, which are kept.

   Default is a DRY RUN: it only reports what it would change. Set @DryRun = 0 to write.
   Every row it changes is recorded in dbo.DrawingPullFlagBackfill (created on first real run);
   undo with deploy/DrawingPullFlag_1b_undo.sql.
   Sized on GenieDev 2026-12-14 (all 2022-2026 worksheets): ~79k part rows on ~17k worksheets; the
   old-rule query takes ~2.5 min, the updates run one release year per transaction. */
USE [GenieDev];   -- change to [Genie] for production
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @DryRun bit = 1;                     -- 1 = report only; 0 = backfill
DECLARE @From datetime = '2022-01-01';
DECLARE @Until datetime =
    CASE WHEN COL_LENGTH('dbo.vwReleasedPart', 'PullDrawing') IS NOT NULL
         THEN (SELECT modify_date FROM sys.objects WHERE object_id = OBJECT_ID('dbo.vwReleasedPart'))
         ELSE GETDATE() END;

IF OBJECT_ID('dbo.vwTpwpChanges') IS NULL OR OBJECT_ID('dbo.vwTpwpmChanges') IS NULL OR OBJECT_ID('dbo.vwDrawings') IS NULL
BEGIN
    RAISERROR('dbo.vwTpwpChanges, dbo.vwTpwpmChanges and dbo.vwDrawings are needed to compute the old rule.', 16, 1);
    RETURN;
END;

PRINT CONCAT('Worksheets released from ', CONVERT(varchar(19), @From, 120), ' up to ', CONVERT(varchar(19), @Until, 120), ', not active now.');

IF OBJECT_ID('tempdb..#ws') IS NOT NULL DROP TABLE #ws;
SELECT tpw.TransactionID, YEAR(tpw.ReleasedDate) AS ReleasedYear
INTO #ws
FROM transfer.tblProjectWorksheet AS tpw
WHERE tpw.ReleasedDate >= @From
  AND tpw.ReleasedDate < @Until
  AND NOT EXISTS (SELECT 1 FROM dbo.vwActiveWorksheet AS a WHERE a.TransactionID = tpw.TransactionID);
CREATE UNIQUE CLUSTERED INDEX IX_ws ON #ws (TransactionID);

-- The old decision per part (it already includes the stored bit, so only 0 -> 1 changes come out of it).
IF OBJECT_ID('tempdb..#pull') IS NOT NULL DROP TABLE #pull;
SELECT DISTINCT x.TransactionID, x.PartID
INTO #pull
FROM
    (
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
               CAST((CASE
                         WHEN ISNULL(EpiPart.Hardware_c, 0) = 0 THEN
               (CASE
                    WHEN dtl.OrderLine IS NULL THEN
                        1
                    ELSE
                        ISNULL(pf.PullDrawing, 1)
                END
               )
                         ELSE
                             0
                     END
                    ) AS BIT) AS PullDrawing,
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
            LEFT OUTER JOIN (
        SELECT DISTINCT
               tpwpc.TransactionID,
               tpwpc.AuthorID,
               tpwpc.ProjectID,
               tpwpc.WorksheetID,
               tpwpc.PartID,
               CAST((CASE
                         WHEN tpwpc.PartDescriptionChanging = 1
                              OR tpwpc.PartNameChanging = 1
                              OR tpwpc.BubbleNumberChanging = 1
                              OR tpwpc.ColorIDChanging = 1
                              OR tpwpc.DrawingNumberChanging = 1
                              OR tpwpc.PartProductionCode1Changing = 1
                              OR tpwpc.PartProductionCode2Changing = 1
                              OR tpwpc.ProductIDChanging = 1
                              OR tpwpc.UnitWeightChanging = 1
                              OR tpwpc.PullDrawing = 1
                              OR tpwpc.NewPart = 1
                              OR
                              (
                                  SELECT TOP (1)
                                         (CASE
                                              WHEN tpwpmc.MaterialIDChanging = 1
                                                   OR tpwpmc.CutLengthChanging = 1
                                                   OR tpwpmc.PieceNameChanging = 1
                                                   OR tpwpmc.PieceQtyChanging = 1
                                                   OR tpwpmc.ReferenceChanging = 1 THEN
                                                  1
                                              ELSE
                                                  0
                                          END
                                         ) AS pullMtlDwg
                                  FROM vwTpwpmChanges AS tpwpmc
                                  WHERE tpwpmc.TransactionID = tpwpc.TransactionID
                                        AND tpwpmc.PartID = tpwpc.PartID
                                        AND tpwpmc.RevisionLevel = tpwpc.RevisionLevel
                                        AND
                                        (
                                            tpwpmc.MaterialIDChanging = 1
                                            OR tpwpmc.CutLengthChanging = 1
                                            OR tpwpmc.PieceNameChanging = 1
                                            OR tpwpmc.PieceQtyChanging = 1
                                            OR tpwpmc.ReferenceChanging = 1
                                        )
                              ) = 1 THEN
                             1
                         ELSE
                             0
                     END
                    ) AS BIT) AS PullDrawing
        FROM dbo.vwTpwpChanges AS tpwpc
            INNER JOIN dbo.vwDrawings AS dwg
                ON dwg.TransactionID = tpwpc.TransactionID
                   AND dwg.PartID = tpwpc.PartID
        WHERE tpwpc.RevisionLevel =
        (
            SELECT MAX(tpwp.RevisionLevel)
            FROM transfer.tblProjectWorksheetPart AS tpwp
            WHERE tpwp.TransactionID = tpwpc.TransactionID
                  AND tpwp.PartID = tpwpc.PartID
        )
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
    ) AS x
WHERE x.TransactionID IN (SELECT TransactionID FROM #ws)
  AND x.PullDrawing = 1
  AND x.IsHardware = 0;
CREATE UNIQUE CLUSTERED INDEX IX_pull ON #pull (TransactionID, PartID);

SELECT w.ReleasedYear,
       COUNT(DISTINCT t.TransactionID) AS worksheets,
       COUNT(*) AS part_rows_to_set
FROM transfer.tblProjectWorksheetPart AS t
    INNER JOIN #pull AS p ON p.TransactionID = t.TransactionID AND p.PartID = t.PartID
    INNER JOIN #ws AS w ON w.TransactionID = t.TransactionID
WHERE ISNULL(t.PullDrawing, 0) = 0
GROUP BY w.ReleasedYear
ORDER BY w.ReleasedYear;

IF @DryRun = 1
BEGIN
    RAISERROR('Dry run: nothing written. Set @DryRun = 0 to backfill.', 0, 1) WITH NOWAIT;
    RETURN;
END;

IF OBJECT_ID('dbo.DrawingPullFlagBackfill') IS NULL
    CREATE TABLE dbo.DrawingPullFlagBackfill
    (
        TransactionID uniqueidentifier NOT NULL,
        PartID int NOT NULL,
        RevisionLevel int NOT NULL,
        ReleasedYear int NOT NULL,
        BackfilledAt datetime2(0) NOT NULL CONSTRAINT DF_DrawingPullFlagBackfill_At DEFAULT SYSDATETIME(),
        CONSTRAINT PK_DrawingPullFlagBackfill PRIMARY KEY (TransactionID, PartID, RevisionLevel)
    );

IF OBJECT_ID('tempdb..#changed') IS NOT NULL DROP TABLE #changed;
CREATE TABLE #changed (TransactionID uniqueidentifier NOT NULL, PartID int NOT NULL, RevisionLevel int NOT NULL);

DECLARE @y int, @n int;
DECLARE years CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT ReleasedYear FROM #ws ORDER BY ReleasedYear;
OPEN years;
FETCH NEXT FROM years INTO @y;
WHILE @@FETCH_STATUS = 0
BEGIN
    TRUNCATE TABLE #changed;
    BEGIN TRANSACTION;

    UPDATE t
       SET t.PullDrawing = 1
    OUTPUT inserted.TransactionID, inserted.PartID, inserted.RevisionLevel INTO #changed (TransactionID, PartID, RevisionLevel)
      FROM transfer.tblProjectWorksheetPart AS t
          INNER JOIN #pull AS p ON p.TransactionID = t.TransactionID AND p.PartID = t.PartID
          INNER JOIN #ws AS w ON w.TransactionID = t.TransactionID AND w.ReleasedYear = @y
     WHERE ISNULL(t.PullDrawing, 0) = 0;
    SET @n = @@ROWCOUNT;

    INSERT INTO dbo.DrawingPullFlagBackfill (TransactionID, PartID, RevisionLevel, ReleasedYear)
    SELECT c.TransactionID, c.PartID, c.RevisionLevel, @y
    FROM #changed AS c
    WHERE NOT EXISTS (SELECT 1 FROM dbo.DrawingPullFlagBackfill AS b
                      WHERE b.TransactionID = c.TransactionID AND b.PartID = c.PartID AND b.RevisionLevel = c.RevisionLevel);

    COMMIT TRANSACTION;
    RAISERROR('%d: set PullDrawing on %d part rows.', 0, 1, @y, @n) WITH NOWAIT;
    FETCH NEXT FROM years INTO @y;
END;
CLOSE years;
DEALLOCATE years;
GO
