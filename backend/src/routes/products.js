// API san pham cho ben ban: CRUD goi thu tuc 2.1; danh sach goi usp_Product_List (2.3);
// chi tiet la truy van doc don gian.
const express = require('express');
const { getPool, withTransaction, sql } = require('../db');
const { HttpError } = require('../httpErrors');
const { parseId, parseOptionalId, parseOptionalInt, parseOptionalText } = require('../parse');

const router = express.Router();

// GET /api/products?searchTerm=&categoryId=&sellerId=
router.get('/', async (req, res, next) => {
  try {
    const categoryId = parseOptionalId(req.query.categoryId, 'categoryId');
    const sellerId = parseOptionalId(req.query.sellerId, 'sellerId');
    const pool = await getPool();
    const result = await pool.request()
      .input('SearchTerm', sql.NVarChar(200), parseOptionalText(req.query.searchTerm))
      .input('Category_ID', sql.Int, categoryId)
      .input('Seller_ID', sql.Int, sellerId)
      .execute('dbo.usp_Product_List');
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

// GET /api/products/:productId - chi tiet, bien the, anh
router.get('/:productId', async (req, res, next) => {
  try {
    const productId = parseId(req.params.productId, 'productId');
    const pool = await getPool();

    const head = await pool.request()
      .input('id', sql.Int, productId)
      .query(`
        SELECT p.Product_ID AS productId, p.Name AS productName, p.Description AS description,
               p.Category_ID AS categoryId, c.Category_Name AS categoryName,
               p.Seller_ID AS sellerId, s.Shop_Name AS shopName, p.Average_Rating AS averageRating
        FROM dbo.Product AS p
        INNER JOIN dbo.Category AS c ON c.Category_ID = p.Category_ID
        INNER JOIN dbo.Seller AS s ON s.User_ID = p.Seller_ID
        WHERE p.Product_ID = @id;`);
    if (head.recordset.length === 0) {
      throw new HttpError(404, `Không tìm thấy sản phẩm ID ${productId}.`);
    }

    const variants = await pool.request()
      .input('id', sql.Int, productId)
      .query(`
        SELECT Variant_ID AS variantId, Variant_Name AS variantName,
               Current_Price AS currentPrice, Stock_Quantity AS stockQuantity
        FROM dbo.Product_Variant WHERE Product_ID = @id ORDER BY Variant_ID;`);

    const images = await pool.request()
      .input('id', sql.Int, productId)
      .query(`SELECT Image_URL AS url FROM dbo.Product_Image WHERE Product_ID = @id ORDER BY Image_URL;`);

    res.json({
      ...head.recordset[0],
      imageUrls: images.recordset.map((r) => r.url),
      variants: variants.recordset,
    });
  } catch (err) {
    next(err);
  }
});

// Doc body san pham. Kieu du lieu duoc kiem tra o day; ten/danh muc/nguoi ban/gia/ton kho
// de thu tuc SQL kiem tra va tra thong bao loi cu the.
function readProductBody(body) {
  const b = body || {};
  return {
    name: parseOptionalText(b.name),
    description: parseOptionalText(b.description),
    categoryId: parseOptionalId(b.categoryId, 'categoryId'),
    sellerId: parseOptionalId(b.sellerId, 'sellerId'),
    price: parseOptionalInt(b.price, 'Giá bán'),
    stock: parseOptionalInt(b.stock, 'Tồn kho'),
  };
}

// POST /api/products -> usp_Product_Insert + usp_Variant_Insert (mot transaction)
router.post('/', async (req, res, next) => {
  try {
    const p = readProductBody(req.body);
    const created = await withTransaction(async (tx) => {
      const productResult = await new sql.Request(tx)
        .input('Name', sql.NVarChar(sql.MAX), p.name)
        .input('Description', sql.NVarChar(sql.MAX), p.description)
        .input('Category_ID', sql.Int, p.categoryId)
        .input('Seller_ID', sql.Int, p.sellerId)
        .output('New_Product_ID', sql.Int)
        .execute('dbo.usp_Product_Insert');
      const productId = productResult.output.New_Product_ID;

      const variantResult = await new sql.Request(tx)
        .input('Product_ID', sql.Int, productId)
        .input('Variant_Name', sql.NVarChar(sql.MAX), 'Mặc định')
        .input('Current_Price', sql.Decimal(15, 0), p.price)
        .input('Stock_Quantity', sql.Int, p.stock)
        .output('New_Variant_ID', sql.Int)
        .execute('dbo.usp_Variant_Insert');

      return { productId, variantId: variantResult.output.New_Variant_ID };
    });
    res.status(201).json({ message: 'Đã thêm sản phẩm.', ...created });
  } catch (err) {
    next(err);
  }
});

// PUT /api/products/:productId -> usp_Product_Update + gia/ton kho cua bien the
// Gia/ton kho chi cap nhat khi san pham co toi da mot phan loai (phan loai mac dinh).
router.put('/:productId', async (req, res, next) => {
  try {
    const productId = parseId(req.params.productId, 'productId');
    const p = readProductBody(req.body);
    const hasPriceFields = p.price !== null || p.stock !== null;

    await withTransaction(async (tx) => {
      await new sql.Request(tx)
        .input('Product_ID', sql.Int, productId)
        .input('Name', sql.NVarChar(sql.MAX), p.name)
        .input('Description', sql.NVarChar(sql.MAX), p.description)
        .input('Category_ID', sql.Int, p.categoryId)
        .input('Seller_ID', sql.Int, p.sellerId)
        .execute('dbo.usp_Product_Update');

      if (!hasPriceFields) return;

      const variants = (await new sql.Request(tx)
        .input('id', sql.Int, productId)
        .query('SELECT Variant_ID AS variantId FROM dbo.Product_Variant WHERE Product_ID = @id ORDER BY Variant_ID;')).recordset;

      if (variants.length > 1) {
        throw new HttpError(409,
          'Sản phẩm có nhiều phân loại nên không sửa giá và tồn kho tại đây. Chức năng sửa theo từng phân loại chưa có trong phạm vi này.');
      }

      if (variants.length === 0) {
        await new sql.Request(tx)
          .input('Product_ID', sql.Int, productId)
          .input('Variant_Name', sql.NVarChar(sql.MAX), 'Mặc định')
          .input('Current_Price', sql.Decimal(15, 0), p.price)
          .input('Stock_Quantity', sql.Int, p.stock)
          .output('New_Variant_ID', sql.Int)
          .execute('dbo.usp_Variant_Insert');
      } else {
        await new sql.Request(tx)
          .input('Variant_ID', sql.Int, variants[0].variantId)
          .input('Current_Price', sql.Decimal(15, 0), p.price)
          .input('Stock_Quantity', sql.Int, p.stock)
          .execute('dbo.usp_Variant_Update');
      }
    });

    res.json({ message: 'Đã cập nhật sản phẩm.', productId });
  } catch (err) {
    next(err);
  }
});

// DELETE /api/products/:productId -> dbo.usp_Product_Delete
router.delete('/:productId', async (req, res, next) => {
  try {
    const productId = parseId(req.params.productId, 'productId');
    const pool = await getPool();
    await pool.request()
      .input('Product_ID', sql.Int, productId)
      .execute('dbo.usp_Product_Delete');
    res.json({ message: 'Đã xóa sản phẩm.', productId });
  } catch (err) {
    next(err);
  }
});

// GET /api/products/:productId/reviews - danh gia cua san pham, moi nhat truoc
router.get('/:productId/reviews', async (req, res, next) => {
  try {
    const productId = parseId(req.params.productId, 'productId');
    const pool = await getPool();
    const result = await pool.request()
      .input('id', sql.Int, productId)
      .query(`
        SELECT r.Review_ID AS reviewId, r.Rating_Score AS ratingScore, r.Comment AS comment,
               CONVERT(VARCHAR(16), r.Review_Date, 120) AS reviewDate,
               u.Fullname AS buyerName
        FROM dbo.Review AS r
        INNER JOIN dbo.Users AS u ON u.User_ID = r.Buyer_ID
        WHERE r.Product_ID = @id
        ORDER BY r.Review_Date DESC, r.Review_ID DESC;`);
    res.json(result.recordset);
  } catch (err) {
    next(err);
  }
});

module.exports = { router };
