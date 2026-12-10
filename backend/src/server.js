// Diem vao backend: REST API /api + phuc vu frontend cung origin.
const path = require('path');
const fs = require('fs');
const express = require('express');
const cors = require('cors');
const config = require('./config');
const { closePool } = require('./db');
const { HttpError, fromSqlError } = require('./httpErrors');
const productsRouter = require('./routes/products').router;
const lookupsRouter = require('./routes/lookups').router;
const sellersRouter = require('./routes/sellers').router;
const variantsRouter = require('./routes/variants').router;
const reportsRouter = require('./routes/reports').router;
const buyersRouter = require('./routes/buyers').router;
const ordersRouter = require('./routes/orders').router;
const reviewsRouter = require('./routes/reviews').router;

const app = express();

app.use(cors());
app.use(express.json({ limit: '1mb' }));

app.get('/api/health', (req, res) => res.json({ status: 'ok' }));
app.use('/api/products', productsRouter);
app.use('/api/lookups', lookupsRouter);
app.use('/api/sellers', sellersRouter);
app.use('/api/variants', variantsRouter);
app.use('/api/reports', reportsRouter);
app.use('/api/buyers', buyersRouter);
app.use('/api/orders', ordersRouter);
app.use('/api/reviews', reviewsRouter);

// API khong ton tai
app.use('/api', (req, res) => {
  res.status(404).json({ message: `Không có API ${req.method} ${req.originalUrl}.` });
});

// Frontend (neu thu muc ton tai) de mo truc tiep http://localhost:PORT
const frontendDir = path.resolve(__dirname, '..', config.frontendDir);
if (fs.existsSync(frontendDir)) {
  app.use(express.static(frontendDir));
}

// Xu ly loi tap trung: loi SQL -> HTTP status; loi khac -> 500 va ghi log day du
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  if (err instanceof HttpError) {
    return res.status(err.status).json({ message: err.message });
  }
  const mapped = fromSqlError(err);
  if (mapped) {
    return res.status(mapped.status).json({ message: mapped.message });
  }
  if (err instanceof SyntaxError && err.type === 'entity.parse.failed') {
    return res.status(400).json({ message: 'Dữ liệu gửi lên không phải JSON hợp lệ.' });
  }
  console.error('[Loi he thong]', err);
  return res.status(500).json({ message: 'Lỗi hệ thống. Xem log của backend để biết chi tiết.' });
});

const server = app.listen(config.port, () => {
  console.log(`Backend ShopeeDB đang chạy tại http://localhost:${config.port}`);
  console.log(`Kết nối SQL Server: ${config.db.server} / database ${config.db.database}`);
});

// Dong ket noi CSDL khi tat server (Ctrl+C)
function shutdown() {
  server.close(async () => {
    await closePool().catch(() => {});
    process.exit(0);
  });
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
