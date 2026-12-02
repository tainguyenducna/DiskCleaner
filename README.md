# DiskCleaner

App macOS (SwiftUI) quét các mục chiếm dung lượng trên máy, cho chọn bằng checkbox rồi xóa. Có thêm phần gỡ ứng dụng kèm dữ liệu/cache của nó, dọn rác của app đã gỡ, và theo dõi RAM.

## Mục lục

- [Build và cài đặt](#build-và-cài-đặt)
- [Cách dùng](#cách-dùng)
- [Hai nhóm mục](#hai-nhóm-mục)
- [Gỡ ứng dụng](#gỡ-ứng-dụng)
- [Rác app đã gỡ](#rác-app-đã-gỡ)
- [DerivedData (Xcode)](#deriveddata-xcode)
- [Bộ nhớ RAM](#bộ-nhớ-ram)
  - [Chạy ngầm (đang tắt)](#chạy-ngầm-đang-tắt)
  - [Icon trên thanh menu](#icon-trên-thanh-menu)
  - [Thông báo khi RAM căng](#thông-báo-khi-ram-căng)
- [Chỉnh danh sách quét (rules.json)](#chỉnh-danh-sách-quét-rulesjson)
- [Quy tắc an toàn](#quy-tắc-an-toàn)
- [Kiến trúc](#kiến-trúc)
  - [Cấu trúc thư mục](#cấu-trúc-thư-mục)
  - [Thêm một tính năng](#thêm-một-tính-năng)
  - [Quy ước để không làm hỏng tính năng cũ](#quy-ước-để-không-làm-hỏng-tính-năng-cũ)
- [Test](#test)

## Build và cài đặt

Cần `xcodegen` (`brew install xcodegen`).

```sh
./scripts/build.sh            # build Release vào build/
./scripts/build.sh --install  # build rồi cài vào /Applications/DiskCleaner.app
```

Muốn mở bằng Xcode: chạy `xcodegen generate` rồi mở `DiskCleaner.xcodeproj`.

Icon app nằm ở `DiskCleaner/Resources/Assets.xcassets/AppIcon.appiconset`, được vẽ bằng code. Sửa `scripts/make-icon.swift` rồi chạy lại để tạo đủ các kích thước:

```sh
swift scripts/make-icon.swift DiskCleaner/Resources/Assets.xcassets/AppIcon.appiconset
```

App không bật sandbox (cần đọc `~/Library`) và được ký ad-hoc, nên chỉ dùng trên máy này, không đưa lên App Store được.

## Cách dùng

Sidebar bên trái có 5 mục: **Dọn hệ thống**, **Gỡ ứng dụng**, **Rác app đã gỡ**, **DerivedData**, **Bộ nhớ RAM**.

App không tự làm gì khi mở: mỗi màn hiện nút **Quét**, chỉ quét khi bạn bấm (hoặc `⌘R`). Màn Bộ nhớ RAM chỉ đọc số liệu trong lúc đang mở màn đó. Đóng cửa sổ là app thoát hẳn.

Phần dưới đây là cho Dọn hệ thống.

1. Bấm **Quét**. `⌘R` để quét lại.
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

## Gỡ ứng dụng

Bấm **Quét** để liệt kê app trong `/Applications` và `~/Applications` (kể cả thư mục con), kèm dung lượng app + dữ liệu. Màn Rác app đã gỡ dùng chung lần quét này.

- Lọc **Tất cả / Ít dùng** (không mở trong 90 ngày) **/ App Store**, tìm theo tên hoặc bundle ID, sắp xếp theo dung lượng, tên, lần mở cuối.
- Chọn một app để xem các file liên quan trong `~/Library`, gom theo loại: Cache, Log, Application Support, Preferences (cả `ByHost`), Containers, Group Containers, Application Scripts, Saved Application State, HTTPStorages/WebKit/Cookies, LaunchAgents.
- **Chọn nhanh**: *Gỡ hoàn toàn* (app + dữ liệu), *Reset app* (chỉ dữ liệu, giữ app), *Chỉ xóa cache*.
- Nút đổi thành **Gỡ cài đặt** khi bundle app được chọn, **Xóa dữ liệu đã chọn** khi không.

Cách nhận diện file của app:

| Cách khớp | Ví dụ | Chọn sẵn |
|---|---|---|
| Tên bắt đầu bằng bundle ID của app hoặc của helper/extension bên trong app (bỏ tiền tố team ID, `group.`, đuôi file, UUID của `ByHost`) | `Caches/com.microsoft.VSCode.ShipIt`, `Group Containers/6N38VWS5BX.ru.keepcoder.Telegram` | Có |
| Thư mục trùng đúng tên app (chỉ trong Application Support, Caches, Logs, dữ liệu web), tên đó chỉ thuộc một app | `Application Support/Code` | Có, ghi chú "Khớp theo tên app" |
| Chỉ trùng tiền tố nhà phát triển và chỉ một app dùng tiền tố đó | `Group Containers/…group.com.shazam` | Không, ghi chú màu cam |

Khi nhiều bundle ID cùng khớp thì lấy ID dài nhất, nên file của `com.google.Chrome.canary` không bị tính cho Chrome.

Cách xóa: app và dữ liệu chuyển vào Thùng rác; cache và log xóa vĩnh viễn. App thuộc quyền root (App Store, bộ cài `.pkg`) được chuyển vào Thùng rác qua Finder nên macOS sẽ hỏi mật khẩu quản trị và lần đầu hỏi quyền cho DiskCleaner điều khiển Finder.

App đang chạy (chấm xanh) không gỡ hay xóa dữ liệu được; bấm **Thoát app** trước.

## Rác app đã gỡ

File trong các thư mục `~/Library` ở trên mà không thuộc app nào đang cài, gom theo bundle ID. Một mục được coi là rác khi:

- Tên có dạng bundle ID (`com.vendor.app`, ít nhất 3 phần; trong Containers thì 2 phần), không phải `com.apple.*` hay `is.workflow.*` (app Phím tắt).
- Không khớp app nào trong `/Applications`, `~/Applications`, app đang chạy, và Launch Services cũng không biết app nào có bundle ID đó (trừ bản nằm trong Thùng rác).
- Với LaunchAgent: chương trình nó chạy không còn trên máy (để không đụng vào dịch vụ Homebrew…).
- Nhóm có ít nhất một mục không phải cache/log/dữ liệu web. Cache của công cụ dòng lệnh (SwiftPM, Sentry…) để mục Dọn hệ thống xử lý.

Nhóm có cùng nhà phát triển với app đang cài (vd. `com.microsoft.office` khi còn Excel) có cảnh báo màu cam và không được **Chọn hết**, vì có thể là dữ liệu dùng chung.

## DerivedData (Xcode)

Dung lượng build của Xcode theo từng project, nằm ở `~/Library/Developer/Xcode/DerivedData` (hoặc thư mục tùy chỉnh trong Xcode ▸ Settings ▸ Locations nếu là đường dẫn tuyệt đối). Bấm **Quét** để bắt đầu.

- **Project**: mỗi thư mục `<Tên>-<mã>` một dòng, đọc `info.plist` để biết file project (`.xcodeproj`/`.xcworkspace`) và lần mở cuối.
  - **Project đã bị xóa**: file project không còn trên máy (xóa hoặc di chuyển) – dữ liệu này sẽ không bao giờ được dùng lại, xóa thoải mái.
  - **Lâu không mở**: không mở trong Xcode quá 30 ngày.
- **Cache dùng chung**: `ModuleCache.noindex`, `SDKExplicitPrecompiledModules`, `SymbolCache.noindex`… Xóa thì mọi project build chậm hơn ở lần đầu.
- **Chọn nhanh**: project đã bị xóa / không mở > 30 ngày (gồm cả đã bị xóa) / tất cả / bỏ chọn.
- Chuột phải: Hiện trong Finder, Mở project trong Xcode, Hiện project trong Finder.
- Xóa **vĩnh viễn** (không qua Thùng rác, vì Xcode tự tạo lại). Lần build đầu sau khi xóa sẽ lâu hơn, Swift Package phải tải lại.
- Khi Xcode đang chạy, màn hình nhắc: xóa DerivedData của project đang mở thì lần build tới build lại từ đầu; nếu đang build có thể báo lỗi, build lại là được.

DerivedData vẫn được bảo vệ ở mọi màn khác (xem [Quy tắc an toàn](#quy-tắc-an-toàn)).

## Bộ nhớ RAM

macOS tự quản lý RAM: RAM trống ít là bình thường, phần "Cache file" được trả lại cho app ngay khi cần. Dấu hiệu thật sự thiếu RAM là **áp lực bộ nhớ** chuyển sang *Cao*/*Nghiêm trọng*, phần **Đã nén** lớn và **Swap** tăng dần. Vì vậy cách hiệu quả là thoát app đang giữ nhiều RAM, không phải "dọn RAM".

- **Tổng quan** (cập nhật mỗi 2 giây trong lúc mở màn này, số liệu giống Activity Monitor): đang dùng / tổng, áp lực bộ nhớ, thanh phân loại App / Hệ thống (wired) / Đã nén / Cache file / Trống, Swap, biểu đồ 3 phút gần nhất. Khi bật chạy ngầm, sidebar hiện thêm % RAM đang dùng.
- **Đang dùng nhiều RAM** (cập nhật mỗi 3 giây khi đang mở màn này): app gộp cả tiến trình helper (vd. 34 tiến trình của Chrome thành một dòng), tiến trình dòng lệnh để riêng.
  - **Thoát**: như `⌘Q`, app có thể hỏi lưu tài liệu. Chuột phải → **Buộc thoát…** (mất dữ liệu chưa lưu, có xác nhận).
  - Không thoát được: thành phần macOS (`/System/Library`, `/usr`, …; vd. Finder, loginwindow), tiến trình của user khác, chính DiskCleaner. Mặc định ẩn, tích **Hiện tiến trình hệ thống** để xem.
- **Giải phóng cache RAM…**: chạy `/usr/sbin/purge` (hỏi mật khẩu quản trị). Chỉ xóa cache file, không làm app dùng ít RAM hơn; sau đó máy có thể chậm một chút vì phải đọc lại file.

### Chạy ngầm (đang tắt)

Icon trên thanh menu, thông báo khi RAM căng và "Mở cùng macOS" đều cần app chạy ngầm. Chạy ngầm tốn khoảng 1–2% một nhân CPU và ~60 MB RAM (đo bản Debug), nên đang **tắt**. Code và test vẫn giữ nguyên.

Bật lại: đổi `FeatureFlags.backgroundMonitoring` trong `DiskCleaner/Core/FeatureFlags.swift` thành `true` rồi build lại. Khi bật:

- App theo dõi RAM từ lúc mở; đóng cửa sổ không thoát app.
- Hiện icon thanh menu, công tắc thông báo, mục **View → Hiện % RAM trên thanh menu**.

Hai mục dưới đây mô tả hành vi khi đã bật.

### Icon trên thanh menu

Thanh menu hiện `% RAM đang dùng`; icon đổi thành dấu cảnh báo khi áp lực bộ nhớ lên Cao. Bấm vào để mở panel: thanh RAM, áp lực, swap, 5 app dùng nhiều RAM nhất (có nút **Thoát**), công tắc thông báo, **Hiện trên thanh menu**, **Mở cùng macOS**, **Mở DiskCleaner**, **Thoát**.

- Đóng cửa sổ chính không thoát app: icon và thông báo vẫn chạy. Thoát hẳn bằng `⌘Q` hoặc nút **Thoát** trong panel.
- Ẩn/hiện icon: trong panel, hoặc menu **View → Hiện % RAM trên thanh menu**.
- **Mở cùng macOS** dùng Login Items của hệ thống; nên cài app vào `/Applications` (`./scripts/build.sh --install`) trước khi bật.

### Thông báo khi RAM căng

Bật/tắt ở màn Bộ nhớ RAM hoặc trong panel (mặc định bật). Lần đầu macOS hỏi quyền gửi thông báo.

- Chỉ báo khi áp lực bộ nhớ ở mức Cao/Nghiêm trọng **3 lần đo liên tiếp** (khoảng 6 giây), để RAM vọt lên chốc lát không gây báo nhầm.
- Nội dung: RAM đang dùng, swap, 3 app dùng nhiều nhất. Bấm vào thông báo để mở màn Bộ nhớ RAM.
- Mỗi 15 phút chỉ báo một lần, kể cả khi áp lực lên xuống liên tục; riêng khi chuyển từ Cao lên Nghiêm trọng thì báo ngay.
- Nếu macOS đang chặn thông báo của DiskCleaner, app hiện nhắc kèm nút mở System Settings → Notifications.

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

- `~/Library/Developer/Xcode/DerivedData` luôn được bảo vệ (hard-code trong `PathGuard`), kể cả khi xóa khỏi `rules.json`. Ngoại lệ duy nhất là màn **DerivedData**: nó dùng `PathGuard.openingContents(of:)`, chỉ cho xóa các mục **bên trong** DerivedData; chính thư mục DerivedData, các thư mục cha và các đường dẫn bảo vệ khác vẫn bị chặn.
- Không xóa một đường dẫn được bảo vệ, bất kỳ thứ gì nằm trong nó, hay thư mục cha chứa nó (vd. `~/Library/Developer/Xcode`).
- Chỉ xóa được thứ nằm trong thư mục home, không xóa chính `~`. Symlink bị bỏ qua.
- `PathGuard` kiểm tra lại một lần nữa ngay trước khi xóa.
- App chỉ được gỡ khi là bundle `.app` thật (không phải symlink) nằm trong `/Applications` hoặc `~/Applications`, không nằm trong bundle khác, không có cờ SIP `restricted` (Safari…) và không phải chính DiskCleaner. File dữ liệu của app vẫn qua các luật ở trên.

## Kiến trúc

### Cấu trúc thư mục

```
DiskCleaner/
  App/                  Điểm vào: DiskCleanerApp (cửa sổ + icon thanh menu), AppDelegate (khởi động, click
                        thông báo), AppState, RootView (sidebar), MenuBarViews, LaunchAtLogin,
                        Feature (protocol Feature/MenuBarProviding + FeatureRegistry)
  Core/                 Dùng chung, không biết tới tính năng cụ thể
    Config/             Rules, RulesStore (rules.json)
    FeatureFlags.swift  cờ bật/tắt tính năng (chạy ngầm)
    FileSystem/         PathGuard, FileRemover (FileOperation), DiskUsage (du)
    Operations/         OperationReport, OperationRunner (chạy từng thao tác, gom lỗi)
    System/             Shell (Process), UserNotifier (thông báo macOS)
    UI/                 Banner, ReportView, ScanPrompt, AppIcon, Tag, Binding(contains:in:)
    Formatting.swift    định dạng dung lượng, ngày, đường dẫn
  Features/             Mỗi tính năng một thư mục: <Tên>Feature, <Tên>Model, Models/, Services/, Views/
    SystemCleanup/      Dọn hệ thống: CleanupScanner, SimulatorService
    Uninstaller/        Gỡ ứng dụng + Rác app đã gỡ: AppCatalog, LibraryIndex, RelatedFileMatcher, AppScanner
    DerivedData/        DerivedData của Xcode: DerivedDataScanner
    Memory/             Bộ nhớ RAM: MemoryStats, ProcessMonitor, MemoryActions, PressureAlertPolicy
  Resources/            rules.json (cấu hình mặc định), Assets.xcassets (icon app)
DiskCleanerTests/       Unit test (Swift Testing)
project.yml             cấu hình XcodeGen
scripts/                build.sh, test.sh, make-icon.swift
```

Luồng phụ thuộc chỉ đi một chiều: `App → Features → Core`. Tính năng không gọi lẫn nhau; thứ dùng chung thì đưa xuống `Core`.

### Thêm một tính năng

1. Tạo `DiskCleaner/Features/<Tên>/` với model (`@Observable`), service và view.
2. Tạo class `<Tên>Feature: Feature` khai báo `id`, `title`, `systemImage`, `group` (nhóm sidebar), `makeView()`; tùy chọn `badge` (chữ bên phải dòng sidebar) và `start()` (việc chạy nền, chỉ được gọi khi `FeatureFlags.backgroundMonitoring` bật; không dùng để quét). Muốn có mặt trên thanh menu thì conform `MenuBarProviding`. Muốn gửi thông báo thì dùng `UserNotifier.post(... featureID: id)`, bấm vào thông báo sẽ mở đúng tính năng.
3. Thêm một dòng vào `FeatureRegistry.makeAll()` trong `App/Feature.swift`.
4. Thêm test trong `DiskCleanerTests/`, chạy `./scripts/test.sh`.

Không cần sửa `RootView` hay code của tính năng khác. Hai tính năng có thể dùng chung một model bằng cách tạo model trong `FeatureRegistry` rồi truyền vào (như Gỡ ứng dụng và Rác app đã gỡ).

### Quy ước để không làm hỏng tính năng cũ

- **Mọi thao tác xóa file đi qua `FileRemover`**, để `PathGuard` luôn được kiểm tra. Không gọi thẳng `FileManager.removeItem`/`trashItem` trong tính năng.
- Thao tác riêng của một tính năng (vd. `simctl` của simulator) nằm trong service của tính năng đó, không thêm case vào `FileOperation` của Core.
- Tách phần đọc hệ thống (ổ đĩa, `NSWorkspace`, libproc) khỏi phần quyết định để test được: vd. `RelatedFileMatcher` nhận `SystemChecks` có thể thay trong test, `ProcessMonitor.group` là hàm thuần.
- `PathGuard`, `CleanupScanner`, `AppCatalog`, `LibraryIndex` nhận `home` qua tham số; test chạy trong thư mục tạm (`TempHome`), không đụng vào `~` thật.
- Khi sửa logic cũ, chạy test trước và sau; thêm test cho đúng trường hợp vừa sửa.
- **App không tự làm gì.** Quét chỉ chạy khi người dùng bấm nút (dùng `ScanPrompt` cho màn chưa quét); việc theo dõi chỉ chạy trong `.task` của màn đang hiện, hoặc trong `start()` khi bật chạy ngầm.
- Tính năng đã làm nhưng tạm tắt thì để sau một cờ trong `FeatureFlags`, không xóa code.
- **Binding/setter chỉ báo thay đổi khi giá trị thật sự khác.** AppKit hay ghi lại cùng một giá trị (vd. `isInserted` của icon thanh menu); nếu mỗi lần ghi đều làm SwiftUI dựng lại scene thì app quay vòng 100% CPU. Xem `AppState.showMenuBarBinding`. Không dùng `@AppStorage` trong `App` cho binding của scene.
- Nhãn của `MenuBarExtra` chỉ để `Image` + `Text` thuần, không đặt view tự chế có modifier/`onChange` vào đó.
- Sau khi thêm thứ chạy nền hoặc sửa scene, mở app và xem CPU (`ps -o %cpu= -p <pid>`) khi đứng yên phải gần 0%.

## Test

```sh
./scripts/test.sh
```

60 test (Swift Testing) chạy trong vài giây, chia theo suite:

| Suite | Khóa lại hành vi |
|---|---|
| `PathGuard` | chỉ xóa trong home, đường dẫn bảo vệ + cha/con của nó, DerivedData, symlink, luật cho bundle `.app` (SIP, lồng nhau, ngoài Applications) |
| `FileRemover` | xóa được thứ cho phép, từ chối và giữ nguyên thứ bị chặn, `emptyFolder` giữ thư mục |
| `CleanupScanner` | `skip`, `hiddenOnly`, `minSizeMB`, `keepNewest`, đường dẫn bảo vệ, `fixedItems`, Thùng rác chạy trước |
| `RelatedFileMatcher` | chuẩn hóa tên, khớp bundle ID / helper / team ID, ID dài nhất thắng, khớp theo tên và nhà phát triển, các luật lọc rác app đã gỡ |
| `ProcessMonitor` | gộp helper vào app, bảo vệ tiến trình hệ thống, đọc số liệu RAM thật |
| `DerivedData` | DerivedData bị chặn mặc định, mở khóa hẹp chỉ cho xóa bên trong (không xóa được gốc, thư mục cha, đường dẫn bảo vệ khác), đọc `info.plist`, nhận project đã bị xóa, nhận dạng thư mục project, bỏ qua symlink |
| `Memory alerts` | không báo khi chỉ vọt lên chốc lát, báo một lần khi kéo dài, báo ngay khi lên Nghiêm trọng, thời gian chờ 15 phút kể cả khi áp lực lên xuống |

Khi chạy test, app mở cửa sổ trống (không quét, không theo dõi RAM, không có icon thanh menu).
