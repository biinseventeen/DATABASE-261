/* =====================================================================
   BTL2 - Phan mo rong: dat hang (Orders, Order_Detail, Payment)
   Nguoi thuc hien: Kiet (backend)

   usp_Order_Create: tao mot don hang trong MOT transaction:
     - kiem tra nguoi mua, dia chi, don vi van chuyen, phuong thuc thanh toan
     - kiem tra tung dong hang, ton kho (khoa dong de tranh ban am kho)
     - kiem tra voucher (nguoi mua da nhan, con luot, trong thoi gian, dat gia tri toi thieu)
     - ghi Orders, Order_Detail (gia chot tai thoi diem dat), Payment
     - tru ton kho; tru 1 luot voucher neu co
   Tong tien khop voi vw_Order_Total:
     tien hang - giam gia + phi van chuyen, giam gia = ROUND(tien hang * %/100) co tran Max_Discount_Amount

   Gia tri gia dinh (ghi ro de bao cao):
     @Shipping_Fee co dinh 30000 (schema khong luu phi theo don vi van chuyen).
     Tru ton kho va tru luot voucher ngay khi dat (chua co buoc xac nhan don).

   Ma loi 52201..52211 (khong trung cac ma khac):
     52201 nguoi mua khong ton tai        52207 don vi van chuyen khong ton tai
     52202 danh sach hang khong hop le    52208 nguoi mua chua nhan voucher nay
     52203 so luong khong hop le          52209 voucher het han hoac het luot
     52204 bien the khong ton tai         52210 chua dat gia tri toi thieu cua voucher
     52205 khong du ton kho                52211 phuong thuc thanh toan khong hop le
     52206 dia chi khong thuoc nguoi mua
   Chay sau V2 (co vw_Order_Total), H2 va cac thu tuc san pham.
   ===================================================================== */
