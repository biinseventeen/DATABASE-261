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

module.exports = { router };
