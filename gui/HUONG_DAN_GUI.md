# Hướng dẫn BUILD & SỬ DỤNG GUI FairyZero

> Giao diện đồ hoạ (Flutter, Windows; Android chỉ để XEM ván huấn luyện, xem mục 8) cho engine cờ biến thể 10×10. Cách dùng chính là **xem mạng tự
> đấu** và **chơi với máy** từ màn hình chính (mục 0), và **xem lại ván đã lưu** (`--replay`, xem `xem_lai.bat`). Số chiếu còn lại in trên quân Hoàng gia, cửa sổ khoá tỉ lệ vuông.
>
> **Bộ quân (12 loại, khớp `custom_engine/src/app/variant_setup.cc`):** Tốt `p`, Mã `n`, Tượng `b`, Xe `r`,
> Hậu `q`, Hoàng gia `k` (quân royal), Centaur `m`, Wildebeest `v`, Alibaba `y`, Sergeant `s`, Pháo `c`,
> Grasshopper `g`. Không còn Archbishop, Chancellor, Amazon.

---

## 0. Tóm tắt nhanh (máy tính, từ 2026-11-29)

```powershell
cd D:\chess_variant\gui
flutter build windows --release
D:\chess_variant\fz_gui.bat          # màn hình chính
D:\chess_variant\xem_tu_dau.bat      # mở thẳng "Xem tự đấu" với cài đặt đã lưu
```
Mở app **không kèm chế độ** ở dòng lệnh (hoặc `--tu-dau`) là vào **màn hình chính**:

- **Mạng:** Kho mạng như app Android: tải `gen<N>.pt` mới nhất từ Release, đổi ngay trên máy (khung ONNX); nếu có `py -3` (torch +
  onnx) thì xuất thêm `gen<N>.onnx` bằng chính hàm của `train.py` (`lay_mang.py onnx`, ~40 giây): đồ thị có gộp phép tính, trên
  DirectML (Iris Xe) nhanh hơn khung ~40%. Kho ở `%LOCALAPPDATA%\FairyZero\mang`. Chọn đời, xoá đời.
- **Chạy mạng bằng** GPU (DirectML, lô 64) hoặc CPU. Đo 2026-11-29 (Iris Xe, gen268, bản gộp): ~150–180 lượt / giây, nên 8000 lượt
  mất khoảng 45–55 giây mỗi nước.
- **Xem tự đấu:** số lượt thăm hoặc thời gian mỗi nước (mặc định 8000 lượt), nhiệt độ (0,5 cả ván), bỏ nước kém hơn nước nhiều lượt
  thăm nhất quá N Elo (70,44 như sinh dữ liệu; engine chọn nước bằng chính hàm `SelectMoveEdge` của tự đấu, tuỳ chọn UCI
  `TempEloCutoff`), nhiễu Dirichlet (mặc định TẮT để xem mạng đánh tốt nhất), thế khởi đầu ngẫu nhiên (`sinh_the_khoi_dau*.py`, chọn 1 trong 3 kiểu: quân thêm ngẫu nhiên,
  quân thêm luôn là Mã, hoặc bản cũ 10 Tốt + 5 Sergeant; cần `py -3`). Thanh trên: về màn hình chính, Tạm dừng / Tiếp tục (Space), Ván mới, bảng tìm kiếm (L; cần cửa sổ rộng hơn bàn: phóng
  to cửa sổ). Ván ghi vào `tu_dau_log\tu_dau_*.txt`.
- **Chơi với máy:** cầm Trắng / Đen, máy nghĩ theo số lượt thăm hoặc thời gian cố định, thế ngẫu nhiên / chuẩn. Máy tìm kiếm như lúc
  sinh dữ liệu nhưng luôn đi nước tốt nhất (nhiệt độ 0), không nhiễu, giữ cây giữa các nước. Thanh nước đi dưới bàn (bấm để xem lại,
  End = về thế hiện tại), Ván mới. Bảng phong cấp dùng ảnh quân trên bàn.
- **Nâng cao** (mục mở ra trong thẻ Xem tự đấu và thẻ Chơi với máy, mỗi chế độ một bộ riêng): `cpuct`, `cpuct-factor`,
  `PolicySoftmaxTemp`, `fpu-value`, `noise-epsilon`, `noise-alpha`, `minibatch-size` / `FixedBatch` (trống = tự động), `nn-cache-size`,
  giữ cây giữa các nước, `two-fold-draws`, `sticky-endgames`, giới hạn ván tự đấu (400 nửa nước), và ô "Tuỳ chọn UCI khác" (mỗi
  dòng `tên = giá trị`, gửi sau cùng). Mặc định như lúc sinh dữ liệu; nút "Về như sinh dữ liệu". Chơi với máy có thêm nhiệt độ,
  ngưỡng Elo (chỉ có tác dụng khi nhiệt độ > 0) và nhiễu như Xem tự đấu.
- **Lưu ván chơi:** mỗi ván chơi với máy ghi vào `choi_log\choi_<ngày giờ>.txt` NGAY SAU MỖI NƯỚC (đóng app giữa chừng vẫn còn đủ các nước): nước của bạn, nước của máy kèm lần tìm của nó (8 nước nhiều lượt nhất, Q, prior), hết ván thêm dòng `# kết quả: ...`.
- **Phân tích ván (điện thoại):** chơi với máy xong ván thì thanh công cụ có nút "Phân tích ván" (biểu tượng cây): nó mở lại đúng ván vừa chơi (từ nhật ký `choi_*.txt`) ở chế độ xem lại, dừng ở nước cuối, để lùi dần. Ở chế độ xem lại (cả mở từ "Xem lại ván") có hai nút như app xem ván: chọn mạng (biểu tượng chip; mặc định là mạng đang chọn ở màn hình chính) và "Phân tích thế đang xem" (MCTS + cây tìm kiếm, tự chọn số lượt, đi xuống từng nước; dùng được cho cả nước của bạn lẫn của máy). Bảng tìm kiếm bên dưới có "Prior thô" của mạng cho từng thế. Cần mạng đã tải ở Kho mạng.
- **Xoá lịch sử:** mỗi dòng ở "Xem lại ván" có nút thùng rác (xoá ván đó), và dưới danh sách có "Xoá hết ván chơi với máy (N)" / "Xoá hết ván tự đấu (N)" (xoá cả những ván không còn nằm trong 12 dòng gần nhất). Luôn hỏi lại trước khi xoá, không hoàn tác được; chỉ xoá các tệp `choi_*.txt` / `tu_dau_*.txt`, không đụng tệp khác trong thư mục. Ván chơi chưa xong mà xoá thì không chơi tiếp được nữa (hộp hỏi có nói rõ).
- **Chơi tiếp ván dở:** thoát giữa ván lúc nào cũng được. Ở "Xem lại ván", ván chơi chưa có dòng `# kết quả:` ghi "chưa xong (chơi tiếp được)"; mở ván đó thì thanh công cụ có nút "Chơi tiếp". Bấm vào thì ván nạp lại đủ các nước đã đi (cùng thế xuất phát, cùng bên bạn cầm), tới lượt ai thì người đó đi, và các nước sau ghi NỐI vào chính tệp nhật ký đó (thêm một dòng `# chơi tiếp ...`), không mở tệp mới. Mạng và cách máy nghĩ lấy theo cài đặt hiện tại.
- **Thế khởi đầu ngẫu nhiên:** trong lúc engine nạp mạng (vài giây, lâu nhất trên điện thoại) bàn để TRỐNG, không vẽ thế chuẩn cũ; thế thật hiện ra khi engine báo.
- **Xem lại ván:** 12 nhật ký gần nhất, cả ván tự đấu (`tu_dau_log`) lẫn ván chơi (`choi_log`, ván cầm Đen mở với bàn lật). Ván trong dữ liệu huấn luyện vẫn mở bằng `xem_lai.bat`.

