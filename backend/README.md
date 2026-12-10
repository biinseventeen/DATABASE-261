# Backend ShopeeDB — BTL2 (Mục 2.1 và Phần 3 backend)

Backend Node.js (Express + mssql) kết nối trực tiếp tới database **ShopeeDB** của Phần 1 trên SQL Server.
Backend không chứa câu lệnh INSERT/UPDATE/DELETE trên bảng Product: mọi thêm/sửa/xóa đều gọi thủ tục 2.1.

## 1. Phạm vi

| Thành phần | Nội dung | Gọi tới |
|---|---|---|
| Mục 2.1 | `usp_Product_Insert`, `usp_Product_Update`, `usp_Product_Delete` trên bảng **Product** | `K1_usp_Product_CRUD.sql` |
| API CRUD | `POST/PUT/DELETE /api/products` | 3 thủ tục 2.1 |
| API truy vấn | `GET /api/products` | `dbo.usp_Product_List` (T3) |
| API truy vấn | `GET /api/products/{id}`, `GET /api/lookups/*` | SELECT đọc dữ liệu |
| API hàm | `GET /api/sellers/{id}/net-revenue` | `dbo.fn_CalculateSellerNetRevenue` |

Bảng Product được chọn vì hợp đồng API (frontend/API_CONTRACT.md) và phân công xác định CRUD sản phẩm là phần 2.1.

## 2. Cấu trúc thư mục

```
<thư mục đồ án>/
├── V2-shopee_schema.sql               # Phần 1: tạo bảng (chạy đầu tiên)
├── H1_triggers.sql, H2_seed.sql ...   # Phần 1: trigger, dữ liệu mẫu
├── T3_product_list.sql                # dbo.usp_Product_List
├── fn_CalculateSellerNetRevenue.sql   # dbo.fn_CalculateSellerNetRevenue
├── K1_usp_Product_CRUD.sql      # Mục 2.1: Insert/Update/Delete Product   ← MỚI
├── K2_demo_CRUD.sql             # Kịch bản demo 2.1                        ← MỚI
├── frontend/                          # Giao diện (của Thịnh), backend phục vụ cùng origin
└── backend/                           # Backend này                              ← MỚI
    ├── package.json
    ├── .env.example                   # Mẫu cấu hình (copy thành .env)
    ├── src/
    │   ├── server.js                  # Điểm vào, định tuyến /api, xử lý lỗi
    │   ├── config.js                  # Đọc .env
    │   ├── db.js                      # Pool kết nối SQL Server
    │   ├── httpErrors.js              # Đổi mã lỗi SQL (THROW 521xx) → HTTP status
    │   ├── parse.js                   # Kiểm tra kiểu dữ liệu ở tầng HTTP
    │   └── routes/
    │       ├── products.js            # CRUD + danh sách + chi tiết sản phẩm
    │       ├── lookups.js             # Danh mục, shop
    │       └── sellers.js             # Hàm doanh thu thuần
    └── README.md
```

## 3. Chuẩn bị cơ sở dữ liệu

### 3.1. Chạy theo thứ tự (SSMS: mở từng file, Execute/F5)

1. `V2-shopee_schema.sql` (tạo lại toàn bộ bảng; sẽ xóa dữ liệu cũ)
2. `H1_triggers.sql`
3. `H2_seed.sql`
4. `T3_product_list.sql`
5. `fn_CalculateSellerNetRevenue.sql`
6. `K1_usp_Product_CRUD.sql`
7. `BTL2_Mo_rong_Variant_CRUD.sql` (thủ tục giá và tồn kho, phần mở rộng)
8. `BTL2_Mo_rong_Order_CRUD.sql` (thủ tục đặt hàng, cần V2 có `vw_Order_Total`)
9. `BTL2_Mo_rong_Review_CRUD.sql` (thủ tục gửi đánh giá, cần H1 và H2)
10. (tùy chọn) `K2_demo_CRUD.sql`, `BTL2_Mo_rong_Variant_demo.sql`, `BTL2_Mo_rong_Order_demo.sql` và `BTL2_Mo_rong_Review_demo.sql` để xem kết quả kiểm thử

