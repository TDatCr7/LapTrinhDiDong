// ==========================
// 🎬 CINEMA APP BACKEND (Node.js + Express + SQL Server + VNPay Sandbox)
// ==========================
import express from "express";
import cors from "cors";
import bodyParser from "body-parser";
import nodemailer from "nodemailer";
import bcrypt from "bcryptjs";
import jwt from "jsonwebtoken";
import sql from "mssql";
import dotenv from "dotenv";
import QRCode from "qrcode";
import crypto from "crypto";

dotenv.config();

const app = express();
app.use(cors());
app.use(bodyParser.json());

// Static
app.use("/uploads", express.static("uploads"));
app.use("/assets", express.static("assets"));

// ================== SQL Server config ==================
const dbConfig = {
  user: process.env.DB_USER || "sa",
  password: process.env.DB_PASS || "123456",
  server: process.env.DB_HOST || "LAPTOP-60BEU8HD\\SQLEXPRESS01",
  port: parseInt(process.env.DB_PORT || "1433", 10),
  database: process.env.DB_NAME || "CinemaMini",
  options: { encrypt: false, trustServerCertificate: true },
};

let poolPromise;
async function getPool() {
  if (!poolPromise) {
    poolPromise = sql
      .connect(dbConfig)
      .then((p) => {
        console.log("✅ Đã kết nối SQL Server");
        return p;
      })
      .catch((err) => {
        console.error("❌ Lỗi kết nối DB:", err);
        poolPromise = null;
        throw err;
      });
  }
  return poolPromise;
}

// ========== Time helpers ==========
function nowVN() {
  const d = new Date();
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, "0");
  const dd = String(d.getDate()).padStart(2, "0");
  const hh = String(d.getHours()).padStart(2, "0");
  const mi = String(d.getMinutes()).padStart(2, "0");
  const ss = String(d.getSeconds()).padStart(2, "0");
  return `${yyyy}${mm}${dd}${hh}${mi}${ss}`;
}
function addMinutesVN(mins) {
  const d = new Date();
  d.setMinutes(d.getMinutes() + mins);
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, "0");
  const dd = String(d.getDate()).padStart(2, "0");
  const hh = String(d.getHours()).padStart(2, "0");
  const mi = String(d.getMinutes()).padStart(2, "0");
  const ss = String(d.getSeconds()).padStart(2, "0");
  return `${yyyy}${mm}${dd}${hh}${mi}${ss}`;
}

// ========== Misc ==========
const SECRET_KEY = process.env.JWT_SECRET || "change_me_secret";

// ================== VNPay config ==================
const VNP_VERSION = "2.1.0";
const VNP_COMMAND = "pay";
const VNP_TMN_CODE = process.env.VNP_TMN_CODE || "DEMOXXXX";
const VNP_HASH_SECRET = process.env.VNP_HASH_SECRET || "YOUR_SECRET";
const VNP_PAY_URL = "https://sandbox.vnpayment.vn/paymentv2/vpcpay.html";

// Auto-fix localhost -> 10.0.2.2 (Android emulator)
function fixLocalhost(u) {
  if (!u) return "";
  return u.replace("://localhost:", "://10.0.2.2:");
}
const VNP_RETURN_URL = fixLocalhost(
  process.env.VNP_RETURN_URL || "http://10.0.2.2:3000/api/vnpay/return"
);
const VNP_IPN_URL = fixLocalhost(
  process.env.VNP_IPN_URL || "http://10.0.2.2:3000/api/vnpay/ipn"
);

console.log("VNPay RETURN_URL =", VNP_RETURN_URL);
console.log("VNPay IPN_URL    =", VNP_IPN_URL);

// ============= VNPay helpers =============
function encodeVN(str) {
  return encodeURIComponent(String(str))
    .replace(/%20/g, "+")
    .replace(/%21/g, "!")
    .replace(/%27/g, "%27")
    .replace(/%28/g, "(")
    .replace(/%29/g, ")")
    .replace(/%7E/g, "~");
}
function buildQuery(params) {
  const keys = Object.keys(params).filter(
    (k) =>
      params[k] !== null &&
      params[k] !== undefined &&
      `${params[k]}` !== ""
  );
  keys.sort();
  return keys.map((k) => `${encodeVN(k)}=${encodeVN(params[k])}`).join("&");
}
function signVNPay(params) {
  const raw = buildQuery(params);
  const hmac = crypto.createHmac("sha512", VNP_HASH_SECRET);
  const signature = hmac.update(raw, "utf8").digest("hex");
  return { raw, signature };
}
function clientIp(req) {
  return (
    req.headers["x-forwarded-for"] ||
    req.socket?.remoteAddress ||
    "127.0.0.1"
  )
    .toString()
    .split(",")[0]
    .trim();
}

// ================= Health =================
app.get("/health", async (_req, res) => {
  try {
    const pool = await getPool();
    const r = await pool
      .request()
      .query("SELECT @@SERVERNAME AS server_name, DB_NAME() AS db_name");
    res.json({ ok: true, info: r.recordset[0] });
  } catch (e) {
    res.status(500).json({ ok: false, message: e?.message || String(e) });
  }
});

app.get("/health/db", async (_req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query(`
      SELECT @@SERVERNAME AS server_name, DB_NAME() AS db_name, SUSER_SNAME() AS login_name, GETUTCDATE() AS utc_now
    `);
    res.json({ ok: true, info: r.recordset[0] });
  } catch (err) {
    res.status(500).json({ ok: false, error: err?.message || String(err) });
  }
});

