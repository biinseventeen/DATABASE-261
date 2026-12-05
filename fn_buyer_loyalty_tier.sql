/* =====================================================================
   ShopeeDB - Phase 3: User-Defined Function Definition
   Target : SQL Server 2022 / 2025 (Linux container), database ShopeeDB
   Style  : IDEMPOTENT. Drops and recreates dbo.fn_GetBuyerLoyaltyTier.
   Run    : sqlcmd -S localhost -U sa -C -I -b -i fn_buyer_loyalty_tier.sql
   ===================================================================== */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE ShopeeDB;
GO

/* ---------------------------------------------------------------------
0. TEARDOWN
   Ensures idempotency by removing the existing function before creation.
   --------------------------------------------------------------------- */
DROP FUNCTION IF EXISTS dbo.fn_GetBuyerLoyaltyTier;
GO

/* ---------------------------------------------------------------------
1. FUNCTION: dbo.fn_GetBuyerLoyaltyTier
      Evaluates a buyer's loyalty tier ('Bronze', 'Silver', 'Gold',
      'Diamond') based on completed, paid, non-refunded orders.
- Parameters:
          @Buyer_ID   : User_ID in dbo.Buyer
          @Min_Orders : Minimum qualifying orders required to advance
                        above 'Bronze' (must be >= 1, defaults to 1)
- Returns:
          VARCHAR(20) tier label, or 'INVALID_INPUT' on bad parameters.
   --------------------------------------------------------------------- */
CREATE FUNCTION dbo.fn_GetBuyerLoyaltyTier
(
    @Buyer_ID   INT,
    @Min_Orders INT = 1
)
RETURNS VARCHAR(20)
AS
BEGIN
    -- (1) Input Parameter Validation
    --     T-SQL scalar functions cannot execute THROW/RAISERROR, so invalid
    --     arguments return a clear sentinel string ('INVALID_INPUT') instead.
    IF @Buyer_ID IS NULL OR @Buyer_ID <= 0
        RETURN 'INVALID_INPUT';

    IF @Min_Orders IS NULL OR @Min_Orders < 1
        RETURN 'INVALID_INPUT';

    -- Ensure the provided @Buyer_ID actually exists in the Buyer table
    IF NOT EXISTS (SELECT 1 FROM dbo.Buyer WHERE User_ID = @Buyer_ID)
        RETURN 'INVALID_INPUT';

    -- Variables for cursor iteration and cumulative spend calculation
    DECLARE @Order_ID          INT;
    DECLARE @Order_Total       DECIMAL(15,0);
    DECLARE @Payment_Amount    DECIMAL(15,0);
    DECLARE @Verified_Subtotal DECIMAL(15,0);
    DECLARE @Refund_Amount     DECIMAL(15,0);
    DECLARE @Qualifying_Spend  DECIMAL(15,0) = 0;
    DECLARE @Qualifying_Orders INT           = 0;
    DECLARE @Tier              VARCHAR(20)   = 'Bronze'; -- Default baseline tier

    -- (2) Cursor Declaration
    --     Iterates over all 'Delivery Successful' orders belonging to this buyer,
    --     joining with vw_Order_Total to retrieve the expected grand total.
    DECLARE cur_BuyerOrders CURSOR LOCAL FAST_FORWARD FOR
        SELECT o.Order_ID,
               t.Total_Amount
        FROM dbo.Orders AS o
        JOIN dbo.vw_Order_Total AS t ON t.Order_ID = o.Order_ID
        WHERE o.Buyer_ID = @Buyer_ID
          AND o.Status   = 'Delivery Successful';

    OPEN cur_BuyerOrders;
    FETCH NEXT FROM cur_BuyerOrders INTO @Order_ID, @Order_Total;

    -- (3) Loop & Data Verification Queries
    --     Validates payment completion, line-item integrity, and returns per order.
    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- Reset per-order verification accumulators for the current iteration
        SET @Payment_Amount    = NULL;
        SET @Verified_Subtotal = 0;
        SET @Refund_Amount     = 0;

        -- Verification Query A: Confirm the order has a 'Paid' record in Payment
        -- matching the derived Total_Amount from vw_Order_Total.
        SELECT @Payment_Amount = p.Amount
        FROM dbo.Payment AS p
        WHERE p.Order_ID       = @Order_ID
          AND p.Payment_Status = 'Paid';

        -- Verification Query B: Re-verify line-item sum directly from Order_Detail
        -- so orders with missing/corrupted lines are excluded.
        SELECT @Verified_Subtotal = ISNULL(SUM(od.Purchased_Quantity * od.Unit_Price_At_Order_Time), 0)
        FROM dbo.Order_Detail AS od
        WHERE od.Order_ID = @Order_ID;

        -- Verification Query C: Check for any approved/refunded return requests
        -- against this order and deduct the refunded value.
        SELECT @Refund_Amount = ISNULL(SUM(rr.Refund_Amount), 0)
        FROM dbo.Return_Request AS rr
        WHERE rr.Order_ID      = @Order_ID
          AND rr.Buyer_ID      = @Buyer_ID
          AND rr.Return_Status IN ('Approved', 'Refunded');

        -- Conditional logic: count the order only if payment is verified
        -- and valid order line items exist.
        IF @Payment_Amount IS NOT NULL
           AND @Payment_Amount = @Order_Total
           AND @Verified_Subtotal > 0
        BEGIN
            -- Calculate net order spend after deducting any approved refunds
            DECLARE @Net_Order_Spend DECIMAL(15,0) = @Order_Total - @Refund_Amount;

            -- Only count orders that retain positive net spend after refunds
            IF @Net_Order_Spend > 0
            BEGIN
                SET @Qualifying_Orders = @Qualifying_Orders + 1;
                SET @Qualifying_Spend  = @Qualifying_Spend + @Net_Order_Spend;

                -- High-value order bonus (+10% loyalty credit for orders >= 2,000,000 VND)
                IF @Net_Order_Spend >= 2000000
                    SET @Qualifying_Spend = @Qualifying_Spend + CAST(ROUND(@Net_Order_Spend * 0.10, 0) AS DECIMAL(15,0));
            END
        END

        FETCH NEXT FROM cur_BuyerOrders INTO @Order_ID, @Order_Total;
    END

    -- Clean up cursor resources
    CLOSE cur_BuyerOrders;
    DEALLOCATE cur_BuyerOrders;

    -- (4) Tier Classification (VND thresholds)
    --     Evaluates tier only if the buyer meets the minimum qualifying order count.
    IF @Qualifying_Orders >= @Min_Orders
    BEGIN
        IF @Qualifying_Spend >= 10000000
            SET @Tier = 'Diamond';
        ELSE IF @Qualifying_Spend >= 5000000
            SET @Tier = 'Gold';
        ELSE IF @Qualifying_Spend >= 1000000
            SET @Tier = 'Silver';
        ELSE
            SET @Tier = 'Bronze';
    END

    RETURN @Tier;
END;
GO
