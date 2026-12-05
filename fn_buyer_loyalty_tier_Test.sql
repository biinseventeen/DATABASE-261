/* =====================================================================
   ShopeeDB - Phase 3: Demonstration & Test Script for fn_GetBuyerLoyaltyTier
   Target : SQL Server 2022 / 2025 (Linux container), database ShopeeDB
   Prereq : Execute fn_buyer_loyalty_tier.sql first so the function exists.
   Style  : TRANSACTIONAL. Creates isolated test records, executes validation
            and tier test cases, and rolls back changes to keep DB clean.
   Run    : sqlcmd -S localhost -U sa -C -I -b -i fn_buyer_loyalty_tier_Test.sql
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE ShopeeDB;
GO

/* ---------------------------------------------------------------------
1. PRE-FLIGHT CHECK
      Verify that dbo.fn_GetBuyerLoyaltyTier has already been deployed.
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.fn_GetBuyerLoyaltyTier', N'FN') IS NULL
BEGIN
    THROW 50001, 'Function dbo.fn_GetBuyerLoyaltyTier not found. Run fn_buyer_loyalty_tier.sql first.', 1;
END;
GO

/* ---------------------------------------------------------------------
2. DEMONSTRATION & TEST DATA SETUP
      Creates isolated sample records respecting all ShopeeDB triggers:
- Seller age >= 18 (trg_Seller_Age)
- Orders start as 'Pending Confirmation' and step sequentially
        through 'Confirmed' -> 'Shipping' -> 'Delivery Successful'
- Payments start as 'Pending' and match vw_Order_Total when 'Paid'
   --------------------------------------------------------------------- */
BEGIN TRANSACTION;

-- 2.1 Insert Users (1 Seller aged 26, 2 Buyers: VIP & New)
INSERT INTO dbo.Users (Username, Fullname, [Password], Email, Gender, Date_of_Birth)
VALUES
    (N'demo_seller_01', N'Tran Van Seller', 'SellerPass1', N'seller01@demo.vn', 'Male',   '2000-01-15'),
    (N'demo_buyer_vip', N'Nguyen Thi Gold', 'BuyerPass1',  N'gold@demo.vn',     'Female', '1998-05-20'),
    (N'demo_buyer_new', N'Le Van Bronze',   'BuyerPass2',  N'bronze@demo.vn',   'Male',   '2002-09-10');

-- Capture generated User_IDs for downstream foreign key references
DECLARE @SellerID   INT = (SELECT User_ID FROM dbo.Users WHERE Username = N'demo_seller_01');
DECLARE @BuyerVipID INT = (SELECT User_ID FROM dbo.Users WHERE Username = N'demo_buyer_vip');
DECLARE @BuyerNewID INT = (SELECT User_ID FROM dbo.Users WHERE Username = N'demo_buyer_new');

-- 2.2 Specialize Roles (Seller / Buyer) & Add Shipping Addresses
INSERT INTO dbo.Seller (User_ID, Shop_Name, Shop_Description)
VALUES (@SellerID, N'Saigon Tech Store', N'Demo electronics shop');

INSERT INTO dbo.Buyer (User_ID) VALUES (@BuyerVipID), (@BuyerNewID);

INSERT INTO dbo.Address (User_ID, Street, Ward, District, City, Address_Type)
VALUES
    (@BuyerVipID, N'123 Le Loi',     N'Ben Thanh', N'District 1', N'Ho Chi Minh City', 'Home'),
    (@BuyerNewID, N'456 Nguyen Hue', N'Ben Nghe',  N'District 1', N'Ho Chi Minh City', 'Home');

-- 2.3 Create Catalog Hierarchy (Category -> Product -> Variant) & Shipping Company
INSERT INTO dbo.Category (Category_Name, Parent_Category_ID)
VALUES (N'Demo Electronics', NULL);
DECLARE @CatID INT = SCOPE_IDENTITY();

INSERT INTO dbo.Product (Name, Category_ID, Seller_ID)
VALUES (N'Mechanical Keyboard Pro', @CatID, @SellerID);
DECLARE @ProdID INT = SCOPE_IDENTITY();

INSERT INTO dbo.Product_Variant (Product_ID, Variant_Name, Current_Price, Stock_Quantity)
VALUES (@ProdID, N'Blue Switch', 2500000, 50);
DECLARE @VarID INT = SCOPE_IDENTITY();

INSERT INTO dbo.Shipping_Company (Company_Name)
VALUES (N'Shopee Express Demo');
DECLARE @ShipID INT = SCOPE_IDENTITY();