// ================= OTP (Gmail) =================
app.post("/api/send-otp", async (req, res) => {
  const { email } = req.body || {};
  if (!email) return res.status(400).json({ message: "Thiếu email" });

  try {
    const pool = await getPool();

    const exists = await pool
      .request()
      .input("Email", sql.NVarChar, email)
      .query("SELECT 1 FROM Users WHERE Email=@Email");
    if (exists.recordset.length > 0) {
      return res.status(400).json({ message: "Email đã được đăng ký tài khoản" });
    }

    const otp = Math.floor(100000 + Math.random() * 900000);

    await pool.request()
      .input("Email", sql.NVarChar, email)
      .query("DELETE FROM OTP WHERE Email=@Email");

    await pool.request()
      .input("Email", sql.NVarChar, email)
      .input("OTP_Code", sql.NVarChar, otp.toString())
      .input("Is_Verified", sql.Bit, 0)
      .input("Expire_At", sql.DateTime, new Date(Date.now() + 5 * 60 * 1000))
      .query(`
        INSERT INTO OTP (Email, OTP_Code, Is_Verified, Expire_At)
        VALUES (@Email, @OTP_Code, @Is_Verified, @Expire_At)
      `);

    const transporter = nodemailer.createTransport({
      service: "gmail",
      auth: { user: process.env.EMAIL_USER, pass: process.env.EMAIL_PASS },
    });

    await transporter.sendMail({
      from: `"Cinema App" <${process.env.EMAIL_USER}>`,
      to: email,
      subject: "Mã OTP xác thực đăng ký",
      text: `Mã OTP của bạn là: ${otp} (có hiệu lực trong 5 phút)`,
    });

    res.json({ message: "✅ Đã gửi mã OTP đến email." });
  } catch (err) {
    console.error("❌ /api/send-otp error:", err?.message || err);
    res.status(500).json({ message: "Lỗi khi gửi OTP" });
  }
});

app.post("/api/verify-otp", async (req, res) => {
  const { email, otp } = req.body || {};
  if (!email || !otp) return res.status(400).json({ message: "Thiếu email hoặc OTP" });

  try {
    const pool = await getPool();
    const r = await pool.request()
      .input("Email", sql.NVarChar, email)
      .input("OTP_Code", sql.NVarChar, otp)
      .query(`
        SELECT 1 FROM OTP
        WHERE Email=@Email AND OTP_Code=@OTP_Code
          AND Is_Verified=0 AND Expire_At > GETUTCDATE()
      `);

    if (r.recordset.length === 0) {
      return res.status(400).json({ message: "Mã OTP không đúng hoặc đã hết hạn" });
    }

    await pool.request()
      .input("Email", sql.NVarChar, email)
      .query("UPDATE OTP SET Is_Verified=1 WHERE Email=@Email");

    res.json({ message: "✅ OTP hợp lệ, có thể đăng ký." });
  } catch (err) {
    console.error("❌ /api/verify-otp error:", err?.message || err);
    res.status(500).json({ message: "Lỗi xác minh OTP" });
  }
});

// ================= Auth: Register / Login / Profile =================
app.post("/api/register", async (req, res) => {
  const { email, password } = req.body || {};
  if (!email || !password) {
    return res.status(400).json({ message: "Thiếu email hoặc mật khẩu" });
  }

  try {
    const pool = await getPool();

    // OTP đã xác minh?
    const otpCheck = await pool.request()
      .input("Email", sql.NVarChar, email)
      .query(`
        SELECT 1 FROM OTP
        WHERE Email=@Email AND Is_Verified=1 AND Expire_At > GETUTCDATE()
      `);
    if (otpCheck.recordset.length === 0) {
      return res.status(400).json({ message: "Email chưa xác thực OTP hoặc OTP đã hết hạn" });
    }

    // Email đã tồn tại?
    const exists = await pool.request()
      .input("Email", sql.NVarChar, email)
      .query(`SELECT 1 FROM Users WHERE Email=@Email`);
    if (exists.recordset.length > 0) {
      return res.status(400).json({ message: "Email đã được đăng ký" });
    }

    const hashed = await bcrypt.hash(password, 10);

    // 👉 Đảm bảo không chèn NULL vào cột unique khác (ví dụ Username)
    // Nếu bảng có Username, gán Username = email.
    // Ta kiểm tra metadata để quyết định chèn thêm cột Username hay không.
    const hasUsernameCol = await pool.request().query(`
      SELECT 1 FROM sys.columns
      WHERE object_id = OBJECT_ID('dbo.Users') AND name = 'Username'
    `);

    if (hasUsernameCol.recordset.length > 0) {
      // Bảng có Username
      await pool.request()
        .input("Email", sql.NVarChar, email)
        .input("Username", sql.NVarChar, email)     // gán Username = email
        .input("PasswordHash", sql.NVarChar, hashed)
        .query(`
          INSERT INTO Users (Email, Username, PasswordHash, Created_At)
          VALUES (@Email, @Username, @PasswordHash, SYSUTCDATETIME())
        `);
    } else {
      // Bảng không có Username
      await pool.request()
        .input("Email", sql.NVarChar, email)
        .input("PasswordHash", sql.NVarChar, hashed)
        .query(`
          INSERT INTO Users (Email, PasswordHash, Created_At)
          VALUES (@Email, @PasswordHash, SYSUTCDATETIME())
        `);
    }

    // Xoá OTP sau khi dùng
    await pool.request()
      .input("Email", sql.NVarChar, email)
      .query("DELETE FROM OTP WHERE Email=@Email");

    res.json({ message: "🎉 Đăng ký thành công" });
  } catch (e) {
    // Bắt duplicate key: 2601 (duplicate key) hoặc 2627 (vi phạm constraint unique/PK)
    const msg = (e && e.message) ? e.message : String(e);
    if (/2627|2601/.test(msg)) {
      return res.status(400).json({ message: "Email hoặc thông tin tài khoản đã tồn tại" });
    }
    console.error("❌ /api/register error:", msg);
    res.status(500).json({ message: "Lỗi đăng ký" });
  }
});
// ================= Auth: Login =================
app.post("/api/login", async (req, res) => {
  const { email, password } = req.body || {};
  if (!email || !password) {
    return res.status(400).json({ message: "Thiếu email hoặc mật khẩu" });
  }

  try {
    const pool = await getPool();

    // Tìm user theo email
    const userQ = await pool.request()
      .input("Email", sql.NVarChar, email)
      .query(`
        SELECT TOP 1 User_ID, Email, PasswordHash
        FROM Users
        WHERE Email = @Email
      `);

    if (userQ.recordset.length === 0) {
      return res.status(400).json({ message: "Không tìm thấy người dùng" });
    }

    const user = userQ.recordset[0];

    // So khớp mật khẩu
    const ok = await bcrypt.compare(password, user.PasswordHash || "");
    if (!ok) {
      return res.status(400).json({ message: "Sai mật khẩu" });
    }

    // Cấp token
    const token = jwt.sign(
      { email: user.Email, userId: user.User_ID },
      SECRET_KEY,
      { expiresIn: "12h" }
    );

    return res.json({
      message: "✅ Đăng nhập thành công",
      token,
      user: { _id: user.User_ID, email: user.Email }
    });
  } catch (e) {
    console.error("❌ /api/login error:", e?.message || e);
    return res.status(500).json({ message: "Lỗi đăng nhập" });
  }
});


