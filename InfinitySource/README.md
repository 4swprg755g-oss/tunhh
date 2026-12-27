# 3105 Infinity 9.8 cho Builder

Gói dự án iOS 16+ dành cho Infinity Builder. Tại thư mục gốc có MidnightInfinity.xcodeproj, scheme MidnightInfinity và bản mô tả XcodeGen project.yml. Dự án có sẵn tài nguyên và không cần thư viện ngoài.

## Dùng trên điện thoại

1. Trong Builder 9.3, chọn ZIP Infinity-9.8-Xcode.zip nguyên vẹn. Trong Builder 9.8, bản này đã được nạp sẵn.
2. Kiểm tra trạng thái Sẵn sàng, loại Xcode và đường dẫn InfinitySource/MidnightInfinity.xcodeproj/project.pbxproj trong Xem mã nguồn.
3. Chọn kho riêng mà bạn có quyền ghi. Nhập token trực tiếp trong Builder. Không đưa token vào ZIP, vào mã nguồn hoặc gửi qua tin nhắn. Để trống ô Xcode scheme hoặc nhập MidnightInfinity.
4. Xem lại danh sách thay đổi trước khi xác nhận tạo commit và chạy GitHub Actions. Bản tải về từ Actions có Infinity.ipa chưa ký. Cần ký hợp lệ trước khi cài lên máy.

Builder lưu nguồn ở InfinitySource và chỉ chạy workflow quản lý bởi Builder. Nếu giải nén vào thư mục gốc của kho riêng thay vì dùng Builder, có thể chọn Build 3105 Infinity 9.8 trong GitHub Actions. Workflow này dùng đúng dự án Xcode có sẵn. Trên Mac, mở MidnightInfinity.xcodeproj. Không cần chạy XcodeGen.

## Phạm vi

Bản độc lập này có mã gói com.tuan2319v.midnight.infinity. Nếu đã cài bản Infinity cũ cùng mã gói, hãy sao lưu các tệp của bạn trước khi cập nhật. Ứng dụng dùng lại ContentView.swift và DesignSystem.swift từ ZIP 3105, cùng giao diện Infinity 9.7, bộ chỉnh mô hình, trình quản lý tệp và trình duyệt dữ liệu cục bộ.

Tab Dữ liệu chỉ đọc thư mục của ứng dụng, bản xuất và thư mục bạn cấp quyền bằng Tệp. Tính năng liệt kê vùng riêng của mọi ứng dụng, cài bản vá .3105 và kho gói của phiên bản 3105 gốc không được tích hợp. ZIP này không thay thế bộ nguồn OGIOS-BUILD gốc. Giữ bản 3105 đó riêng nếu cần các tính năng này.

Khi chuyển tab, phiên chỉnh sửa được giữ lại. Để mở tệp, chọn Nguồn hoặc Infinity → Nạp tệp. Để liên kết thư mục avatar, chọn đúng thư mục mà iOS cho phép trong Tệp. AIM và AIM R8 hoạt động trên tệp mô hình cục bộ. Chưa xác nhận tác dụng trong game.

Đã kiểm tra cấu trúc dự án và đường dẫn tệp. Việc biên dịch, ký và kiểm tra trên iPhone cần môi trường Apple.
