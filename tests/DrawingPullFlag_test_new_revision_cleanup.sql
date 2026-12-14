/* DrawingPullFlag_test_new_revision_cleanup.sql - removes the fake revision inserted by
   DrawingPullFlag_test_new_revision.sql from PB6TestTransfer. Revision 0 (F26CED43-...) becomes the latest again;
   it is processed, so it stays out of the active list.
   Genie may also have written rows of its own for the test TransactionID while analysing it (logs, wishes,
   QuickNotes); the last query lists GenieDev tables that still hold it, for you to decide on. */
USE [PB6TestTransfer];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @New uniqueidentifier = 'D4C2D1CF-6F5F-4AFA-862E-1894963A0C23';

BEGIN TRANSACTION;
DELETE FROM dbo.tblProjectWorksheetPartMaterial WHERE TransactionID = @New;
DELETE FROM dbo.tblProjectWorksheetPart WHERE TransactionID = @New;
DELETE FROM dbo.tblProjectWorksheetHardware WHERE TransactionID = @New;
DELETE FROM dbo.tblProjectWorksheet WHERE TransactionID = @New;
COMMIT TRANSACTION;
RAISERROR('Test revision removed from PB6TestTransfer.', 0, 1) WITH NOWAIT;
GO

-- GenieDev tables with a TransactionID column that still mention the test revision (read-only).
USE [GenieDev];
GO
SET NOCOUNT ON;
DECLARE @sql nvarchar(max) = N'';
SELECT @sql = @sql + N'SELECT ''' + s.name + N'.' + t.name + N''' AS tbl, COUNT(*) AS rows_ FROM ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name)
            + N' WHERE TransactionID = ''D4C2D1CF-6F5F-4AFA-862E-1894963A0C23'' HAVING COUNT(*) > 0 UNION ALL '
FROM sys.tables AS t
    INNER JOIN sys.schemas AS s ON s.schema_id = t.schema_id
    INNER JOIN sys.columns AS c ON c.object_id = t.object_id AND c.name = N'TransactionID'
WHERE TYPE_NAME(c.user_type_id) = N'uniqueidentifier';
IF LEN(@sql) > 0
BEGIN
    SET @sql = LEFT(@sql, LEN(@sql) - LEN(N' UNION ALL')) + N';';
    EXEC sys.sp_executesql @sql;
END;
GO