Hoặc dùng sqlcmd trong PowerShell tại thư mục đồ án:

```powershell
$files = @('V2-shopee_schema.sql','H1_triggers.sql','H2_seed.sql','T3_product_list.sql',
           'fn_CalculateSellerNetRevenue.sql','fn_buyer_loyalty_tier.sql','K1_usp_Product_CRUD.sql',
           'BTL2_Mo_rong_Variant_CRUD.sql','proc_SearchProduct.sql','BTL2_Mo_rong_Order_CRUD.sql','BTL2_Mo_rong_Review_CRUD.sql')
foreach ($f in $files) {
    sqlcmd -S localhost -E -C -I -b -f 65001 -i $f
    if ($LASTEXITCODE -ne 0) { throw "Lỗi khi chạy $f" }
}
```

Với `-E` là Windows Authentication. Nếu dùng tài khoản sa, thay bằng `-U sa -P <mật khẩu>`.

### 3.2. Tạo tài khoản SQL cho backend

Backend dùng SQL Server Authentication. Chạy trong SSMS (thay mật khẩu):

```sql
USE master;
CREATE LOGIN shopee_app WITH PASSWORD = N'MatKhau@App123', CHECK_POLICY = ON;
GO
USE ShopeeDB;
CREATE USER shopee_app FOR LOGIN shopee_app;
ALTER ROLE db_datareader ADD MEMBER shopee_app;
ALTER ROLE db_datawriter ADD MEMBER shopee_app;
GRANT EXECUTE ON SCHEMA::dbo TO shopee_app;
GO
```

Chỉ dùng cho môi trường thực hành. Nếu chỉ chạy máy cá nhân, có thể dùng `sa` trong `.env`.

## 4. Cấu hình

Tạo file `.env` trong thư mục `backend/` từ `.env.example`:

| Biến | Ý nghĩa | Ví dụ |
|---|---|---|
| `PORT` | Cổng backend | `3000` |
| `DB_SERVER` | Máy/instance SQL Server | `localhost` hoặc `localhost\SQLEXPRESS` |
| `DB_PORT` | Cổng SQL Server (để trống nếu dùng instance có tên) | `1433` |
| `DB_NAME` | Tên database | `ShopeeDB` |
| `DB_USER` / `DB_PASSWORD` | Tài khoản ở mục 3.2 | `shopee_app` |
| `DB_ENCRYPT` | Mã hóa kết nối | `false` (máy thực hành) |
| `DB_TRUST_SERVER_CERT` | Tin cậy chứng chỉ tự ký | `true` (máy thực hành) |
| `FRONTEND_DIR` | Thư mục frontend được phục vụ tại `/` | `../frontend` |

Thiếu `DB_SERVER`, `DB_USER` hoặc `DB_PASSWORD` thì backend dừng với thông báo cho biết biến nào còn thiếu.

## 5. Chạy backend

Yêu cầu: Node.js 18 trở lên.

```powershell
cd backend
npm install
npm start
```

Khi thấy `Backend ShopeeDB đang chạy tại http://localhost:3000` là thành công.
Mở `http://localhost:3000` để xem frontend, hoặc kiểm tra `http://localhost:3000/api/health`.

Chạy có tự tải lại khi sửa code: `npm run dev`.

## 6. Danh sách API