app.get("/api/profile", async (req, res) => {
  const auth = req.headers.authorization || "";
  if (!auth.startsWith("Bearer ")) return res.status(401).json({ message: "Thiếu token" });
  try {
    const token = auth.split(" ")[1];
    const decoded = jwt.verify(token, SECRET_KEY);
    res.json({ email: decoded.email, userId: decoded.userId });
  } catch {
    res.status(401).json({ message: "Token không hợp lệ" });
  }
});

// ================= Movies / Showtimes / Seats =================
app.get("/api/movies", async (req, res) => {
  try {
    const pool = await getPool();
    const status = (req.query.status || "").toString().toLowerCase();

    let q = `
      SELECT
        Movie_ID      AS movieId,
        Title         AS title,
        Summary       AS summary,
        Duration_Min  AS durationMin,
        Age_Rating    AS ageRating,
        Poster_URL    AS posterUrl,
        Banner_URL    AS bannerUrl,
        Trailer_URL   AS trailerUrl,
        Release_Date  AS releaseDate,
        Status        AS status,
        ISNULL(Genres,'')         AS genres,
        ISNULL(Director_Name,'')  AS director,
        ISNULL(Cast_Names,'')     AS cast,
        ISNULL(Languages,'')      AS languages
      FROM Movies
    `;
    if (status === "now") q += " WHERE Status = 1";
    else if (status === "upcoming") q += " WHERE Status = 0";
    q += " ORDER BY Release_Date DESC";

    const r = await pool.request().query(q);
    res.json(r.recordset);
  } catch (e) {
    console.error("❌ /api/movies error:", e);
    res.status(500).json({ message: "Movie query error" });
  }
});

app.get("/api/movies/:movieId", async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request()
      .input("Movie_ID", sql.VarChar, req.params.movieId)
      .query(`
        SELECT TOP 1
          Movie_ID AS movieId, Title AS title, Summary AS summary,
          Duration_Min AS durationMin, Age_Rating AS ageRating,
          Poster_URL AS posterUrl, Banner_URL AS bannerUrl,
          Trailer_URL AS trailerUrl, Release_Date AS releaseDate, Status AS status,
          ISNULL(Director_Name,'') AS director,
          ISNULL(Cast_Names,'')    AS cast,
          ISNULL(Genres,'')        AS genres,
          ISNULL(Languages,'')     AS languages
        FROM Movies WHERE Movie_ID = @Movie_ID
      `);
    if (r.recordset.length === 0) return res.status(404).json({ message: "Not found" });
    res.json(r.recordset[0]);
  } catch (e) {
    res.status(500).json({ message: "Movie detail error" });
  }
});

app.get("/api/movies/:movieId/showtimes", async (req, res) => {
  try {
    const { movieId } = req.params;
    const pool = await getPool();
    const r = await pool
      .request()
      .input("Movie_ID", sql.VarChar, movieId)
      .query(`
        SELECT st.ShowTime_ID AS showTimeId,
               st.Start_Time  AS startTime,
               st.End_Time    AS endTime,
               c.Name         AS cinemaName,
               sc.Name        AS screenName
        FROM ShowTimes st
        JOIN Screens sc ON sc.Screen_ID = st.Screen_ID
        JOIN Cinemas c  ON c.Cinema_ID = sc.Cinema_ID
        WHERE st.Movie_ID = @Movie_ID AND st.Status = 1
        ORDER BY st.Start_Time ASC
      `);
    res.json(r.recordset);
  } catch (e) {
    console.error("❌ /api/movies/:movieId/showtimes error:", e);
    res.status(500).json({ message: "Showtimes query error" });
  }
});

