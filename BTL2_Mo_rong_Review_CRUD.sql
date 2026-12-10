/* =====================================================================
   BTL2 - Phan mo rong: danh gia san pham (bang Review)
   Nguoi thuc hien: Kiet (backend)

   usp_Review_Insert: them mot danh gia.
     - Diem Rating_Score la SO NGUYEN tu 1 den 5 (kiem tra o day, khong de TINYINT tu lam tron)
     - Quyen danh gia (da mua, da nhan) va ngay danh gia do trigger trg_Review_Eligibility_Timing
       kiem tra (ma loi 51101, 51102); Average_Rating do trg_Review_AverageRating tinh lai.
   Ma loi 52301..52304:
     52301 san pham khong ton tai       52303 diem khong phai so nguyen tu 1 den 5
     52302 nguoi mua khong ton tai       52304 nhan xet qua 1000 ky tu
   Chay sau V2, H1 (trigger), H2 va thu tuc san pham.
   ===================================================================== */
USE ShopeeDB;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

CREATE OR ALTER PROCEDURE dbo.usp_Review_Insert
    @Product_ID     INT,
    @Buyer_ID       INT,
    @Rating_Score   INT,
    @Comment        NVARCHAR(MAX) = NULL,
    @New_Review_ID  INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        SET @Comment = NULLIF(LTRIM(RTRIM(@Comment)), N'');

        IF @Product_ID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Product WHERE Product_ID = @Product_ID)
            THROW 52301, N'Sản phẩm không tồn tại.', 1;

        IF @Buyer_ID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Buyer WHERE User_ID = @Buyer_ID)
            THROW 52302, N'Người mua không tồn tại.', 1;

        IF @Rating_Score IS NULL OR @Rating_Score < 1 OR @Rating_Score > 5
            THROW 52303, N'Điểm đánh giá phải là số nguyên từ 1 đến 5.', 1;

        IF LEN(@Comment) > 1000
            THROW 52304, N'Nhận xét tối đa 1000 ký tự.', 1;

        BEGIN TRANSACTION;
            INSERT INTO dbo.Review (Product_ID, Rating_Score, Comment, Buyer_ID)
            VALUES (@Product_ID, @Rating_Score, @Comment, @Buyer_ID);

            SET @New_Review_ID = SCOPE_IDENTITY();
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