Cài đặt được nhớ ở `%LOCALAPPDATA%\FairyZero\cai_dat.json` (mở app là ghi đủ mọi tham số, kể cả phần nâng cao `spNangCao` / `plNangCao`; chỉnh tay khi app TẮT, khoá sai kiểu thì dùng mặc định). Engine: `custom_engine\build-dml\custom_engine.exe` (tự tìm từ chỗ đặt
app; build lại sau mỗi lần đổi luật: `ninja -C custom_engine\build-dml custom_engine.exe` trong shell MSYS2 ucrt64). Các cờ dòng lệnh
cũ (`--self-play`, `--replay`, `--replay-dir`, `--start-fen`, ...) vẫn mở thẳng bàn cờ như trước (mục 3).

---

## 1. Cần gì để build

| Thứ | Ghi chú |
|---|---|
| **Flutter SDK** | Đã cài ở `D:\flutter` (kênh stable). Gõ `flutter` được nếu `D:\flutter\bin` đã trong PATH; nếu chưa, dùng `D:\flutter\bin\flutter.bat`. |
| **Visual Studio Build Tools** (C++ desktop) | Để Flutter biên dịch app Windows. Máy này đã có. `flutter doctor` báo `[√] Visual Studio - develop Windows apps` là đủ. |
| **Engine đã build** | File `custom_engine.exe` — xem `custom_engine\HUONG_DAN.md`. Bản **`build-dml`** để chạy GPU (provider `dml`), bản `build` cho CPU. |
| **Một model `.onnx`** | Mạng đã huấn luyện (vd `...\dist\FairyZero\models\12bx144fx8s_3.onnx`). |

> GUI **không tự chứa engine**: nó *mở* `custom_engine.exe` ở nền và nói chuyện qua giao thức UCI.
> Phải trỏ đúng `--engine` tới file engine và `--model` tới file `.onnx`.

---

## 2. Build

```powershell
cd D:\chess_variant\gui

# Bản phát hành (KHUYẾN NGHỊ để dùng/mang đi — nhanh, gọn):
flutter build windows --release
#   -> build\windows\x64\runner\Release\   (gồm fairyzero_gui.exe + data\ + *.dll)

# Bản gỡ lỗi (có hot-reload khi phát triển):
flutter build windows --debug
#   -> build\windows\x64\runner\Debug\
```

Cả thư mục `Release\` (hoặc `Debug\`) là **tự đủ để chạy** (đã kèm runtime Flutter + ảnh quân trong
`data\`). Muốn mang sang máy khác: copy nguyên thư mục đó **+** engine (`custom_engine.exe` và các
`.dll` đi kèm như `onnxruntime.dll`, `DirectML.dll`) **+** file model `.onnx`.

---

## 3. Cách chạy & cờ lệnh

### 3.1 Hai cách truyền cờ lệnh
- **Chạy thẳng exe (chuẩn, ít lỗi nhất):**
  ```powershell
  .\build\windows\x64\runner\Release\fairyzero_gui.exe --engine "..." --model "..." --provider dml
  ```
- **Qua `flutter run` (khi đang phát triển):** cờ lệnh phải bọc trong `--dart-entrypoint-args`:
  ```powershell
  flutter run -d windows --dart-entrypoint-args "--engine ... --model ... --provider dml --movetime 5000"
  ```
  > ⚠️ `flutter run` gửi cả cụm trong dấu nháy là **một chuỗi**; GUI đã tự tách theo khoảng trắng.
  > Nhưng nếu **đường dẫn có dấu cách** thì hãy chạy thẳng exe (cách trên).

### 3.2 Bảng cờ lệnh
| Cờ | Ý nghĩa | Mặc định |
|---|---|---|
| `--engine <path>` | Đường dẫn `custom_engine.exe`. **Bắt buộc để chơi với máy.** | `engine/custom_engine.exe` |
| `--model <onnx>` | File trọng số `.onnx`. **Bắt buộc để máy ĐI.** | (không nạp) |
| `--provider cpu\|dml\|cuda` | `dml` = GPU (cần bản `build-dml`); `cpu` = không GPU. | `cpu` |
| `--movetime <ms>` | Thời gian máy nghĩ mỗi nước (mili-giây). | `5000` |
| `--visits <N>` | Hoặc số node/nước cố định (ưu tiên hơn `--movetime`). | — |
| `--black` | Bạn cầm **Đen** (bàn tự lật, quân bạn ở đáy). | cầm Trắng |
| `--white` | Bạn cầm Trắng. | (mặc định) |
| `--start-fen "<FEN>"` | Thế cờ bắt đầu tuỳ chọn. | startpos biến thể |
| `--demo-move <uci>` | (Gỡ lỗi) tự đi 1 nước của NGƯỜI ngay khi mở, vd `--demo-move b3b4`. | — |
| `--self-play` | Máy tự đấu cả hai bên, người chỉ xem; tham số tìm kiếm như lúc sinh dữ liệu (`LaunchConfig.trainingUciOptions`), chỉ khác số lượt thăm (`--visits`). Nhật ký ghi vào `tu_dau_log\`. | tắt |
| `--replay <tệp>` | Chỉ **xem lại** một ván đã lưu (không tìm kiếm): nhật ký `tu_dau_log\tu_dau_*.txt` hoặc tệp các nước UCI. Đường dẫn không được có khoảng trắng. | — |
| `--replay-dir <thư mục>` | **Xem lại nhiều ván** có bảng chọn ván bên trái (xem 4b): thư mục có `chi_muc.tsv` + `van_NNNN.txt` do `xem_du_lieu.py --xuat` ghi. | — |
| `--replay-game <N>` | (Với `--replay-dir`) mở sẵn ván có cột `so` = N. | ván đầu bảng |
| `--start-fen-file <tệp>` | Như `--start-fen`, đọc FEN (dòng đầu không rỗng, không bắt đầu bằng `#`) từ tệp; `xem_tu_dau.bat` dùng để bắt đầu từ thế ngẫu nhiên. | — |
| `--temperature <T>` | (Tự đấu) nhiệt độ chọn nước. | `0.5` (như sinh dữ liệu) |
| `--temp-cutoff <N>` | (Tự đấu) chỉ dùng nhiệt độ trong N nửa nước đầu; `0` = cả ván. | `0` (như sinh dữ liệu) |

> **Kiểm tra cờ đã ăn chưa:** khi mở, terminal in dòng `LaunchConfig:` — phải thấy `engine`, `model`,
> `provider` đúng (KHÔNG phải mặc định). Nếu engine không khởi động (sai đường dẫn) sẽ có dòng chữ
> **cam** ở đáy cửa sổ và chạm quân không thấy gì.

---

## 4. Cách chơi (tính năng)

- **Chạm-chạm:** chạm quân mình → các ô đi được **sáng lên** (ô đang chọn nền vàng, ô đích chấm
  tròn, ô ăn quân vòng tròn) → chạm ô đích để đi.