app.get("/api/showtimes/:showTimeId/seats", async (req, res) => {
  try {
    const { showTimeId } = req.params;
    const pool = await getPool();

    const screenQ = await pool
      .request()
      .input("ShowTime_ID", sql.VarChar, showTimeId)
      .query(`SELECT Screen_ID FROM ShowTimes WHERE ShowTime_ID = @ShowTime_ID`);

    if (screenQ.recordset.length === 0) {
      return res.status(404).json({ message: "Showtime not found" });
    }
    const screenId = screenQ.recordset[0].Screen_ID;

    const r = await pool
      .request()
      .input("Screen_ID", sql.VarChar, screenId)
      .input("ShowTime_ID", sql.VarChar, showTimeId)
      .query(`
        SELECT s.Seat_ID    AS seatId,
               s.Row_Label  AS rowLabel,
               s.Col_Index  AS colIndex,
               s.Seat_Type  AS seatType,
               s.Base_Price AS basePrice,
               CASE WHEN t.Seat_ID IS NULL THEN 0 ELSE 1 END AS isBooked
        FROM Seats s
        LEFT JOIN Tickets t
          ON t.Seat_ID = s.Seat_ID AND t.ShowTime_ID = @ShowTime_ID AND t.Status IN (1,2)
        WHERE s.Screen_ID = @Screen_ID
        ORDER BY s.Row_Label, s.Col_Index
      `);

    res.json({ seats: r.recordset });
  } catch (e) {
    console.error("❌ /api/showtimes/:showtimeId/seats error:", e);
    res.status(500).json({ message: "Seats query error" });
  }
});

app.get("/api/snacks", async (_req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query(`
      SELECT Snack_ID, Name, Price, Image_URL, Is_Active
      FROM Snacks
      WHERE Is_Active = 1
      ORDER BY Name
    `);
    res.json(r.recordset);
  } catch (e) {
    console.error("❌ /api/snacks error:", e);
    res.status(500).json({ message: "Snack query error" });
  }
});

// ======================================================================
// VNPay – TẠO THANH TOÁN
// ======================================================================
app.post("/api/vnpay/create", async (req, res) => {
  try {
    const { userId, email, showtimeId, seatIds, snacks, movieTitle } =
      req.body || {};
    if (!userId || !showtimeId || !Array.isArray(seatIds) || seatIds.length === 0) {
      return res.status(400).json({ message: "Thiếu userId / showtimeId / seatIds" });
    }
    const pool = await getPool();

    // Lấy giá ghế theo showtime
    const seatPriceQ = await pool
      .request()
      .input("ShowTime_ID", sql.VarChar, showtimeId)
      .query(`
        SELECT s.Seat_ID, s.Base_Price
        FROM Seats s
        JOIN ShowTimes st ON st.Screen_ID = s.Screen_ID
        WHERE st.ShowTime_ID = @ShowTime_ID
      `);
    const priceMap = new Map(
      seatPriceQ.recordset.map((r) => [String(r.Seat_ID), Number(r.Base_Price || 0)])
    );

    let seatTotal = 0;
    for (const id of seatIds) seatTotal += priceMap.get(String(id)) || 0;

    let snackTotal = 0;
    if (Array.isArray(snacks)) {
      for (const it of snacks) snackTotal += Number(it.price || 0) * Number(it.qty || 0);
    }
    const totalAmount = seatTotal + snackTotal;

    // Tạo payment pending
    const paymentId = "PAY" + Date.now();
    const payloadJson = JSON.stringify({ userId, email, showtimeId, seatIds, snacks, movieTitle });

    await pool
      .request()
      .input("Payment_ID", sql.VarChar, paymentId)
      .input("User_ID", sql.Int, userId)
      .input("Payment_Method_ID", sql.VarChar, "VNPAY")
      .input("Total_Amount", sql.Int, totalAmount)
      .input("Currency", sql.Char, "VND")
      .input("Status", sql.Int, 0)
      .input("Provider_Txn_ID", sql.NVarChar, null)
      .input("Provider_Order_No", sql.NVarChar(sql.MAX), payloadJson)
      .query(`
        INSERT INTO Payments (Payment_ID, User_ID, Payment_Method_ID, Total_Amount, Currency, Status, Provider_Txn_ID, Provider_Order_No, Created_At)
        VALUES (@Payment_ID, @User_ID, @Payment_Method_ID, @Total_Amount, @Currency, @Status, @Provider_Txn_ID, @Provider_Order_No, SYSUTCDATETIME())
      `);

    const createDate = nowVN();
    const expireDate = addMinutesVN(15);

    const vnpParams = {
      vnp_Version: VNP_VERSION,
      vnp_Command: VNP_COMMAND,
      vnp_TmnCode: VNP_TMN_CODE,
      vnp_Amount: totalAmount * 100,
      vnp_CurrCode: "VND",
      vnp_TxnRef: paymentId,
      vnp_OrderInfo: `Thanh toan ve phim: ${movieTitle} - ${paymentId}`,
      vnp_OrderType: "other",
      vnp_Locale: "vn",
      vnp_ReturnUrl: VNP_RETURN_URL,
      vnp_IpAddr: clientIp(req),
      vnp_CreateDate: createDate,
      vnp_ExpireDate: expireDate,
      // vnp_BankCode: "NCB" // tùy sandbox
    };

    const { raw, signature } = signVNPay(vnpParams);
    const query = `${raw}&vnp_SecureHashType=HMACSHA512&vnp_SecureHash=${signature}`;
    const paymentUrl = `${VNP_PAY_URL}?${query}`;

    console.log("🔗 VNPay URL:", paymentUrl);
    return res.json({ ok: true, paymentUrl, orderId: paymentId, amount: totalAmount });
  } catch (e) {
    console.error("❌ /api/vnpay/create error:", e);
    res.status(500).json({ ok: false, message: e?.message || String(e) });
  }
});

