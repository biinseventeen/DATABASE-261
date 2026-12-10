/* Kich ban demo usp_Review_Insert. Chay sau BTL2_Mo_rong_Review_CRUD.sql, tren du lieu H2. */
USE ShopeeDB;
GO
SET NOCOUNT ON;
DECLARE @B INT, @R INT;

-- Nguoi mua da nhan don chua san pham 1 (du lieu mau)
SELECT TOP 1 @B = o.Buyer_ID
FROM dbo.Orders AS o
JOIN dbo.Order_Detail AS od ON od.Order_ID = o.Order_ID
JOIN dbo.Product_Variant AS pv ON pv.Variant_ID = od.Variant_ID
WHERE pv.Product_ID = 1 AND o.Status = 'Delivery Successful';

-- Nguoi mua chua tung mua gi
DECLARE @NotBought INT = (SELECT TOP 1 b.User_ID FROM dbo.Buyer AS b
                          WHERE NOT EXISTS (SELECT 1 FROM dbo.Orders AS o WHERE o.Buyer_ID = b.User_ID));

PRINT N'--- 1. Danh gia hop le (3 diem) ---';
BEGIN TRY
    EXEC dbo.usp_Review_Insert @Product_ID = 1, @Buyer_ID = @B, @Rating_Score = 3,
         @Comment = N'Dung cho demo', @New_Review_ID = @R OUTPUT;
    PRINT N'OK: danh gia #' + CAST(@R AS NVARCHAR(20));
    SELECT Product_ID, Average_Rating FROM dbo.Product WHERE Product_ID = 1;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;

PRINT N'--- 2. Diem 6 (ky vong 52303) ---';
BEGIN TRY
    EXEC dbo.usp_Review_Insert @Product_ID = 1, @Buyer_ID = @B, @Rating_Score = 6, @New_Review_ID = @R OUTPUT;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;

PRINT N'--- 3. Nguoi mua chua mua san pham (ky vong 51101) ---';
BEGIN TRY
    EXEC dbo.usp_Review_Insert @Product_ID = 1, @Buyer_ID = @NotBought, @Rating_Score = 4, @New_Review_ID = @R OUTPUT;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;
GO