- **Kéo-thả:** bấm giữ quân rồi kéo — quân **giữ đúng điểm bạn đã bấm** (không nhảy về tâm con trỏ);
  **ô đích xác định theo VỊ TRÍ CON TRỎ** lúc thả. Thả vào ô hợp lệ thì đi; thả sai thì quân về chỗ cũ.
- **Phong cấp:** khi Tốt/Sergeant tới hàng 8 (tuỳ chọn) hoặc hàng 9 (bắt buộc), hiện **bảng chọn quân**
  tại cột ô đích (Hậu, Xe, Centaur, Wildebeest, Pháo, Grasshopper, Alibaba, Mã, Tượng) — chạm chọn
  (chạm nền tối = huỷ).
- **Số trên quân Hoàng gia:** số lần Hoàng gia bên đó **còn có thể bị chiếu trước khi thua** (luật
  8 lần chiếu). Bắt đầu là `8`, giảm dần mỗi lần bị chiếu. Ván của các đời trước 2026-11-22 bắt đầu từ `7`.
- **Lật bàn:** thêm `--black` để cầm Đen (quân bạn ở đáy).
- **Cửa sổ:** vuông, **khoá tỉ lệ** — kéo giãn vẫn giữ bàn cờ vuông, vừa khít.
- Máy đi xong nước của bạn sẽ hiện **"Máy đang nghĩ…"**; hết ván hiện **kết quả** (Trắng/Đen thắng / Hoà).

### 4b. Xem mạng tự đấu và xem lại ván (cách dùng chính)

- `xem_tu_dau.bat`: máy tự đấu cả hai bên với mạng ở `--model`, GPU tích hợp qua DirectML. Đổi mạng: sửa
  đường dẫn `--model` trong tệp. **Mạng phải là mạng của biến thể hiện tại** (`.onnx` đổi từ `genN.pt` bằng
  `custom_engine\python\lay_mang.py`, có đầu ra `mlh`) và **engine `build-dml` phải được dựng lại sau mỗi lần
  đổi luật** (`ninja -C build-dml`), nếu không engine đọc luật / thế xuất phát cũ.
- `xem_tu_dau.bat` bắt đầu từ **thế xuất phát ngẫu nhiên**, đúng như lúc sinh dữ liệu và arena (`python\sinh_the_khoi_dau.py --n 1`, mỗi lần bật một thế khác); thế cứng `kStartposFen` của engine chỉ là thế tạm. Không có `py -3` thì rơi về thế tạm.
- `xem_lai.bat` có ba cách dùng:
  - không tham số: ván mới nhất trong `tu_dau_log\` (nhật ký của `xem_tu_dau.bat`);
  - `xem_lai.bat tu_dau_log\tu_dau_XXXX.txt`: một nhật ký cụ thể;
  - **`xem_lai.bat "Dữ liệu huấn luyện\games_gen1" [số]`**: xem các ván tự đấu nằm trong **dữ liệu huấn luyện** (thư mục, gói `.zip` của vòng lặp hoặc một tệp `.xz`; kéo thả lên tệp `.bat` cũng được). Lần đầu `custom_engine\python\xem_du_lieu.py` đổi cả nguồn sang nhật ký + bảng chỉ mục trong `tu_dau_log\xem_<tên>` (463 ván ≈ 11 giây, ≈ 62 MB; engine được hỏi thế cuối để biết lý do kết thúc), các lần sau mở ngay. Thư mục đã đổi sẵn (có `chi_muc.tsv`) mở thẳng.
- **Bảng chọn ván** (xem lại nhiều ván, bên trái cửa sổ): lọc theo kết quả (Trắng thắng / Đen thắng / Hoà), theo lý do kết thúc (đủ 7 lần chiếu, hết nước đi, luật 50 nước, lặp thế, bị cắt) và theo **số quân còn lại ở cuối ván**; sắp xếp theo số nửa nước hoặc số quân; bấm một dòng để xem ván đó; **[** và **]** = ván trước / sau trong danh sách đang lọc; **G** = ẩn / hiện bảng. Tìm các ván "thắng thua mà còn gần đủ 60 quân": chọn Trắng thắng hoặc Đen thắng, kéo thanh "còn ít nhất N quân" lên cao, sắp xếp "Ít nửa nước nhất".
- Để hiểu vì sao ván kết thúc: dòng trên cùng ghi **lý do** ("Đen hết nước đi (thua)", "Trắng đủ số lần chiếu"...) và số quân hai bên ở thế đang xem; thanh nước đi đánh dấu nước **chiếu** (`+` chiếu, `++` chiếu đôi, tô đỏ), số trên quân Hoàng gia là số lần chiếu còn lại.
- **Xem xác suất chọn nước khi áp nhiệt độ:** cột **%N** của bảng tìm kiếm là tỉ lệ lượt thăm (N / tổng). **Rê chuột vào tiêu đề %N** thì hiện menu: %N^2 (T = 0,5, như sinh dữ liệu và arena), %N^4 (T = 0,25), %N^10 (T = 0,1), %N^0.5 (T = 2). Chọn một mức thì thêm một cột %N^e cạnh %N = N^e / ΣN^e: đúng xác suất engine chọn từng nước ở thế đó (engine chọn theo (N / N_max)^(1/T), `MoveChoiceProbabilities` trong selfplay_game.cc). Mức đã chọn giữ nguyên khi đổi nước; chọn lại %N (T = 1) để bỏ cột phụ. Số tính trên các nước đang liệt kê (dữ liệu huấn luyện: 8 nước nhiều lượt nhất).
- Nhật ký dựng từ dữ liệu huấn luyện: bảng tìm kiếm (phím L) cho **N** = số lượt thăm của 8 nước nhiều nhất, **Q** chỉ có ở nước đã đi và nước tốt nhất, không có P / Pnet (dữ liệu huấn luyện không lưu).
- Phím: **Space** = tạm dừng / tiếp (tự đấu) hoặc tự chạy 1 giây/nước (xem lại); **← →**, lăn chuột hoặc bấm nước ở
  thanh dưới = xem từng nước; **Home / End** = về đầu / về cuối; **PageUp / PageDown** = lùi / tiến 10 nước;
  **L** = bật / tắt bảng tìm kiếm bên phải (lượt thăm N, prior P, giá trị Q theo phía Trắng và điểm cp của nước đang xem; không có cột Trắng/Hòa/Đen %).

---

## 5. Phát triển / bảo trì

- **Chạy ở chế độ dev (hot reload):** `flutter run -d windows --dart-entrypoint-args "..."`. Sửa code
  Dart → lưu → bấm `r` để nạp lại nhanh.
- **Chạy test:** `flutter test` (logic + golden ảnh bàn cờ). Cập nhật ảnh golden khi đổi giao diện:
  `flutter test --update-goldens` (ảnh ở `test/goldens/`). *Lưu ý:* golden render CHỮ thành ô vuông
  (môi trường test không nạp font) — chữ thật chỉ thấy khi chạy app.
- **Đổi / thêm ảnh quân:** ảnh nguồn ở `fairyzero_piece_svg/` thường dùng `<style>` CSS mà `flutter_svg`
  không đọc; phải **làm phẳng** thành `assets/pieces/` bằng:
  ```powershell
  dart run tool/flatten_svgs.dart
  ```
  → chạy lại MỖI KHI sửa SVG nguồn (chép ảnh mới vào `fairyzero_piece_svg/`, KHÔNG chỉ vào `assets/pieces/`;
  tool ghi đè toàn bộ `assets/pieces/`, nên xem `git status` sau khi chạy). Quy ước tên:
  `<color>-<name>-<L>.svg`, L hoa cho Trắng / thường cho Đen; bảng `ký tự → name` ở
  `lib/ui/piece_assets.dart`. Hoàng gia `k` có ảnh riêng (`*-king-K/k.svg`), Centaur `m` dùng ảnh
  `general`, Grasshopper `g` dùng `*-grasshoper-G/g.svg` (tên tệp thiếu một chữ p, giữ nguyên).
- **Đổi / xem dữ liệu huấn luyện:** `custom_engine/python/xem_du_lieu.py` (có `--liet-ke`, `--kiem`, `--xuat`; chạy `py -3 xem_du_lieu.py --help`); test: `py -3 test_xem_du_lieu.py` (đặt `FZ_ENGINE` để so thế cuối với engine), `flutter test test/replay_picker_test.dart` (đặt `FZ_ENGINE` và `FZ_REPLAY_DIR` để chạy phần dùng engine thật).
- **Có ảnh quân dạng PNG/JPG (nền trắng, tranh phẳng)** thì đổi sang SVG bằng
  `python tool/png_to_piece_svg.py ảnh.png fairyzero_piece_svg/white-cannon-C.svg c` (cần
  `pip install vtracer pillow numpy scipy`): tách nền thành trong suốt, vector hoá nhiều màu, đưa vào khung
  180×180 đúng cỡ các quân khác; rồi chép tệp vào `assets/pieces/` (không cần `flatten_svgs.dart` vì SVG đầu ra
  không có CSS). Ảnh Pháo (`c`) làm bằng cách này từ hai PNG chủ dự án cấp (2026-11-21).
- `test/piece_assets_test.dart` kiểm: mỗi quân hai màu có ảnh, ảnh đã làm phẳng (không còn `<style>` / `class=`),
  không có ảnh mồ côi. `test/engine_integration_test.dart` (đặt `FZ_ENGINE=...\custom_engine.exe`) kiểm thế xuất
  phát của GUI khớp engine thật.
- **Đổi kích thước/tỉ lệ cửa sổ:** kích thước ban đầu ở `windows/runner/main.cpp`; khoá tỉ lệ vuông ở
  `windows/runner/win32_window.cpp` (xử lý `WM_SIZING`).
- **Kiểm thử nhanh lớp engine không cần mở cửa sổ:**
  ```powershell
  dart run tool/m2_smoke.dart --engine "..." --model "..." --provider cpu --visits 40
  ```

---

## 6. Cấu trúc thư mục

```
gui/
  lib/
    main.dart                     # điểm vào: cờ lệnh -> BoardScreen + GameController
    config/launch_config.dart     # parse cờ lệnh
    domain/
      board_state.dart            # parse FEN -> bàn cờ (+ lượt, số chiếu)
      uci_move.dart               # Sq, UciMove.tryParse (hàng 2 chữ số, hậu tố phong)
      game_controller.dart        # điều phối lượt người↔máy, chọn/đi, phong cấp
    engine/
      engine_service.dart         # interface (Android sau này tái dùng)
      uci_process_engine.dart     # DESKTOP: spawn engine, nói UCI bất đồng bộ
    ui/
      board_painter.dart          # nền 10×10 + nhãn toạ độ (màu chess.com)
      board_view.dart             # quân SVG + tô sáng + chạm/kéo + bảng phong cấp
      piece_assets.dart           # ký tự quân -> đường dẫn SVG
  fairyzero_piece_svg/            # SVG NGUỒN (do người dùng cấp)
  assets/pieces/                  # SVG đã LÀM PHẲNG (asset dùng thật)
  tool/
    flatten_svgs.dart             # làm phẳng SVG
    m2_smoke.dart                 # test lớp engine headless
  windows/runner/                 # main.cpp (kích thước), win32_window.cpp (khoá tỉ lệ)
  test/                           # widget_test.dart (logic) + board_golden_test.dart (ảnh)
  build/windows/x64/runner/Release/fairyzero_gui.exe   # KẾT QUẢ build