-- 2.4 Create Orders (MUST start as 'Pending Confirmation' per trigger rules)
-- Order 1: VIP Buyer buys 2 keyboards (5,000,000 + 30,000 ship = 5,030,000 -> +10% bonus = 5,533,000 -> Gold)
INSERT INTO dbo.Orders (Shipping_Fee, Company_ID, Buyer_ID, Street, Ward, District, City)
VALUES (30000, @ShipID, @BuyerVipID, N'123 Le Loi', N'Ben Thanh', N'District 1', N'Ho Chi Minh City');
DECLARE @Order1 INT = SCOPE_IDENTITY();

INSERT INTO dbo.Order_Detail (Order_ID, Variant_ID, Purchased_Quantity, Unit_Price_At_Order_Time)
VALUES (@Order1, @VarID, 2, 2500000);

-- Order 2: New Buyer buys 1 keyboard (2,500,000), but order stays 'Pending Confirmation' (uncompleted)
INSERT INTO dbo.Orders (Shipping_Fee, Company_ID, Buyer_ID, Street, Ward, District, City)
VALUES (30000, @ShipID, @BuyerNewID, N'456 Nguyen Hue', N'Ben Nghe', N'District 1', N'Ho Chi Minh City');
DECLARE @Order2 INT = SCOPE_IDENTITY();

INSERT INTO dbo.Order_Detail (Order_ID, Variant_ID, Purchased_Quantity, Unit_Price_At_Order_Time)
VALUES (@Order2, @VarID, 1, 2500000);

-- 2.5 Advance Order 1 through the required sequential status transitions
UPDATE dbo.Orders SET Status = 'Confirmed'           WHERE Order_ID = @Order1;
UPDATE dbo.Orders SET Status = 'Shipping'            WHERE Order_ID = @Order1;
UPDATE dbo.Orders SET Status = 'Delivery Successful' WHERE Order_ID = @Order1;

-- 2.6 Record Payment for Order 1 (starts 'Pending', then updated to 'Paid' with exact total)
INSERT INTO dbo.Payment (Method, Amount, Order_ID)
VALUES ('E-Wallet', 5030000, @Order1);

UPDATE dbo.Payment
SET Payment_Status = 'Paid', Paid_Date = SYSDATETIME()
WHERE Order_ID = @Order1;

/* ---------------------------------------------------------------------
3. EXECUTE FUNCTION CALLS (DEMONSTRATION & ASSERTIONS)
   --------------------------------------------------------------------- */
SELECT
    -- Case A: Parameter Validation Tests (all expected to return 'INVALID_INPUT')
    dbo.fn_GetBuyerLoyaltyTier(NULL, 1)         AS Test_Null_Buyer,
    dbo.fn_GetBuyerLoyaltyTier(-5, 1)           AS Test_Negative_Buyer,
    dbo.fn_GetBuyerLoyaltyTier(999999, 1)       AS Test_NonExistent_Buyer,
    dbo.fn_GetBuyerLoyaltyTier(@BuyerVipID, 0)  AS Test_Invalid_MinOrders,

    -- Case B: Valid Tier Evaluations
    dbo.fn_GetBuyerLoyaltyTier(@BuyerVipID, 1)  AS VIP_Buyer_Tier_Min1,    -- Expected: 'Gold'
    dbo.fn_GetBuyerLoyaltyTier(@BuyerVipID, 3)  AS VIP_Buyer_Tier_Min3,    -- Expected: 'Bronze' (only 1 order)
    dbo.fn_GetBuyerLoyaltyTier(@BuyerNewID, 1)  AS Pending_Buyer_Tier;     -- Expected: 'Bronze' (not delivered)

-- Case C: Side-by-side audit query against vw_Order_Total to verify calculation
SELECT
    u.User_ID AS Buyer_ID,
    u.Username,
    COUNT(o.Order_ID) AS Delivered_Orders,
    ISNULL(SUM(t.Total_Amount), 0) AS Verified_Paid_Total,
    dbo.fn_GetBuyerLoyaltyTier(u.User_ID, 1) AS Calculated_Loyalty_Tier
FROM dbo.Users AS u
JOIN dbo.Buyer AS b ON b.User_ID = u.User_ID
LEFT JOIN dbo.Orders AS o
       ON o.Buyer_ID = b.User_ID AND o.Status = 'Delivery Successful'
LEFT JOIN dbo.vw_Order_Total AS t
       ON t.Order_ID = o.Order_ID
WHERE u.User_ID IN (@BuyerVipID, @BuyerNewID)
GROUP BY u.User_ID, u.Username;

/* ---------------------------------------------------------------------
4. CLEANUP
      Roll back demo data so the database remains clean.
      (Comment out ROLLBACK and use COMMIT if you wish to retain test rows.)
   --------------------------------------------------------------------- */
ROLLBACK TRANSACTION;
GO
