// Du lieu tham chieu cho cac combo box (danh muc, nguoi ban).
const express = require('express');
const { getPool } = require('../db');

const router = express.Router();

// GET /api/lookups/categories
router.get('/categories', async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT Category_ID AS categoryId, Category_Name AS categoryName,
             Parent_Category_ID AS parentCategoryId
      FROM dbo.Category
      ORDER BY Category_Name;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/lookups/buyers (combo box nguoi mua)
router.get('/buyers', async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT b.User_ID AS buyerId, u.Fullname AS fullname, u.Username AS username
      FROM dbo.Buyer AS b
      INNER JOIN dbo.Users AS u ON u.User_ID = b.User_ID
      ORDER BY u.Fullname;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/lookups/shipping-companies
// estimatedShippingFee co dinh 30000, phai khop voi @Shipping_Fee trong usp_Order_Create.
router.get('/shipping-companies', async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT Company_ID AS companyId, Company_Name AS companyName, 30000 AS estimatedShippingFee
      FROM dbo.Shipping_Company
      ORDER BY Company_Name;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/lookups/sellers
router.get('/sellers', async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT s.User_ID AS sellerId, s.Shop_Name AS shopName, u.Username AS username
      FROM dbo.Seller AS s
      INNER JOIN dbo.Users AS u ON u.User_ID = s.User_ID
      ORDER BY s.Shop_Name;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

module.exports = { router };