```

---

## 7. Lỗi thường gặp

| Hiện tượng | Nguyên nhân & cách sửa |
|---|---|
| Chạm quân không sáng gì, terminal in toàn cờ mặc định | Cờ lệnh không ăn / sai `--engine`. Chạy thẳng exe với đường dẫn đầy đủ; xem dòng `LaunchConfig:`. |
| Chọn quân được nhưng đi 1 nước rồi **kẹt** | **Thiếu `--model`** → engine không nghĩ được. Thêm `--model "...onnx"`. |
| Dòng chữ **cam** ở đáy cửa sổ | Engine không khởi động (sai đường dẫn exe / thiếu `.dll` của engine). Kiểm tra `--engine` và các `.dll` cạnh nó. |
| Muốn dùng **GPU** | Dùng bản engine **`build-dml`** + `--provider dml`. |
| Bảng phong cấp ra sai quân | Bảng theo luật hiện tại: `q r m v c g y n b` (hàng 9), `n m y g` (hàng 8, tuỳ chọn; từ 2026-11-24, trước đó `n b y c g`). |
| Đổi SVG quân nhưng app vẫn ảnh cũ | Chưa chạy `dart run tool/flatten_svgs.dart` (hoặc chưa build lại `flutter build windows --release`). |
| Xem lại dữ liệu huấn luyện báo "Nước thứ N không hợp lệ" | Engine `build-dml\custom_engine.exe` là bản cũ: từ 2026-11-21 engine ghi đúng chữ cái phong cấp (`n b r q m v y c g`); bản trước in 4 loại phong cấp thành nước trơn và nhầm chữ `v` / `y`. Dựng lại: `ninja -C build-dml`. |
| Quân hiện trống / không hiện | SVG còn `<style>` (chưa làm phẳng): `flutter test test/piece_assets_test.dart` báo tệp nào. |
| Engine thoát ngay khi mở / báo lỗi mạng | `--model` là mạng cũ (không có đầu ra `mlh` hoặc cỡ policy cũ), hoặc `build-dml\custom_engine.exe` là bản dựng của luật cũ: dựng lại engine và đổi mạng mới. |

---

## 8. Android: xem ván huấn luyện ngay trên điện thoại / máy tính bảng (2026-11-23)

App Android **"FairyZero Xem ván"** (gói `vn.fairyzero.xem`) đọc thẳng dữ liệu huấn luyện mà vòng lặp Termux ghi ở
`Download/FairyZero/games_genN` (cả gói `.zip`), không cần chuyển về máy tính và không cần Python. Chỉ để XEM
(bàn cờ, thanh nước đi, bảng chọn ván, bảng tìm kiếm N / %N / Q); không chơi với máy.

**Hai kiểu dữ liệu (2026-11-24).** Vòng lặp theo đời (menu `v`) ghi `games_genN`. Vòng lặp LIÊN TỤC (menu `w`) không có
`games_genN` nữa: mỗi máy Colab gửi các gói nhỏ `Download/FairyZero/goi/goi_<số thứ tự>_n<đời mạng>_<số ván>_<số thế>.zip`
(mỗi gói chứa ván của MỘT đời mạng, thành viên `games_gen<N>/...xz`). App quét cả `goi/`, gom mọi gói cùng `n<đời>` thành một
"Đời N" (dòng phụ: số ván, số gói, giờ gói mới nhất); thứ tự ván = thứ tự tên gói. Nhóm gói là một nguồn riêng
(`groupSource` trong `lib/data/game_library.dart`, dấu vân tay chỉ dựa vào tên / kích thước / giờ sửa nên quét nhanh); gói
hỏng hoặc đã bị vòng lặp dọn giữa chừng thì bị bỏ qua. Đời mạng mới nhất còn nhận thêm gói nên mỗi lần mở lại phải đổi lại
(~10 giây cho 1000 ván); các đời cũ mở ngay. Vòng lặp chỉ giữ gói đủ cho cửa sổ huấn luyện (khoảng 1,5 lần), nên các đời xa
sẽ biến mất khỏi danh sách theo thời gian. Bài thử: `flutter test test/goi_nhom_test.dart`.

**Số ván cố định + dọn bộ nhớ đệm (2026-11-25).** (1) Với ván của gói vòng lặp liên tục, app gọi ván bằng nhãn `<số gói>.<thứ tự
trong gói, từ 1>` (vd `985.1`; `992.8` = ván thứ 8 của gói `goi_00992_...zip`) thay cho `#<vị trí trong danh sách của đời>`: vị trí
đó đổi khi vòng lặp thêm / dọn gói và không khớp công cụ nào khác, còn nhãn đi theo ván mãi mãi và khớp tên gói trên điện thoại
(`ReplayLibrary.labelsFromSources`, đọc từ `nguon.txt` cạnh `chi_muc.tsv`; `xem_du_lieu.py --liet-ke` in cùng nhãn ở cuối mỗi dòng).
Nguồn không phải gói (thư mục `games_genN`, gói đơn) vẫn hiện `#<id>`. (2) Mỗi lần quét màn hình đầu, app xoá thư mục đệm
(`files/xem/<đời>`) không còn đúng với dữ liệu: đời đã bị vòng lặp dọn hết gói, hoặc đời đã thêm / bớt gói (bảng ván và nhật ký trong
đó nói về dữ liệu cũ); mở đời đó lần sau đổi lại từ nguồn. Không dọn đời đang đổi / đang xem, và không dọn gì khi quét lỗi hoặc
không có quyền đọc thư mục dữ liệu (`purgeStaleCaches` trong `lib/data/generation_cache.dart`).