// ======================================================================
// VNPay RETURN (browser redirect)
// ======================================================================
app.get("/api/vnpay/return", async (req, res) => {
  try {
    const vnpParams = { ...req.query };
    const secureHash = (vnpParams.vnp_SecureHash || "").toLowerCase();
    delete vnpParams.vnp_SecureHash;
    delete vnpParams.vnp_SecureHashType;

    const { signature } = signVNPay(vnpParams);

    const orderId = vnpParams.vnp_TxnRef;
    const responseCode = vnpParams.vnp_ResponseCode;
    const txnNo = vnpParams.vnp_TransactionNo;

    const pool = await getPool();
    const payQ = await pool
      .request()
      .input("Payment_ID", sql.VarChar, orderId)
      .query("SELECT * FROM Payments WHERE Payment_ID = @Payment_ID");
    if (payQ.recordset.length === 0) return res.status(404).send("Order not found");
    const payment = payQ.recordset[0];

    if (secureHash !== signature.toLowerCase()) {
      await pool
        .request()
        .input("Payment_ID", sql.VarChar, orderId)
        .input("Status", sql.Int, 2)
        .query("UPDATE Payments SET Status=@Status WHERE Payment_ID=@Payment_ID");
      return res.send(`<h3>Chữ ký không hợp lệ</h3>`);
    }

    if (responseCode === "00" && payment.Status === 0) {
      const payload = JSON.parse(payment.Provider_Order_No || "{}");
      await issueTicketsAndNotify(pool, orderId, txnNo, payload, payment.Total_Amount);
      return res.send(`<h3>Thanh toán thành công. Mã đơn: ${orderId}</h3>`);
    }

    if (responseCode !== "00") {
      await pool
        .request()
        .input("Payment_ID", sql.VarChar, orderId)
        .input("Status", sql.Int, 2)
        .query("UPDATE Payments SET Status=@Status WHERE Payment_ID=@Payment_ID");
      return res.send(`<h3>Thanh toán thất bại. Mã lỗi: ${responseCode}</h3>`);
    }

    res.send(`<h3>Đơn đã xử lý</h3>`);
  } catch (e) {
    console.error("❌ /api/vnpay/return error:", e);
    res.status(500).send("Server error");
  }
});

// ======================================================================
// VNPay IPN (server to server)
// ======================================================================
app.get("/api/vnpay/ipn", async (req, res) => {
  try {
    const vnpParams = { ...req.query };
    const secureHash = (vnpParams.vnp_SecureHash || "").toLowerCase();
    delete vnpParams.vnp_SecureHash;
    delete vnpParams.vnp_SecureHashType;

    const { signature } = signVNPay(vnpParams);
    const orderId = vnpParams.vnp_TxnRef;
    const responseCode = vnpParams.vnp_ResponseCode;
    const txnNo = vnpParams.vnp_TransactionNo;

    if (secureHash !== signature.toLowerCase()) {
      return res.json({ RspCode: "97", Message: "Invalid signature" });
    }

    const pool = await getPool();
    const payQ = await pool
      .request()
      .input("Payment_ID", sql.VarChar, orderId)
      .query("SELECT * FROM Payments WHERE Payment_ID = @Payment_ID");
    if (payQ.recordset.length === 0) return res.json({ RspCode: "01", Message: "Order not found" });
    const payment = payQ.recordset[0];

    if (responseCode === "00" && payment.Status === 0) {
      const payload = JSON.parse(payment.Provider_Order_No || "{}");
      await issueTicketsAndNotify(pool, orderId, txnNo, payload, payment.Total_Amount);
      return res.json({ RspCode: "00", Message: "Confirm Success" });
    }

    if (responseCode !== "00") {
      await pool
        .request()
        .input("Payment_ID", sql.VarChar, orderId)
        .input("Status", sql.Int, 2)
        .query("UPDATE Payments SET Status=@Status WHERE Payment_ID=@Payment_ID");
      return res.json({ RspCode: "00", Message: "Payment Failed Updated" });
    }

    return res.json({ RspCode: "00", Message: "Already processed" });
  } catch (e) {
    console.error("❌ /api/vnpay/ipn error:", e);
    res.json({ RspCode: "99", Message: "Unknown error" });
  }
});