| Method | Đường dẫn | Mô tả | Thành công | Lỗi nghiệp vụ |
|---|---|---|---|---|
| GET | `/api/health` | Kiểm tra server | 200 | |
| GET | `/api/products?searchTerm=&categoryId=&sellerId=` | Danh sách sản phẩm (`usp_Product_List`) | 200 | 400 nếu id không hợp lệ |
| GET | `/api/products/{productId}` | Chi tiết, biến thể, ảnh | 200 | 404 |
| POST | `/api/products` | Thêm sản phẩm (`usp_Product_Insert`) | 201 `{productId}` | 400 |
| PUT | `/api/products/{productId}` | Sửa sản phẩm (`usp_Product_Update`) | 200 | 400, 404, 409 |
| DELETE | `/api/products/{productId}` | Xóa sản phẩm (`usp_Product_Delete`) | 200 | 404, 409 |
| PUT | `/api/variants/{variantId}` | Sửa giá và tồn kho của một phân loại (`usp_Variant_Update`), body `{"price":..., "stock":...}` | 200 | 400, 404 |
| GET | `/api/reports/top-products?minOrders=1` | Sản phẩm bán chạy (`sp_SearchProducts`, sắp xếp theo đã bán) | 200 | 400 |
| GET | `/api/buyers/{buyerId}/loyalty-tier?minOrders=1` | Bậc thành viên của người mua (`fn_GetBuyerLoyaltyTier`) | 200 | 400 |
| GET | `/api/buyers/{buyerId}/addresses` | Địa chỉ giao hàng của người mua | 200 | |
| GET | `/api/buyers/{buyerId}/vouchers` | Voucher người mua đã nhận, còn hiệu lực | 200 | |
| GET | `/api/buyers/{buyerId}/orders` | Lịch sử đơn hàng, tổng tiền, trạng thái thanh toán | 200 | |
| POST | `/api/orders` | Đặt hàng (`usp_Order_Create`, một transaction) | 201 `{orderId}` | 400, 409 |
| GET | `/api/products/{productId}/reviews` | Danh sách đánh giá của sản phẩm, mới nhất trước | 200 | |
| POST | `/api/reviews` | Gửi đánh giá (`usp_Review_Insert`, điểm nguyên 1–5) | 201 `{reviewId}` | 400 |
| GET | `/api/lookups/shipping-companies` | Đơn vị vận chuyển (phí ước tính cố định 30000) | 200 | |
| GET | `/api/lookups/categories` | Danh mục cho combo box | 200 | |
| GET | `/api/lookups/sellers` | Shop cho combo box | 200 | |
| GET | `/api/sellers/{sellerId}/net-revenue?from=&to=` | Doanh thu thuần (`fn_CalculateSellerNetRevenue`) | 200 | 400 |

Body thêm/sửa sản phẩm:

```json
{
  "name": "Tai nghe Bluetooth",
  "description": "Chống ồn chủ động",
  "categoryId": 2,
  "sellerId": 1,
  "price": 150000,
  "stock": 20
}
```

- Thêm sản phẩm: `price` và `stock` bắt buộc. Backend tạo sản phẩm và một phân loại mặc định "Mặc định" trong cùng một transaction; lỗi ở bước nào thì hoàn tác tất cả.
- Sửa sản phẩm: nếu sản phẩm có tối đa một phân loại thì `price` và `stock` được cập nhật vào phân loại đó (hoặc tạo mới nếu chưa có). Nếu có nhiều phân loại, trả 409 khi gửi kèm giá hoặc tồn kho. Không gửi `price` và `stock` thì giữ nguyên giá.

Ví dụ:

```powershell
curl -X POST http://localhost:3000/api/products -H "Content-Type: application/json" -d '{"name":"Cáp sạc","categoryId":2,"sellerId":1}'
curl "http://localhost:3000/api/products?searchTerm=tai%20nghe"
curl "http://localhost:3000/api/sellers/1/net-revenue?from=2026-10-01&to=2026-11-30"
curl -X DELETE http://localhost:3000/api/products/11
```

Tham số `from` và `to` của hàm doanh thu nhận `YYYY-MM-DD` hoặc `YYYY-MM-DD HH:mm:ss`. Nếu chỉ có ngày, `from` là 00:00:00 và `to` là 23:59:59.

## 7. Quy tắc kiểm tra ở thủ tục 2.1

Kiểm tra dữ liệu nằm trong SQL (`usp_Product_ValidateInput` và từng thủ tục), backend chỉ kiểm tra kiểu số. Mỗi lỗi có mã và thông báo cụ thể:

