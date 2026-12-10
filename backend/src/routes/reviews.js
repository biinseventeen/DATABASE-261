// API danh gia: POST /api/reviews -> dbo.usp_Review_Insert.
// Diem la so nguyen 1..5; quyen danh gia va ngay do trigger trong CSDL kiem tra.
const express = require('express');
const { getPool, sql } = require('../db');
const { parseId, parseOptionalText } = require('../parse');
const { HttpError } = require('../httpErrors');

const router = express.Router();

// POST /api/reviews  body: { productId, buyerId, rating, comment }
router.post('/', async (req, res, next) => {
  try {
    const b = req.body || {};
    const productId = parseId(b.productId, 'productId');
    const buyerId = parseId(b.buyerId, 'buyerId');

    const rating = Number(b.rating);
    if (b.rating === undefined || b.rating === null || b.rating === '' || !Number.isInteger(rating) || rating < 1 || rating > 5) {
      throw new HttpError(400, 'Điểm đánh giá phải là số nguyên từ 1 đến 5.');
    }

    const pool = await getPool();
    const result = await pool.request()
      .input('Product_ID', sql.Int, productId)
      .input('Buyer_ID', sql.Int, buyerId)
      .input('Rating_Score', sql.Int, rating)
      .input('Comment', sql.NVarChar(sql.MAX), parseOptionalText(b.comment))
      .output('New_Review_ID', sql.Int)
      .execute('dbo.usp_Review_Insert');

    res.status(201).json({ message: 'Đã gửi đánh giá.', reviewId: result.output.New_Review_ID });
  } catch (err) {
    next(err);
  }
});

module.exports = { router };