// ======================================================================
//                Phát vé + gửi mail + khóa ghế (FULL DETAIL)
// ======================================================================
async function issueTicketsAndNotify(pool, paymentId, providerTxnNo, payload, totalAmount) {
  const { userId, email, showtimeId, seatIds, snacks, movieTitle } = payload || {};
  const trx = new sql.Transaction(pool);
  await trx.begin();

  try {
    // 1) Cập nhật trạng thái thanh toán
    await new sql.Request(trx)
      .input("Payment_ID", sql.VarChar, paymentId)
      .input("Provider_Txn_ID", sql.NVarChar, providerTxnNo || null)
      .query(`
        UPDATE Payments
        SET Status = 1, Provider_Txn_ID = @Provider_Txn_ID, Paid_At = SYSUTCDATETIME()
        WHERE Payment_ID = @Payment_ID
      `);

    // 2) Lấy giá ghế theo showtime (để chốt Price_Paid từng ghế)
    const seatPriceQ = await new sql.Request(trx)
      .input("ShowTime_ID", sql.VarChar, showtimeId)
      .query(`
        SELECT s.Seat_ID, s.Base_Price, s.Row_Label, s.Col_Index
        FROM Seats s JOIN ShowTimes st ON st.Screen_ID = s.Screen_ID
        WHERE st.ShowTime_ID = @ShowTime_ID
      `);
    const priceMap = new Map(
      seatPriceQ.recordset.map(r => [String(r.Seat_ID), Number(r.Base_Price || 0)])
    );

    // 3) Tạo QR cho đơn
    const qrPayloadBase = { paymentId, showtimeId, userId, seatIds, total: totalAmount, pm: "VNPAY" };
    const qrText = JSON.stringify(qrPayloadBase);
    const qrBuffer = await QRCode.toBuffer(qrText, { type: "png", width: 512 });
    const qrDataURL = `data:image/png;base64,${qrBuffer.toString("base64")}`;

    // 4) Chèn Tickets (mỗi ghế 1 ticket)
    for (const sid of seatIds) {
      const price = priceMap.get(String(sid)) || 0;
      await new sql.Request(trx)
        .input("Ticket_ID",   sql.VarChar, "T" + Date.now() + Math.floor(Math.random() * 1000))
        .input("User_ID",     sql.Int,     userId)
        .input("ShowTime_ID", sql.VarChar, showtimeId)
        .input("Seat_ID",     sql.VarChar, sid)
        .input("Price_Paid",  sql.Int,     price)
        .input("Payment_ID",  sql.VarChar, paymentId)
        .input("Status",      sql.Int,     1)
        .input("QR_Image",    sql.VarBinary(sql.MAX), qrBuffer)
        .input("QR_Payload",  sql.NVarChar(512), qrText)
        .query(`
          INSERT INTO Tickets (
            Ticket_ID, User_ID, ShowTime_ID, Seat_ID, Price_Paid, Payment_ID, Status,
            QR_Image, QR_Payload, Issued_At
          )
          VALUES (
            @Ticket_ID, @User_ID, @ShowTime_ID, @Seat_ID, @Price_Paid, @Payment_ID, @Status,
            @QR_Image, @QR_Payload, SYSUTCDATETIME()
          )
        `);
    }

    // 5) Ghi snack mua kèm (nếu có)
    if (Array.isArray(snacks)) {
      for (const it of snacks) {
        await new sql.Request(trx)
          .input("Ticket_Snack_ID", sql.VarChar, "TS" + Date.now() + Math.floor(Math.random() * 1000))
          .input("Payment_ID", sql.VarChar, paymentId)
          .input("Snack_ID", sql.VarChar, it.snackId)
          .input("Quantity", sql.Int, it.qty)
          .input("Line_Total", sql.Int, Number(it.price || 0) * Number(it.qty || 0))
          .input("Size", sql.NVarChar, it.size || null)
          .query(`
            INSERT INTO Ticket_Snacks (Ticket_Snack_ID, Payment_ID, Snack_ID, Quantity, Line_Total, Size)
            VALUES (@Ticket_Snack_ID, @Payment_ID, @Snack_ID, @Quantity, @Line_Total, @Size)
          `);
      }
    }

    await trx.commit();

    // 6) Truy vấn đủ thông tin để gửi mail chi tiết
    const headQ = await pool.request()
      .input("Payment_ID", sql.VarChar, paymentId)
      .query(`
        SELECT TOP 1
          p.Payment_ID   AS orderId,
          p.Total_Amount AS total,
          p.Paid_At      AS paidAt,
          m.Title        AS movieTitle,
          st.Start_Time  AS startTime,
          sc.Name        AS screenName,
          c.Name         AS cinemaName
        FROM Payments p
        JOIN Tickets t  ON t.Payment_ID = p.Payment_ID
        JOIN ShowTimes st ON st.ShowTime_ID = t.ShowTime_ID
        JOIN Screens sc   ON sc.Screen_ID   = st.Screen_ID
        JOIN Cinemas c    ON c.Cinema_ID    = sc.Cinema_ID
        JOIN Movies m     ON m.Movie_ID     = st.Movie_ID
        WHERE p.Payment_ID = @Payment_ID
      `);

    const seatsQ = await pool.request()
      .input("Payment_ID", sql.VarChar, paymentId)
      .query(`
        SELECT s.Row_Label AS rowLabel, s.Col_Index AS colIndex
        FROM Tickets t JOIN Seats s ON s.Seat_ID = t.Seat_ID
        WHERE t.Payment_ID = @Payment_ID
        ORDER BY s.Row_Label, s.Col_Index
      `);

    const snacksQ = await pool.request()
      .input("Payment_ID", sql.VarChar, paymentId)
      .query(`
        SELECT ts.Quantity AS qty, ts.Line_Total AS lineTotal, ISNULL(ts.Size,'') AS size,
               s.Name
        FROM Ticket_Snacks ts
        JOIN Snacks s ON s.Snack_ID = ts.Snack_ID
        WHERE ts.Payment_ID = @Payment_ID
        ORDER BY s.Name
      `);

    // 7) Gửi mail (nếu có cấu hình)
    if (process.env.EMAIL_USER && (email || process.env.EMAIL_USER)) {
      const head = headQ.recordset[0] || {};
      const seatLabels = seatsQ.recordset.map(x => `${x.rowLabel}${x.colIndex}`);
      const snackLines = snacksQ.recordset.map(x => {
        const size = x.size ? ` (${x.size})` : '';
        return `• ${x.Name}${size} x ${x.qty} — ${Number(x.lineTotal || 0).toLocaleString('vi-VN')} đ`;
      });

      await sendTicketEmail({
        to: email || process.env.EMAIL_USER,
        paymentId,
        movieTitle: head.movieTitle || movieTitle || '',
        cinemaName: head.cinemaName || '',
        screenName: head.screenName || '',
        startTime: head.startTime,
        totalAmount: Number(head.total || totalAmount || 0),
        seatLabels,
        snackLines,
        qrBuffer,
        qrDataURL,
      });
    }
  } catch (e) {
    try { await trx.rollback(); } catch {}
    console.error("❌ issueTicketsAndNotify error:", e);
    throw e;
  }
}