USE ShopeeDB;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Order_Create
    @Buyer_ID        INT,
    @Street          NVARCHAR(150),
    @Ward            NVARCHAR(60),
    @District        NVARCHAR(60),
    @City            NVARCHAR(60),
    @Company_ID      INT,
    @Voucher_Code    VARCHAR(20) = NULL,
    @Payment_Method  VARCHAR(20),
    @Items           NVARCHAR(MAX),          -- JSON: [{"variantId":1,"quantity":2}, ...]
    @New_Order_ID    INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @msg NVARCHAR(2048);
    DECLARE @Shipping_Fee DECIMAL(15,0) = 30000;
    DECLARE @Subtotal DECIMAL(15,0) = 0;
    DECLARE @Discount DECIMAL(15,0) = 0;
    DECLARE @Total DECIMAL(15,0);
    DECLARE @Pct TINYINT, @MaxDisc DECIMAL(15,0), @MinOrder DECIMAL(15,0), @Qty INT;
    DECLARE @VStart DATE, @VEnd DATE, @Today DATE;
    DECLARE @Lines TABLE (Variant_ID INT PRIMARY KEY, Quantity INT NOT NULL);

    BEGIN TRY
        -- 1. Kiem tra cac tham chieu (khong khoa)
        IF @Buyer_ID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Buyer WHERE User_ID = @Buyer_ID)
            THROW 52201, N'Người mua không tồn tại.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Address
                       WHERE User_ID = @Buyer_ID AND Street = @Street AND Ward = @Ward
                         AND District = @District AND City = @City)
            THROW 52206, N'Địa chỉ giao hàng không thuộc người mua này.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Shipping_Company WHERE Company_ID = @Company_ID)
            THROW 52207, N'Đơn vị vận chuyển không tồn tại.', 1;

        IF @Payment_Method IS NULL OR @Payment_Method NOT IN ('COD', 'Bank Transfer', 'E-Wallet', 'Credit Card')
            THROW 52211, N'Phương thức thanh toán không hợp lệ.', 1;

        -- 2. Doc danh sach hang tu JSON
        IF ISJSON(@Items) <> 1
            THROW 52202, N'Danh sách sản phẩm không đúng định dạng JSON.', 1;

        IF EXISTS (SELECT 1 FROM OPENJSON(@Items)
                   WITH (variantId INT '$.variantId', quantity INT '$.quantity') AS j
                   WHERE j.variantId IS NULL OR j.quantity IS NULL OR j.quantity <= 0)
            THROW 52203, N'Mỗi dòng hàng cần mã biến thể và số lượng lớn hơn 0.', 1;

        INSERT INTO @Lines (Variant_ID, Quantity)
        SELECT j.variantId, SUM(j.quantity)
        FROM OPENJSON(@Items)
             WITH (variantId INT '$.variantId', quantity INT '$.quantity') AS j
        GROUP BY j.variantId;

        IF NOT EXISTS (SELECT 1 FROM @Lines)
            THROW 52202, N'Đơn hàng phải có ít nhất một sản phẩm.', 1;

        -- 3. Giao dich: khoa dong bien the, kiem tra ton kho, voucher, ghi du lieu
        BEGIN TRANSACTION;

            IF EXISTS (SELECT 1 FROM @Lines l
                       LEFT JOIN dbo.Product_Variant pv WITH (UPDLOCK, ROWLOCK)
                              ON pv.Variant_ID = l.Variant_ID
                       WHERE pv.Variant_ID IS NULL)
                THROW 52204, N'Có biến thể sản phẩm không tồn tại.', 1;

            IF EXISTS (SELECT 1 FROM @Lines l
                       JOIN dbo.Product_Variant pv ON pv.Variant_ID = l.Variant_ID
                       WHERE l.Quantity > pv.Stock_Quantity)
                THROW 52205, N'Không đủ tồn kho cho ít nhất một sản phẩm trong đơn.', 1;

            SELECT @Subtotal = SUM(l.Quantity * pv.Current_Price)
            FROM @Lines l
            JOIN dbo.Product_Variant pv ON pv.Variant_ID = l.Variant_ID;

            IF @Voucher_Code IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM dbo.Buyer_Voucher
                               WHERE Buyer_ID = @Buyer_ID AND Voucher_Code = @Voucher_Code)
                    THROW 52208, N'Người mua chưa nhận voucher này.', 1;

                SELECT @Pct = v.Discount_Percent, @MaxDisc = v.Max_Discount_Amount,
                       @MinOrder = v.Min_Order_Value, @Qty = v.Quantity,
                       @VStart = v.Start_Date, @VEnd = v.End_Date
                FROM dbo.Voucher AS v WITH (UPDLOCK, ROWLOCK)
                WHERE v.Voucher_Code = @Voucher_Code;

                SET @Today = CAST(SYSDATETIME() AS DATE);
                IF @Today < @VStart OR @Today > @VEnd OR @Qty < 1
                BEGIN
                    THROW 52209, N'Voucher đã hết hạn hoặc đã hết lượt sử dụng.', 1;
                END;

                IF @Subtotal < @MinOrder
                BEGIN
                    SET @msg = N'Đơn hàng chưa đạt giá trị tối thiểu ' + CAST(@MinOrder AS NVARCHAR(20)) + N' ₫ của voucher.';
                    THROW 52210, @msg, 1;
                END;

                -- Cung cong thuc voi vw_Order_Total: lam tron, co tran Max_Discount_Amount
                SET @Discount = CASE WHEN ROUND(@Subtotal * @Pct / 100.0, 0) > @MaxDisc
                                     THEN @MaxDisc
                                     ELSE CAST(ROUND(@Subtotal * @Pct / 100.0, 0) AS DECIMAL(15,0)) END;
            END;

            SET @Total = @Subtotal - @Discount + @Shipping_Fee;

            INSERT INTO dbo.Orders (Shipping_Fee, Company_ID, Voucher_Code, Buyer_ID, Street, Ward, District, City)
            VALUES (@Shipping_Fee, @Company_ID, @Voucher_Code, @Buyer_ID, @Street, @Ward, @District, @City);
            SET @New_Order_ID = SCOPE_IDENTITY();

            INSERT INTO dbo.Order_Detail (Order_ID, Variant_ID, Purchased_Quantity, Unit_Price_At_Order_Time)
            SELECT @New_Order_ID, l.Variant_ID, l.Quantity, pv.Current_Price
            FROM @Lines l
            JOIN dbo.Product_Variant pv ON pv.Variant_ID = l.Variant_ID;

            UPDATE pv
            SET pv.Stock_Quantity = pv.Stock_Quantity - l.Quantity
            FROM dbo.Product_Variant AS pv
            JOIN @Lines AS l ON l.Variant_ID = pv.Variant_ID;

            IF @Voucher_Code IS NOT NULL
                UPDATE dbo.Voucher SET Quantity = Quantity - 1 WHERE Voucher_Code = @Voucher_Code;

            INSERT INTO dbo.Payment (Method, Amount, Payment_Status, Order_ID)
            VALUES (@Payment_Method, @Total, 'Pending', @New_Order_ID);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
