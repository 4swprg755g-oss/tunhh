# 3105 Infinity 9.9 cho iPhone và iPad

Ứng dụng iOS 16 trở lên. Mã gói mặc định là `com.tuan2319v.midnight.infinity`. Đây là bản phát triển riêng từ Infinity 9.8. ZIP OGIOS gốc được giữ riêng. Nếu thiết bị đã có bản Infinity cùng mã gói, hãy sao lưu dữ liệu quan trọng trước khi cài.

## Chỉnh đầu và cổ trong tệp

1. Chọn **Trang chủ → Nạp từ Tệp** hoặc **Avatar → AIM R8 → Nạp từ Tệp**. Có thể mở assetindexer UnityFS chưa nén, kể cả bản đã sửa. Tệp trực tiếp tối đa 32 MB. ZIP tối đa 16 MB cần chứa một mẫu hợp lệ. Khi chọn nhiều tệp ở R8, hãy chọn tiếp một tệp trong danh sách đã kiểm tra.
2. Chọn **Nam** hoặc **Nữ**, sau đó chọn **Đầu** hoặc **Cổ**. Tắt **Đồng bộ Nam và Nữ** để sửa riêng. Khi bật, các giá trị nhập từ thời điểm đó được ghi cho cả hai mẫu có trong tệp.
3. Dùng thanh trượt hoặc chạm vào số để nhập Float32 chính xác. Có thể dùng dấu chấm hoặc dấu phẩy. Kiểm tra HEX gốc và mới ngay dưới từng dòng. Chỉ các trục đã sửa được ghi. Tên, mã xương, góc xoay và các điểm gắn tay được giữ nguyên.
4. Chạm **Tạo tệp AIM**. Bản xuất đã kiểm tra nằm trong **Trên iPhone → 3105 Infinity → Device Storage → AIM**, mỗi lần tạo có thư mục riêng và giữ tên tệp. Mở thư mục, chia sẻ hoặc nạp vào Avatar để chỉnh tiếp. Khi nạp kết quả R8 vào Avatar, ứng dụng chuyển sang chế độ Xương và tắt ghi đè đầu, cổ bằng mẫu Avatar.
5. Trong **Tệp đã tạo**, chọn **Khôi phục** để tạo thêm một bản từ dữ liệu đầu phiên đã lưu. Tệp bên ngoài và các bản xuất cũ được giữ nguyên. Bản sao lưu trong bộ nhớ riêng của app sẽ mất khi gỡ ứng dụng. Hãy chia sẻ hoặc sao chép các tệp cần giữ.

Mục **Đối chiếu R8** so sánh hai đoạn 32 byte cách nhau 16 byte tại điểm gắn tay trái. Dữ liệu đó chứa cả tên và mã xương. Bộ chỉnh đầu, cổ xác minh riêng từng bộ xương theo tên, mã và quan hệ với thân. Có thể sửa cả khi mẫu đối chiếu khác. Với tệp đã đổi liên kết, đầu gắn thẳng vào thân có thể không di chuyển theo cổ. Ứng dụng chỉnh tệp mô hình cục bộ. Chưa xác nhận tác dụng trong trò chơi.

## Tìm dữ liệu và xem tệp

- Thẻ **Device Storage** trên Trang chủ mở thư mục cùng cấp với Infinity trong Documents. Nút thư mục có dấu cộng cho phép chọn thư mục trong Tệp. Có thể duyệt tệp và tìm ứng dụng theo tên, mã gói. Nút **R8** cạnh tệp assetindexer mở thẳng bộ chỉnh đầu và cổ.
- **Quét dữ liệu ứng dụng** đọc siêu dữ liệu từ bản xuất, thư mục ứng dụng và danh sách sao lưu. Trình quét đọc thêm một cấp trong các nhóm như App Data. Mục chỉ có tên chưa có thư mục để mở. Thư mục xuất AIM luôn thuộc Infinity, kể cả khi bạn đang xem một nguồn ngoài.
- Chỉ các thư mục mà iOS cấp quyền được đọc. Không có quyền tự động truy cập vùng riêng của mọi ứng dụng trên máy. Thư mục Device Storage mới tạo có thể trống. Để quét dữ liệu cũ, chọn thư mục chứa bản xuất của bạn.

## Dựng ứng dụng

- **Builder 9.9** có sẵn ZIP. Có thể tải lại ZIP hoặc nạp ZIP riêng. Dùng kho GitHub bạn có quyền quản lý. Token chỉ nhập trực tiếp trong Builder. Kiểm tra danh sách thay đổi trước khi xác nhận. Builder dùng thư mục InfinitySource và một workflow riêng.
- **Xcode trên macOS** mở MidnightInfinity.xcodeproj và chọn scheme MidnightInfinity. Thiết lập signing bằng tài khoản và mã gói bạn có quyền dùng. Cũng có project.yml cho XcodeGen.
- **GitHub Actions** khi giải nén ZIP vào gốc kho riêng, chạy workflow Build 3105 Infinity 9.9. Tệp Infinity.ipa do workflow đóng gói chưa ký. Cần ký hợp lệ trước khi cài đặt.

Môi trường kiểm tra Linux chạy các phép thử Swift về đọc, sửa, lưu và khôi phục dữ liệu cùng kiểm tra cấu trúc dự án. Cần macOS có Xcode và thiết bị iOS để xác nhận giao diện, quyền truy cập của nhà cung cấp tệp và việc cài đặt.