**Cách dùng.** Mở app → danh sách các đời dữ liệu (mới nhất trên cùng) → bấm một đời. Lần đầu mỗi đời được đổi sang bảng
ván (~10 giây cho 1000 ván, có thanh tiến độ; kết quả lưu đệm trong thư mục riêng của app); các lần sau mở ngay. Đời đang
được vòng lặp ghi thêm ván thì lần mở sau đổi lại (nguồn đã đổi). Trên màn hình xem: nút **Ván** (ngăn kéo trái) = bảng chọn
ván có lọc / sắp xếp như trên máy tính; nút biểu đồ (ngăn kéo phải) = bảng tìm kiếm của nước đang xem; nút ▶ = tự chạy
1 giây / nước; **vuốt ngang trên bàn** hoặc các nút ‹ › ở thanh dưới = lùi / tiến nước. Màn hình ngang đủ rộng thì bảng tìm
kiếm hiện cạnh bàn như bản máy tính. Menu ⋮ ở màn hình đầu: đổi thư mục dữ liệu, xoá bộ nhớ đệm.

**Quyền.** Android 11+ chỉ cho app đọc tệp do Termux ghi trong Download khi bật "Cho phép truy cập mọi tệp" cho app. Bản
cài bằng `adb install` đã có sẵn quyền; nếu không, màn hình đầu hiện thẻ "Cần quyền truy cập tệp" có nút mở đúng trang
Cài đặt (gạt một lần, quay lại app).

**Cách hoạt động** (mọi thứ nằm trong `lib/data/`, thuần Dart + engine trong tiến trình):
- `v6_game.dart` giải mã tệp ván `.xz` (định dạng v6, gói `archive`); `van.dart` dựng thế xuất phát, dãy nước, FEN, nhật ký
  xem lại (đúng định dạng `tu_dau_log`), lý do kết thúc. Đây là bản Dart của `custom_engine/python/xem_du_lieu.py`
  và **phải giống từng byte**: `flutter test test/data_van_test.dart` (ván mẫu trong `test/fixtures/v6`); đặt thêm
  `FZ_ENGINE`, `FZ_DATA` (thư mục / `.zip`), `FZ_DATA_REF` (thư mục do `xem_du_lieu.py --xuat` ghi) để so cả một đời.
- Lý do kết thúc (hết nước đi, đủ số lần chiếu, luật 50 nước, lặp thế) và số quân còn lại do ENGINE trả lời:
  `libfairyzero.so` (engine arm64, chế độ chỉ luật cờ, không cần mạng) qua dart:ffi, ở isolate nền (`generation_cache.dart`).
  Bảng ván tính trên máy bảng **giống hệt từng byte** bản Python trên máy tính (đã kiểm với đời 44, 1016 ván).
- Nhật ký từng ván (`van_NNNN.txt`, vài trăm KB) chỉ được ghi khi ván đó được mở (`GameFilePreparer`).
- Chuyển ngữ cảnh khác với máy tính: `NativeFfiEngine(rulesOnly: true)` (không nạp mạng, trả lời tức thì không qua bộ đếm giờ).

**Dựng và cài** (trong `D:\chess_variant\gui`, máy đã có Android SDK + NDK 28.2 + Flutter):
```powershell
powershell -ExecutionPolicy Bypass -File tool\dung_engine_android.ps1      # engine HIỆN TẠI -> jniLibs (*.so không nằm trong git)
flutter build apk --release --target-platform android-arm64 --flavor xem
adb install -r build\app\outputs\flutter-apk\app-xem-release.apk
```
(Từ 2026-11-29 có hai flavor, xem mục 9; `--flavor` là bắt buộc.)
**Đổi luật / bộ quân thì chạy lại `dung_engine_android.ps1` rồi dựng lại APK**: app dùng engine trong tiến trình để kiểm
nước đi và dựng FEN, bản `.so` cũ = luật cũ (bản tháng 6 còn bộ quân và luật chiếu cũ nên mọi ván mới đều "không hợp lệ").
Đổi định dạng dữ liệu huấn luyện (`trainingdata_v6.py`) thì sửa `lib/data/v6_game.dart` và chạy lại bài so với Python.

**Hai bộ luật trong một app (2026-11-24).** Luật phong cấp hàng 8/3 đổi ngày 2026-11-24 (`n b y c g` thành `n m y g`) nên ván
của các đời trước có nước mà engine mới cấm (phong Tượng / Pháo ở hàng 8/3, ~14% ván đời 54) và ván luật mới có nước mà engine
cũ cấm (phong Centaur). Hai tập này không giao nhau, nên app mang CẢ HAI engine: `libfairyzero.so` (luật hiện tại) và
`libfzcu.so` (luật trước 2026-11-24; là bản dựng cũ đổi SONAME để hai thư viện cùng nạp được; bản sao lưu ở
`ban_linux\android\libfzcu.so`, vì `*.so` không nằm trong git; dựng lại từ commit `744dceb` bằng `dung_engine_android.ps1` ở
worktree đó rồi đổi chuỗi SONAME `libfairyzero.so` thành `libfzcu.so` (ngắn hơn, chèn byte 0 cho đủ độ dài)). Chỉ mục thế
cuối (`generation_cache.dart`): hỏi engine mới, nếu thế cuối lệch bản ghi thì hỏi engine cũ. Màn hình xem ván
(`GameController.initReplay` + `RuleSetSwitcher`, `NativeFfiEngine.switchRuleSet`): gặp nước "không hợp lệ" thì đổi sang bộ
luật kia và phát lại từ đầu một lần; engine giữ bộ luật vừa dùng cho ván kế tiếp. Khi không còn ván đời cũ nào cần xem thì
xoá `libfzcu.so` (app vẫn chạy: không có thư viện kia thì không đổi luật).

