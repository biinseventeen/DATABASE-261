// Ham 2.4 (buyer): bac thanh vien cua nguoi mua, goi dbo.fn_GetBuyerLoyaltyTier.
const express = require('express');
const { getPool, sql } = require('../db');
const { HttpError } = require('../httpErrors');
const { parseId, parseOptionalInt } = require('../parse');

const router = express.Router();

// GET /api/buyers/:buyerId/loyalty-tier?minOrders=1
router.get('/:buyerId/loyalty-tier', async (req, res, next) => {
  try {
    const buyerId = parseId(req.params.buyerId, 'buyerId');
    const minOrders = parseOptionalInt(req.query.minOrders, 'Số đơn tối thiểu') ?? 1;
    if (minOrders < 1) {
      throw new HttpError(400, 'Số đơn tối thiểu phải là số nguyên từ 1 trở lên.');
    }

    const pool = await getPool();
    const result = await pool.request()
      .input('Buyer_ID', sql.Int, buyerId)
      .input('Min_Orders', sql.Int, minOrders)
      .query('SELECT dbo.fn_GetBuyerLoyaltyTier(@Buyer_ID, @Min_Orders) AS Tier;');

    const tier = result.recordset[0].Tier;
    // Ham tra 'INVALID_INPUT' khi nguoi mua khong ton tai
    if (tier === 'INVALID_INPUT') {
      throw new HttpError(400, 'Người mua không tồn tại hoặc tham số không hợp lệ.');
    }

    res.json({ buyerId, minOrders, tier });
  } catch (err) {
    next(err);
  }
});

// GET /api/buyers/:buyerId/addresses - dia chi giao hang cua nguoi mua
router.get('/:buyerId/addresses', async (req, res, next) => {
  try {
    const buyerId = parseId(req.params.buyerId, 'buyerId');
    const pool = await getPool();
    const result = await pool.request()
      .input('id', sql.Int, buyerId)
      .query(`
        SELECT Street AS street, Ward AS ward, District AS district, City AS city,
               Address_Type AS addressType
        FROM dbo.Address
        WHERE User_ID = @id
        ORDER BY City, District, Ward, Street;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/buyers/:buyerId/vouchers - voucher nguoi mua da nhan, con dung duoc
router.get('/:buyerId/vouchers', async (req, res, next) => {
  try {
    const buyerId = parseId(req.params.buyerId, 'buyerId');
    const pool = await getPool();
    const result = await pool.request()
      .input('id', sql.Int, buyerId)
      .query(`
        SELECT bv.Voucher_Code AS voucherCode,
               v.Discount_Percent AS discountPercent,
               v.Max_Discount_Amount AS maxDiscountAmount,
               v.Min_Order_Value AS minOrderValue,
               v.End_Date AS endDate
        FROM dbo.Buyer_Voucher AS bv
        INNER JOIN dbo.Voucher AS v ON v.Voucher_Code = bv.Voucher_Code
        WHERE bv.Buyer_ID = @id
          AND v.Quantity >= 1
          AND CAST(SYSDATETIME() AS DATE) BETWEEN v.Start_Date AND v.End_Date
        ORDER BY v.End_Date;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/buyers/:buyerId/orders - lich su don hang, tong tien lay tu vw_Order_Total
router.get('/:buyerId/orders', async (req, res, next) => {
  try {
    const buyerId = parseId(req.params.buyerId, 'buyerId');
    const pool = await getPool();
    const result = await pool.request()
      .input('id', sql.Int, buyerId)
      .query(`
        SELECT o.Order_ID AS orderId,
               CONVERT(VARCHAR(16), o.Order_Date, 120) AS orderDate,
               (SELECT STRING_AGG(CAST(pr.Name + N' x' + CAST(od.Purchased_Quantity AS NVARCHAR(10)) AS NVARCHAR(MAX)), N', ')
                FROM dbo.Order_Detail AS od
                INNER JOIN dbo.Product_Variant AS pv ON pv.Variant_ID = od.Variant_ID
                INNER JOIN dbo.Product AS pr ON pr.Product_ID = pv.Product_ID
                WHERE od.Order_ID = o.Order_ID) AS itemsSummary,
               t.Total_Amount AS totalAmount,
               o.Status AS status,
               p.Payment_Status AS paymentStatus
        FROM dbo.Orders AS o
        INNER JOIN dbo.vw_Order_Total AS t ON t.Order_ID = o.Order_ID
        LEFT JOIN dbo.Payment AS p ON p.Order_ID = o.Order_ID
        WHERE o.Buyer_ID = @id
        ORDER BY o.Order_Date DESC, o.Order_ID DESC;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

module.exports = { router };