// Gửi email vé chi tiết (Gmail)
async function sendTicketEmail({
  to,
  paymentId,
  movieTitle,
  cinemaName,
  screenName,
  startTime,     // Date or string
  totalAmount,
  seatLabels = [],
  snackLines = [],
  qrBuffer,
  qrDataURL,
}) {
  const transporter = nodemailer.createTransport({
    service: "gmail",
    auth: { user: process.env.EMAIL_USER, pass: process.env.EMAIL_PASS },
  });

  const dt = startTime ? new Date(startTime) : null;
  const when = dt
    ? `${String(dt.getDate()).padStart(2,'0')}/${String(dt.getMonth()+1).padStart(2,'0')}/${dt.getFullYear()} - ${String(dt.getHours()).padStart(2,'0')}:${String(dt.getMinutes()).padStart(2,'0')}`
    : "—";

  const seatHtml = seatLabels.length
    ? seatLabels.map(s => `<span style="display:inline-block;padding:6px 10px;border:1px solid #ddd;border-radius:8px;margin:3px 6px 3px 0;font-weight:600;">${s}</span>`).join('')
    : '—';

  const snackHtml = snackLines.length
    ? `<ul style="margin:6px 0 0 18px;padding:0;">${snackLines.map(li => `<li>${li}</li>`).join('')}</ul>`
    : '—';

  const totalHtml = Number(totalAmount || 0).toLocaleString('vi-VN') + ' đ';

  const html = `
  <div style="font-family:Arial,Helvetica,sans-serif;max-width:640px;margin:auto;">
    <h2 style="color:#8e24aa;margin:0 0 10px;">🎟️ Vé xem phim được phát hành</h2>
    <p style="margin:6px 0 14px;">Cảm ơn bạn đã thanh toán. Mã đơn của bạn: <b>${paymentId}</b></p>

    <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="width:100%;border-collapse:collapse;background:#fafafa;border:1px solid #eee;border-radius:10px;">
      <tr>
        <td style="padding:12px 14px;width:160px;color:#666;font-weight:600;">Phim</td>
        <td style="padding:12px 14px;">${movieTitle || '—'}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:600;">Rạp</td>
        <td style="padding:12px 14px;">${cinemaName || '—'}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:600;">Phòng</td>
        <td style="padding:12px 14px;">${screenName || '—'}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:600;">Suất</td>
        <td style="padding:12px 14px;">${when}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:600;vertical-align:top;">Ghế</td>
        <td style="padding:12px 14px;">${seatHtml}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:600;vertical-align:top;">Bắp/nước</td>
        <td style="padding:12px 14px;">${snackHtml}</td>
      </tr>
      <tr>
        <td style="padding:12px 14px;color:#666;font-weight:700;">Tổng tiền</td>
        <td style="padding:12px 14px;font-weight:700;">${totalHtml}</td>
      </tr>
    </table>

    <h3 style="margin:18px 0 10px;">Mã QR</h3>
    <p style="margin:0 0 12px;">Vui lòng đưa QR này tại quầy/soát vé:</p>
    <div style="border:1px solid #eee;display:inline-block;border-radius:12px;padding:10px;">
      <img src="${qrDataURL}" alt="QR" style="width:220px;height:220px;display:block;"/>
    </div>

    <p style="margin:18px 0 6px;color:#888;font-size:12px;">(QR cũng được đính kèm trong email này dưới dạng file hình.)</p>
  </div>`;

  const subject = `Vé xem phim - ${movieTitle || ''} (${paymentId})`;

  await transporter.sendMail({
    from: `"Cinema App" <${process.env.EMAIL_USER}>`,
    to,
    subject,
    html,
    attachments: [
      { filename: `qr-${paymentId}.png`, content: qrBuffer, contentType: "image/png" },
    ],
  });
}

// ======================================================================
//         API cho client: trạng thái, chi tiết vé, lịch sử
// ======================================================================
app.get("/api/orders/:orderId/status", async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request()
      .input("Payment_ID", sql.VarChar, req.params.orderId)
      .query("SELECT Status FROM Payments WHERE Payment_ID=@Payment_ID");
    if (r.recordset.length === 0) return res.json({ status: -1 });
    return res.json({ status: r.recordset[0].Status }); // 0 chờ, 1 OK, 2 fail
  } catch (e) {
    res.status(500).json({ status: -1 });
  }
});