**Bảng tìm kiếm trên điện thoại (2026-11-24).** Màn hình dọc: bàn rộng hết bề ngang sát phía trên, bảng tìm kiếm nằm ngay
dưới thanh nước đi (khi còn từ 170 dp chiều cao; thấp hơn thì là ngăn kéo bên phải như trước). Màn hình ngang: cạnh bàn.
Bảng tự thu nhỏ vừa bề ngang (không còn tràn cột Q Trắng khi xoay ngang hoặc cỡ chữ hệ thống lớn); cột P / Pnet chỉ hiện khi
nhật ký có (dữ liệu huấn luyện không lưu prior); bảng nằm ngay dưới dòng tổng, các ghi chú xuống dưới; liệt kê MỌI nước có
lượt thăm (`nhatKy(..., tatCaNuocCoLuot: true)`, chỉ ở Android; bản Python và bài so byte vẫn 8 nước). **Q chỉ có ở nước đã đi
và nước nhiều lượt nhất**: bản ghi huấn luyện chỉ lưu `played_q`, `best_q`, `root_q` và phân bố lượt thăm, không lưu Q của nước khác
(chủ dự án đồng ý để vậy, 2026-11-24).

**Kho mạng, prior thô, phân tích MCTS trên máy bảng (2026-11-27).** App tự chạy mạng ngay trên máy bảng bằng engine trong tiến
trình (`libfairyzero.so` + `libonnxruntime.so` 1.18), không cần máy tính.
- **Kho mạng** (nút chip ở màn hình đầu): danh sách `gen<N>.pt` trên Release `NN_Model` (API GitHub, không đăng nhập, 60 lần
  hỏi / giờ), nút "Tải mạng mới nhất", tải đời bất kỳ, xoá đời không dùng; mạng nằm trong `Android/data/vn.fairyzero.xem/files/mang/gen<N>/`
  (gỡ app là sạch). Release chỉ có `.pt` mà máy bảng không có PyTorch, nên app tự đổi: `assets/mang/khung.onnx` là đồ thị
  dựng tay (`custom_engine/python/khung_mang.py dung`), mọi trọng số nằm ở tệp ngoài `trong_so.bin`, mỗi trọng số là ĐÚNG một
  tensor của state_dict (cùng tên, cùng byte); app đọc `.pt` (zip không nén + pickle, bộ đọc chỉ nhận đúng 3 tên toàn cục của
  một state_dict, `lib/mang/pt_doc.dart`) rồi chép byte theo `assets/mang/bang_ghep.json` (`lib/mang/doi_pt.dart`). Đổi
  kiến trúc mạng thì chạy lại `khung_mang.py dung` (`.pt` lệch hình dạng thì app báo lỗi, không chạy). Kiểm:
  `py khung_mang.py kiem gen201.pt` (so với PyTorch) và `flutter test test/doi_pt_test.dart` với `FZ_PT` / `FZ_PT_REF`
  (so từng byte với bản Python, cả đường đổi trong isolate như app).
- **Chọn mạng**: nút `gen<N>` trên thanh công cụ màn xem ván; mặc định là đời đã sinh dữ liệu đang xem nếu đã tải, không thì
  đời mới nhất đã tải.
- **Prior thô**: nút "Prior thô" ở đầu bảng tìm kiếm. Bật thì app chạy mạng MỘT lần cho đúng thế của lần tìm đang xem (đủ
  lịch sử: FEN đầu ván + các nước) bằng lệnh engine `nneval policy`, điền cột Pnet và giá trị thô (Q Trắng, hoà); chỉ tính thế
  đang xem, thế đã tính thì giữ lại.
- **Phân tích** (nút cây trên thanh công cụ): MCTS độc lập ở thế ĐANG HIỆN trên bàn với số lượt chọn được (200 … 20000), thông
  số như tìm sâu lúc sinh dữ liệu (c_puct 1,5, cpuct-factor 0, fpu 0, không two-fold, không sticky, PolicySoftmaxTemp 1,0) nhưng
  KHÔNG nhiễu; "Tìm thêm" cộng lượt vào cùng cây (ReuseTree). Xem cây: lệnh engine `tree <đường đi>` trả các con của một nút
  (N, P, Q, D), chạm một nước để đi xuống, đường dẫn phía trên để quay lên, bàn cờ nhỏ hiện thế của nút. Ở tầng gốc, cột
  "%N ghi" = tỉ lệ lượt thăm trong dữ liệu huấn luyện ở cùng thế, dòng tô vàng = nước ván đã đi.
  **Đi thử nước (2026-12-09):** bàn trong màn Phân tích chơi được như bàn phân tích của chess.com: chạm quân rồi chạm ô đích (hoặc kéo; có bảng phong cấp, kể cả tầng
  phong tuỳ chọn) để đi một nước BẤT KỲ, kể cả nước ngoài cây. Nước đó thành thế mới; bấm "Tìm mới" để chạy MCTS ở đúng thế đó (bật "Tự tìm sau mỗi nước tôi đi" thì tìm luôn).
  Các nước thử xếp thành một đường nối tiếp từ thế của ván (chip "Các nước bạn đã đi thử"): bấm một chip để quay lại thế ngay sau nó, "Thế của ván" để bỏ hết, "Lùi một nước"
  để lùi từng bước (đang đi sâu trong cây thì lùi lên một nút). Nước thử trùng một nút đã có lượt thăm của cây hiện tại thì app chỉ đi xuống nút đó, không thêm vào đường thử.
  Quay lại một thế mà engine còn giữ cây của nó thì cây hiện lại, không phải tìm lại. Thế hết nước đi hợp lệ (ván kết thúc) thì không tìm. Mã: `lib/domain/chon_nuoc.dart`
  (chọn nước, dùng cho màn Phân tích), `lib/ui/phan_tich_screen.dart`; thử: `test/phan_tich_di_thu_test.dart`.
- **GPU (2026-11-27).** App chạy mạng trên GPU (TFLite / LiteRT 1.4.2 + GPU delegate qua OpenCL, FP16, lô 16), không được thì
  tự lùi về CPU (ONNX Runtime); tiêu đề màn Phân tích và nút mạng ghi `GPU` / `CPU`. Mạng GPU `gen<N>/gpu_b16.tflite` (~22 MB)
  tạo lúc tải, hoặc lần dùng đầu tiên với mạng tải trước đó, từ `trong_so.bin` (không cần `.pt`): khung
  `assets/mang/khung_gpu_b16.tflite` (trọng số để 0) + `assets/mang/bang_ghep_gpu_b16.json` (mỗi chỗ ghép = một tensor qua phép
  `id` / `T` / `relb`), dựng bằng `custom_engine/python/khung_gpu.py dung --kiem <mạng thật>` trong môi trường có tensorflow +
  onnx2tf + ai-edge-litert + onnxruntime (không cần torch); `khung_gpu.py va` vá như app để thử bằng adb. Đồ thị GPU khác khung
  ONNX ở hai chỗ: chỉ tensor <= 4 chiều, không Gather (GPU delegate từ chối, cả attention rơi về CPU), và LayerNorm viết tay
  chia x cho 32 trước khi bình phương (dòng dư lệch tới ~625, bình phương tràn FP16: prior ra gần đều nhau). Engine:
  `src/lczero_chess/neural/tflite_backend.cc` (chỉ bản Android, dlopen `libtensorflowlite_jni.so` + `libtensorflowlite_gpu_jni.so`
  từ gói Maven `com.google.ai.edge.litert:litert(-gpu):1.4.2`; LiteRT 2.x không còn GPU delegate cổ điển), `provider=gpu`.
  Manifest khai `uses-native-library libOpenCL.so` (Android 12+). Kiểm: `flutter test test/doi_pt_test.dart` với `FZ_GPU_REF`
  (giống từng byte `khung_gpu.py va`).