| Mã | Điều kiện | HTTP |
|---|---|---|
| 52101 | Tên sản phẩm rỗng | 400 |
| 52102 | Tên dài hơn 200 ký tự | 400 |
| 52103 | Chưa chọn danh mục | 400 |
| 52104 | Danh mục không tồn tại | 400 |
| 52105 | Chưa chọn người bán | 400 |
| 52106 | Người bán chưa đăng ký shop (không có trong bảng Seller) | 400 |
| 52107 | Không tìm thấy sản phẩm | 404 |
| 52108 | Xóa khi sản phẩm đã có dòng trong đơn hàng | 409 |
| 52109 | Xóa khi sản phẩm đã có đánh giá | 409 |
| 52110 | Sửa đổi người bán khi sản phẩm đã có đơn hàng | 409 |
| 52111 | Không tìm thấy sản phẩm khi thêm phân loại | 404 |
| 52112 / 52113 | Tên phân loại rỗng / quá 100 ký tự | 400 |
| 52114 / 52115 | Giá bán để trống / ngoài khoảng 1 đến 1.000.000.000 | 400 |
| 52116 | Tồn kho để trống hoặc âm | 400 |
| 52117 | Không tìm thấy phân loại khi sửa | 404 |
| 52118 | Tên phân loại trùng trong cùng sản phẩm | 400 |

**Quy tắc xóa:** được xóa khi sản phẩm chưa từng xuất hiện trong đơn hàng nào (kể cả đơn đã hủy) và chưa có đánh giá. Khi xóa được, các biến thể và ảnh bị xóa theo. Lý do: đơn hàng và đánh giá là lịch sử giao dịch và uy tín của shop, không được mất khi sản phẩm bị gỡ.

**Quy tắc sửa:** được sửa tên, mô tả, danh mục. Không được đổi người bán khi sản phẩm đã có đơn, vì doanh thu lịch sử sẽ bị gán sang shop khác. Điểm trung bình (`Average_Rating`) không sửa tay; trigger H1 tự cập nhật.

## 8. Kiểm tra nhanh

1. Chạy `K2_demo_CRUD.sql` trong SSMS, tab Messages sẽ in kết quả từng ca: 1 và 5 là OK, 2, 3, 4, 6, 7, 8, 10 là LỖI có mã đúng như bảng mục 7, ca 9 là OK.
2. Gọi `GET /api/products` và kiểm tra có danh sách sản phẩm.
3. Dùng frontend: thêm, sửa, xóa một sản phẩm mới, sau đó thử xóa sản phẩm 1 để thấy thông báo bị chặn.

## 9. Lỗi thường gặp

| Hiện tượng | Nguyên nhân và cách xử lý |
|---|---|
| `Login failed for user 'shopee_app'` | Chưa tạo login (mục 3.2) hoặc sai mật khẩu trong `.env` |
| `Không kết nối được tới cơ sở dữ liệu` (503) | Sai `DB_SERVER`/`DB_PORT`; SQL Server chưa bật TCP/IP hoặc SQL Browser chưa chạy với instance có tên |
| `The certificate chain was not trusted` | Đặt `DB_TRUST_SERVER_CERT=true` |
| `Could not find stored procedure 'dbo.usp_Product_Insert'` | Chưa chạy `K1_usp_Product_CRUD.sql` |
| `EXECUTE permission was denied` | Chưa chạy `GRANT EXECUTE ON SCHEMA::dbo` (mục 3.2) |

## 10. Giới hạn của phiên bản này

- Thêm/sửa chỉ thao tác trên bảng Product (đúng yêu cầu 2.1). Biến thể (`Product_Variant`) và ảnh (`Product_Image`) chưa có API CRUD. Vì vậy sản phẩm mới tạo chưa có biến thể và chưa hiển thị ở phía người mua cho đến khi thêm chức năng này.
- Thống kê 2.3 do Hải phụ trách (procedure thứ hai) chưa được nối vào backend.
- Phần người mua (đặt hàng, địa chỉ, voucher) trong `API_CONTRACT.md` chưa được triển khai. Khi mở frontend, các chức năng đó sẽ báo lỗi "không có API".
