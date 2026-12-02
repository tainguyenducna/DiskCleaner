# DiskCleaner

App macOS (SwiftUI) quét các mục chiếm dung lượng trên máy, cho chọn bằng checkbox rồi xóa.

## Mục lục

- [Build và cài đặt](#build-và-cài-đặt)
- [Cách dùng](#cách-dùng)
- [Hai nhóm mục](#hai-nhóm-mục)
- [Chỉnh danh sách quét (rules.json)](#chỉnh-danh-sách-quét-rulesjson)
- [Quy tắc an toàn](#quy-tắc-an-toàn)
- [Cấu trúc code](#cấu-trúc-code)

## Build và cài đặt

Cần `xcodegen` (`brew install xcodegen`).

```sh
./scripts/build.sh            # build Release vào build/
./scripts/build.sh --install  # build rồi cài vào /Applications/DiskCleaner.app
```

Muốn mở bằng Xcode: chạy `xcodegen generate` rồi mở `DiskCleaner.xcodeproj`.

App không bật sandbox (cần đọc `~/Library`) và được ký ad-hoc, nên chỉ dùng trên máy này, không đưa lên App Store được.

## Cách dùng

1. Mở app, app tự quét khi khởi động. `⌘R` để quét lại.
2. Tích chọn từng mục, hoặc bấm **Chọn hết** ở đầu mỗi nhóm.
3. Bấm **Xóa các mục đã chọn** (`⌘⌫`) rồi xác nhận.
4. Chuột phải lên một mục để:
   - **Hiện trong Finder**
   - **Erase simulator**: xóa app và dữ liệu nhưng giữ lại máy ảo (chỉ có với simulator)

Muốn quét và dọn được Thùng rác thì cấp **Full Disk Access** cho DiskCleaner (System Settings → Privacy & Security → Full Disk Access). App ký ad-hoc nên mỗi lần build lại có thể phải cấp lại quyền.

## Hai nhóm mục

| Nhóm | Nội dung | Cách xóa |
|---|---|---|
| An toàn | Cache trong `~/Library/Caches`, npm, Gradle, `IB Support`, `DocumentationCache`, `iOS DeviceSupport` cũ, simulator không còn dùng được | Xóa vĩnh viễn |
| Cần cân nhắc | Simulator, runtime, `Application Support` lớn, thư mục ẩn lớn trong `~`, Archives, store pnpm, Thùng rác | File chuyển vào Thùng rác; simulator, runtime và Thùng rác thì xóa hẳn |

Mục chuyển vào Thùng rác chỉ giải phóng dung lượng sau khi dọn Thùng rác.

## Chỉnh danh sách quét (rules.json)

Lần chạy đầu tiên, app chép file cấu hình mặc định ra `~/Library/Application Support/DiskCleaner/rules.json`. Mở file này bằng menu **Cấu hình → Sửa danh sách quét**, sửa xong bấm **Quét lại**. Không cần build lại app.

- `protectedPaths`: các đường dẫn không bao giờ bị quét hay xóa.
- `fixedItems`: từng đường dẫn cụ thể (`title`, `path`, `category`, `group`: `safe`/`review`, `note`).
- `folderScans`: quét các thư mục con trực tiếp của `path`.
  - `minSizeMB`: ẩn mục nhỏ hơn mức này.
  - `hiddenOnly`: chỉ lấy thư mục bắt đầu bằng dấu `.`.
  - `skip`: tên cần bỏ qua, dùng glob (`com.apple.*`).
  - `keepNewest`: chuyển mục mới nhất sang nhóm cần cân nhắc.

Nếu file bị lỗi cú pháp, app báo lỗi và dùng cấu hình mặc định. Menu **Khôi phục danh sách mặc định** sẽ ghi đè file bằng bản gốc.

## Quy tắc an toàn

- `~/Library/Developer/Xcode/DerivedData` luôn được bảo vệ (hard-code trong `PathGuard`), kể cả khi xóa khỏi `rules.json`.
- Không xóa một đường dẫn được bảo vệ, bất kỳ thứ gì nằm trong nó, hay thư mục cha chứa nó (vd. `~/Library/Developer/Xcode`).
- Chỉ xóa được thứ nằm trong thư mục home, không xóa chính `~`. Symlink bị bỏ qua.
- `PathGuard` kiểm tra lại một lần nữa ngay trước khi xóa.

## Cấu trúc code

```
DiskCleaner/
  App/        DiskCleanerApp, AppModel (trạng thái, quét, xóa)
  Models/     CleanItem, CleanGroup, CleanAction, Rules
  Services/   Scanner, Cleaner, PathGuard, DiskUsage (du), Shell (Process), RulesStore
  Views/      ContentView
  Resources/  rules.json (cấu hình mặc định)
project.yml   cấu hình XcodeGen
scripts/      build.sh
```
