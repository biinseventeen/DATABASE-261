// Chuyen loi tu SQL Server (THROW trong thu tuc/ham) thanh HTTP status + message tieng Viet.
// Ma loi 521xx do usp_Product_* dinh nghia trong BTL2_2.1_usp_Product_CRUD.sql.

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const VALIDATION_ERRORS = new Set([52101, 52102, 52103, 52104, 52105, 52106, 52112, 52113, 52114, 52115, 52116, 52118,
  52201, 52202, 52203, 52204, 52206, 52207, 52208, 52210, 52211,
  51101, 51102, 52301, 52302, 52303, 52304]);
const CONFLICT_ERRORS = new Set([52108, 52109, 52110, 52205, 52209]);

function fromSqlError(err) {
  const number = err.number ?? err.originalError?.number;

  if (number === 52107 || number === 52111 || number === 52117) return new HttpError(404, err.message);
  if (VALIDATION_ERRORS.has(number)) return new HttpError(400, err.message);
  if (CONFLICT_ERRORS.has(number)) return new HttpError(409, err.message);

  // Loi ràng buộc khoa ngoai / trung khoa tu SQL Server
  if (number === 547) {
    return new HttpError(409, 'Dữ liệu đang được tham chiếu bởi bảng khác nên không thể thực hiện.');
  }
  if (number === 2601 || number === 2627) {
    return new HttpError(409, 'Dữ liệu bị trùng với bản ghi đã có.');
  }

  // Loi ket noi CSDL
  if (['ESOCKET', 'ELOGIN', 'ETIMEOUT', 'ECONNCLOSED', 'ENOTOPEN'].includes(err.code)) {
    return new HttpError(503, 'Không kết nối được tới cơ sở dữ liệu. Kiểm tra cấu hình .env và SQL Server.');
  }

  return null;
}

module.exports = { HttpError, fromSqlError };
