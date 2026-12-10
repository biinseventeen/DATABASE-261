// API dat hang: POST /api/orders -> dbo.usp_Order_Create (mot transaction trong SQL).
// Backend bo qua shippingFee do client gui: phi van chuyen do thu tuc quyet dinh.
const express = require('express');
const { getPool, sql } = require('../db');
const { parseId, parseOptionalText } = require('../parse');
const { HttpError } = require('../httpErrors');

const router = express.Router();

// POST /api/orders
// body: { buyerId, address:{street,ward,district,city}, companyId, voucherCode, paymentMethod,
//         items:[{variantId, quantity}] }
router.post('/', async (req, res, next) => {
  try {
    const b = req.body || {};
    const buyerId = parseId(b.buyerId, 'buyerId');
    const companyId = parseId(b.companyId, 'companyId');
    const addr = b.address || {};

    if (!Array.isArray(b.items) || b.items.length === 0) {
      throw new HttpError(400, 'Đơn hàng phải có ít nhất một sản phẩm.');
    }
    const items = b.items.map((it, i) => ({
      variantId: parseId(it.variantId, `variantId dòng ${i + 1}`),
      quantity: parseId(it.quantity, `Số lượng dòng ${i + 1}`),
    }));

    const pool = await getPool();
    const result = await pool.request()
      .input('Buyer_ID', sql.Int, buyerId)
      .input('Street', sql.NVarChar(150), parseOptionalText(addr.street))
      .input('Ward', sql.NVarChar(60), parseOptionalText(addr.ward))
      .input('District', sql.NVarChar(60), parseOptionalText(addr.district))
      .input('City', sql.NVarChar(60), parseOptionalText(addr.city))
      .input('Company_ID', sql.Int, companyId)
      .input('Voucher_Code', sql.VarChar(20), parseOptionalText(b.voucherCode) || null)
      .input('Payment_Method', sql.VarChar(20), parseOptionalText(b.paymentMethod))
      .input('Items', sql.NVarChar(sql.MAX), JSON.stringify(items))
      .output('New_Order_ID', sql.Int)
      .execute('dbo.usp_Order_Create');

    res.status(201).json({
      message: 'Đặt hàng thành công.',
      orderId: result.output.New_Order_ID,
    });
  } catch (err) {
    next(err);
  }
});

module.exports = { router };
