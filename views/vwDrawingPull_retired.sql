/* The three drawing-pull views retired by deploy/DrawingPullFlag_2_drop_pull_views.sql - kept so they can be restored.
   Captured verbatim with OBJECT_DEFINITION() from GenieDev on 2026-12-14, right after its restore from the production Genie backup.
   Their rule (any PB part/material change OR the stored PullDrawing bit) now lives in genie-api
   GenieDrawingPuller/DrawingPullRules.cs, which writes the bit; the puller reads only the bit.
   vwDrawingPull: modify_date 2026-10-19 18:07:52.390, SHA2_256 0xC74B9BFEFD73556E14715490C83BC8CB2458504D9A74D28314E47A20C0238A46
   vwDrawingPullByPlant: modify_date 2026-10-19 18:07:52.387, SHA2_256 0x590A7DA7F80E29A109A7316C391EF5C6EB5072B95576F4D12213D7B846A16048
   vwDrawingPullFlag: modify_date 2026-10-19 18:07:52.393, SHA2_256 0x3105E60CD97E3CE5A5A36B72E78A07191D214A76460711437EA80D689F02F559
   This comment sits in its own batch so it does not become part of a stored definition. */
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE VIEW [dbo].[vwDrawingPull]
AS
SELECT DISTINCT 
tpwpc.TransactionID,
tpwpc.AuthorID,
tpwpc.ProjectID,
tpwpc.WorksheetID,
tpwpc.PartID,
tpwpc.IsPhantom,
tpwpc.PartNumber,
tpwpc.PartDescription,
       tpwpc.NewPart,
       tpwpc.PartDescriptionChanging,
       tpwpc.PartNameChanging,
       tpwpc.BubbleNumberChanging,
       tpwpc.ColorIDChanging,
       tpwpc.DrawingNumberChanging,
       tpwpc.PartProductionCode1Changing,
       tpwpc.PartProductionCode2Changing,
       tpwpc.ReleasedQtyChanging,
       tpwpc.ProductIDChanging,
       tpwpc.UnitWeightChanging,
       tpwpmc.MaterialIDChanging,
       tpwpmc.CutLengthChanging,
       tpwpmc.PieceNameChanging,
       tpwpmc.PieceQtyChanging,
       tpwpmc.ReferenceChanging,
       dwg.DrawingNumber,
	   dwg.Reference,
       dwg.Reference1,
       dwg.Reference2,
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
                      OR tpwpmc.MaterialIDChanging = 1
                      OR tpwpmc.CutLengthChanging = 1
                      OR tpwpmc.PieceNameChanging = 1
                      OR tpwpmc.PieceQtyChanging = 1
                      OR tpwpmc.ReferenceChanging = 1
                      OR tpwpc.PullDrawing = 1 THEN
                     1
                 ELSE
                     0
             END
            ) AS BIT) AS PullDrawing
FROM dbo.vwTpwpChanges AS tpwpc
    LEFT JOIN dbo.vwTpwpmChanges AS tpwpmc
        ON tpwpc.TransactionID = tpwpmc.TransactionID
           AND tpwpc.PartID = tpwpmc.PartID
    INNER JOIN dbo.vwDrawings AS dwg
        ON dwg.TransactionID = tpwpc.TransactionID
           AND dwg.PartID = tpwpc.PartID;
GO
CREATE VIEW [dbo].[vwDrawingPullByPlant]
AS
SELECT DISTINCT
       tpwpc.TransactionID,
       tpwpc.AuthorID,
       tpwpc.ProjectID,
       tpwpc.WorksheetID,
       tpwpc.PartID,
       pp.Company,     --tpwpc.Company,
       tpwpc.IsPhantom,
       pp.OrderNum,    --tpwpc.OrderNum,
       pp.OrderLine,   --tpwpc.OrderLine,
       pp.OrderRelNum, --tpwpc.OrderRelNum,
       pp.ProcessingCompany,
       pp.ProcessingPlant,
       tpwpc.NewPart,
       tpwpc.PartDescriptionChanging,
       tpwpc.PartNameChanging,
       tpwpc.BubbleNumberChanging,
       tpwpc.ColorIDChanging,
       tpwpc.DrawingNumberChanging,
       tpwpc.PartProductionCode1Changing,
       tpwpc.PartProductionCode2Changing,
       tpwpc.ReleasedQtyChanging,
       tpwpc.ProductIDChanging,
       tpwpc.UnitWeightChanging,
       dwg.DrawingNumber,
       dwg.Reference,
       dwg.Reference1,
       dwg.Reference2,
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
                      OR tpwpmc.MaterialIDChanging = 1
                      OR tpwpmc.CutLengthChanging = 1
                      OR tpwpmc.PieceNameChanging = 1
                      OR tpwpmc.PieceQtyChanging = 1
                      OR tpwpmc.ReferenceChanging = 1
                      OR tpwpc.PullDrawing = 1 THEN
                     1
                 ELSE
                     0
             END
            ) AS BIT) AS PullDrawing
FROM dbo.vwTpwpChanges AS tpwpc
    LEFT JOIN dbo.vwTpwpmChanges AS tpwpmc
        ON tpwpc.TransactionID = tpwpmc.TransactionID
           AND tpwpc.PartID = tpwpmc.PartID
		   AND tpwpmc.RevisionLevel = tpwpc.RevisionLevel
    INNER JOIN dbo.vwDrawings AS dwg
        ON dwg.TransactionID = tpwpc.TransactionID
           AND dwg.PartID = tpwpc.PartID
    INNER JOIN dbo.vwProcessingPlant AS pp
        ON pp.FPBAuthorID_c = tpwpc.AuthorID
           AND pp.FPBProjectID_c = tpwpc.ProjectID
           AND pp.FPBWorksheetID_c = tpwpc.WorksheetID
           AND pp.FPBPartID_c = tpwpc.PartID;
--ON pp.OrderNum = tpwpc.OrderNum
--   AND pp.OrderLine = tpwpc.OrderLine
--   AND pp.OrderRelNum = tpwpc.OrderRelNum;
GO
CREATE VIEW [dbo].[vwDrawingPullFlag]
AS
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
);
GO