- **Tốc độ** (SM-X110, Helio G99, mạng 10 lớp d 192). MCTS 800 lượt: GPU ~66–72 lượt / giây (~12 giây), CPU ~19 (~42 giây),
  tức GPU ~3,5 lần. Thuần mạng (`benchmark_model` của TFLite / `custom_engine --bench-nn --bench-batches 1,16` qua adb): GPU
  FP16 lô 1 / 8 / 16 / 32 = 28 / 73 / 80 / 81 thế / giây (GPU FP32 lô 16: 33); ORT CPU 4 luồng ≈ XNNPACK ≈ 15–20; NNAPI (GPU /
  APU qua trình điều khiển MediaTek; fp32, fp16, cấm CPU tham chiếu) chỉ ~3,8 ở lô 1. GPU và CPU ra cùng nước, cùng biến chính;
  Q lệch ~0,003, prior lệch ~0,001 (FP16, như tự đấu trên T4). Engine nhận thêm `--provider xnnpack|nnapi`,
  `--nnapi-opt fp16=1|cpu_disabled=1|cpu_only=1` (UCI `Provider`: `xnnpack`, `nnapi`, `nnapi-fp16`, `gpu`).

## 9. App FairyZero trên điện thoại (`vn.fairyzero.gui`, Galaxy A36, 2026-11-29)

Cùng mã Flutter, flavor `gui`: màn hình chính như máy tính (Kho mạng, Xem tự đấu, Chơi với máy, Xem lại ván, mục Nâng
cao). App xem ván của máy bảng là flavor `xem` (`vn.fairyzero.xem`, không đổi).
```powershell
powershell -ExecutionPolicy Bypass -File tool\dung_engine_android.ps1
flutter build apk --release --target-platform android-arm64 --flavor gui
adb install -r build\app\outputs\flutter-apk\app-gui-release.apk
```
- **Engine nằm trong app** (`libfairyzero.so`, FFI): `UciProcessEngine` nói UCI qua `FfiUciTransport` thay vì tiến trình
  (`lib/engine/uci_transport.dart`), nên bảng tìm kiếm, nhật ký ván, tự đấu, chơi với máy dùng chung mã với máy tính.
- **Chạy mạng**: `GPU + CPU` (mặc định; provider `dual` của engine = `DualBackend`: hai luồng tìm, mỗi lô chạy trên thiết
  bị đang rảnh), `GPU` (TFLite GPU delegate FP16, lô 16), `CPU` (ONNX Runtime, 4 luồng).
- **Số đo Galaxy A36** (Snapdragon 6 Gen 3: 4 nhân A78 + 4 A55, Adreno 710; thế / lượt mỗi giây, lô 16, gen289):

  | Cách chạy | Mạng thuần | MCTS |
  |---|---|---|
  | CPU, khung cũ (Erf viết tay) | 42 | |
  | CPU, khung mới (BiasGelu) = bản gộp của train.py | 84 (lô 1: 78) | ~50 |
  | GPU FP16 (sau khi sửa LayerNorm) | 87 (lô 32: 87, lô 64: 82) | ~86 |
  | GPU + CPU cùng lúc | 90 + 76 | ~117 (trong app: 95 cho 8000 lượt, tính cả lúc cây còn nhỏ) |
  | XNNPACK / NNAPI / GPU FP32 | 24 / ~9 / 50 | |

  NPU (Hexagon HTP qua ONNX Runtime QNN) không dùng được: QNN báo "The SocModel doesn't support FP16", chip này chỉ chạy
  mạng lượng tử hoá (đổi đầu ra của mạng). CPU từ 5 luồng trở lên tụt hẳn (nhân A55 kéo cả nhóm). MCTS cần
  `task-workers 0`, `max-prefetch 0` (tham số sinh dữ liệu, đã có trong mặc định): thiếu thì GPU chỉ ~54 lượt / giây.
  Máy nóng (~69 °C) thì chậm đi rõ (GPU + CPU 117 -> ~85-105).
- **Khung GPU mới** (`khung_gpu.py`): LayerNorm chia `x - m` cho `max|x - m|` của chính dòng trước khi bình phương. Adreno
  làm tròn số FP16 dưới chuẩn (< 6,1e-5) về 0, nên khung cũ (chỉ chia 32) có phương sai 0 ở LayerNorm đầu tiên -> NaN
  (Mali thì không). Khung mới CHƯA thử trên Mali của máy bảng (mạng đã tải trên máy bảng vẫn giữ tệp GPU cũ).
- **Khung CPU mới** (`khung_mang.py`): GELU bằng `BiasGelu` (com.microsoft) như bản gộp của `train.fuse_onnx`; cùng
  `trong_so.bin`, nên app không cần Python.
- **Thế khởi đầu ngẫu nhiên**: mỗi ván một thế mới của một trong ba bộ `custom_engine/python/sinh_the_khoi_dau*.py`
  (+ `luat_py.py`), chạy bằng Python trong app (Chaquopy 17.2, `android/app/build.gradle.kts` chép bốn tệp đó mỗi lần build;
  `MainActivity.randomStartFen` nhận `kind` = `moi` / `moiMa` / `cu`, kênh `fairyzero/paths`). APK nặng thêm ~20 MB (cả flavor `xem`).
- **Bộ đệm mạng**: điện thoại dùng bộ đệm gọn (`nn-cache-compact`, ~300 byte / thế), mặc định 200.000 thế, tối đa
  1.000.000. Kiểu thường giữ sẵn ~1,7 KB / thế: 2.000.000 thế (mặc định máy tính) = 3,4 GB ngay khi engine khởi động,
  Android tắt app vì thiếu bộ nhớ. App khi chạy: ~550-620 MB.
- **Lệnh UCI chạy trên isolate riêng** (`FfiUciTransport`): `isready` nạp mạng (kernel GPU ~5,5 giây) và `quit` chờ lần
  tìm dừng; gọi trên isolate giao diện thì "Ván mới" giữa lúc máy nghĩ làm app đứng và bị Android đóng.
- **Nhật ký ván và cài đặt**: `/storage/emulated/0/Android/data/vn.fairyzero.gui/files/` (`tu_dau_log`, `choi_log`,
  `cai_dat.json`, `mang/`).
- **Đo trên máy qua adb**: `custom_engine --bench-nn --provider gpu --weights <.tflite> [--nnapi-opt fp32=1]` (mạng thuần
  trên GPU); engine Android ở `custom_engine/build-android`, các .so lấy từ jniLibs và gói LiteRT.
