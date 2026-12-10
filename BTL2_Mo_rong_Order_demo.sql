/* Kich ban demo usp_Order_Create. Chay sau BTL2_Mo_rong_Order_CRUD.sql, tren du lieu H2. */
USE ShopeeDB;
GO
SET NOCOUNT ON;
DECLARE @B INT, @S NVARCHAR(150), @W NVARCHAR(60), @D NVARCHAR(60), @C NVARCHAR(60), @Order INT;

SELECT TOP 1 @B = a.User_ID, @S = a.Street, @W = a.Ward, @D = a.District, @C = a.City
FROM dbo.Address AS a JOIN dbo.Buyer AS b ON b.User_ID = a.User_ID
ORDER BY a.User_ID;

PRINT N'--- 1. Dat hang hop le (COD, 1 san pham) ---';
BEGIN TRY
    EXEC dbo.usp_Order_Create @Buyer_ID = @B, @Street = @S, @Ward = @W, @District = @D, @City = @C,
         @Company_ID = 1, @Payment_Method = 'COD', @Items = N'[{"variantId":1,"quantity":1}]',
         @New_Order_ID = @Order OUTPUT;
    PRINT N'OK: don #' + CAST(@Order AS NVARCHAR(20));
    SELECT o.Order_ID, o.Status, t.Total_Amount, p.Method, p.Amount, p.Payment_Status
    FROM dbo.Orders o
    JOIN dbo.vw_Order_Total t ON t.Order_ID = o.Order_ID
    JOIN dbo.Payment p ON p.Order_ID = o.Order_ID
    WHERE o.Order_ID = @Order;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;

PRINT N'--- 2. Vuot ton kho (ky vong 52205) ---';
BEGIN TRY
    EXEC dbo.usp_Order_Create @Buyer_ID = @B, @Street = @S, @Ward = @W, @District = @D, @City = @C,
         @Company_ID = 1, @Payment_Method = 'COD', @Items = N'[{"variantId":1,"quantity":999999}]',
         @New_Order_ID = @Order OUTPUT;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;

PRINT N'--- 3. Dia chi khong thuoc nguoi mua (ky vong 52206) ---';
BEGIN TRY
    EXEC dbo.usp_Order_Create @Buyer_ID = @B, @Street = N'Dia chi gia', @Ward = @W, @District = @D, @City = @C,
         @Company_ID = 1, @Payment_Method = 'COD', @Items = N'[{"variantId":1,"quantity":1}]',
         @New_Order_ID = @Order OUTPUT;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;

PRINT N'--- 4. Phuong thuc thanh toan sai (ky vong 52211) ---';
BEGIN TRY
    EXEC dbo.usp_Order_Create @Buyer_ID = @B, @Street = @S, @Ward = @W, @District = @D, @City = @C,
         @Company_ID = 1, @Payment_Method = 'Cash', @Items = N'[{"variantId":1,"quantity":1}]',
         @New_Order_ID = @Order OUTPUT;
END TRY BEGIN CATCH PRINT N'LOI ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE(); END CATCH;
GO
