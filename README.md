# 🎬 Flutter Movie App

A new Flutter project.
> 📱 Đồ án **Lập Trình Di Động** – ứng dụng đặt vé xem phim tích hợp chọn ghế, combo bắp nước và thanh toán.

## Getting Started
## ✨ Giới thiệu

This project is a starting point for a Flutter application.
**Flutter Movie App** là ứng dụng mobile hỗ trợ người dùng:
- 🎞️ Xem danh sách phim đang chiếu
- 🕒 Chọn suất chiếu phù hợp
- 💺 Chọn ghế trực tiếp trên sơ đồ rạp
- 🍿 Mua thêm combo/bắp nước
- 🛒 Quản lý giỏ hàng và thanh toán
- 🧾 Theo dõi lịch sử đơn hàng

A few resources to get you started if this is your first Flutter project:
## 🧩 Chức năng chính

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)
- 🔐 **Đăng ký / Đăng nhập** tài khoản
- 🏠 **Trang chủ phim** và thông tin chi tiết phim
- 📅 **Đặt vé theo suất chiếu**
- 💳 **Thanh toán** (bao gồm luồng VNPay WebView)
- ✅ **Hiển thị vé thành công** sau khi đặt
- 📦 **Lịch sử đơn hàng** và chi tiết đơn

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
## 🛠️ Công nghệ sử dụng

- 💙 **Flutter** (Dart)
- 🧱 Kiến trúc nhiều màn hình (`pages`, `services`, `model`)
- 🌐 Tích hợp backend qua API/`server.js`
- 🗄️ SQL script mẫu: `cinema.sql`

## 📂 Cấu trúc thư mục (rút gọn)

```text
flutter_movie_app/
├── lib/
│   ├── main.dart
│   ├── model/
│   ├── pages/
│   └── services/
├── assets/
├── server.js
├── pubspec.yaml
└── README.md
```

## 🚀 Cách chạy dự án

### 1) Cài đặt môi trường
- Cài [Flutter SDK](https://docs.flutter.dev/get-started/install)
- Cài Android Studio hoặc VS Code + Flutter Extension
- Kiểm tra môi trường:

```bash
flutter doctor
```

### 2) Cài dependencies

```bash
flutter pub get
```

### 3) Chạy ứng dụng

```bash
flutter run
```

> 💡 Nếu dùng backend cục bộ, hãy cấu hình URL API trong phần `services` cho phù hợp IP máy chạy server.

## 👨‍💻 Nhóm thực hiện

- 🎓 Đồ án môn **Lập Trình Di Động**
- 🏫 Mục tiêu: xây dựng ứng dụng đặt vé phim hoàn chỉnh từ giao diện đến quy trình thanh toán