- **Bẫy**: Gradle có lúc không gộp `libapp.so` mới vào APK (giao diện vẫn là bản cũ dù build "thành công"): xoá
  `build/app/intermediates/{merged_jni_libs,merged_native_libs,stripped_native_libs}/guiRelease` rồi build lại.

## 10. Thế thiên tài trong app xem ván (2026-12-09)

Cửa sổ Termux `fz` → `b` (xem `custom_engine/HUONG_DAN_TERMUX.md` mục 9.3) lưu các **ván có thế `!!` (nước thiên tài) / `!` (nước hay)** thành gói
`Download/FairyZero/thien_tai/goi/tt_<run>_<offset>.zip`. App xem ván (`vn.fairyzero.xem`) có thêm thẻ **Thế thiên tài** ở màn hình đầu (chỉ hiện khi đã có gói); xem ván của vòng lặp fz và tải về như cũ, không đổi.

- **Xem cả ván, có dấu hiệu:** mở một ván thì app tới thẳng thế có dấu hiệu đầu tiên. Thanh nước đi có **viền vàng (`!!`) hoặc xanh (`!`)** ở nước đi từ thế đó; thanh dấu hiệu phía trên nói rõ
  nước nào được gắn (bàn vẫn tô nước vừa đi của ván như mọi thế khác, và tô **thêm nước thiên tài / nước hay bằng nền xanh dương có viền**; ô nào trùng giữa hai nước thì giữ màu nước vừa đi và thêm viền xanh), nước tìm nông và prior thô chọn nước nào, prior thô của nước đó, tìm nông cho nước đó bao nhiêu phần lượt, và hơn nước đối thủ bao nhiêu về Q (ΔQ; ván quét trước 9/12/2026 theo ngưỡng Elo cũ thì hiện Elo).
  Cách gắn `!!` / `!` theo bốn tiêu chí Q chỉnh được khi chạy `fz` → `b` (định nghĩa ở `custom_engine/HUONG_DAN_TERMUX.md` mục 9.3); dòng phụ của mỗi ván trong bảng chọn ván / màn quản lý ghi bốn số đã dùng (hoặc "G ≥ …" với ván quét cũ). Nút ⏮ / ⏭ (phím **M** / **Shift+M**) nhảy giữa các thế có dấu hiệu.
  Nước thiên tài là nước tìm sâu (8000 lượt) chọn, **không nhất thiết là nước ván đã đi**; vì thế màu xanh dương chỉ là gợi ý, còn quân cờ vẫn đi tiếp theo ván.
  Muốn thử nước đó trên bàn thì mở Phân tích ở thế này rồi đi nước ấy.
- **Quân đã bị ăn (2026-12-09):** góc dưới bên phải màn xem ván (bên phải bảng thống kê khi màn dọc rộng >= 740, dưới bảng khi màn hẹp hoặc bảng nằm cạnh bàn) và cạnh bàn ở màn Phân tích có bảng hai hàng "Đen mất" / "Trắng mất". Mỗi LOẠI quân một cột cố định (Hậu, Xe, Centaur, Wildebeest, Pháo, Grasshopper, Tượng, Mã, Alibaba, Sergeant, Tốt), thẳng cột giữa hai hàng; một quân thì chỉ biểu tượng, từ 2 quân trở lên ghi số làm chỉ số dưới góc phải dưới. Đếm bằng cách so FEN từng nửa nước liền nhau (số quân của bên không đi giảm = bị ăn; phong cấp không tính là ăn), nên đúng cả với nước ăn đặc biệt và theo thế đang xem. Mã: `lib/domain/captured.dart`, `lib/ui/captured_panel.dart`; thử: `test/quan_bi_an_test.dart`.
- **Lợi thế ước lượng (2026-12-10):** hai dòng ngay dưới bảng quân bị ăn, cùng nền xám: **"Vật chất"** (chỉ chênh số quân theo giá trị từng loại) và **"+ chiếu"** (thêm chênh số lần chiếu mỗi bên còn phải thực hiện), mỗi dòng ghi bên nào hơn, hơn bao nhiêu **Tốt**, và q dự đoán (= P(thắng) − P(thua), từ −1 đến +1) theo góc nhìn Trắng. Công thức bình phương nhỏ nhất trên đánh giá của mạng: $\operatorname{atanh}(q) = \sum_i b_i\,(\text{quân loại }i\text{ của ta} - \text{của địch}) + g'\,(c_{\text{địch}}^{p} - c_{\text{ta}}^{p})$, không có hệ số tự do; $c$ là số lần chiếu bên đó còn phải thực hiện (trường `A+B` của FEN). Hệ số khớp lại trên 4020 ván mới nhất (mạng gen706–710, 602.412 thế) bằng mạng gen710 trên T4: R² 0,705; quy ra Tốt: Hậu 9,5, Xe 4,7, wildebeest 4,4, Pháo 4,2, Centaur 4,1, Grasshopper 4,1, Tượng 3,8, Alibaba 2,9, Mã 2,4, Sergeant 1,9; một lần chiếu từ 8 xuống 7 đáng 0,9 Tốt, từ 2 xuống 1 đáng 4,4 Tốt. Số mũ p = 0,048 ± 0,029 gần như không xác định (R² chỉ đổi 0,0005 khi ép p = 0,2), nên đừng đọc hơn một con số thập phân. Đây là ước lượng của mô hình thô trên một mạng, không phải đánh giá của mạng ở thế đó (so với Q thật ở bảng tìm kiếm khi cần). Hệ số nằm cứng ở `lib/domain/advantage.dart` (`AdvantageModel.fitted`); khớp lại: `custom_engine/scripts/thu_gia_tri_quan_t4.py` (đổi `GEN`, chạy trên T4 bằng `chay_t4_thu.py`, in dòng `KETQUA_JSON`); thử: `test/loi_the_test.dart`.
- **Bảng chọn ván:** mỗi ván hiện số thế `!!×n` / `!×n`, có bộ lọc "Có thế !!" và cách sắp "Nhiều thế !! / ! nhất". Số ván là `<tháng><ngày>-<số thứ tự của lần chạy>` (vd `1209-7`).
- **Màn quản lý** (bấm thẻ): danh sách gói, mở rộng từng gói để xem từng ván, **Xem tất cả / Xem các gói đã chọn / Xem cả gói**, **Gom** các gói đã chọn thành MỘT gói, **Xoá** gói, xoá từng ván.
  - **Gom ảnh hưởng tới tệp thật:** gói mới `tt_gop_<giờ>.zip` được ghi (chép nguyên byte từng ván, ván trùng giữ một bản, dấu hiệu hợp lại), **đọc lại kiểm đủ ván**, rồi mới xoá các gói cũ khỏi bộ nhớ; gói hỏng / có tệp lạ được để nguyên. Hỏi lại trước khi làm.
  - **Xoá** ván / gói ghi mã ván vào `thien_tai/da_xoa.txt` (cửa sổ Termux không lưu lại ván đó nữa). Xoá ván cuối cùng của gói thì gói bị xoá. Xoá hẳn, không khôi phục được; luôn hỏi lại.
- Mã: `lib/data/thien_tai.dart` (đọc gói, gom, xoá, dấu hiệu theo ván), `lib/ui/thien_tai_screen.dart` (màn quản lý), `lib/ui/android_home.dart` (thẻ + mở), `lib/main.dart` (thanh dấu hiệu, tô nước).
  Kiểm: `test/thien_tai_test.dart`, `test/thien_tai_xem_test.dart`, mẫu gói do Python tạo `test/fixtures/thien_tai/`.
