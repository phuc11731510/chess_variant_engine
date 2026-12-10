# FairyZero trên điện thoại — chạy Colab GPU từ Termux

Tệp này hướng dẫn chạy **một đời huấn luyện** (sinh dữ liệu → huấn luyện → arena) trên máy Colab
**có GPU T4**, điều khiển hoàn toàn từ **Termux** trên Android, **không mở Chrome/Colab web**.

Công cụ: **Google Colab CLI** (`google-colab-cli`, Google phát hành 6/2026) — xin máy Colab, gửi
lệnh, tải tệp lên/xuống, trả máy, tất cả bằng dòng lệnh.

Có hai cách dùng:

| Cách | Dành cho | Tệp |
|---|---|---|
| **A. Ô lệnh (khuyên dùng)** | Tự chạy từng ô như sổ tay, **xem và sửa** mọi lệnh, mọi siêu tham số | `scripts/colab_cells/*.py` |
| B. Script tự động | Chạy nhanh cả đời bằng vài lệnh, **không** sửa được tham số | `scripts/colab_termux.sh` (mục 11) |

---

## Mục lục

1. [Bức tranh chung](#1-bức-tranh-chung)
2. [Cài đặt một lần](#2-cài-đặt-một-lần)
3. [Đăng nhập Google một lần](#3-đăng-nhập-google-một-lần)
4. [Xin máy T4 (không phải CPU)](#4-xin-máy-t4-không-phải-cpu)
5. [Lấy các ô lệnh về điện thoại](#5-lấy-các-ô-lệnh-về-điện-thoại)
6. [Xem, sửa, chạy một ô](#6-xem-sửa-chạy-một-ô)
7. [Một đời, từng ô](#7-một-đời-từng-ô)
8. [Tải tệp lên / về](#8-tải-tệp-lên--về)
9. [Sang đời tiếp theo](#9-sang-đời-tiếp-theo)
   - [9.1. Vòng lặp tự động (mục v)](#91-vòng-lặp-tự-động-mục-v)
   - [9.1b. Vòng lặp liên tục (mục w)](#91b-vòng-lặp-liên-tục-mục-w-từ-2026-11-24)
10. [Giữ Termux sống khi tắt màn hình](#10-giữ-termux-sống-khi-tắt-màn-hình)
11. [Cách B: script tự động](#11-cách-b-script-tự-động)
12. [Lệnh Colab CLI dùng tay](#12-lệnh-colab-cli-dùng-tay)
13. [Sự cố thường gặp](#13-sự-cố-thường-gặp)

---

## 1. Bức tranh chung

```
 Điện thoại (Termux)                              Máy Colab (Linux + GPU T4)
 ───────────────────                              ──────────────────────────
 fz  → menu, chọn  m                 ──────────▶   xin máy T4
 fz  → chọn  02                      ──────────▶   chạy ô 02 như một ô sổ tay
 fz  → chọn  04   (colab exec)       ──────────▶   khởi động ô 04 chạy NỀN, log /content/fz_log/04.log
      màn hình log trực tiếp (ssh) ◀──────────────  tail -F log: từng dòng hiện ngay khi in
      Ctrl+C → về menu                                ô 04 VẪN chạy tiếp
 fz  → chọn  l    (ssh)              ◀──────────────  xem tiếp log ô đang chạy
 fz  → chọn  d                    ◀──────────────  tải games_gen0.zip về điện thoại
 fz  → chọn  t                       ──────────▶   trả máy (xoá sạch /content)
```

- **Mỗi ô của sổ tay là một tệp** trong thư mục chung **`Download/FairyZero/o_lenh/`** của điện thoại
  — mở, đọc, sửa bằng **MT Manager** (hay trình quản lý tệp bất kỳ) — (`02_khoi_dong.py`,
  `04_sinh_du_lieu.py`, …), viết đúng cú pháp ô Colab (`!lệnh`, `%cd`, biến Python).
- Gõ **`fz`** trong Termux → hiện **menu** liệt kê các ô kèm tên; gõ số ô (vd `04`) → ô đó được gửi
  lên máy Colab và chạy. Trước mỗi ô, menu **ghép ô cấu hình `00_cau_hinh.py` vào đầu**, nên mọi ô
  đều biết `GEN_CURRENT`, `E`, `CURRENT_NET`, `NET_EXT`, … — giống sổ tay chạy ô cấu hình trước.
- **Mọi ô** (trừ 3 ô ngắn 01, 05, 09) chạy **nền** trên máy Colab, và menu **hiện log của ô đó
  trực tiếp** như ô sổ tay trên web. **Ctrl+C** chỉ đóng màn hình log, **ô vẫn chạy tiếp**; mất sóng
  hay đóng Termux cũng vậy. Xem lại: menu `l`. Chi tiết cơ chế: mục 6.1.
- Tải tệp giữa điện thoại và máy Colab: `colab upload` / `colab download` (thay cho `files.download`
  của sổ tay, vốn cần trình duyệt). Các ô in sẵn lệnh tải đúng đường dẫn.

---

## 2. Cài đặt một lần

### 2.1. Termux

Cài Termux từ **F-Droid** hoặc **GitHub** (bản trên Google Play đã cũ). Mở Termux.

### 2.2. Gói hệ thống

```bash
pkg update && pkg upgrade        # hỏi [Y/n] thì bấm Enter
pkg install python python-pip clang git openssh nano
```

### 2.3. Thư viện có mã máy (không tự biên dịch được trên điện thoại)

```bash
pkg install python-cryptography python-rpds-py python-pyarrow
pip install tornado
```

### 2.4. Colab CLI

```bash
pip install --only-binary=:all: \
  --extra-index-url https://termux-user-repository.github.io/pypi/ \
  "google-colab-cli==0.6.0"
```

Thay `jupyter-kernel-client` bằng bản sửa (bản gốc không chạy trên Termux):

```bash
pip install --no-deps --force-reinstall \
  "git+https://github.com/googlecolab/jupyter-kernel-client.git@f18e982c3265df5e923aa9def101ab3fd737e139"
```

### 2.5. Kiểm tra

```bash
pip check
python -c "import jupyter_kernel_client as j; print(hasattr(j,'KernelClient'))"   # phải in True
colab version
```

### 2.6. Cho Termux ghi vào bộ nhớ máy

```bash
termux-setup-storage     # Android hỏi quyền -> Cho phép
mkdir -p ~/storage/downloads/FairyZero
```

`~/storage/downloads/FairyZero` chính là thư mục **Download/FairyZero** của điện thoại — nơi để
dữ liệu và mạng tải về, mở được bằng trình quản lý tệp, chép sang máy tính được.

> Thư mục home của Termux (`~`, tức `/data/data/com.termux/files/home`) là bộ nhớ **riêng** của
> Termux: trình quản lý tệp không thấy. Vì vậy các ô lệnh và dữ liệu đều để ở `Download/FairyZero/`.

---

## 3. Đăng nhập Google một lần

Lần đầu gọi lệnh cần máy Colab, CLI in ra một **đường link** rồi chờ:

```
Go to the following link in your browser: https://accounts.google.com/o/oauth2/...
Enter the authorization code:
```

1. Nhấn giữ link → **Sao chép**, mở bằng **bất kỳ trình duyệt nào** (chỉ lần này).
2. Chọn đúng tài khoản Google dùng Colab → **Cho phép**. Trang ghi "gcloud CLI" là bình thường
   (Colab CLI mượn ứng dụng OAuth của gcloud).
3. Sao chép **mã** hiện ra, dán vào Termux sau `Enter the authorization code:`, Enter.

Thông tin đăng nhập được lưu lại; các lần sau không hỏi nữa.

### 3.1. Nhiều tài khoản Google (dùng cùng lúc, hoặc đổi khi một tài khoản hết quota GPU)

Colab CLI lấy mọi thứ từ thư mục nhà `~`: đăng nhập (`~/.config/colab-cli/token.json`), danh sách
máy (`sessions.json`), khoá ssh (`~/.ssh`). Nên menu cho **mỗi tài khoản phụ một thư mục nhà
riêng cho CLI**: `~/.fz_tk/<tên>/` (`.config/colab-cli` riêng, `.ssh` trỏ về `~/.ssh`). Mỗi tài
khoản có đăng nhập, máy, hạn mức riêng; không cần đăng xuất tài khoản này để dùng tài khoản kia.
Tài khoản **chính** vẫn là `~/.config/colab-cli` như trước.

**Thêm tài khoản:** menu `fz` → `a` → `n` → gõ tên (vd `B`) → mở link, **chọn đúng tài khoản
Google** trong trình duyệt (như mục 3). Cửa sổ đó chuyển sang dùng `B`.

**Dùng nhiều tài khoản CÙNG LÚC** — mỗi cửa sổ Termux một tài khoản:

1. Cửa sổ 1: `fz` (tài khoản chính) → `m` xin T4 → chạy ô 04…
2. Vuốt từ mép trái Termux → **NEW SESSION** → cửa sổ 2: `fz @B` → `m` → chạy ô 04… trên máy của `B`.
3. Qua lại giữa các cửa sổ bằng cùng thanh vuốt đó. Dòng đầu menu ghi `Tài khoản: B` để khỏi nhầm.

Chạy thẳng ô cũng được: `o @B 05`. `fz @<tên>` nhận cả tên của tài khoản chính (và `@chinh`).

**Tránh hai cửa sổ dùng chung một máy:** mỗi menu đang mở ghi lại nó dùng tài khoản nào
(`~/.fz_tk/.cua_so/<pid>`, tự dọn khi thoát). Mở / chọn một tài khoản đang mở ở cửa sổ khác thì menu
cảnh báo "hai cửa sổ sẽ dùng CHUNG máy 'fz'" và chỉ tiếp tục khi gõ `co`. Danh sách ở mục `a` ghi
`<- cửa sổ này` / `đang mở ở cửa sổ khác` cạnh từng tài khoản.

Mục `a` còn làm được (từ 2026-11-20 vào `a` chỉ hiện **số tài khoản theo từng loại**, tức thì, không hỏi mạng:
ví dụ `42 tài khoản`, `20 còn đủ hạn mức`, `5 đã tới giờ nạp lại`, `12 còn ít / hết`, `4 đang giữ máy`; danh sách từng
tài khoản với số thứ tự và hạn mức nằm ở lệnh `l`, nơi mới chụp lại hạn mức của các tài khoản đang giữ máy):

| Gõ | Việc |
|---|---|
| `l` | **Xem từng tài khoản**: số thứ tự, hạn mức, giờ nạp lại, tài khoản đang mở ở cửa sổ khác (màn hình cũ của `a`). Enter quay về bản tóm tắt |
| số | Cửa sổ này dùng tài khoản đó (cửa sổ khác không đổi). Tài khoản đang dùng còn giữ máy thì menu liệt kê các máy đó và hỏi: **`co`** = trả HẾT rồi đổi (chụp hạn mức trước khi trả; `/content` các máy đó mất), **`giu`** = đổi mà giữ máy (vẫn tiêu hạn mức), **Enter** = huỷ. Colab miễn phí giờ không cho chạy nhiều máy cùng lúc trên một tài khoản, nên thường chọn `co` |
| `n` | Thêm tài khoản mới |
| `r` | Đổi tên (tên nội bộ để phân biệt, vd `phuc`, `phuc2`) — cả tài khoản chính (mặc định tên `chinh`). Chữ, số, `_`, `-`, tối đa 20 ký tự. Không đổi được khi tài khoản đang mở ở cửa sổ khác |
| `x` | Đăng xuất một tài khoản (không được khi nó đang mở ở cửa sổ khác): hỏi trả máy `fz` của nó trước (nên trả — máy vẫn tiêu hạn mức tới khi Colab thu hồi), gõ `co` → xoá token; tài khoản phụ bị xoá khỏi danh sách |
| `d` | **Dò tài khoản trùng token** (từ 2026-10-01): so tệp token của mọi tài khoản trên điện thoại -- hai tên cùng một tệp token (chép nhầm khi chuyển điện thoại) thì báo `[TRÙNG]`. Chỉ so tệp, không hỏi mạng, không đổi gì. Sửa: giữ một tên, xoá tên kia (`x`) rồi thêm lại bằng đúng tệp token của tài khoản còn thiếu (hoặc `n` đăng nhập lại) |
| `t` | **Xuất token** (từ 2026-10-17) để chuẩn bị Colab trên máy tính: chọn số tài khoản → chép `token.json` của nó ra `Download/FairyZero/token_<tên>.json`. Chép tệp đó sang máy tính **bằng cáp USB**, đặt tên `D:\chess_variant\token.json` (Claude chép vào Colab CLI trong WSL rồi xoá). Tệp = mật khẩu tài khoản: không gửi qua chat/Zalo/email. Chép xong nhấn Enter → menu xoá tệp trên điện thoại (gõ `giu` nếu muốn giữ, rồi tự xoá sau) |

Tài khoản đã "cất" bằng menu cũ (`~/.config/colab-cli/luu/<tên>/`) tự thành tài khoản phụ cùng tên
khi mở `a`. Token hết hạn thì CLI hỏi đăng nhập lại như bình thường.

Làm tay (không qua menu): chạy lệnh `colab` với `HOME` của tài khoản đó, vd
`HOME=~/.fz_tk/B colab sessions`. Đăng xuất tài khoản chính = `rm -f ~/.config/colab-cli/token.json
~/.config/colab-cli/sessions.json` (các tệp khác trong thư mục đó không chứa đăng nhập).

---

## 4. Xin máy T4 (không phải CPU)

```bash
colab new -s fz --gpu T4
```

⚠ **Thiếu `--gpu T4` thì Colab cấp máy CPU** (mặc định). `fz` là tên phiên; mọi lệnh sau dùng `-s fz`.

**Chỉ thử nghiệm (chưa sinh dữ liệu thật)?** Xin máy CPU để giữ hạn mức T4: menu **`c`**. Trên máy
CPU chạy được ô 01, 02, 03, 05, 06, 09, duyệt / tải tệp, log trực tiếp; ô 04, 07, 08 dùng GPU
(`--provider cuda`, `--amp`) sẽ lỗi. Muốn chuyển sang T4: `t` (trả máy — mất `/content`) rồi `m`.
Menu `h` cho biết máy đang giữ tiêu bao nhiêu đơn vị/giờ.

Kiểm tra:

```bash
colab sessions               # các máy đang giữ
colab status -s fz           # phải có "Hardware: T4 ... Variant: GPU"
```

Nếu `colab sessions` đã có sẵn phiên `fz` từ trước thì **không cần `new` nữa** — dùng luôn (kiểm
bằng `colab status -s fz`). Phiên đó là CPU thì trả rồi xin lại:

```bash
colab stop -s fz
colab new -s fz --gpu T4
```

`colab new --gpu T4` báo lỗi hết tài nguyên = tài khoản miễn phí đã dùng hết GPU trong ngày; đợi vài
giờ đến một ngày, hoặc Colab Pro. GPU khác: `--gpu L4` / `A100` / `H100` (cần Pro / đơn vị tính toán).
Ở menu (`m`), lỗi đó (máy chủ trả `503 Service Unavailable`) in gọn một dòng thay cho cả trang
traceback, kèm giờ nạp lại đã biết của tài khoản và gợi ý `h` / `a`.

**Còn bao lâu nữa bị ngắt?** Menu **`h`**. `colab usage` chỉ in số dư đơn vị **mua** (tài khoản
miễn phí: 0) — nên menu chạy thêm `~/fz_han_muc.py`. Nó hỏi đúng nơi `colab usage` hỏi
(`/tun/m/ccu-info`) nhưng đọc **nguyên** câu trả lời: Colab CLI chỉ lấy 3 trường và bỏ trường
`freeCcuQuotaInfo` (hạn mức miễn phí còn lại, đơn vị phần nghìn; giờ nạp lại) — trường mà tiện ích
Colab cho VS Code của Google đọc:

```
== Hạn mức Colab của tài khoản ==
Máy đang giữ:  T4 (1 máy) -- đang tiêu 1.070 đơn vị/giờ
Còn lại:       4.748 đơn vị
=> Máy T4 đang giữ chạy được thêm ≈ 4 giờ 26 phút (theo mức tiêu hiện tại)
Đơn vị mua:    0.00
GPU được dùng: T4 · không được: H100, G4, A100, L4
Nạp lại lúc:   18:50 25/09 (sau 22 giờ 16 phút)
Gợi ý SECS ô 04 (trên T4): 14774 (= thời gian GPU còn lại - 20 phút để gom zip + tải về)
```

Hạn mức là **một con số chung của cả tài khoản**; mọi máy đang giữ tiêu vào nó theo mức tiêu riêng
(T4 ~1,07/giờ, CPU rất ít). Đang giữ máy CPU thì dòng `=>` cho biết máy CPU còn chạy được bao lâu
(thường vài chục giờ — giống "tối đa X giờ" trên trang web), kèm dòng "Nếu dùng T4" để biết còn bao
nhiêu giờ T4.

`python ~/fz_han_muc.py --raw` in nguyên dữ liệu API trả về để tự kiểm. Đây là API nội bộ của Google
(không có tài liệu chính thức), có thể đổi.

**Máy chủ CHỈ trả hạn mức khi tài khoản đang giữ máy** (đo 2026-09-26: không giữ máy thì câu trả lời
không có `freeCcuQuotaInfo`, dù còn hạn mức — không phải lỗi, cũng không phải dấu hiệu hết hạn mức).
Vì vậy mỗi lần đọc được, hạn mức được **chụp** lại (tệp `~/.config/colab-cli/fz_han_muc.json` trong
HOME của tài khoản đó — mỗi tài khoản một bản): tự động ở `m` (xin được máy), `h`, `t` (ngay TRƯỚC khi
trả máy) và khi mở `a`. Không giữ máy thì `h` in lần chụp gần nhất và hỏi **`d`** = xin tạm một máy
CPU tên `fzhm<số>` (~30 giây, gần như không tốn hạn mức), đọc hạn mức + giờ nạp lại, rồi trả ngay
(Ctrl+C giữa chừng vẫn trả).

Mục **`a`** → **`l`** hiện dưới mỗi tài khoản một dòng từ lần chụp gần nhất, để biết nên đổi sang tài khoản nào:

```
== Tài khoản Colab ==
giờ điện thoại 13:49 26/09 · UTC+07:00

 1  chinh (chính) ◀ đang dùng
    HẾT  T4 bị từ chối 09:40 26/09
    Nạp  02:20 27/09 · sau 12 giờ 31
    chụp lúc 09:38 26/09

 2  phuc2
    Còn  5.27 đv ≈ 4 giờ 55 T4
    Nạp  17:09 26/09 · sau 3 giờ 20
    chụp lúc 12:49 26/09
```

Mỗi dòng ≤ ~38 ký tự (vừa màn hình điện thoại, không bị gãy dòng), có màu: **xanh lá** = còn ≥ 1
giờ T4, **vàng** = còn dưới 1 giờ, **đỏ** = HẾT / chưa đăng nhập, **xanh dương** = đã tới giờ nạp
lại, **mờ** = thông tin phụ. Tắt màu: `NO_COLOR=1 fz`.

- **Giờ nạp lại** máy chủ trả là giây epoch (mốc tuyệt đối theo UTC, không phụ thuộc múi giờ); menu in
  theo **múi giờ của điện thoại**, kèm nhãn (`UTC+07:00`) — thấy nhãn sai thì chỉnh múi giờ Android.
- Đã qua giờ nạp lại kể từ lần chụp: dòng ghi `ĐÃ TỚI giờ nạp lại -- có lẽ đã có hạn mức mới`.
- Số "còn" là **lúc chụp**; tài khoản còn giữ máy (ở cửa sổ khác) thì mở lại `a` để chụp mới.

### 4.1. Nhiều máy cùng lúc (đặt tên máy)

Mỗi máy có một **tên** (mặc định `fz`); mọi thứ của menu (ô chạy, log, tải lên / về, trả máy) đi
theo tên máy của cửa sổ đó. Dòng đầu menu ghi `Máy: <tên>`.

- **Mở thẳng một máy:** `fz :may2` (tài khoản chính) hoặc `fz @B :may2` (tài khoản phụ `B`);
  chạy ô thẳng: `o :may2 04`.
- **Trong menu:** **`p`** → danh sách máy đang giữ của tài khoản (`<- cửa sổ này` / `đang mở ở cửa sổ
  khác`); gõ số = cửa sổ này dùng máy đó; gõ **tên mới** (vd `may2`) = cửa sổ này sẽ xin máy tên đó →
  rồi `m` (T4) hoặc `c` (CPU).
- **Chạy song song:** mỗi cửa sổ Termux một tên máy, vd cửa sổ 1 `fz` (máy `fz`) chạy ô 04, cửa sổ 2
  `fz :may2` → `m` → chạy ô 04 trên máy thứ hai. Hai cửa sổ chọn **cùng** tài khoản + tên máy thì
  menu cảnh báo như mục 3.1.
- **Không bao giờ xin trùng tên:** `m` / `c` từ chối nếu tên đó đang là một máy còn chạy. (Colab CLI
  không tự kiểm: `colab new` với tên đã có sẽ GHI ĐÈ phiên — máy cũ thành `?`, tiến trình giữ máy của
  nó tự dừng, Colab thu hồi máy cũ cùng `/content`.)

Lưu ý: **mỗi máy đang giữ đều tiêu hạn mức** — hai máy T4 thì hết hạn mức nhanh gấp đôi (`h` hiện
tổng mức tiêu). Tài khoản miễn phí thường chỉ được **một** GPU cùng lúc: máy T4 thứ hai có thể bị từ
chối (lỗi hết tài nguyên / hạn mức) — khi đó dùng tài khoản khác (mục 3.1) cho máy thứ hai. Máy CPU
thứ hai (`c`) thường xin được, hợp để thử.

---

## 5. Lấy các ô lệnh về điện thoại

```bash
cd ~
curl -fLO https://raw.githubusercontent.com/phuc11731510/chess_variant_engine/main/custom_engine/scripts/colab_cells/lay_ve.sh
bash lay_ve.sh
source ~/.bashrc
```

(`-f`: đường link lỗi thì `curl` báo lỗi, thay vì lưu trang `404: Not Found` vào tệp.)

`lay_ve.sh` trước hết **tự cập nhật chính nó** (tải bản mới nhất của `lay_ve.sh`, khác thì thay
và chạy lại bằng bản mới), rồi làm ba việc:

1. Cập nhật các ô trong **`Download/FairyZero/o_lenh/`** (trong Termux: `~/storage/downloads/FairyZero/o_lenh`)
   **đúng cái đã đổi, không ghi đè phần bạn đã sửa** (từ 2026-11-20, `fz_lay_ve.py`). Máy nhớ **bản gốc** của từng ô
   (`~/.fz_lay_ve/co_so/`: bản mới nhất đã lấy về lần trước) và so ba bản: bản gốc, bản của bạn (có thể bạn sửa tay, hoặc
   menu/vòng lặp đã ghi `SECS`, `GAMES`, `GEN_CURRENT` vào), và bản mới trên GitHub. Mỗi ô được xử lý một trong các cách sau
   (dòng in ra có nhãn tương ứng; ô không đổi gì thì không in):

   | Tình huống | Việc làm | Nhãn |
   |---|---|---|
   | chưa có ô đó | tải về | `[tai]` |
   | bạn không sửa, GitHub có bản mới | thay bằng bản mới | `[moi]` |
   | bạn sửa, GitHub không đổi ô đó | giữ bản của bạn | `[giu]` |
   | bạn sửa một chỗ, GitHub đổi chỗ khác | **trộn** (giữ phần bạn sửa, thêm phần mới; vd `GEN_CURRENT = 7` vẫn còn) | `[tron]` |
   | cả hai sửa **cùng một chỗ** | **không ghi đè**; bản mới lưu ở `<ô>.py.moi`, kèm lệnh thay hẳn | `[XUNG DOT]` |
   | máy chưa có bản gốc (lần đầu dùng cách này) và ô khác bản mới | **không ghi đè** (không biết bạn sửa chưa); bản mới ở `<ô>.py.moi` | `[chua ro]` |

   - **Xem trước, không ghi gì:** `bash lay_ve.sh --xem`.
   - Ép thay riêng vài ô (ghi đè cả phần bạn sửa, xoá `.moi`): `bash lay_ve.sh 05 07`.
   - Ép thay tất cả: `bash lay_ve.sh -f`.
   - `.moi` là tệp phụ, menu không thấy (nó chỉ tìm `NN_*.py`). So sánh: `diff 08_arena.py 08_arena.py.moi`.
   - Không tải được `fz_lay_ve.py` thì `lay_ve.sh` dùng cách cũ (chỉ tải ô còn thiếu; `-f` hoặc số ô để ghi đè), không báo lỗi.
   - Kiểm: `python/test_lay_ve.py` (40 mục: trộn ba bên, mọi tình huống ở bảng trên, và chạy cả `lay_ve.sh` với máy chủ giả thay GitHub).

   **Xoá một tệp ô** trong `o_lenh` thì ô đó biến khỏi menu và không chạy được nữa — menu đọc thẳng
   các tệp này mỗi lần. Lấy lại: `bash lay_ve.sh` (tải ô còn thiếu). Riêng `00_cau_hinh.py` mà
   mất thì **mọi ô** đều hỏng (chúng cần biến của nó).
2. Tải menu về `~/fz_menu.sh` và phần chạy trên máy Colab về `~/fz_may.py` (luôn lấy bản mới —
   đây không phải thứ bạn sửa).
3. Thêm hai lệnh vào `~/.bashrc` (chạy lại thì thay dòng cũ, không nhân đôi): **`fz`** mở menu, và
   **`o`** — cách gõ tắt không qua menu (mục 6).

Sau `source ~/.bashrc` (hoặc mở lại Termux), gõ `fz` là vào menu.

Danh sách ô, đối chiếu với sổ tay `FairyZero_1.ipynb`:

| Ô | Tệp | Mục sổ tay | Việc |
|---|---|---|---|
| 00 | `00_cau_hinh.py` | Cấu hình | `GEN_CURRENT` và mọi đường dẫn — **tự ghép vào đầu mọi ô** |
| 01 | `01_kiem_gpu.py` | 0 | `nvidia-smi` |
| 02 | `02_khoi_dong.py` | 1 | mã (lần đầu clone **thưa** chỉ `custom_engine` ~1 MB; các đời sau chỉ `git fetch` + `reset`, **không** xoá thư mục), binary từ Release `v3.0.0` (chỉ tải lại khi chưa có hoặc Release đổi; ONNX Runtime 79 MB **chỉ** tải khi máy phải dùng kiểu mạng `onnx`), `gen<N>.pt` từ Release `NN_Model` rồi chuyển ngay trên máy sang `.fzw` (mặc định) hoặc `.onnx` (xem "Kiểu mạng" dưới). **Dung lượng tải đo trên T4: máy mới ~351 MiB (phần lớn là pip `onnxruntime-gpu`), mỗi đời kế trên cùng máy ~19,5 MiB** (chỉ `gen<N>.pt`) |
| 02c | `02c_chuan_bi_huan_luyen.py` | 5a | chỉ máy sắp huấn luyện: `gen<N>.pt` từ Release `NN_Model` + (chỉ kiểu mạng `onnx`) `pip install onnx…` (chạy trước 07) |
| 02b | `02b_bien_dich.py` | 1b | biên dịch lại (chỉ khi cần) |
| 03 | `03_tao_gen0.py` | 2 | tạo mạng đời 0 mới (ghi đè gen0) |
| 04 | `04_sinh_du_lieu.py` | 3 | sinh dữ liệu (dừng mềm được bằng 09b / vòng lặp tự động) |
| 04l | `04l_sinh_lien_tuc.py` | 3 | sinh dữ liệu **liên tục** của vòng lặp mục w (mỗi lần chạy một mã RUN riêng, chạy song song được; xem 9.1b) |
| 05 | `05_xem_log.py` | — | tình trạng ô chạy nền gần nhất: còn chạy hay xong, log cuối |
| 06 | `06_dong_goi.py` | 4 | gom ván thành zip, tự tải zip về điện thoại |
| 07 | `07_huan_luyen.py` | 5 | huấn luyện đời sau |
| 08 | `08_arena.py` | 6 | arena |
| 09 | `09_dung_viec_nen.py` | — | dừng ngay ô đang chạy nền |
| 09b | `09b_dung_mem.py` | — | dừng MỀM ô 04: không nhận ván mới, chơi nốt ván dở, rồi 06 chạy tiếp |
| 04t | `04t_thien_tai.py` | — | quét thế thiên tài `!!` / nước hay `!` của cửa sổ riêng `fz` → `b` (không thuộc vòng lặp; xem 9.3) |

---

## 6. Xem, sửa, chạy một ô

1. **Xem / sửa** bằng **MT Manager**: vào bộ nhớ trong → `Download` → `FairyZero` → `o_lenh` →
   chạm `04_sinh_du_lieu.py` → mở bằng trình sửa văn bản của MT Manager → sửa → **Lưu**.
2. **Chạy**: trong Termux gõ `fz`, menu hiện ra:

   ```
   ======== FairyZero trên Colab ========
    Tài khoản: chinh   ·   Máy: fz   ·   Đời: 0
    Ô lệnh: Download/FairyZero/o_lenh
   --------------------------------------
    01   Kiểm GPU (mục 0)
    02   Khởi động: mã, binary, ONNX Runtime, mạng (mục 1)
    02b  Biên dịch lại, chỉ khi cần (mục 1b)
    02c  Chuẩn bị huấn luyện: gen.pt + thư viện (trước ô 07)
    03   Tạo mạng đời 0 MỚI, ghi đè gen0 (mục 2)
    04   Sinh dữ liệu (mục 3)
    05   Tình trạng ô chạy nền gần nhất
    06   Gom ván thành zip (mục 4)
    07   Huấn luyện đời sau (mục 5)
    08   Arena đời mới đấu đời cũ (mục 6)
    09   Dừng NGAY ô đang chạy nền
    09b  Dừng MỀM ô 04 (chơi nốt ván đang dở)
   --------------------------------------
    m    Xin máy T4 (tên 'fz')
    p    Chọn máy / đặt tên máy mới (chạy nhiều máy cùng lúc)
    g    Đổi đời mạng GEN_CURRENT (hiện 0): + / - / số
    c    Xin máy CPU (thử nghiệm, không tốn hạn mức T4)
    l    Log trực tiếp ô đang chạy nền
    k    Xem máy đang giữ
    h    Hạn mức còn lại (máy đang giữ + T4)
    d    Duyệt tệp Colab, tải về điện thoại
    u    Duyệt tệp điện thoại, tải lên Colab
    t    Trả máy -- chọn trong mọi máy đang giữ (XOÁ /content)
    a    Tài khoản Colab (thêm / đổi / đăng xuất; nhiều tài khoản cùng lúc)
    v    Vòng lặp tự động: sinh -> huấn luyện -> lên đời
    w    Vòng lặp LIÊN TỤC: engine chơi mãi, huấn luyện chạy chồng (không chạy cùng v)
    q    Thoát
   --------------------------------------
    Nhiều ô liền nhau: gõ cách nhau, vd: 01 02
   Chọn:
   ```

   Gõ `04`, Enter → ô 04 chạy, kết quả hiện ra; xong nhấn Enter để về menu. Gõ `01 02` → chạy ô 01
   rồi ô 02.

Menu đọc tệp **ngay lúc chạy**: sửa trong MT Manager, lưu, rồi chọn ô trong menu là dùng bản mới —
không cần tải lại gì. Tên mỗi ô trong menu là **dòng đầu tiên** của tệp (dòng `# …`); đổi dòng đó
thì tên trong menu đổi theo. Thêm ô mới: tạo tệp `10_ten_gi_do.py` trong `o_lenh`, menu tự hiện.

Các mục chữ của menu:

| Chọn | Việc | Tương đương lệnh |
|---|---|---|
| `m` | Xin máy T4 tên của cửa sổ này (mặc định `fz`); từ chối nếu tên đó đang là máy còn chạy | `colab new -s <tên> --gpu T4` |
| `g` | Đổi đời mạng `GEN_CURRENT` trong `00_cau_hinh.py`: `+` = tăng 1, `-` = giảm 1, gõ số = đặt đúng số đó (ghi thẳng vào tệp) | `sed` trên tệp ô 00 |
| `p` | Chọn máy / đặt tên máy mới — nhiều máy cùng lúc (mục 4.1) | `colab sessions` |
| `c` | Xin máy **CPU** — để thử menu / ô mà không tốn hạn mức T4 (ô 04, 07, 08 cần GPU sẽ lỗi) | `colab new -s fz` |
| `l` | Log trực tiếp ô chạy nền gần nhất (từ đầu), Ctrl+C để về menu | `ssh … tail -F` |
| `k` | Xem máy đang giữ, có GPU gì | `colab sessions` + `colab status -s fz` |
| `h` | **Hạn mức GPU miễn phí còn lại** (≈ bao nhiêu giờ T4), giờ nạp lại, gợi ý `SECS` cho ô 04 | `colab usage` + `~/fz_han_muc.py` (mục 4) |
| `d` | **Duyệt thư mục trên Colab** (bắt đầu ở `/content`): gõ số để vào thư mục / tải tệp về `Download/FairyZero/`, `0` lên thư mục cha, `/đường/dẫn` để nhảy tới, `q` về menu. Trùng tên → `ten (2).duoi` như Explorer, không ghi đè; tải vào tệp tạm, đủ kích thước mới đặt tên (hai cửa sổ tải cùng lúc không hỏng tệp) | `ssh … find` + `ssh … cat` (lỗi thì `colab download`) |
| `u` | **Duyệt thư mục trên điện thoại** (bắt đầu ở `Download/FairyZero`, `0` lên được tới `~/storage/shared` = bộ nhớ trong): số = vào thư mục / tải tệp lên `/content/` (giữ tên); `.` = hiện/ẩn tệp ẩn; `c` = trình chọn tệp của Android (cần Termux:API). Tải qua `ssh` vào tệp tạm, đủ kích thước mới đặt tên; đứt thì tự thử lại 3 lần | `find` + `ssh … cat` |
| `t` | `n <số>` = **nhận lại** máy `?` (còn sống nhưng mất tên trên điện thoại) làm phiên `fz` (mục 6.1). **Trả máy — liệt kê MỌI máy** đang giữ trên tài khoản (cả máy không có tên ở điện thoại này: tạo từ web / thiết bị khác), chọn một hay nhiều số, `a` = tất cả; hỏi lại, gõ `co` | `colab stop -s <tên>`; máy không tên: `unassign` |
| `a` | Tài khoản Colab: thêm, chọn tài khoản cho cửa sổ này, đăng xuất. Nhiều tài khoản cùng lúc: mỗi cửa sổ Termux một `fz @<tên>` | mục 3.1 |

**Vì sao duyệt trong menu thấy mọi tệp mà trình chọn của Android thì không?** Menu đọc thẳng thư mục
(lệnh `find`, như MT Manager làm) nhờ quyền bộ nhớ của Termux, nên thấy mọi tệp và biết tên. Trình
chọn `c` là của Android: nó hiện theo danh mục tệp của Android, và `termux-storage-get` chỉ trả về
nội dung tệp, không trả tên.

**Tải lên bằng trình chọn tệp của Android (`u` → `c`).** Cần app **Termux:API** (cài cùng nguồn với
Termux — F-Droid hoặc GitHub, không trộn với bản Google Play) và gói `pkg install termux-api`.
Android không cho biết tên gốc của tệp đã chọn, nên menu hỏi tên để đặt trên Colab.

**Tải lên bằng "Chia sẻ" (giữ tên tệp).** Trong MT Manager / Files: chọn tệp → **Chia sẻ** →
**Termux** → **Edit**. Termux chép tệp vào `~/downloads` rồi gọi `~/bin/termux-file-editor`;
`lay_ve.sh` đặt ở đó một móc nhỏ hỏi "Enter = tải" rồi `colab upload` lên `/content/<tên gốc>`.
(Nếu bạn đã có `termux-file-editor` riêng thì `lay_ve.sh` không ghi đè.)

**Tải tệp về chạy thế nào mà không cần trình duyệt?** Máy Colab chạy một máy chủ Jupyter; Colab CLI
nói chuyện với nó qua HTTPS bằng token đăng nhập của bạn. `colab download` gọi API "contents" của
Jupyter: máy chủ đọc tệp, gửi về dạng base64 trong JSON, CLI giải mã và ghi ra tệp trên điện thoại
(`colab upload` làm ngược lại). Trình duyệt trên web cũng chỉ gọi đúng API đó.

**Lệnh `o` — gõ tắt, không qua menu.** `o 04` = chọn `04` trong menu; `o 04 05` = chọn `04 05`.
Nó gọi đúng menu (`bash ~/fz_menu.sh 04 05`), chỉ không vẽ menu ra. Dùng menu là đủ; `o` chỉ để ai
quen gõ lệnh.

### 6.1. Menu chạy một ô như thế nào

1. **Ghép:** lấy `00_cau_hinh.py` và tệp ô trong `Download/FairyZero/o_lenh`, nối thành một khối
   (bỏ ký tự lạ BOM, `\r` mà trình sửa tệp trên điện thoại có thể thêm vào). Nhờ vậy mỗi ô biết
   `GEN_CURRENT`, `E`, … — không có biến nào được "truyền" giữa các ô, mã của ô 00 chạy lại ở đầu
   mỗi ô.
2. **Mọi ô chạy qua `ssh`, không qua kernel Jupyter của máy Colab** — áp dụng cho mọi ô, kể cả ô
   bạn tự thêm sau này, không cần đánh dấu gì. Menu gửi `fz_may.py` + khối mã qua `ssh`, máy Colab
   chạy khối bằng IPython riêng (hiểu `!lệnh`, `%cd` như ô sổ tay).
   - **Ô ngắn** — có dòng `# fz: nhanh` (01, 05, 09): chạy ngay, chữ hiện ngay về Termux.
   - **Ô còn lại:** chạy **nền**: lưu khối thành `/content/fz_log/<ô>.ipy`, mọi chữ in ra ghi vào
     `/content/fz_log/<ô>.log`, ghi "ô nào đang chạy" vào `/content/fz_log/dang_chay`.
3. **Môi trường:** phiên `ssh` có biến môi trường khác kernel (đường dẫn tới driver GPU, `COLAB_*`…).
   Nên **mỗi máy, lần chạy ô đầu tiên**, menu dùng `colab exec` **một lần** để chụp môi trường của
   kernel vào `/content/fz_log/env.json` (in `[máy mới] Chụp môi trường kernel Colab…`); mọi ô sau
   chạy với đúng môi trường đó. `ssh` hỏng thì menu quay về cách cũ (khởi động ô qua `colab exec`).
4. **Xem:** menu mở `ssh` tới máy Colab và chạy `fz_may.py theo_doi`: in log từ đầu rồi in tiếp
   mỗi dòng **ngay lúc ô in ra**. Ô kết thúc thì log in `[fz] o 04 xong …, ma thoat 0` và màn hình
   tự dừng. **Ctrl+C** đóng `ssh`; `theo_doi` trên Colab thấy đầu bên kia đã đóng và tự thoát —
   **ô không bị ảnh hưởng**.

**Ô xong hay chưa — xác định thế nào.** Toàn bộ phần chạy trên máy Colab nằm trong một tệp đọc được:
`~/fz_may.py` (menu gửi lên `/content/fz_log/fz_may.py` mỗi lần khởi động ô). Hàm `trang_thai` của
nó cho mỗi ô một trong ba trạng thái, không đoán theo thời gian hay nội dung log:

| Trạng thái | Khi nào |
|---|---|
| **xong** (kèm mã thoát) | có tệp `/content/fz_log/<ô>.rc`. Vỏ `bash` bọc ngoài ô ghi mã thoát vào đó **ngay khi IPython chạy ô kết thúc** (ghi qua tệp tạm rồi đổi tên, nên không bao giờ đọc phải tệp ghi dở) |
| **chạy** | chưa có `.rc`, **và** số PID của ô còn sống (không phải zombie), **và** dòng lệnh của PID đó có `fz_log/<ô>.ipy` — nếu Linux đã cấp lại số PID đó cho tiến trình khác thì dòng lệnh không khớp, không bị nhầm |
| **bị dừng** | không có `.rc` và tiến trình không còn: bị ô 09 dừng, hoặc máy giết giữa chừng |

Ô 05 và 09 cũng dùng đúng hàm đó. Ô 09 chỉ giết khi trạng thái là **chạy** (đã khớp dòng lệnh), nên
không bao giờ giết nhầm tiến trình lạ.

Vì sao tránh kernel? (1) Máy Colab chỉ có **một kernel**, chạy mỗi lần một khối; Ctrl+C trên
`colab exec` **không** dừng được khối đang chạy (đã thử). (2) **Nguy hiểm hơn:** kernel có thể chết /
khởi động lại trong lúc ô chạy nền vẫn chạy bình thường (ô là tiến trình riêng — log vẫn in đều).
Lần `colab exec` sau nối vào kernel cũ → lỗi 404 → Colab CLI **xoá phiên `fz` và tắt tiến trình giữ
máy (keep-alive)** dù máy vẫn sống → Colab thu hồi máy vì idle → **mất toàn bộ `/content`**. Chạy mọi
ô qua `ssh` thì không còn đụng tới kernel cũ.

Phòng thêm (`~/fz_nhan_may.py`, chạy trên điện thoại): trước mỗi ô chạy nền và sau `m`/`c`, menu kiểm
phiên — keep-alive chết thì bật lại, ghi lại máy của phiên. Nếu CLI vẫn lỡ xoá phiên (vd khi chụp môi
trường) mà máy còn sống, menu **tự nhận lại đúng máy đó** (lấy mã truy cập mới từ danh sách máy của tài
khoản, bật lại keep-alive). Máy đã thành `?` (mất tên) mà vẫn còn: menu **`t`** → `n <số>` = nhận lại
máy đó làm phiên `fz` — nếu phiên `fz` đang là máy khác (vd máy trống vừa xin), menu hỏi trả máy kia trước.

`ssh` cần gói `openssh` và khoá cá nhân `~/.ssh/id_ed25519` — `lay_ve.sh` tự cài / tự tạo nếu thiếu.
Menu gọi `ssh` qua `colab ssh --proxy-mode`, không cần `~/.ssh/config`.

Đang có ô chạy nền mà chọn thêm một ô chạy nền khác → menu hỏi lại (`co` = vẫn chạy song song).
Hai ô cùng dùng GPU thì chậm cả hai — thường là không nên.

Sửa trong Termux cũng được: `nano ~/storage/downloads/FairyZero/o_lenh/04_sinh_du_lieu.py`
(lưu: Ctrl+O, Enter; thoát: Ctrl+X).

Lưu ý khi sửa: ô là mã Python — giữ nguyên thụt lề (dấu cách đầu dòng) của các dòng trong `if`/`for`,
và giữ dấu ngoặc kép `"""` bao quanh lệnh.

Ví dụ sửa siêu tham số sinh dữ liệu — mở `04_sinh_du_lieu.py`, đổi `SECS = 15480` thành
`SECS = 3600` (1 giờ) và `--visits 800` thành `--visits 400` ngay trong lệnh:

```python
SECS = 3600

cmd = f"""bash {E}/run.sh --selfplay \
    --games 1000 --max-seconds {SECS} \
    --visits 400 --max-moves 400 --fast-visits 200 --fast-prob 0.5 --fast-cpuct 1.25 --fast-noise-eps 0.125 \
    ...
```

Mỗi dòng của lệnh phải kết thúc bằng ` \` (trừ dòng cuối); đừng thêm chú thích `#` vào giữa lệnh.

Mỗi ô in lệnh đầy đủ (`print(cmd)`) trước khi chạy, nên bạn luôn thấy chính xác cái gì được chạy.

**Ô chạy một lệnh lẻ** không cần tệp:

```bash
echo '!ls -la /content' | colab exec -s fz
echo '!nvidia-smi' | colab exec -s fz
```

**Shell thật** trên máy Colab (gõ lệnh Linux trực tiếp, xem log chạy liên tục):

```bash
colab console -s fz
# trong đó:  ls /content/fz_log ; nvidia-smi ; …    (exit để thoát)
```

---

## 7. Một đời, từng ô

Ví dụ đời 0 → đời 1. Trước khi bắt đầu:

1. MT Manager: `Download/FairyZero/o_lenh/00_cau_hinh.py` → `GEN_CURRENT = 0`, lưu.
2. Termux: `termux-wake-lock` (mục 10), rồi `fz` để mở menu.
3. Menu: `k` xem đã có máy `fz` T4 chưa; chưa có thì `m` để xin (mục 4).

### Ô 01 — kiểm GPU

Menu `fz` → chọn **`01`** (gõ tắt: `o 01`).

Phải thấy `Tesla T4, 15360 MiB`. Không thấy → máy CPU, xem mục 4.

### Ô 02 — khởi động · ~2-3 phút

Mở xem trước bằng MT Manager (`02_khoi_dong.py`). Cuối ô có:

```python
TAI_MANG = True     # lấy gen{GEN_CURRENT}.pt từ GitHub Release NN_Model (REL_NN ở ô 00) rồi chuyển sang .fzw / .onnx
```

Đặt `False` cho tệp nào bạn định **tự tải lên từ điện thoại** (mục 8) hoặc **tự tạo** (ô 03).

Menu `fz` → chọn **`02`** (gõ tắt: `o 02`).

Phải thấy `[quick] OK -- engine chay duoc tren Colab image nay.` và cuối cùng danh sách
`/content/gen0.fzw`, `/content/gen0.pt` (kiểu mạng `fzw`) và dòng `FZ_NET=fzw`. Nếu mạng không lấy được từ Release, ô in
`[!] Khong lay duoc …` và **không để lại tệp rỗng**.

> Mạng nằm ở Release **`NN_Model`** (tên "NN Models", `REL_NN` trong ô 00), không còn ở `v3.0.0`
> (`REL`: chỉ còn binary `custom_engine` và ONNX Runtime). `NN_Model` giữ **`.pt` của mọi đời** nhưng
> **chỉ `.onnx` của đời mới nhất** (một Release chứa tối đa 1000 tệp). Ô 02 cần `gen{GEN_CURRENT}.onnx`:
> có trên Release thì tải; đời cũ hơn thì tự tải `gen{GEN_CURRENT}.pt` rồi **chuyển sang `.onnx` ngay
> trên máy** (`python/lay_mang.py`, ~20 giây trên máy có sẵn PyTorch). Không có cả hai trên Release thì
> `[!] Khong lay duoc …` và không để lại tệp rỗng; khi đó tải lên từ điện thoại:
> `colab upload -s fz ~/storage/downloads/FairyZero/gen0.onnx /content/gen0.onnx`

Cảnh báo `protobuf ... incompatible` khi `pip install` là của các gói khác của Colab, không ảnh hưởng
FairyZero.

#### Kiểu mạng: `fzw` (bộ chạy CUDA riêng) hay `onnx` (ONNX Runtime)

Từ 2026-11-22 engine có bộ chạy mạng CUDA riêng (`--provider fzcuda`, tệp `.fzw` ~10 MB; thiết kế và số đo
ở Walkthrough §22): trên T4 tự đấu **12.600 nps so với 6.590** của ONNX Runtime (gấp 1,9), và máy **không cần**
`pip install onnx onnxscript onnxruntime-gpu` (~250 MB) lẫn ONNX Runtime (79 MB): một máy Colab mới tải khoảng
26 MB (binary 5 MB + mã 1 MB + `gen<N>.pt` 20 MB), mỗi đời sau ~20 MB. Dòng `NET_KIND` trong ô 00 chọn:

| `NET_KIND` | Nghĩa |
|---|---|
| `"auto"` (mặc định) | `fzw` nếu bộ chạy CUDA chạy được trên máy đó, không thì `onnx`. Ô 02 **chạy thử thật** (một ván hai nước bằng `--provider fzcuda`) trên từng máy mới, ghi kiểu thật vào `/content/fz_log/net_kind` và in `FZ_NET=fzw` / `FZ_NET=onnx`. Máy đã được thử thì các đời sau giữ kết luận. |
| `"fzw"` | chỉ bộ chạy CUDA; không chạy được thì ô 02 **dừng** và nói lý do (không tự đổi) |
| `"onnx"` | ONNX Runtime như trước (kiểu cũ, `.onnx`, `--provider cuda`) |

`.fzw` làm từ `.pt` ngay trên máy (`python/lay_mang.py fzw`, chỉ cần torch có sẵn của Colab) và **được kiểm trước
khi ghi**: mô hình CPU của bộ chạy phải ra gần như số FP32 của mạng (cùng ngưỡng FP16 của `train.py`), lệch hay NaN thì
không ghi tệp. Ô 07 ở kiểu `fzw` gọi `train.py --out gen<N+1>.pt` (không xuất ONNX) rồi `lay_mang.py fzw` — nên
một mạng hỏng bị chặn ngay ở máy huấn luyện. Release `NN_Model` vẫn chỉ giữ `.pt`. Mỗi máy tự chọn kiểu của nó: một
máy `auto` bị hỏng bộ chạy CUDA rơi về `onnx` (tải ONNX Runtime + pip) mà các máy khác vẫn `fzw`.

### Ô 03 — tạo mạng đời 0 mới (tuỳ chọn)

Chỉ khi muốn mạng đời 0 **mới** (seed mới). Nó ghi đè `/content/gen0.onnx` và `gen0.pt`. Có mạng
đời 0 rồi (từ Release hay điện thoại) thì bỏ qua.

Menu `fz` → chọn **`03`** (gõ tắt: `o 03`).

### Ô 04 — sinh dữ liệu · theo `SECS`

Sửa tham số khác trong `04_sinh_du_lieu.py` nếu muốn, rồi menu `fz` → chọn **`04`** (gõ tắt:
`o 04`). Menu hỏi **chế độ** (số chọn được **ghi luôn vào ô** — lần sau Enter là dùng lại):

| Gõ | GAMES (số ván) | SECS (giới hạn giây) |
|---|---|---|
| `1` | 1000 | lúc **hết hạn mức T4 − số phút chừa** — menu hỏi số phút ngay sau khi chọn (mặc định 10, Enter = số bạn gõ lần trước); giây tính ngay lúc ô 04 bắt đầu chạy (sau 02 trong chuỗi `02 04 06` cũng đúng) |
| `2` | bạn gõ | 10000 |
| `3` | bạn gõ | bạn gõ |
| Enter | giữ số đang ghi trong ô | giữ số đang ghi trong ô |

Chạy chuỗi (vd `04 06 07 08`): menu hỏi hết các câu **trước** khi chạy ô đầu, nên chuỗi không dừng
giữa chừng chờ bạn. Số phút chừa lại phải đủ cho: engine chơi nốt ván đang dở (~2-3 phút), ô 06 gom
zip, tải zip về (~50 MB cho vài trăm ván). Hết hạn mức trước đó thì Colab ngắt máy, mất cả lượt.

Màn hình log hiện lệnh đầy đủ rồi log của engine chạy ra liên tục. Ctrl+C để về menu (selfplay vẫn
chạy), có thể thoát Termux; xem lại: menu `l`.

> `--max-seconds` dừng mềm: hết giờ thì không nhận ván mới, ván đang chạy vẫn chơi nốt —
> thường vượt 2-3 phút.

**Trước khi chạy**, menu so `SECS` với hạn mức còn lại (như mục `h`, đã trừ số phút chừa). `SECS`
lớn hơn thì cảnh báo — Colab sẽ **ngắt máy khi hết hạn mức**, `/content` mất theo, 06 không kịp chạy
— và chỉ chạy tiếp khi gõ `co`. Menu không tự sửa `SECS`.

### Theo dõi: `l` (trực tiếp) và ô 05 (tóm tắt)

- Menu **`l`**: mở lại log trực tiếp của ô chạy nền gần nhất, từ đầu log; Ctrl+C để về.
- Ô **`05`**: tóm tắt nhanh — **`[DANG CHAY: ô 04]`**, **`[DA XONG, ma thoat 0: ô 04]`** hoặc
  **`[BI DUNG giua chung: ô 04]`**, 15 dòng log cuối,
  số tệp ván, mức dùng GPU. Nhiều dòng hơn: sửa `SO_DONG` trong ô.

Khi selfplay xong, cuối log có khối `--- Throughput ---` — so cấu hình bằng `NN eval/giay`, đừng bằng
`Van/gio`.

Lỡ sai tham số, muốn dừng ngay: ô **`09`** (dừng ô chạy nền gần nhất cùng engine / train.py của nó).

Muốn dừng **mềm** (đủ ván rồi, hay cần máy cho việc khác): ô **`09b`**. Engine thôi nhận ván mới, các ván
đang chơi chơi nốt (vài phút) rồi ô 04 kết thúc như hết `SECS` — chuỗi `04 06` chạy tiếp 06 như thường,
không mất ván nào. Cần binary có `--stop-file` (biên dịch từ 2026-09-26, ô 02b); ô 04 in
`FZ_DUNG_MEM=co` khi binary hỗ trợ, `FZ_DUNG_MEM=khong` kèm cảnh báo khi là binary cũ.

### Ô 06 — đóng gói · vài phút

**Cách tiện nhất: gõ `04 06` ngay từ đầu.** Menu chạy 04, xem log tới khi 04 xong, tự chạy 06: gom
ván thành `games_gen0.zip` rồi **tự tải zip về** `Download/FairyZero/` với **tên tích luỹ**
`games_gen<đời>_<tổng>.zip`: `<tổng>` = số lớn nhất trong tên các gói cùng đời đã có + số ván trong gói
này. Vd đã có `games_gen3_487.zip`, gói mới 223 ván → `games_gen3_710.zip`. Nhìn tên gói lớn nhất là biết
đời đó đã có bao nhiêu ván, qua mọi máy / mọi lần chạy (vòng lặp tự động đếm đúng như vậy). Hai cửa sổ
tải cùng lúc thì xếp hàng lúc đặt tên, không trùng số. Tải xong, các ván đó trên Colab được chuyển sang
`/content/da_tai/<giờ>/` để 06 lần sau trên cùng máy chỉ gom ván **mới** (không đếm trùng). Ctrl+C lúc
đang xem 04 thì dừng chuỗi; 06 không chạy.

> Tên `games_gen<đời>.zip` (không có số) trên điện thoại từ nay chỉ dành cho **gói gộp 4 đời** (3 đời trước đời 12) mà vòng
> lặp tự động tạo để huấn luyện. Gói cũ trùng tên đó (dữ liệu của một máy, từ ô 06 trước đây) thì đổi tên
> theo kiểu tích luỹ trước khi chạy vòng lặp.

Chạy riêng: đợi ô 04 chạy xong (log in `[fz] o 04 xong …`; hoặc ô 05 báo `DA XONG`), rồi menu `fz` →
**`06`** (gõ tắt: `o 06`). Zip tự tải về khi 06 xong. Ctrl+C giữa chừng (hoặc ssh lỗi) thì mở lại
**`l`**: xem tới cuối là menu **tải bù** (mỗi lần chạy ô chỉ tải một lần — `l` lần nữa không tải lại).

**Tệp về đâu:** bộ nhớ trong → `Download` → `FairyZero` (MT Manager: `/sdcard/Download/FairyZero`);
menu in `[xong] Download/FairyZero/<tên>`. Không thấy dòng đó:
- `Ô 06 trên điện thoại là bản CŨ` → ô 06 trên điện thoại chưa có phần tự tải (`lay_ve.sh` không ghi
  đè ô đã có): `bash ~/lay_ve.sh 06`. Zip vẫn trên Colab — tải tay bằng `d`.
- `Ô 06 không yêu cầu tải gì` → gom zip lỗi; xem log (`l`).
- `Không đọc được log ô 06 qua ssh` → thử lại `l`.

Gom vào tệp tạm rồi mới thay zip, nên gom lỗi thì zip cũ trên Colab vẫn nguyên, không tải gì. Ô nào
in dòng `FZ_TAI_VE=<đường dẫn>` thì menu tải tệp đó về khi ô xong — tự thêm vào ô của bạn được.

Đây là bản gốc dữ liệu của bạn — giữ cẩn thận.

### Ô 07 — huấn luyện · 10-40 phút

Chạy **`02c`** trước (tải `gen<N>.pt` + thư viện huấn luyện — ô 02 không tải để máy chỉ sinh dữ liệu
đỡ ~55 MB), hoặc gõ luôn `02c 07`. Sửa tham số
trong `07_huan_luyen.py` nếu muốn (`--epochs`, `--lr`, `DATA`, …), rồi:

Menu `fz` → chọn **`07`** (gõ tắt: `o 07`).

Log huấn luyện hiện trực tiếp. Xong thì menu **tự tải `gen1.onnx` và `gen1.pt` về**
`Download/FairyZero/` (trùng tên → `gen1 (2).onnx`, không ghi đè). Xem ô 07 tới cuối; Ctrl+C giữa
chừng thì `l` tải bù.

### Ô 08 — arena · ~30 phút (tuỳ chọn)

Menu `fz` → chọn **`08`** (gõ tắt: `o 08`).

Menu hỏi **số ván** (Enter = số đang ghi, mặc định 100; số gõ được ghi vào ô). 100 ván: sai số
khoảng ±8 điểm phần trăm; phát hiện chênh ~50 Elo cần 400-1000 ván. Ô chạy với
`--search-opt max-prefetch=0` như ô 04 (nhanh hơn).

Arena trước đây chậm hơn sinh dữ liệu (~1600 so với ~2750 nps) là **thật**, không phải lỗi hiển
thị: sinh dữ liệu chơi 4 ván song song nên GPU nhận lô đầy hơn, arena chơi từng ván một. Từ
2026-09-25 engine có **arena song song** (`--parallel 4` trong ô 08; ván thứ g vẫn cho A cầm Trắng khi
g chẵn, nên màu vẫn cân dù các ván xong không theo thứ tự). Log in `[arena] 4 games in parallel`,
mỗi dòng ván ghi `(#g)` = số ván gốc. Không thấy dòng đó = binary trên Release là bản cũ (vẫn chạy,
từng ván một): chạy **02 rồi 02b** một lần — 02b biên dịch từ mã mới (~10 phút) và menu **tự tải
binary về** `Download/FairyZero/custom_engine`; đưa tệp đó lên GitHub Release `v3.0.0` (thay tệp
`custom_engine` cũ) để máy sau khỏi biên dịch.

### Trả máy

Kiểm chắc trong `Download/FairyZero/` đã có `games_gen0.zip`, `gen1.onnx`, `gen1.pt`, rồi:

```bash
colab stop -s fz
termux-wake-unlock
```

⚠ `stop` **xoá sạch `/content`**. Không trả thì máy vẫn chiếm quota GPU của bạn.

---

## 8. Tải tệp lên / về

```bash
# điện thoại -> máy Colab
colab upload   -s fz ~/storage/downloads/FairyZero/gen1.onnx /content/gen1.onnx
# máy Colab -> điện thoại
colab download -s fz /content/games_gen1.zip ~/storage/downloads/FairyZero/games_gen1.zip
# xem trên máy Colab có gì
colab ls -s fz /content
```

**Nguồn mạng đời hiện tại — bạn chọn, không có gì tự động:**

| Muốn | Làm |
|---|---|
| Lấy từ GitHub Release | `TAI_MANG = True` trong ô 02 (mặc định) |
| Lấy từ điện thoại | `TAI_MANG = False` trong ô 02, rồi `colab upload` như trên (tải lên `.fzw` hoặc `.onnx` đúng kiểu mạng của máy) |
| Tạo mới (đời 0) | `TAI_MANG = False` trong ô 02, rồi `o 03` |

---

## 9. Sang đời tiếp theo

1. MT Manager: `00_cau_hinh.py` → `GEN_CURRENT = 1`, lưu.
2. Menu `fz`: `m` (nếu đã trả máy), rồi `01 02`.
3. Mạng đời 1: có trên Release `NN_Model` thì ô 02 tự tải (`.onnx` chỉ có đời mới nhất, đời cũ hơn tự
   chuyển từ `.pt`); không có thì `TAI_MANG = False` và `colab upload` từ `Download/FairyZero/`.
4. Ô `04` → `05` → `06` → `07` → …

Kiến trúc `144 × 12` SE-8 phải giữ nguyên suốt chuỗi warm-start.

**Cửa sổ trượt nhiều đời** (ô 07): tải các zip cũ lên trước, rồi sửa `DATA`:

```bash
colab upload -s fz ~/storage/downloads/FairyZero/games_gen0.zip /content/games_gen0.zip
```
```python
DATA = "/content/games_gen0.zip,/content/games_gen1.zip"
```

Máy còn sống từ đời trước (chưa `stop`) thì chỉ cần đổi `GEN_CURRENT` rồi `o 04` — `gen1.onnx`
vẫn nằm ở `/content`. Colab miễn phí tự ngắt sau tối đa khoảng 12 giờ, nên một phiên thường chỉ đủ
một đời với selfplay 4,3 giờ.

### 9.1. Vòng lặp tự động (mục v)

Treo máy cả ngày: vòng lặp tự xin máy, sinh dữ liệu, huấn luyện, đưa mạng mới lên GitHub rồi sang đời
sau, lặp lại. Mở bằng menu **`v`** hoặc gõ thẳng **`fz tu_dong`**.

**Chuẩn bị một lần**

1. Quyền GitHub (giai đoạn 4 tải mạng lên Release): `pkg install gh`, rồi `gh auth login` → chọn
   **GitHub.com** → **HTTPS** → **Login with a web browser** → mở link, dán mã hiện trong Termux.
   Chỉ một lần (kiểm: `gh auth status`).
2. Binary có `--stop-file` trên Release: xin máy (CPU là đủ: `c`), chạy **`02 02b`** (~10-40 phút tuỳ
   máy), binary mới tự tải về `Download/FairyZero/custom_engine`, rồi đưa lên Release thay tệp cũ:
   ```bash
   gh release upload v3.0.0 ~/storage/downloads/FairyZero/custom_engine --clobber -R phuc11731510/chess_variant_engine
   ```
   (tệp tải về mang tên khác, vd `custom_engine (2)`, thì đổi tên thành `custom_engine` trước).
3. Ô 04 bản mới (có `DUNG_MEM`): `bash ~/lay_ve.sh 04` (ghi đè ô 04; tham số bạn đã sửa thì sửa lại).
   Từ 2026-10-20 mạng nằm ở Release `NN_Model`: `bash ~/lay_ve.sh 02 02c 08` (ô 02, 02c, 08 mới) — **đừng**
   tải lại ô 00 bằng `-f`/`00` (GEN_CURRENT về 0); vòng lặp tự thêm dòng `REL_NN` vào ô 00 của bạn
   nếu thiếu và giữ nguyên `GEN_CURRENT`.
4. Đặt đúng đời trong ô 00 (`g`) — vòng lặp **bắt đầu từ `GEN_CURRENT`** (đổi điện thoại thì đặt lại).
5. Thư mục dữ liệu các đời trước trong `Download/FairyZero/`: `games_gen<N-1>/`, `games_gen<N-2>/`
   (mỗi thư mục chứa thẳng các tệp `.gz`). Thiếu thì vòng lặp hỏi có chạy tiếp không.

**Chạy:** mở **tối đa 2 cửa sổ** Termux, cửa sổ nào cũng gõ `fz tu_dong`. Mỗi cửa sổ lo trọn **một**
máy của **một** tài khoản (hai cửa sổ không bao giờ lấy cùng tài khoản), hiện log trực tiếp như `l`.
Lúc bắt đầu hỏi: tổng số ván mỗi đời (Enter = lần trước, mặc định 1000), số phút chừa trước lúc hết
hạn mức (như ô 04), rồi in đời đang ở giai đoạn nào (vd `Đã có 487/1000 ván đời 3 -> sinh tiếp`).

**Một đời G, tự động:**

| Giai đoạn | Việc |
|---|---|
| 1. Xin máy | Thử T4 lần lượt: tài khoản **đã tới giờ nạp lại** → **xanh** (≥ 1 giờ T4, nhiều trước) → chưa chụp hạn mức. Bỏ qua: vàng (< 1 giờ), HẾT chờ giờ nạp lại, tài khoản đang mở ở cửa sổ khác hoặc đang giữ máy không phải của vòng lặp. Không xin được máy nào → **lịch xin chung** cho mọi cửa sổ (từ 2026-10-01): xin lại đúng lúc **giờ nạp lại sớm nhất đã biết** của các tài khoản; tài khoản HẾT mà không rõ giờ nạp lại thì mỗi giờ thử một lần (xin được mới biết giờ nạp); tài khoản còn hạn mức mà Colab từ chối (hết T4 tạm thời) thì 10 phút. Trước lúc đó **không cửa sổ nào xin** — chỉ một cửa sổ xin mỗi lần; log in `xin lại lúc HH:MM (lý do)`. |
| 2. Sinh dữ liệu | Máy mới: `02`. Rồi `04` với `SECS` = hạn mức T4 − số phút chừa, `GAMES` = số ván còn thiếu → `06` → tải về với tên tích luỹ `games_genG_<tổng>.zip`. **Tổng** = số lớn nhất trong tên gói + số ván đã xong trên các máy đang chạy. Đủ mục tiêu → mỗi cửa sổ **dừng mềm** máy của mình (ván dở chơi nốt). Máy hết lượt mà chưa đủ → tải về, trả máy, xin tài khoản khác. |
| 3. Huấn luyện | Khi mọi máy đã tải về: cửa sổ có máy **nhiều hạn mức nhất** huấn luyện, cửa sổ kia trả máy và chờ (không xin máy trong lúc chờ). Gộp mọi `games_genG_*.zip` vào thư mục `games_genG/`, gói `games_genG/`, `games_gen(G-1)/`, `games_gen(G-2)/` thành `games_genG.zip`. Máy phải còn **≥ 20 phút T4 lúc sắp tải dữ liệu lên** (không thì trả, xin máy khác), tải lên, `07`, tải `gen(G+1).onnx` + `.pt` về. Máy mất giữa chừng → xin máy mới ngay, rồi 10 phút một lần, làm lại. |
| 4. Lên đời | `gh release upload` `gen(G+1).onnx` + `.pt` lên Release **`NN_Model`** (`REL_NN` ô 00), đối chiếu sha256 trên GitHub với tệp trên điện thoại, **xoá `.onnx` các đời trước trên Release** (Release giữ `.pt` mọi đời, `.onnx` chỉ đời mới nhất), `GEN_CURRENT` + 1, **dọn điện thoại** (xem dưới), sang đời mới — máy vừa huấn luyện (đã có mạng mới) sinh dữ liệu tiếp luôn. Ra **đời 990 thì dừng cả vòng lặp** (xem dưới). |
| 0. Arena (tuỳ chọn) | Xem dưới. Nếu đời mới là một số trong **dãy đời arena**, nó đấu đời đứng ngay trước nó trong dãy **trước khi** sinh dữ liệu (giai đoạn 2). |

**Dọn điện thoại** (từ 2026-10-20) — lúc **bắt đầu vòng lặp** (sau khi bạn bấm Enter) và **sau mỗi lần lên đời**
(trước khi sinh dữ liệu đời G, vd G = 91), vòng lặp xoá những gì không còn dùng trong `Download/FairyZero/`
(lệnh `python ~/fz_tu_dong.py don_dep …`, in từng tệp bị xoá):

- **Gói ván** `games_gen<k>_<N>.zip` và `games_gen<k>.zip` của mọi đời `k < G` (91 → xoá đời ≤ 90; ván
  của chúng đã nằm trong thư mục `games_gen<k>/`). Đời `k` còn nằm trong cửa sổ huấn luyện mà **chưa có**
  thư mục `games_gen<k>/` thì **giữ** gói và báo `giữ gói …` (xoá là mất ván).
- **Thư mục ván** `games_gen<k>/` của các đời ra khỏi cửa sổ 4 đời (G = 91 → giữ 88..91, xoá ≤ 87).
- **Mạng** `gen<k>.onnx` / `gen<k>.pt` đã lên GitHub: chỉ xoá khi **sha256 của tệp trên điện thoại khớp
  sha256 trên Release** (tệp khác bản trên GitHub, hoặc chưa lên GitHub → giữ). Mạng đời G+1 vừa huấn
  luyện mà chưa lên GitHub được giữ lại để tải lên.

**Giới hạn Release** — một Release GitHub chứa tối đa **1000 tệp**. `NN_Model` có `.pt` của mọi đời + 1
`.onnx` (đời 990: 991 `.pt` + 1 `.onnx` = 992 tệp). Vòng lặp: (1) trước mỗi lần tải lên đếm số tệp, thêm
tệp mới mà vượt 1000 thì **không tải, dừng vòng lặp báo lỗi**; (2) khi huấn luyện ra **đời 990**, tải
`gen990` lên rồi **dừng mềm cả vòng lặp** (trả máy, mọi cửa sổ thoát); (3) `GEN_CURRENT` ≥ 990 lúc mở
vòng lặp → từ chối chạy. Muốn chạy tiếp cần Release mới (đổi `REL_NN` ở ô 00 và `TD_GEN_CUOI` đầu
`fz_tu_dong.sh`).

**Lỗi tải tạm thời** (từ 2026-10-01)
: máy không tải được `gen<G>.onnx` / `.pt` từ Release (vd GitHub trả
`ERROR 500`) → vòng lặp chạy lại 02 sau 5 phút, tối đa 6 lần liền rồi mới dừng (wget tự thử 4 lần mỗi
lượt). Vòng lặp **dừng vì lỗi** mà còn giữ máy → nếu máy còn ván chưa tải về thì gom + tải về trước, rồi
**trả máy** (tải về không được thì giữ máy để lấy tay `d`).

**Arena trong vòng lặp** (từ 2026-09-30; cần ô 08 mới `bash ~/lay_ve.sh 08` và binary từ 2026-09-30).
Lúc bắt đầu, sau số phút chừa, vòng lặp hỏi:

- **Dãy đời arena**, vd `11 12 15` (dấu phẩy cũng được): đời 12 ra đời thì đấu đời 11, đời 15 ra đời
  thì đấu đời 12 (13, 14 không đấu). Dãy phải tăng dần, ít nhất 2 số. Enter = giữ dãy cũ, `-` = tắt.
- **Số ván mỗi arena** (Enter = lần trước, mặc định 100).
- Rồi in tình trạng từng cặp: `xong -- 59.5% (95%: 50-69%), +67 Elo`, `đã bỏ`, hoặc `37/100 ván`.

Arena chạy như sinh dữ liệu: **mọi cửa sổ** cùng đấu (mỗi máy ô 08 với `GAMES` = số ván còn thiếu,
`SECS` theo hạn mức), tổng tính cả ván đang dở, đủ số thì **dừng mềm** (không thừa cả loạt ván song
song). Mạng `.onnx` của hai đời: máy Colab đã có thì dùng; chưa có thì ô 08 lấy từ Release `NN_Model`
(`.onnx` đời mới nhất tải thẳng) hoặc, với đời cũ hơn (Release không còn `.onnx` của đời đó), **tự tải
`gen<a>.pt` rồi chuyển sang `.onnx` ngay trên máy** (`python/lay_mang.py`, ~20 giây, cần PyTorch có sẵn
trên Colab; vòng lặp làm bước này trước khi tính `SECS`). Release không có cả `.onnx` lẫn `.pt` của đời
đó thì thử `Download/FairyZero/gen<a>.onnx` (hoặc `.pt`) trên điện thoại, không có nữa → `BO_QUA`. Ô 08
chạy tay cũng tự lấy đủ mạng hai bên như vậy. Kết quả từng máy cộng vào
**`Download/FairyZero/arena/gen<b>_vs_gen<a>.txt`** (mỗi máy một dòng `W= D= L= N=`, W = đời mới
thắng); đủ số ván → dòng **`XONG`** kèm tỉ lệ thắng, khoảng tin cậy 95%, Elo. Có `XONG` = arena đó
**đã xong, vòng lặp không làm lại** (mở lại vòng lặp bao nhiêu lần cũng vậy). Dừng mềm giữa arena → các
ván đã xong vẫn được ghi, lần sau chỉ đấu phần còn thiếu. Thiếu mạng đời cũ ở cả hai nơi → dòng
`BO_QUA <lý do>`, vòng lặp sang sinh dữ liệu. Binary hoặc ô 08 còn bản cũ → vòng lặp **dừng** kèm hướng
dẫn (cập nhật rồi mở lại, arena vẫn còn nguyên). Muốn đấu lại một cặp: xoá tệp của cặp đó. Ô 08 chạy tay (menu) **không** đọc / ghi các tệp này.

**Dừng:** gõ **`fz dung`** ở bất kỳ cửa sổ Termux nào (kể cả cửa sổ mới), hoặc Ctrl+C trong cửa sổ vòng lặp → **`s`** = dừng mềm **cả** vòng lặp (mọi cửa sổ: chơi nốt ván
dở, gom, tải về, trả máy rồi thoát; đang huấn luyện thì làm xong đời đó rồi mới dừng) · **`q`** = thoát
riêng cửa sổ này, máy và ô trên Colab **vẫn chạy** (tiêu hạn mức) — mở lại `fz tu_dong` là nó **nhận
lại** máy đó và làm tiếp · Enter = xem tiếp.

**Chạy tiếp sau khi dừng** (hay điện thoại tắt): mở lại `fz tu_dong`. Vòng lặp đọc thẳng thư mục
FairyZero: có `gen(G+1).onnx` + `.pt` → chỉ còn tải lên GitHub; có `games_genG.zip` → huấn luyện; còn
lại → tổng = số lớn nhất trong tên `games_genG_<số>.zip`, sinh tiếp.

> Các gói lẻ `games_genG_<số>.zip` vẫn giữ sau khi gộp — xoá tay khi không cần. `games_genG.zip` (không
> số) chỉ dành cho gói gộp; tệp cũ trùng tên thì đổi tên trước.

---

### 9.1b. Vòng lặp LIÊN TỤC (mục w, từ 2026-11-24)

Khác mục **v** ở chỗ **không còn "hết một đời rồi mới huấn luyện"**: engine chơi mãi trên mọi máy, huấn luyện chạy chồng lên, các
máy khác vẫn sinh dữ liệu suốt lúc đó (đo trên log đợt 22–23/11: 24,6% thời gian cũ là chờ nhau). Mở bằng menu **`w`** hoặc **`fz lien_tuc`**.
**Không chạy cùng lúc với `v`** (vòng lặp mới từ chối nếu còn cửa sổ của vòng lặp cũ).

**Cách chạy**

- Mỗi cửa sổ Termux = một máy của một tài khoản như cũ (số cửa sổ tuỳ ý). Mỗi máy chạy **ô 04l** (engine với mạng `GEN_CURRENT`): nó chơi mãi,
  chỉ dừng khi hết hạn mức T4, có lệnh dừng, hoặc có mạng mới (xem dưới). Máy **không bị trả để chờ nhau**; chỉ trả khi hết hạn mức (còn <
  20 phút sau khi trừ phần chừa) rồi xin máy tài khoản khác.
- **Dữ liệu đi theo gói nhỏ.** Cứ mỗi 50 ván mới của một máy (`LT_PACK_VAN`), cửa sổ ngắt luồng log một lúc, chạy `python/goi_van.py pack` trên máy
  (gom các ván **đã xong** — engine ghi `.xz.tmp` rồi mới đổi tên nên gom lúc đang chạy là an toàn), tải gói về
  `Download/FairyZero/goi/goi_<số thứ tự>_n<mạng>_<số ván>_<số thế>.zip` rồi đánh dấu đã gửi. Engine không bị dừng.
- **Huấn luyện** khi không có lượt nào đang chạy **và** số ván mới ≥ số bạn đặt (mặc định 1000): *ván mới* = ván trong các gói có số thứ tự lớn hơn
  mốc (`~/.fz_tk/.tu_dong/.lt_moc` = gói cuối cùng lúc lượt trước **bắt đầu**) cộng ván các máy chưa kịp gửi. Bộ đếm **không tính lại khi đổi mạng**.
  Cửa sổ nào thấy đủ điều kiện, giữ được khoá (`lt_hl/`) và máy còn đủ T4 (**ngưỡng theo cỡ cửa sổ**, xem dưới) thì làm: (1) yêu cầu mọi máy gửi gói **ngay** (tối đa 120 giây),
  (2) dừng engine của chính nó (ván dở chơi nốt, ≤ 8 phút), (3) lấy **cửa sổ huấn luyện = các gói mới nhất cho tới khi đủ số thế của cửa sổ** (**tự canh**, xem dưới;
  hoặc cố định nếu đặt tay), chỉ tải lên máy những gói máy chưa có, (4) chạy ô 07 thật với `DATA` = danh sách gói đó, (5) tải mạng mới về, đưa lên
  GitHub (kiểm sha256), `GEN_CURRENT + 1`, dọn gói cũ. Xong thì chính máy đó chạy tiếp engine bằng mạng mới.
- **Đổi mạng:** các cửa sổ khác thấy `GEN_CURRENT` đổi → tải `gen<N>.pt` từ Release và chuyển `.fzw` (~20 giây, engine cũ vẫn chạy), khởi động **engine mới**
  (`04_<mã mới>`) ngay, rồi dừng mềm engine cũ (chơi nốt ván dở 1,5–3,5 phút). **Hai tiến trình engine cùng một máy** (RAM ~8,4 GB trong 12,9 GB). Ván của
  engine cũ được gom ở lần gửi gói kế tiếp (gói ghi đúng mạng đã chơi).
- **Arena:** như cũ (hỏi dãy đời lúc bắt đầu). Đời mới nằm trong dãy thì mọi cửa sổ **dừng sinh dữ liệu**, gửi gói, đấu arena rồi sinh tiếp bằng mạng mới.

**Số đo trên T4 thật (2026-11-24, `scripts/thu_lien_tuc_t4.py`, cửa sổ 627.180 thế):**

| Việc | Kết quả |
|---|---|
| Hai engine cùng một máy (mạng cũ + mạng mới) | RAM đỉnh 9,1 GB trên 13 GB; mỗi engine ~5,8k nps, **tổng ~11,6k nps** (một engine một mình ~12,6k): đổi mạng không mất công suất |
| Engine mới tới nhịp đầu tiên | ~70 giây (trong lúc đó engine cũ vẫn chạy) |
| Engine cũ chơi nốt ván dở sau khi dừng mềm | 93 giây |
| Gom gói khi engine đang chạy | zip hợp lệ, số ván khớp, gửi lại sau khi đánh dấu không trùng |
| Huấn luyện **một mình** (cửa sổ 627.180 thế) | **527 giây (8,8 phút)**, RAM đỉnh 5,9 GB |
| Huấn luyện **chồng lên engine đang chạy** | 1106 giây (18,4 phút), engine chậm đi 33% (9,4k → 6,3k nps), RAM đỉnh 10 GB |

Vì chồng lên engine làm huấn luyện chậm gấp 2,1 lần và mạng mới ra muộn thêm ~10 phút mà không được thêm dữ liệu đáng kể, máy huấn luyện **chờ engine của chính nó chơi nốt
ván dở (~1,5 phút) rồi huấn luyện một mình** (`LT_CHO_DUOI=1`, mặc định). Các máy còn lại không dừng.

**Chuẩn bị / chuyển từ vòng lặp cũ**

1. Dừng mềm vòng lặp cũ (`fz dung`), đợi mọi cửa sổ trả máy và thoát. **Đừng** mở `w` khi còn cửa sổ `v`.
2. `bash ~/lay_ve.sh` (tải thêm `~/fz_lien_tuc.sh`, ô `04l_sinh_lien_tuc.py`, `fz_tu_dong.py`/`fz_may.py` bản mới; ô bạn đã sửa được giữ).
**Cửa sổ tự canh + ngưỡng T4 theo cỡ cửa sổ (2026-11-25).** Mỗi thế được dùng lại bao nhiêu lần = số thế của cửa sổ / số thế MỚI của một lượt huấn luyện. Cửa sổ cố định (625.447) làm số lần
  dùng lại trôi theo độ dài ván và theo số cửa sổ đang chạy (đo 24/11: 3,36 lần thay vì 4; ít cửa sổ thì lại vượt 4). Nay `lt_the` (fz_lien_tuc.sh) trả **cửa sổ = số lần mục tiêu (`.lt_dung_lai`, mặc định 4)
  × trung bình số thế mới của 5 lượt thành công gần nhất** (`.lt_the_moi`; chưa đủ 3 lượt thì lấy số thế trung bình mỗi ván của các gói gần nhất × số ván mới / lượt), kẹp trong [300.000; 1.500.000]. Một số ≥ 100000 trong
  `.lt_cua_so_the` (nhập tay ở menu `w`) = cửa sổ cố định, bỏ qua tự canh. Cỡ cửa sổ được chốt MỘT lần lúc lấy khoá huấn luyện (`LT_THE_HL`). Ngưỡng T4 để nhận lượt (`lt_can_giay`) không còn là 28 phút cố định:
  **phân vị 90% (hạng gần nhất, trên tối đa 10 lượt sạch gần nhất) của [giây gom + tải gói + giây huấn luyện quy theo số thế cửa sổ hiện tại] + 6 phút** (`LT_DU_PHUT`), không thấp hơn 15 phút; chưa đủ 3 lượt thì dùng số đo
  (240 giây + 9 giây / 10.000 thế). Lượt sạch = không phải thử lại, không chờ 429 (`.lt_lich_su_hl`: "giây_gom giây_huấn_luyện số_thế_cửa_sổ"). Kịch bản thử: `thu_lien_tuc/chay_thu.sh tu_canh`, `thu_lien_tuc/test_tu_canh.sh`.

**Máy MỒ CÔI (2026-11-25).** `colab new` bị treo quá giờ (Colab đọc quá 120 đến 180 giây) nhưng máy chủ VẪN cấp T4 sau đó: phiên không tên `[?]` ngồi giữ hạn mức, không ai trả, và vòng lặp thấy
  "đang giữ máy" nên bỏ qua tài khoản. Trước đây chỉ có hai lớp (`xin_may` trả máy mới ngay sau lệnh lỗi; một lượt quét nền sau 100 giây, mất theo cửa sổ). Nay thêm (menu.sh, mục "MÁY MỒ CÔI"):
  (1) GHI NHỚ BỀN `~/.fz_tk/.tu_dong/xin_hong_<tk>` (dòng 1 = giờ, các dòng sau = endpoint các máy tài khoản đang giữ lúc xin): ghi mỗi lần xin hỏng có kết quả mơ hồ (hết giờ, lỗi lạ; KHÔNG ghi khi bị từ chối rõ như hết hạn mức),
  sống sót khi cửa sổ chết; `quet_mo_coi` trả mọi phiên `[?]` MỚI (không có trong danh sách lúc xin, không phải máy của vòng lặp `fz_may_*.txt`) cho tới khi hết `FZ_MO_COI_TTL` (1800 giây); xin được máy sau đó KHÔNG xoá ghi nhớ
  (máy cấp muộn của lần hỏng trước vẫn quét được) mà ghi thêm máy đang giữ vào danh sách "không phải mồ côi". Quét ở: quét nền nhiều mốc (100, 200, 300 giây), đầu mỗi lượt `td_xin_mot_vong`, và đầu mỗi vòng của `lt_vong_chinh`
  (`quet_mo_coi_tat_ca`, cách nhau tối thiểu `FZ_MO_COI_GAP` = 20 giây mỗi tài khoản). (2) `xin_dang_<tk>`: dấu "đang xin" (bao quanh `xin_may`, hết hạn 400 giây) để quét của cửa sổ khác không trả nhầm máy của chính lần xin đó.
  (3) KHOÁ NGOÀI `khoa_ngoai_<tk>` (dòng 1 = giờ, hết hạn `FZ_KHOA_NGOAI_TTL` = 7200 giây): máy khác (WSL: `custom_engine/scripts/chay_t4_thu.py`) đặt chỗ trước khi thuê T4 thử nghiệm; vòng lặp KHÔNG xin và KHÔNG quét tài khoản đó.
  Phía WSL, `chay_t4_thu.py` tránh tài khoản có `may_*`, `xin_dang_*`, `xin_hong_*`, `thu_*` mới, `khoa_ngoai_*`; xin hỏng thì quét ngay, +100 giây, +300 giây rồi ghi `xin_hong_<tk>` cho điện thoại quét tiếp; ghi nhớ
  `~/.chay_t4_thu_dang_xin.json` giúp lần chạy sau (hoặc `chay_t4_thu.py --don`) trả máy mồ côi nếu tiến trình bị giết. Kịch bản thử: `thu_lien_tuc/chay_thu.sh xin_rat_muon` (máy cấp sau CẢ ba mốc quét nền: bản cũ để lại `[?]`), `khoa_ngoai`, `khoa_het_han`;
  `scripts/test_chay_t4_thu.py` (WSL, điện thoại + Colab giả).

**Mạng lên GitHub TỪ MÁY COLAB (2026-11-25, tùy chọn: bật khi có tệp token).** Cũ: điện thoại tải `gen<N>.pt` (20,3 MB) từ máy huấn luyện về rồi tải lên Release (20,3 MB lần nữa),
  mất 39 đến 83 giây mỗi mạng. Nay, nếu có tệp `~/.fz_nets_token` (một dòng: token GitHub quyền ghi Release của kho `REL_NN`), `lt_len_github_colab` (fz_lien_tuc.sh) cho MÁY HUẤN LUYỆN tự
  chạy `gh release upload --clobber` (`gh` có sẵn trên ảnh Colab, đo 25/11: gh 2.102; gửi 20 MB ra ngoài khoảng 0,3 đến 0,7 giây). Token đi từ điện thoại qua ĐẦU VÀO của một lệnh ssh
  (`read -r GH_TOKEN` phía máy), KHÔNG nằm trên dòng lệnh, không ghi tệp trên máy, không vào nhật ký. Điện thoại chỉ đọc danh sách tệp của Release (công khai) để kiểm kích thước + sha256 do máy tính;
  khớp thì coi là đã lên, không tải mạng về điện thoại. Lỗi bất kỳ (không có gh, GitHub từ chối token, 429 hết 3 lần, không khớp) thì ghi rõ lý do, DÙNG ĐƯỜNG CŨ cho lượt này và nghỉ đường mới
  30 phút (`LT_NETS_NGHI_GIAY`). Xoá tệp token = tắt hẳn. Lưu ý an toàn: quyền ghi Release của kho này cũng cho phép đẩy mã lên `main` (GitHub không có quyền riêng cho Release), nên token lộ ra
  thì kẻ xấu chèn được mã vào những gì máy Colab và điện thoại tải từ `main`: dùng token fine-grained chỉ cho kho này, hạn ngắn. Kịch bản thử: `chay_thu.sh len_colab`, `len_colab_loi`.

3. `fz` → **`w`** (hoặc `fz lien_tuc`) ở mỗi cửa sổ. Lần đầu nó hỏi: *số ván mới mỗi lượt huấn luyện* (1000), *cửa sổ huấn luyện* (Enter = **tự canh** 4 lần; số nhỏ hơn 100 = số lần dùng lại mỗi thế, vd 3.5; số từ 100000 = cửa sổ cố định), số phút chừa,
   dãy đời arena; rồi tự **nhập** thư mục `games_gen<k>/` của 4 đời gần nhất thành 4 gói làm cửa sổ ban đầu (mốc đặt ở gói cuối: dữ liệu cũ tính là cũ).
4. Hai thư mục `games_gen…` cũ vẫn nằm đó; `fz_tu_dong.py don_dep` (chạy lúc bắt đầu) dọn chúng theo cửa sổ 4 đời như trước.

**Dừng:** `fz dung` hoặc Ctrl+C → `s` (cả vòng lặp: dừng engine, gom nốt, trả máy, thoát; đang huấn luyện thì làm xong đã) · `d` riêng cửa sổ này · `q` thoát nhưng máy **vẫn chạy**
(ván chưa gửi chỉ an toàn khi Colab chưa thu hồi; mở lại `w` sẽ nhận lại máy, dừng mềm engine còn chạy, gom ván rồi sinh tiếp).

**Mất máy giữa chừng:** mất tối đa số ván chưa gửi (< 50 ván/máy) cộng ván đang chơi dở; cửa sổ xin máy khác ngay. Mất điện thoại/Termux bị giết: cùng cách như `v`.

**Thử mô phỏng:** `custom_engine/scripts/thu_lien_tuc/chay_thu.sh [co_ban|arena|mat_may]` (WSL, root) chạy **đúng mã thật** của vòng lặp với máy Colab / GitHub / engine **giả**,
rồi đối chiếu sổ cái của engine giả với các gói trên điện thoại giả: mỗi ván sinh ra phải về đúng một lần. `scripts/thu_lien_tuc_t4.py` đo trên T4 thật hai engine cùng lúc và
huấn luyện chồng engine (RAM, nps, thời gian).

---

### 9.2. Nhật ký từng cửa sổ (từ 2026-11-20)

Mỗi cửa sổ Termux chạy `fz` (menu hoặc vòng lặp tự động) được bọc bởi `~/fz_nhat_ky.py` (do `lay_ve.sh` tải về): chương
trình chạy **như bình thường**, nhưng **toàn bộ chữ hiện trên màn hình** (menu, câu hỏi và phím bạn gõ, vòng lặp, cả log engine
kéo từ Colab về như `[selfplay] k/N ... nps`, `[nhip]`, `step`) được ghi vào **một tệp riêng của cửa sổ đó**:

```
~/fz_nhat_ky/cua_so_<ngày_giờ>_<pid>.log      mỗi dòng có tiền tố [HH:MM:SS]
```

- **Mỗi lần mở cửa sổ (hay mở lại) một tệp mới.** `<pid>` cũng là số đầu mỗi dòng của `~/.fz_tk/.tu_dong/nhat_ky.txt`, để đối chiếu.
- **Tự cắt:** tệp vượt 20.000 dòng thì bỏ phần đầu, chỉ giữ 10.000 dòng cuối (dòng đầu ghi đã cắt bao nhiêu dòng). Màn hình không bị cắt.
- **Tự xoá:** mỗi lần mở cửa sổ, xoá các tệp `cua_so_*.log` **không thay đổi quá 7 ngày** (nhật ký của cửa sổ đã đóng từ lâu). Chỉ đụng đúng
  mẫu tên đó.
- Mã màu và mã di chuyển con trỏ được bỏ; thanh tiến độ (`\r`) chỉ còn dòng cuối. Dòng đang chờ bạn gõ (câu hỏi) được ghi khi bạn bấm Enter.
- **Không bao giờ làm hỏng cửa sổ:** không phải terminal (ssh không `-t`), thiếu `python3`, `fz_nhat_ky.py` hỏng hoặc chưa tải, hoặc bạn đặt
  `FZ_KHONG_NHAT_KY=1` thì chương trình chạy thẳng như trước và không ghi gì. Lỗi lúc khởi tạo cũng chạy thẳng.
- Xem từ máy tính: `ssh dt 'ls -t ~/fz_nhat_ky | head'` rồi `ssh dt 'tail -n 80 ~/fz_nhat_ky/<tệp>'`. Trên điện thoại: mở tệp bằng trình soạn thảo.
- Cập nhật: `bash ~/lay_ve.sh` (tải thêm `~/fz_nhat_ky.py`; `menu.sh` mới có đoạn bọc ở đầu). Cửa sổ nào đang chạy bằng bản cũ thì chưa được ghi
  cho tới khi mở lại.
- Kiểm: `python/test_fz_nhat_ky.py` (48 mục; cần pty Unix: chạy trong WSL/Linux/Termux).

### 9.3. Cửa sổ "thế thiên tài" (`fz` → `b`, từ 2026-12-09)

Một cửa sổ Termux **riêng, chạy song song với vòng lặp `v` / `w`**, không đụng tới nó: giữ một máy T4, cho **hai bên cùng một mạng** tự chơi ván, rồi hỏi **mọi thế của ván**
ba lần (prior thô = tìm 1 nút, tìm nông, tìm sâu) để đánh dấu thế có **nước thiên tài `!!`** hoặc **nước hay `!`**. Chỉ dùng kết quả tìm kiếm của engine (không luật tay, không xếp hạng).
Định nghĩa đầy đủ (năm tiêu chí, hai tìm kiếm so sánh) nằm ở đầu `custom_engine/python/thien_tai.py`.

**Định nghĩa dấu hiệu (đổi ngày 2026-12-09 từ ngưỡng Elo sang Q thực nghiệm).** Q là giá trị trung bình của một nước ở lần tìm kiếm, từ -1 đến +1, góc nhìn bên đi.
Ở mỗi thế: `a1` = nước có prior thô cao nhất, `a200` = nước nhiều lượt nhất khi tìm nông, `a8k` = nước nhiều lượt nhất khi tìm sâu (nước "thiên tài"),
đối thủ = nước có Q sâu cao nhất trong {nước nhiều lượt thứ hai khi tìm sâu, `a200` nếu khác `a8k`}.
- **Chung cho `!!` và `!`:** thế có ít nhất 2 nước hợp lệ; `a8k` khác `a1`; `dq` = Q sâu(`a8k`) − Q sâu(đối thủ) ≥ **0,2**; prior(`a8k`) / prior(`a1`) ≤ **0,25**.
- **`!!`:** đạt phần chung, thêm cả ba: `a200` khác `a8k`; `a8k` chiếm **< 25%** lượt tìm nông; Q sâu(`a8k`) − Q nông(`a200`) ≥ **0,1** (tìm nông còn mù về lợi thế).
- **`!`:** đạt phần chung, không đủ ba điều kiện thêm của `!!`, và `a8k` chiếm **< 75%** lượt tìm nông (điều kiện riêng của `!`, thêm ngày 2026-12-10: tìm nông đã dồn gần hết lượt vào nước đó thì nước quá lộ, không gắn nhãn). Ngưỡng này không được thấp hơn ngưỡng 25% của `!!`, nên hai cấp lồng nhau.
Lý do bỏ Elo: Elo phình ra gần |Q| = 1 (Q 0,998 so với 0,996 đã là 121 Elo nhưng chỉ hơn 0,002 Q, tức thế đã an bài), còn hiệu Q tuyến tính nên ngưỡng 0,2 có cùng nghĩa ở mọi mức thế.

- **Mở:** menu `fz` → phím **`b`**, hoặc `fz thien_tai [tiêu chí] [bộ sinh] [lọc]` (bỏ trống thì hỏi, Enter = lần chọn trước). Ba tuỳ chọn:
  - **Năm tiêu chí** gắn nhãn, mặc định `0.2:0.25:0.25:0.1:0.75` = `dq` : tỉ lệ prior tối đa : tỉ lệ lượt nông tối đa cho `!!` : hiệu Q nông tối thiểu cho `!!` : tỉ lệ lượt nông tối đa cho `!` (100% = tắt). Menu hỏi lần lượt từng số
    (Enter giữ số trong ngoặc); gõ thẳng một chuỗi thì ô trống = mặc định, `25%` = 0,25 (chỉ cho các tỉ lệ), dấu phẩy thập phân được, ví dụ `fz thien_tai 0,15:20%::`. Hiệu Q nông gõ −2 để bỏ điều kiện đó.
    Khoảng hợp lệ: `dq` 0..2, ba tỉ lệ 0..1 (tỉ lệ nông của `!` không thấp hơn của `!!`), hiệu Q nông −2..2; sai thì báo lý do và không chạy. Giá trị được nhớ cho lần sau và ghi vào mỗi ván (trường `tieu_chi`) để app biết ván quét bằng số nào;
  - **Bộ sinh ván = số lượt khi chơi:** `G3,G5` (mặc định, xen kẽ từng đợt; G3 = 200 lượt hai bên, không PCR; G5 = PCR 75% nước 200 lượt / 25% nước 8000 lượt) hoặc tự chọn
    `nông:sâu:%`, ví dụ `200:8000:25` (= G5), `100:3000:40`;
  - **Số lượt khi LỌC** `nông:sâu` (mặc định `200:8000`): KHÁC với số lượt tìm nông khi chơi; đây là hai tìm kiếm đem so sánh để chấm `!!` / `!`.
- **Tham số tìm kiếm** giữ như sinh dữ liệu huấn luyện. **Lúc sinh ván có nhiễu Dirichlet** y như huấn luyện (từ 2026-12-10: $\varepsilon = 0.25$, $\alpha = 0.15$ ở gốc cho nước tìm đầy đủ, nước tìm nông của PCR không nhiễu; bộ `G3` không dùng PCR nên nước nào cũng có nhiễu); **lúc quét thế thì tắt nhiễu** để nhãn không phụ thuộc may rủi. Bốc nước theo nhiệt độ 0,5 và loại nước kém quá 70,44 Elo; thế khởi đầu từ bộ sinh 3 Mã với cặp đổi màu.
  Lượt thăm của mỗi lần lọc không bao giờ quá 8000.
- **Binary engine:** cửa sổ này hỏi mạng bằng engine UCI (`--uci-nn`: `nneval policy` + `go nodes` + `RootStats`), nên cần binary `custom_engine` dựng từ mã **từ 2026-11-27**
  (`nneval policy`; `--uci-nn` chạy mạng `.fzw` bằng fzcuda có từ 2026-11-25). Binary Release dựng 2026-11-24 **chưa đủ**: ô 04t kiểm trước khi sinh ván và thoát mã 4 với dòng
  "engine không dùng được", cửa sổ dừng ngay (không thử lại vô ích). Dựng bản mới bằng `bien_dich_linux_cuda.bat` (Docker) rồi đưa lên Release là việc của chủ dự án.
- **Tốc độ đo trên T4 thật (2026-12-09, mạng gen687, binary dựng từ HEAD 9d7c00e):** chỉ có **một ô 04t chạy trên máy**, gồm một tiến trình sinh ván và `LUONG` tiến trình engine quét
  (ô 04t, dòng `LUONG`, mặc định **3**). Mỗi thế quét tốn khoảng 8.200 lượt thăm (1 + 200 + 8000), nên `thế/giây × 8000` ≈ lượt thăm/giây:

  | Cài đặt | Số tiến trình quét | Thế quét/giây | Lượt thăm/giây (xấp xỉ) | GPU bận | RAM máy |
  |---|---|---|---|---|---|
  | G3 (200:200, không PCR) | 3 | 2,05 | 16.400 | 84% | 8,3 GB |
  | G5 (200:8000, PCR 25%) | 3 | 1,65 | 13.200 | 86% | 8,4 GB |
  | G3 | 4 | 2,15 | 17.200 | 89% | 9,5 GB |

  So với ô 04l (sinh dữ liệu huấn luyện) cùng máy, cùng binary: 16.700 nps (binary mới) / 18.100 nps (binary Release cũ), tức là quét thế đạt cỡ 90–100% tốc độ sinh dữ liệu.
  GPU đã bận 84–89% nên thêm tiến trình quét chỉ tăng ~5% mà tốn thêm ~1,1 GB RAM; mặc định giữ 3. G5 chậm hơn G3 vì các nước 8000 lượt trong lúc chơi tranh GPU với việc quét.
  Một ô 04t chạy 420 giây (một ô thường chạy hàng giờ) cho 7 ván (G3) với 42 dấu hiệu (17 `!!`, 25 `!`), nên (ngoại suy tuyến tính, chưa đo một giờ liền) một giờ T4 ra cỡ 60 ván / 360 dấu hiệu.
- **Mã thoát của ô:** `04t_thien_tai.py` kết thúc bằng `os._exit(mã)` chứ không `sys.exit(mã)`, vì IPython coi mọi `SystemExit` là lỗi và trả mã 1; nếu không, vỏ báo ô
  (`fz_may.py` ghi mã vào `<ô>.rc`) luôn thấy "lỗi" kể cả khi quét xong thật (đã gặp trên T4: xong thật vẫn ra `rc 1`).
- **Xin máy** đúng nguyên tắc nhiều cửa sổ của vòng lặp (khoá chọn chung `.khoa_chon`, lịch xin chung `.xin_sau`, bỏ qua tài khoản đang dùng ở cửa sổ khác, chụp hạn mức trước khi trả máy).
  Dấu hiệu của cửa sổ này là `tt_w_<pid>` / `tt_may_<tk>` và phiên Colab tên `fztt` nên vòng lặp không nhầm nó với máy của mình.
- **Kết quả:** cứ ~45 giây cửa sổ tải về các ván **có thế `!!` / `!`** (cả ván, kèm dấu hiệu: ở nửa nước nào, nước nào) thành các **gói bất biến**
  `Download/FairyZero/thien_tai/goi/tt_<run>_<offset>.zip` (mỗi gói: các tệp ván `<mã ván>.xz` + `dau_hieu.jsonl`), kèm `thong_ke_<run>.json` (số thế đã quét, số `!!`, `!`).
  Gói chỉ được ghi một lần, nên app đọc lúc nào cũng thấy gói nguyên vẹn.
- **Dừng:** Ctrl+C → **d** = dừng mềm (ô dừng ngay sau thế đang quét, tải nốt, trả máy), **q** = thoát ngay (máy vẫn chạy, mở lại `b` để nhận lại), Enter = tiếp tục.
- **Xoá ván trong app** ghi mã ván vào `thien_tai/da_xoa.txt` (mỗi dòng một mã); cửa sổ Termux đọc tệp này và **không lưu lại** các ván đó.
- **Xem trong app** FairyZero xem ván (`vn.fairyzero.xem`): thẻ **Thế thiên tài** ở màn hình đầu; xem `gui/HUONG_DAN_GUI.md` mục 10.
- **Kiểm:** `python/test_thien_tai.py` (93), `test_thien_tai_sinh.py` (38), `test_fz_thien_tai.py` (53), `test_fz_thien_tai.sh` (74; cần bash, chạy trong WSL), `gui/test/thien_tai_*.dart`.

## 10. Giữ Termux sống khi tắt màn hình

Engine chạy trên Colab nên không phụ thuộc điện thoại. Nhưng tiến trình **giữ máy khỏi bị thu hồi vì
"ngồi không"** chạy **trên điện thoại**: `~/fz_giu_may.py` (menu tự bật sau `m` / `c`, khi mở menu và
trước mỗi ô; tắt khi trả máy ở `t`). Termux bị Android giết thì tiến trình đó chết theo và máy Colab
bị thu hồi sau khoảng 10 phút. Nên suốt lúc selfplay/train hãy giữ Termux sống (cách làm: các gạch
đầu dòng ngay dưới bảng).

**Vì sao cần (đo 2026-09-26, Colab CLI 0.7.4, mỗi cách một máy CPU):**

| Cách | Kết quả |
|---|---|
| Không làm gì / một tiến trình ghi tệp mỗi phút | bị thu hồi ~10 phút sau khi xin |
| Báo `tun/m/<máy>/keep-alive/` mỗi 60 giây (cách CLI ≤ 0.7.2 giữ máy; 0.7.4 đã bỏ) | **vẫn** bị thu hồi ~10 phút |
| Kernel bận (một khối lệnh chạy dài) / CPU 100% qua ssh | bị thu hồi ~12–15 phút |
| `colab status` mỗi 60 giây | bị thu hồi ~12 phút |
| Một phiên ssh luôn mở có dữ liệu chạy / **ssh ngắn (`true`) mỗi 60 giây** | **sống** (20+ phút, đo tiếp) |

Tức là Colab tính "đang dùng" theo **kết nối ssh vào máy**. `fz_giu_may.py` mở một phiên ssh ngắn
mỗi 60 giây — trừ khi menu đang có phiên ssh tới máy đó (xem log `l`, khởi động ô: chính nó đã là
hoạt động). Colab chỉ cho **một** phiên ssh mỗi máy, nên trong vài giây nó ssh, nó giữ tệp khoá
`fz_giu_<tên máy>.ssh` và menu chờ khoá đó rồi mới nối (khoá cũ hơn 60 giây = sót lại, bỏ qua).
Trước mỗi lần nó kiểm tên phiên còn trỏ đúng máy (`colab ssh --proxy-mode` TỰ XIN MÁY MỚI nếu tên
không còn); tự dừng khi máy không còn trong danh sách của tài khoản. Kiểm:
`python ~/fz_giu_may.py song <endpoint>` (0 = đang chạy; endpoint xem ở `k`), nhật ký
`~/.config/colab-cli/fz_giu_<endpoint>.log`.

Giữ Termux sống:

- `termux-wake-lock` (hoặc kéo thanh thông báo Termux → **Acquire wakelock**).
- **Cài đặt → Ứng dụng → Termux → Pin → Không hạn chế**. Trên Samsung còn phải bỏ Termux khỏi
  "Ứng dụng ngủ" / "Ứng dụng ngủ sâu".
- Đừng vuốt tắt Termux khỏi danh sách đa nhiệm.

Termux lỡ bị giết: mở lại, `colab sessions` xem máy còn không. Còn thì menu `l` xem tiếp; mất rồi thì dữ
liệu trên máy đó mất theo — máy hay chết thì selfplay theo lượt ngắn hơn (`SECS = 7200`) và tải zip
về sau mỗi lượt.

### 10.1. Rớt mạng một lúc (vd 30 giây)

Không sao — ô đang chạy **trên máy Colab** (tiến trình riêng, xem mục 6.1), không cần điện thoại nối
mạng. Từng phần:

| Phần | Rớt mạng thì |
|---|---|
| Ô chạy nền (04, 06, 07…) | Chạy tiếp bình thường, log vẫn ghi trên Colab |
| Giữ máy (keep-alive, 60 giây/lần) | Lỗi mạng chỉ bị bỏ qua và thử lại lần sau; 30 giây = lỡ tối đa một lần. Chỉ dừng khi Colab trả lỗi 4xx hai lần liền (hết hạn đăng nhập) |
| Xem log trực tiếp | ssh tự phát hiện đường truyền chết sau ~60 giây (`ServerAliveInterval`). Menu in `[mất kết nối … nối lại sau N giây]` và tự nối lại, chờ giãn dần 5 → 30 giây (Colab chỉ cho một phiên ssh; phiên cũ chưa được dọn thì báo `HTTP 429`), in 20 dòng log cuối rồi xem tiếp. Chỉ bỏ cuộc khi mất kết nối **liên tục** hơn 10 phút (tính từ lúc bắt đầu mất, không phải từ lúc bắt đầu xem). **Chuỗi `04 06` không bị dứt.** Lỡ về menu giữa chuỗi (Ctrl+C / mất kết nối quá lâu): menu nhớ phần còn lại (dòng đầu menu: `Chuỗi đang chờ …`) — `l` xem ô đó tới khi xong rồi hỏi chạy tiếp (Enter = chạy, `n` = bỏ) |
| Khởi động ô (`colab exec`) | `Connection was lost` → tự thử lại 3 lần (mục 13) |
| Tải về (`d`, ô 06 tự tải) | Đứt giữa chừng → bỏ phần dở, tự tải lại (3 lần). Vẫn lỗi: `l` tải bù / `d` |
| Ô nhanh (01, 05, 09) | Lỗi thì chạy lại |

Rớt mạng **lâu** (hàng giờ) thì ô vẫn chạy, nhưng Colab có thể thu hồi máy vì không nhận được
keep-alive — càng lâu càng rủi ro; máy mất thì `/content` mất theo.

### 10.2. Cài trên một điện thoại khác

Làm lại từ mục 2 tới mục 5 trên máy mới (cài gói, `termux-setup-storage`, đăng nhập, `lay_ve.sh`).
Mỗi điện thoại giữ **riêng** đăng nhập, danh sách máy (`sessions.json`) và tài khoản phụ (`~/.fz_tk`).
Cần biết:

- Cảnh báo "hai cửa sổ cùng tài khoản" chỉ thấy các cửa sổ **trên cùng một điện thoại**. Dùng cùng
  một tài khoản Google trên hai điện thoại thì điện thoại kia thấy máy của điện thoại này là `?` ở
  menu `t` (không có tên), không xem log / chạy ô trên đó được. Nên: **mỗi điện thoại một tài khoản
  Google khác nhau**.
- Keep-alive (mục 10) chạy trên điện thoại đã xin máy (`m`) — giữ Termux sống ở **điện thoại đó**.
- Ô lệnh bạn đã sửa (vd `SECS` ở ô 04, `GEN_CURRENT` ở ô 00) không tự sang máy mới: chép thư mục
  `Download/FairyZero/o_lenh` sang, hoặc sửa lại.

---

## 11. Cách B: script tự động

`scripts/colab_termux.sh` gói cả đời thành vài lệnh, **tham số cố định** (giống ô sổ tay mặc định).
Chỉ nên dùng khi đã quen và không cần sửa gì.

```bash
curl -LO https://raw.githubusercontent.com/phuc11731510/chess_variant_engine/main/custom_engine/scripts/colab_termux.sh
export GEN=0
bash colab_termux.sh start      # colab new --gpu T4 (hoặc dùng lại phiên fz có sẵn), kiểm GPU, ô 02, nạp mạng
bash colab_termux.sh selfplay   # ô 04 (SECS=… để đổi thời gian)
bash colab_termux.sh status     # ô 05 (status train / status arena)
bash colab_termux.sh fetch      # ô 06 + colab download zip
bash colab_termux.sh train      # ô 07 (DATA=… để cửa sổ trượt)
bash colab_termux.sh getnet     # colab download gen{GEN+1}.onnx/.pt
bash colab_termux.sh arena      # ô 08
bash colab_termux.sh stop
```

**`start` chọn nguồn mạng đời `GEN` theo thứ tự** (khác ô 02!):

1. Có `Download/FairyZero/genN.onnx` / `.pt` trên điện thoại → **tải lên tệp đó**.
2. Không có, `GEN=0` → **tạo mạng đời 0 mới** rồi tải về điện thoại.
3. Không có, `GEN>0` → tải từ Release `NN_Model` (`colab_termux.sh` dùng `python/lay_mang.py`: `.onnx` đời cũ tự chuyển từ `.pt`).

Muốn chắc chắn dùng mạng trên Release thì dùng cách A.

---

## 12. Lệnh Colab CLI dùng tay

| Lệnh | Việc |
|---|---|
| `colab sessions` | Liệt kê các máy đang giữ |
| `colab status -s fz` | Phần cứng, cấu hình máy, trạng thái |
| `colab new -s fz --gpu T4` | Xin máy T4 (thiếu `--gpu` = CPU) |
| `echo '!lệnh' \| colab exec -s fz` | Chạy một lệnh (cú pháp ô Colab) |
| `colab exec -s fz -f tệp.py` | Chạy một tệp (không ghép ô cấu hình — dùng `o` nếu ô cần biến của ô 00) |
| `colab console -s fz` | Shell thật (tmux) trên máy Colab |
| `colab ls -s fz /content` | Liệt kê tệp trên máy |
| `colab upload -s fz <điện thoại> <máy>` | Tải lên |
| `colab download -s fz <máy> <điện thoại>` | Tải về |
| `colab log -s fz -o log.md` | Lưu lịch sử các lệnh đã chạy |
| `colab stop -s fz` | Trả máy |

---

## 13. Sự cố thường gặp

**Nhận máy CPU thay vì T4** → mục 4.

**Menu `u` thiếu tệp so với MT Manager (nhất là ở bộ nhớ trong)** — Android 11 trở lên: quyền bộ nhớ
thường của Termux chỉ cho thấy thư mục, ảnh/video/nhạc, và tệp Termux tự tạo; tệp khác do ứng dụng
khác tạo (pdf, apk, zip của trình duyệt…) bị Android giấu. MT Manager thấy hết vì có quyền **Quản lý
tất cả các tệp**. Cấp quyền đó cho Termux: **Cài đặt → Ứng dụng → Termux → Quyền → Tệp và phương
tiện → Cho phép quản lý tất cả các tệp** (hoặc Cài đặt → Ứng dụng → Quyền truy cập đặc biệt → Quyền
truy cập tất cả các tệp → Termux), rồi mở lại menu. Không thấy Termux trong danh sách đó thì bản
Termux quá cũ, cập nhật từ cùng nguồn (GitHub/F-Droid). Riêng `Android/data`, `Android/obb` thì
Android chặn cả khi có quyền này. Tệp tên bắt đầu bằng dấu chấm: gõ `.` trong menu `u`.

**`[!] Thiếu …/fz_may.py`** — `~/lay_ve.sh` trên máy là bản cũ (trước 24/09, chưa biết tự cập nhật
và chưa biết tệp `fz_may.py`). Tải lại nó một lần; từ đó nó tự cập nhật:
`cd ~ && curl -fLO https://raw.githubusercontent.com/phuc11731510/chess_variant_engine/main/custom_engine/scripts/colab_cells/lay_ve.sh && bash lay_ve.sh`

**`o: command not found`** — chưa `source ~/.bashrc` sau khi chạy `lay_ve.sh`, hoặc mở Termux
mới trước khi `.bashrc` được sửa. Chạy `source ~/.bashrc`.

**`cat: …/o_lenh/04_*.py: No such file`** — sai số ô, hoặc chưa `bash lay_ve.sh`, hoặc đổi tên tệp
(tên phải bắt đầu bằng `<số>_`). Xem: `ls ~/storage/downloads/FairyZero/o_lenh`.

**`SyntaxError` / `IndentationError` sau khi sửa ô** — lỡ xoá dấu cách thụt lề, dấu ngoặc hay dấu
`\` cuối dòng của lệnh. So với bản gốc: `bash lay_ve.sh -f` tải lại (ghi đè) — sao lưu ô đã sửa trước.

**`NameError: name 'E' is not defined`** — chạy ô bằng `colab exec -f` thay vì `o`, nên thiếu ô
cấu hình. Dùng `o <số>`.

**Ô 02 báo `[quick]` lỗi** — Release chưa có binary hoặc Colab đổi image: `o 02b` (8-12 phút), rồi
tải binary về theo lệnh ô in ra và đưa lên GitHub Release (tên đúng: `custom_engine`).

**Ô chạy nền xong ngay (`ma thoat` khác 0)** — lỗi khi khởi động; đọc log bằng menu `l` (in từ đầu). Hay gặp: thiếu mạng (`/content/genN.fzw` — hoặc `.onnx` ở kiểu mạng `onnx` — không có: kiểm `GEN_CURRENT`),
hoặc máy không có GPU.

**Huấn luyện báo không thấy `.pt`** — `gen{GEN_CURRENT}.pt` chưa có trên máy (Release chưa có tệp đó):
`colab upload` từ điện thoại (mục 8).

**`colab: command not found`** — chạy lại mục 2.4.

**Tải lên báo `SSLError … UNEXPECTED_EOF_WHILE_READING`** — lỗi của `colab upload`: nó gửi CẢ tệp
(mã hoá base64, to thêm 1/3) trong một yêu cầu, tệp lớn (~100 MB) bị proxy Colab cắt ngang. Menu
(`u`, `c`, chia sẻ tệp → Termux) giờ tải lên qua `ssh` — không bị giới hạn này. Tránh gõ tay
`colab upload` cho tệp lớn.

**`RuntimeError: Connection was lost.`** (khung Traceback của `colab exec`) — không mở được kết nối
tới kernel Colab (mạng chập chờn). Giờ menu chỉ dùng `colab exec` khi chụp môi trường cho máy mới hoặc
khi `ssh` hỏng; lúc đó nó tự thử lại 3 lần (cách 5 giây). Vẫn lỗi: kiểm mạng, `fz` → `k`, chạy lại ô.

**Mất dữ liệu dù máy chưa hết hạn mức** (ô 09 không dừng được, `Session 'fz' not found`, máy mới
tên `fz` trống trơn) — Colab CLI đã xoá phiên khi `colab exec` vào kernel cũ bị lỗi 404 (mục 6.1).
Bản menu mới không còn gọi kernel cũ. Nếu vẫn gặp: **đừng xin máy mới vội** — mở `fz` → `t`: còn
máy `?` thì `n <số>` để nhận lại (dữ liệu còn nguyên nếu máy chưa bị thu hồi).

**`lay_ve.sh` tải về ô vẫn là bản cũ** — trước đây `raw.githubusercontent.com` lưu đệm ~5 phút sau
mỗi lần cập nhật. Giờ `lay_ve.sh` tải theo mã commit mới nhất (dòng cuối in `ban <mã>`); vẫn cũ thì
chạy lại sau vài phút (GitHub API giới hạn 60 lần/giờ, quá thì quay về cách cũ).

**Đăng nhập hết hạn / lỗi quyền** — chạy `colab sessions` để nó in lại link đăng nhập, làm lại mục 3.

**Cửa sổ "đứng hình", đòi mã đăng nhập dù vừa đăng nhập / tệp token vẫn tốt** (đo 2026-10-26) — hai nguyên nhân:
1. Colab CLI 0.7.x xin làm mới token (mỗi giờ) kèm 6 quyền; có tài khoản Google chỉ cấp 3 quyền cơ bản
   (openid, email, profile) thì Google trả `invalid_scope`, CLI tưởng token hỏng và hỏi lại mã -- trong khi
   `refresh_token` vẫn hiệu lực và API Colab chấp nhận token 3 quyền. `~/fz_colab.py` (tải bằng `bash ~/lay_ve.sh`)
   làm lại bước làm mới cho đúng; menu và vòng lặp tự dùng nó. Kiểm tra: `python ~/fz_colab.py --token`
   (chạy với `HOME=~/.fz_tk/<tên>` cho tài khoản phụ): `FZ_TOKEN=ok` / `hong` / `thieu` / `mang`.
2. Lệnh chạy nền bị bắt đầu ra thì lời nhắc "Enter the authorization code" không ai thấy mà vẫn chờ bạn gõ.
   Vòng lặp v và các lệnh nền giờ **không bao giờ hỏi mã** (thoát ngay, báo tài khoản nào cần đăng nhập lại:
   `fz` → `a` → `x` → `n`). Xoá tài khoản ở `a` → `x` không cần token dùng được.

**Thoát khỏi vòng lặp v** — `Ctrl+C` hoặc `Ctrl+D` (một lần) mở menu: `d` dừng mềm CHỈ cửa sổ này (chơi nốt ván dở,
tải về, trả máy; cửa sổ khác không bị ảnh hưởng), `s` dừng mềm cả vòng lặp, `q` thoát ngay (máy VẪN CHẠY, hỏi lại
để chắc). `Ctrl+C` hai lần liền (trong 3 giây) = thoát ngay kể cả khi đang kẹt. `Ctrl+D` ở menu chính `fz` = hỏi
thoát; ở các lời nhắc khác = huỷ.

**`$'\r': command not found`** — tệp mang xuống dòng kiểu Windows: `sed -i 's/\r$//' <tệp>`.

---

Tham khảo: [google-colab-cli](https://github.com/googlecolab/google-colab-cli) ·
[Hướng dẫn cài trên Termux (issue #131)](https://github.com/googlecolab/google-colab-cli/issues/131) ·
tham số engine đầy đủ: `HUONG_DAN.md` mục D.