app.get("/api/orders/:orderId/details", async (req, res) => {
  try {
    const pool = await getPool();
    const orderId = req.params.orderId;

    const headQ = await pool.request()
      .input("Payment_ID", sql.VarChar, orderId)
      .query(`
        SELECT TOP 1
          p.Payment_ID   AS orderId,
          p.Total_Amount AS total,
          p.Paid_At      AS paidAt,
          m.Title        AS movieTitle,
          st.Start_Time  AS startTime,
          sc.Name        AS screenName,
          c.Name         AS cinemaName
        FROM Payments p
        JOIN Tickets t  ON t.Payment_ID = p.Payment_ID
        JOIN ShowTimes st ON st.ShowTime_ID = t.ShowTime_ID
        JOIN Screens sc   ON sc.Screen_ID   = st.Screen_ID
        JOIN Cinemas c    ON c.Cinema_ID    = sc.Cinema_ID
        JOIN Movies m     ON m.Movie_ID     = st.Movie_ID
        WHERE p.Payment_ID = @Payment_ID
      `);

    if (headQ.recordset.length === 0) return res.status(404).json({ message: "Not found" });

    const seatsQ = await pool.request()
      .input("Payment_ID", sql.VarChar, orderId)
      .query(`
        SELECT s.Row_Label AS rowLabel, s.Col_Index AS colIndex
        FROM Tickets t JOIN Seats s ON s.Seat_ID = t.Seat_ID
        WHERE t.Payment_ID = @Payment_ID
        ORDER BY s.Row_Label, s.Col_Index
      `);

    const qrQ = await pool.request()
      .input("Payment_ID", sql.VarChar, orderId)
      .query(`SELECT TOP 1 QR_Image FROM Tickets WHERE Payment_ID=@Payment_ID AND QR_Image IS NOT NULL`);

    const qrBase64 = qrQ.recordset.length
      ? `data:image/png;base64,${Buffer.from(qrQ.recordset[0].QR_Image).toString("base64")}`
      : null;

    const seats = seatsQ.recordset.map(x => `${x.rowLabel}${x.colIndex}`);

    const head = headQ.recordset[0];
    return res.json({
      orderId: head.orderId,
      total: head.total,
      paidAt: head.paidAt,
      movieTitle: head.movieTitle,
      startTime: head.startTime,
      screenName: head.screenName,
      cinemaName: head.cinemaName,
      seats,
      qrData: qrBase64,
    });
  } catch (e) {
    console.error(e);
    res.status(500).json({ message: "Server error" });
  }
});

app.get("/api/users/:userId/orders", async (req, res) => {
  try {
    const uid = parseInt(req.params.userId, 10);
    if (!uid) return res.status(400).json({ message: "Invalid userId" });

    const pool = await getPool();

    const q = `
      ;WITH SeatList AS (
        SELECT
          p.Payment_ID                                        AS orderId,
          m.Title                                             AS movieTitle,
          c.Name                                              AS cinemaName,
          sc.Name                                             AS screenName,
          CONVERT(varchar(16), st.Start_Time, 126)            AS startTime, -- yyyy-MM-ddTHH:mm
          p.Total_Amount                                      AS total,
          STUFF((
            SELECT ', ' + (s.Row_Label + CAST(s.Col_Index AS nvarchar(10)))
            FROM Tickets t2
            JOIN Seats s ON s.Seat_ID = t2.Seat_ID
            WHERE t2.Payment_ID = p.Payment_ID
            FOR XML PATH(''), TYPE
          ).value('.','nvarchar(max)'), 1, 2, '')             AS seats
        FROM Payments p
        JOIN Tickets   t  ON t.Payment_ID   = p.Payment_ID
        JOIN ShowTimes st ON st.ShowTime_ID = t.ShowTime_ID
        JOIN Screens   sc ON sc.Screen_ID   = st.Screen_ID
        JOIN Cinemas   c  ON c.Cinema_ID    = sc.Cinema_ID
        JOIN Movies    m  ON m.Movie_ID     = st.Movie_ID
        WHERE p.User_ID = @User_ID AND p.Status = 1
        GROUP BY p.Payment_ID, m.Title, c.Name, sc.Name, st.Start_Time, p.Total_Amount
      )
      SELECT *
      FROM SeatList
      ORDER BY (SELECT COALESCE(MAX(Paid_At), MAX(Created_At))
                FROM Payments p2 WHERE p2.Payment_ID = SeatList.orderId) DESC;
    `;

    const r = await pool.request()
      .input("User_ID", sql.Int, uid)
      .query(q);

    res.json(r.recordset || []);
  } catch (e) {
    console.error("❌ /api/users/:userId/orders error:", e);
    res.status(500).json({ message: "Order history error" });
  }
});

// ================= START =================
const PORT = parseInt(process.env.PORT || "3000", 10);
app.listen(PORT, "0.0.0.0", async () => {
  console.log("[dotenv] injected");
  console.log("🚀 Server đang chạy tại:");
  console.log(`   • http://localhost:${PORT}`);
  console.log(`   • http://10.0.2.2:${PORT} (Android emulator)`);
  console.log(`   • VNPay RETURN_URL: ${VNP_RETURN_URL}`);
  console.log(`   • VNPay IPN_URL   : ${VNP_IPN_URL}`);

  try {
    const pool = await getPool();
    const r = await pool
      .request()
      .query("SELECT @@SERVERNAME AS server_name, DB_NAME() AS db_name");
    console.log(`🟢 DB READY → server=${r.recordset[0].server_name}, db=${r.recordset[0].db_name}`);
  } catch (err) {
    console.error("🔴 DB NOT READY:", err?.message || err);
  }
});
