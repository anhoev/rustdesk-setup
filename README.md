# rustdesk-setup

Cài RustDesk lên máy Windows và trỏ thẳng về server RustDesk riêng `rustdesk.atcgroup.cc`, bằng một lệnh.

## Dùng

Mở **PowerShell** trên máy Windows (không cần mở bằng quyền Admin, script tự xin quyền), gõ lệnh này rồi bấm Enter:

```powershell
irm https://atcgroup.cc/rd | iex
```

Nhớ gõ cả `https://`. Nếu link ngắn hỏng, dùng link dài; link này lấy cùng file thẳng từ GitHub:

```powershell
irm https://raw.githubusercontent.com/anhoev/rustdesk-setup/main/install.ps1 | iex
```

1. Windows hỏi quyền Administrator: bấm **Yes**, sau đó làm tiếp ở cửa sổ PowerShell mới mở ra.
2. Gõ **mật khẩu cố định** hai lần. Khi gõ, màn hình không hiện ký tự nào; đó là bình thường.
3. Chờ khoảng 1 phút. Cuối cùng màn hình hiện **RustDesk ID**, đồng thời ID đã được copy sẵn vào clipboard.

Máy dùng để điều khiển (PC khác, Mac, điện thoại) cũng phải trỏ về cùng server với cùng Key:
mở RustDesk → ⋮ cạnh ID → Network → ID Server `rustdesk.atcgroup.cc`, Key như trong `install.ps1`.

## Điều khiển từ Chrome, không cần cài gì

Server hỗ trợ bản web của RustDesk qua WSS (`wss://rustdesk.atcgroup.cc/ws/id` và `/ws/relay`).

1. Mở **https://rustdesk.com/web** trong Chrome, Edge hoặc trình duyệt khác.
2. Bấm ⋮ (góc trên bên phải) → **Network** → **ID/Relay server**. Điền ID server `rustdesk.atcgroup.cc`
   và Key như trong `install.ps1`, để trống API server rồi bấm **OK**. Dòng cảnh báo màu cam về HTTP có thể bỏ qua:
   trang web luôn nối tới server bằng WSS. Trình duyệt nhớ cài đặt này cho những lần sau.
3. Gõ ID của máy cần điều khiển → Enter → nhập mật khẩu cố định.

Trình duyệt chỉ làm bên điều khiển; máy bị điều khiển vẫn phải cài RustDesk bằng lệnh ở trên. Nếu không nối thẳng
được bằng WebRTC, sau khoảng 2,5 giây kết nối tự chuyển sang đi qua relay của server. Mã của trang web tải từ
rustdesk.com.

## Script làm những gì

- Tải RustDesk chính thức từ GitHub, so SHA-256; nếu không khớp thì dừng, không cài.
- Cài RustDesk thành service Windows: tự chạy khi bật máy và vào được cả màn hình đăng nhập.
  Nếu máy đã có bản bằng hoặc mới hơn thì bỏ qua bước cài.
- Đặt mật khẩu cố định, ghi ID Server, Relay Server và Key, rồi kiểm lại trong file cấu hình của service.
- In ID ra màn hình và thử hai cổng 21116, 21117 tới server.

Chạy lại trên cùng một máy vẫn an toàn: script chỉ ghi lại mật khẩu và cấu hình server.

## Cài không cần người gõ (RMM, Intune)

Chạy bằng quyền Administrator hoặc SYSTEM, đặt biến môi trường `RUSTDESK_PASSWORD` trước khi chạy:

```powershell
$env:RUSTDESK_PASSWORD = '...'; irm https://atcgroup.cc/rd | iex
```

## Link ngắn `atcgroup.cc/rd`

Link ngắn là Cloudflare Worker `rustdesk-short-link` (mã ở `short-link/`), gắn route `atcgroup.cc/rd`.
Worker tự tải `install.ps1` từ nhánh `main` rồi trả về cho máy, không chuyển hướng sang GitHub. Nhờ vậy máy chỉ
nói chuyện với Cloudflare; Windows PowerShell 5.1 đời cũ chưa bật TLS 1.2 vẫn tải được script. Gõ `http://` thì
Worker chuyển sang `https://`.
Push lên `main` sẽ có hiệu lực sau vài phút (GitHub cache khoảng 5 phút, Worker cache thêm 60 giây).

- Deploy: `cd short-link && CLOUDFLARE_ACCOUNT_ID=<account> npx --yes wrangler@4 deploy`.
  Wrangler cần đăng nhập OAuth có quyền ghi `workers_scripts` và `workers_routes`.
- Gỡ: `npx --yes wrangler@4 delete --name rustdesk-short-link`. Sau khi gỡ, `atcgroup.cc/rd` trả 404 như trước.

## Lên bản RustDesk mới

Sửa `$version` và hai giá trị SHA-256 trong `install.ps1`. Lấy SHA-256 ở trường `digest` của
`https://api.github.com/repos/rustdesk/rustdesk/releases/tags/<version>`. CI trên Windows sẽ kiểm cú pháp bằng
Windows PowerShell 5.1 và so hai SHA-256 với GitHub mỗi lần push.

## Gỡ RustDesk

Trong PowerShell mở bằng quyền Admin:

```powershell
& "$env:ProgramFiles\RustDesk\rustdesk.exe" --uninstall
```

## Lưu ý

- Key trong script là khoá **công khai** của server; mọi máy client đều cần nó. Nhưng vì repo này public, ai đọc
  được repo cũng có thể dùng server làm relay. Nếu server bị dùng lạ: tạo key mới trên server (xoá `id_ed25519*`,
  khởi động lại hbbs/hbbr), sửa Key trong script, rồi chạy lại script trên từng máy.
- `irm … | iex` chạy code của repo này với quyền Admin. Chỉ cấp quyền ghi repo cho người tin cậy.
- File `install.ps1` chỉ dùng ký tự ASCII, vì Windows PowerShell 5.1 đọc file không có BOM theo bảng mã ANSI.
  Vì vậy chữ tiếng Việt trong script không có dấu.
