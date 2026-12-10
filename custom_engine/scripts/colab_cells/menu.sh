#!/data/data/com.termux/files/usr/bin/bash
# menu.sh -- menu FairyZero tren Termux: chon o lenh bang so, chay tren may Colab.
# Mo bang lenh `fz` (lay_ve.sh them vao ~/.bashrc). O lenh: Download/FairyZero/o_lenh.
# `bash menu.sh 04 05` (lenh `o 04 05`): chay thang cac o do theo cung cach, khong hien menu.
# `fz @B` / `o @B 04`: dung tai khoan Colab B. Nhieu tai khoan CUNG LUC = moi cua so Termux mot
# tai khoan (xem tai_khoan() -- muc a).
# `fz :may2` / `fz @B :may2` / `o :may2 04`: dung may ten may2 (mac dinh fz). Nhieu MAY cung luc (ca
# cung tai khoan) = moi cua so mot ten may (xem chon_may() -- muc p).
#
# Cach chay mot o -- MOI o (ke ca o ban them sau nay) chay QUA SSH, khong dung kernel Jupyter
# cua may Colab (kernel chet / khoi dong lai khong anh huong; colab exec vao kernel cu con lam
# Colab CLI xoa phien + tat keep-alive, xem fz_nhan_may.py):
#   - O co dong "# fz: nhanh" (01, 05, 09): IPython chay ngay tren may, ket qua hien ngay.
#   - O con lai: chay nen tren may (IPython rieng, log /content/fz_log/<o>.log), menu xem log truc
#     tiep (fz_may.py theo_doi). Ctrl+C chi dong phan xem, o van chay tiep.
#   - Moi may, lan dau: colab exec MOT lan de chup moi truong kernel (env.json) -- ssh co moi
#     truong khac (thieu duong dan toi driver GPU...). ssh hong thi quay ve colab exec.
# NHAT KY CUA SO (2026-11-20): boc ca cua so trong ~/fz_nhat_ky.py -- chay NHU BINH THUONG, nhung moi chu hien tren man
# hinh (menu, cau hoi, vong lap, log keo tu Colab ve) duoc ghi vao MOT tep rieng cua cua so:
# ~/fz_nhat_ky/cua_so_<ngay_gio>_<pid>.log (tu cat khi qua 20000 dong, tu xoa tep khong doi qua 7 ngay).
# Bo qua (chay thang) khi: khong phai terminal, khong co python3 hoac fz_nhat_ky.py chay loi (--kiem-tra), FZ_KHONG_NHAT_KY=1,
# hoac da duoc boc roi (FZ_NK_ACTIVE).
if [ -z "${FZ_NK_ACTIVE:-}" ] && [ -z "${FZ_KHONG_NHAT_KY:-}" ] && [ -t 0 ] && [ -t 1 ] \
   && command -v python3 >/dev/null 2>&1 && python3 "$HOME/fz_nhat_ky.py" --kiem-tra >/dev/null 2>&1; then
  exec python3 "$HOME/fz_nhat_ky.py" -- bash "$0" "$@"
fi
D=$HOME/storage/downloads/FairyZero/o_lenh
TAI=$HOME/storage/downloads/FairyZero
S=${S:-fz}
LOGD=/content/fz_log

# Mau ANSI (Termux hieu) -- tat khi khong phai terminal hoac co NO_COLOR.
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  M_DAM=$'\e[1m' M_XANH=$'\e[32m' M_VANG=$'\e[33m' M_DO=$'\e[31m' M_LAM=$'\e[36m' M_MO=$'\e[2m' M_HET=$'\e[0m'
else
  M_DAM= M_XANH= M_VANG= M_DO= M_LAM= M_MO= M_HET=
fi

# Tai khoan Colab. Colab CLI lay moi thu (token.json, sessions.json, ~/.ssh) tu ~ = $HOME, nen
# moi tai khoan phu co mot HOME rieng cho CLI: ~/.fz_tk/<ten>/ (.config/colab-cli rieng, .ssh
# tro ve ~/.ssh). Tai khoan chinh (TK rong) = ~ nhu cu. Chi lenh colab (va python dung
# colab_cli) chay voi HOME do -- con lai cua menu van dung ~ that.
TKG=$HOME/.fz_tk
dat_tk() {
  TK=$1
  if [ -z "$TK" ]; then TKH=$HOME; return; fi
  TKH=$TKG/$TK
  mkdir -p "$TKH/.config/colab-cli"
  [ -e "$TKH/.ssh" ] || ln -s "$HOME/.ssh" "$TKH/.ssh"
  [ -e "$HOME/.colab-cli-oauth-config.json" ] && [ ! -e "$TKH/.colab-cli-oauth-config.json" ] &&
    ln -s "$HOME/.colab-cli-oauth-config.json" "$TKH/.colab-cli-oauth-config.json"
  return 0
}
# Ten tai khoan = ten thu muc ~/.fz_tk/<ten> (doi ten = doi ten thu muc). Tai khoan chinh
# khong co thu muc: ten cua no nam trong ~/.fz_tk/.ten_chinh (mac dinh "chinh").
ten_chinh() { local t; t=$(cat "$TKG/.ten_chinh" 2>/dev/null); echo "${t:-chinh}"; }
ten_tk() { if [ -n "$1" ]; then echo "$1"; else ten_chinh; fi; }
# Ten dung cho tai khoan moi / doi ten: chu, so, _ -, khong trung tai khoan nao.
tk_hop_le() { [[ "$1" =~ ^[A-Za-z0-9_-]{1,20}$ ]]; }
tk_trung() { [ "$1" = chinh ] || [ "$1" = "$(ten_chinh)" ] || [ -e "$TKG/$1" ]; }
# `fz @<ten>`: ten -> TK ("" = tai khoan chinh). In ra TK, sai thi tra 1.
tim_tk() {
  if [ "$1" = chinh ] || [ "$1" = "$(ten_chinh)" ]; then echo ""; return; fi
  tk_hop_le "$1" && [ -d "$TKG/$1" ] && echo "$1"
}
# Muc a -> x: go SO trong danh sach HOAC TEN tai khoan (co the bo @ va hai dau _: banphu -> _banphu_). $1 = chuoi go vao,
# $2.. = danh sach TK theo thu tu so. In TK ("" = chinh); khong co tai khoan do thi tra 1.
tk_so_hoac_ten() {
  local x=${1#@}; shift
  local ds=("$@")
  if [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#ds[@]} ]; then echo "${ds[$((x - 1))]}"; return 0; fi
  [ -n "$x" ] && { tim_tk "$x" || tim_tk "_${x}_"; }
}

# Cua so nao dung may nao: moi menu dang mo ghi ~/.fz_tk/.cua_so/<pid> = "@<TK>:<ten may>".
# Hai cua so cung tai khoan VA cung ten may = dung chung mot may -> canh bao truoc khi chon.
CS=$TKG/.cua_so
ghi_cua_so() { mkdir -p "$CS" && echo "@$TK:$S" > "$CS/$$"; }
trap 'rm -f "$CS/$$"' EXIT
# In pid cac cua so KHAC dang dung tai khoan $1 -- ten may $2 (bo trong = may bat ky cua tai
# khoan do). Don tep cua cua so da dong.
cua_so_khac() {
  local f pid g
  for f in "$CS"/*; do
    [ -f "$f" ] || continue
    pid=${f##*/}
    [ "$pid" = $$ ] && continue
    if ! tr '\0' ' ' 2>/dev/null < "/proc/$pid/cmdline" | grep -q 'menu\.sh'; then
      rm -f "$f"; continue          # cua so da dong (pid co the da cap cho tien trinh khac)
    fi
    g=$(cat "$f" 2>/dev/null)
    if [ -n "${2:-}" ]; then [ "$g" = "@$1:$2" ] && echo "$pid"
    else [ "${g%%:*}" = "@$1" ] && echo "$pid"; fi
  done
}
# Tai khoan $1 bi danh dau "dang mo o cua so khac" (tien trinh menu do con song -- ke ca cua so da TREO hoac da vuot
# bo khoi man hinh Termux ma tien trinh con ton tai): cho go 'xoa' de bo dau hieu. 0 = tai khoan trong / da bo.
cua_so_ket() {
  local p ps x
  ps=$(cua_so_khac "$1")
  [ -z "$ps" ] && return 0
  echo "[!] Tài khoản $(ten_tk "$1") đang mở ở cửa sổ khác (pid: $(echo $ps))."
  # Cua so do co dang cap nhat khong? (vong lap ghi $TKG/.tu_dong/w_<pid> moi buoc) -- dang chay tot thi KHONG xoa:
  # xoa dau hieu cua mot cua so dang song de hai cua so dung chung tai khoan / may.
  local f t
  for p in $ps; do
    f=$TKG/.tu_dong/w_$p
    if [ -f "$f" ]; then
      t=$(( $(date +%s) - $(stat -c %Y "$f" 2>/dev/null || echo 0) ))
      echo "    pid $p: vòng lặp, bước '$(sed -n 's/^buoc=//p' "$f" | tail -1)', cập nhật lần cuối $((t / 60)) phút trước"
      [ "$t" -lt 300 ] && echo "    ${M_VANG}→ cửa sổ này VẪN đang cập nhật: nhiều khả năng chạy tốt, xoá dấu hiệu sẽ làm hai cửa sổ dùng chung.${M_HET}"
    else
      echo "    pid $p: không phải vòng lặp v (menu thường)"
    fi
  done
  echo "    Nếu cửa sổ đó đã TREO, hoặc bạn đã đóng nó mà tiến trình còn lại:"
  read -rp "    gõ 'xoa' để bỏ dấu hiệu đó và tiếp tục (Enter = thôi): " x
  [ "$x" = xoa ] || return 1
  for p in $ps; do rm -f "$CS/$p"; done
  return 0
}
# Email Google cua tai khoan $1 ("" = chinh): token.json KHONG ghi tai khoan (truong account rong), nen doc bang
# `fz_colab.py --ai` (userinfo) va nho trong fz_email.txt cung thu muc token. Rong = chua doc.
email_tk() { cat "$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME")/.config/colab-cli/fz_email.txt" 2>/dev/null; }
doc_email() {
  [ -f ~/fz_colab.py ] || return 1
  HOME=$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME") timeout 40 python ~/fz_colab.py --ai >/dev/null 2>&1
}
# Ten cac tai khoan KHAC cung tai khoan Google voi $1 (hai ten Termux dang nhap nham cung mot tai khoan).
tk_cung_google() {
  local e t x out=
  e=$(email_tk "$1"); [ -n "$e" ] || return 0
  for x in "" $(ls -1 "$TKG" 2>/dev/null); do
    [ "$x" = "$1" ] && continue
    [ -z "$x" ] || [ -d "$TKG/$x" ] || continue
    tk_dang_nhap "$x" || continue
    t=$(email_tk "$x"); [ "$t" = "$e" ] && out+=" $(ten_tk "$x")"
  done
  echo "${out# }"
}
# Ctrl+D o menu chinh: thoat menu fz co hoi. Thoat menu KHONG tra may Colab -- nhac neu tai khoan dang giu may.
thoat_hoi() {
  local ds x
  echo "Thoát menu fz?"
  mapfile -t ds < <(KHONG_HOI=1 COLAB_TO=20 colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')
  if [ ${#ds[@]} -gt 0 ]; then
    echo "${M_VANG}Tài khoản $(ten_tk "$TK") đang giữ ${#ds[@]} máy: thoát menu KHÔNG trả máy"
    echo "(máy vẫn tiêu hạn mức; trả máy: t).${M_HET}"
  fi
  read -rp "Gõ 'co' để thoát (Enter hoặc Ctrl+D lần nữa = ở lại): " x || x=
  [ "$x" = co ] && exit 0
  return 0
}
# Hoi truoc khi dung may $2 cua tai khoan $1 neu cua so khac dang dung dung may do. 0 = dung duoc.
hoi_trung() {
  local x
  [ -z "$(cua_so_khac "$1" "$2")" ] && return 0
  echo "[!] Máy '$2' của tài khoản $(ten_tk "$1") đang mở ở cửa sổ Termux khác -- hai cửa sổ sẽ dùng"
  echo "    CHUNG một máy (ô chạy nền cửa sổ này có thể chồng lên cửa sổ kia). Máy khác: đặt tên khác (p)."
  read -rp "    Vẫn dùng? Gõ 'co' (Enter = không): " x
  [ "$x" = co ]
}
# Cua so nay chuyen sang tai khoan $1 (giu ten may; co hoi neu trung). 0 = da chuyen.
chon_tk() { hoi_trung "$1" "$S" || return 1; dat_tk "$1"; ghi_cua_so; }

TK=
ten_may_hop_le() { [[ "$1" =~ ^[A-Za-z0-9_-]{1,20}$ ]]; }
while [[ "${1:-}" == @* || "${1:-}" == :* ]]; do
  if [[ "$1" == @* ]]; then
    TK=$(tim_tk "${1#@}") || { echo "[!] Không có tài khoản '${1#@}' -- xem/thêm: fz -> a"; exit 1; }
  else
    ten_may_hop_le "${1#:}" || { echo "[!] Tên máy chỉ gồm chữ, số, _ và - (vd: fz :may2)"; exit 1; }
    S=${1#:}
  fi
  shift
done
LE=                                   # `fz_menu.sh [@tk] --tai-len <tep>`: moc chia se tep
[ "${1:-}" = --tai-len ] && LE=1
TUDONG=                               # `fz tu_dong`: vong lap tu dong (tu chon tai khoan -- khong hoi trung)
[ "${1:-}" = tu_dong ] && TUDONG=1
LIENTUC=                              # `fz lien_tuc`: vong lap LIEN TUC (engine choi mai, huan luyen chay chong len; fz_lien_tuc.sh)
[ "${1:-}" = lien_tuc ] && LIENTUC=1
NAPSOM=                               # `fz nap_som [phut]`: cua so NAP SOM han muc (fz_nap_som.sh), chay song song vong lap
[ "${1:-}" = nap_som ] && NAPSOM=1
THIENTAI=                             # `fz thien_tai`: cua so THE THIEN TAI (fz_thien_tai.sh): quet the co nuoc thien tai !! / nuoc hay !, chay song song vong lap
[ "${1:-}" = thien_tai ] && THIENTAI=1
# `fz dung`: dung mem MOI cua so vong lap tu dong tren dien thoai nay (go o bat ky cua so nao).
if [ "${1:-}" = dung ]; then
  mkdir -p "$TKG/.tu_dong" && : > "$TKG/.tu_dong/dung_tay"
  echo "[đã yêu cầu dừng mềm] Mọi cửa sổ vòng lặp: chơi nốt ván dở, gom, tải về, trả máy rồi thoát."
  exit 0
fi
[ -n "$LE$TUDONG$LIENTUC$NAPSOM$THIENTAI" ] || hoi_trung "$TK" "$S" || exit 1
dat_tk "$TK"
[ -n "$LE" ] || ghi_cua_so
# fz_colab.py = Colab CLI da sua loi lam moi token (invalid_scope -> doi dang nhap lai moi gio). KHONG_HOI=1:
# KHONG BAO GIO hoi ma dang nhap (thoat ma 75, in FZ_CAN_DANG_NHAP) -- bat buoc khi dau ra bi bat (out=$(...))
# hoac chay nen, neu khong cua so "dung hinh" cho mot ma khong ai thay loi nhac. COLAB_TO=<giay>: gioi han thoi gian.
# Tat kiem tra cap nhat cua Colab CLI cho HOME tai khoan $1 ("enable_update_check": false trong .config/colab-cli/settings.json, giu cac khoa
# khac). Chu du an 2026-11-26: khong muon thay loi nhac cap nhat (va KHONG nang cap CLI). Goi truoc moi lenh colab, nen tai khoan moi dang nhap
# cung tu tat; da tat roi thi chi ton mot lan grep. Loi thi bo qua.
colab_tat_cap_nhat() {
  local f="$1/.config/colab-cli/settings.json"
  grep -qE '"enable_update_check": *false' "$f" 2>/dev/null && return 0
  mkdir -p "${f%/*}" 2>/dev/null && python - "$f" <<'PY' 2>/dev/null || :
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p, encoding="utf-8"))
except (OSError, ValueError):
    d = {}
d["enable_update_check"] = False
with open(p + ".fz", "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
os.replace(p + ".fz", p)
PY
}
_colab_chay() {
  colab_tat_cap_nhat "$TKH"
  if [ -f ~/fz_colab.py ]; then
    HOME=$TKH FZ_KHONG_HOI=${KHONG_HOI:-} ${COLAB_TO:+timeout "$COLAB_TO"} python ~/fz_colab.py "$@"
  else
    HOME=$TKH command colab "$@"
  fi
}
colab() {
  local out rc
  if [ "${1:-}" = status ]; then
    # `colab status` khi phien KHONG co in "[colab] Session 'x' not found." roi THOAT MA 0 (2026-11-24, do tren dien thoai): moi cho dung
    # ma thoat de hoi "phien co khong" deu bi nham. Truoc day xin_may coi lenh xin het gio (khong co may nao) la "may da duoc cap" ->
    # chay o 02 tren may khong ton tai -> bao "may da mat" du tai khoan con han muc. Nay: in "not found" thi tra 1.
    out=$(_colab_chay "$@"); rc=$?
    [ -n "$out" ] && printf '%s\n' "$out"
    grep -q "not found" <<<"$out" && return 1
    return $rc
  fi
  _colab_chay "$@"
}
py_colab() { HOME=$TKH python "$@"; }

# Ctrl+C: dung lenh dang chay (ssh xem log), KHONG thoat menu. Handler (khong phai bo qua)
# de tien trinh con van nhan Ctrl+C binh thuong. NGAT=1: nguoi dung vua bam Ctrl+C (ssh tra 255
# ca khi bi Ctrl+C lan khi rot mang -- xem() dua vao co nay de phan biet).
NGAT=0
# Ctrl+C: vong lap v (KHONG_HOI=1) dung td_int (2 lan lien tiep = thoat ngay), menu thuong chi dat co NGAT.
bat_ctrl_c() { if [ -n "${KHONG_HOI:-}" ]; then trap 'td_int' INT; else trap 'NGAT=1' INT; fi; }
bat_ctrl_c

# Doc tep o: bo BOM va \r ma trinh sua tep tren dien thoai co the them vao.
doc() { sed 's/^\xEF\xBB\xBF//; s/\r$//' "$@"; }

# Mot o = o cau hinh 00 + o do (de moi o biet GEN_CURRENT va duong dan).
ghep() { doc "$D/00_cau_hinh.py" "$1"; }

tieu_de() { doc "$1" | sed -n '1s/^# *//p'; }

dung() { echo; read -rp "--- Enter để về menu ---" _; }

# ssh toi may Colab cua phien $S (khong can ~/.ssh/config).
ssh_colab() {
  # Tien trinh giu may (~/fz_giu_may.py) dang mo phien ssh ngan cua no (vai giay) -> cho: Colab chi
  # cho MOT phien ssh moi may, noi chen vao se bi tu choi (429).
  # Khoa cu hon 60 giay = sot lai (mot lan ssh ngan chi vai giay) -> bo qua.
  local k=$TKH/.config/colab-cli/fz_giu_$S.ssh i=0
  [ -n "$(find "$k" -mmin -1 2>/dev/null)" ] || rm -f "$k"
  while [ -e "$k" ] && [ $i -lt 40 ]; do sleep 0.5; i=$((i + 1)); done
  # ProxyCommand: ~/fz_giu_may.py proxy = `colab ssh --proxy-mode` nhung KHONG tu xin may moi khi
  # phien khong con (CLI mac dinh xin may CPU moi -- vd bam l sau khi may bi thu hoi).
  local px="$(type -P colab) ssh --proxy-mode -s $S"
  [ -f ~/fz_giu_may.py ] && px="$(type -P python) $HOME/fz_giu_may.py proxy $S"
  ssh -o ProxyCommand="env HOME=$TKH $px" \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
      -o ServerAliveInterval=15 -o ServerAliveCountMax=4 -o ConnectTimeout=45 \
      "root@colab-$S" "$@"
}

# Phan chay tren may Colab (khoi dong o, trang thai, theo doi log): ~/fz_may.py, gui len
# /content/fz_log/fz_may.py moi lan khoi dong o. Doc tep do de biet chinh xac no lam gi.
MAY=$HOME/fz_may.py

# Khoi dong o $1 (so o) tu tep $2 chay nen tren Colab. In "FZ_PID=<pid>", hoac "FZ_BAN=<o>" neu
# dang co o khac chay nen (khi do khong khoi dong, tru khi $3 = ep).
khoi_dong() {
  local b m
  [ -f "$MAY" ] || { echo "[!] Thiếu $MAY -- cập nhật: bash ~/lay_ve.sh (lay_ve.sh cũ thì tải lại nó trước, xem HUONG_DAN_TERMUX.md mục 5)"; return 1; }
  b=$(ghep "$2" | base64 -w0)
  m=$(base64 -w0 "$MAY")
  colab exec -s "$S" <<EOF
import base64, os
os.makedirs("$LOGD", exist_ok=True)
open("$LOGD/fz_may.py", "w").write(base64.b64decode("$m").decode())
g = {"__name__": "fz_may"}
exec(open("$LOGD/fz_may.py").read(), g)
g["khoi_dong"]("$1", "$b", ep=("${3:-}" == "ep"))
EOF
}

# Gui ~/fz_may.py (dong 1 cua stdin, base64) + ma o $3 (dong 2) roi chay "fz_may.py $1 $2 [$4]"
# tren may qua ssh. $1 = khoi_dong (o chay nen, in FZ_PID=/FZ_BAN=) | chay_nhanh (o nhanh, in thang).
# Ma thoat 97 = may chua co env.json (FZ_THIEU_ENV), 255 = ssh loi.
ssh_fz() {
  { base64 -w0 "$MAY"; echo; ghep "$3" | base64 -w0; echo; } |
    ssh_colab "mkdir -p $LOGD && read -r m && echo \"\$m\" | base64 -d > $LOGD/fz_may.py && python3 $LOGD/fz_may.py $1 $2 ${4:-}"
}

# Chup moi truong cua kernel Colab vao $LOGD/env.json (mot lan moi may) -- duy nhat cho con dung
# colab exec. Phien bi CLI xoa (kernel cu 404) -> nhan lai may roi thu lai.
luu_env() {
  local ma out rc
  ma="import json, os
os.makedirs('$LOGD', exist_ok=True)
json.dump(dict(os.environ), open('$LOGD/env.json.tmp', 'w'))
os.replace('$LOGD/env.json.tmp', '$LOGD/env.json')
print('FZ_ENV_OK')"
  echo "[máy mới] Chụp môi trường kernel Colab (một lần mỗi máy; tối đa ~2,5 phút mỗi lần)..."
  # COLAB_TO: trước đây lệnh này KHÔNG có giới hạn thời gian -- máy mới vừa xin mà kernel chưa sẵn sàng/websocket
  # kẹt thì cả vòng lặp im lặng mãi (đầu ra bị bắt).
  out=$(COLAB_TO=150 colab exec -s "$S" <<<"$ma" 2>&1); rc=$?
  grep -q FZ_ENV_OK <<<"$out" && return 0
  [ $rc = 124 ] && echo "[!] colab exec quá 150 giây chưa xong -- bỏ, thử lại"
  cuu_phien && { out=$(COLAB_TO=150 colab exec -s "$S" <<<"$ma" 2>&1); rc=$?; }
  grep -q FZ_ENV_OK <<<"$out" && return 0
  echo "$out" | tail -3
  [ $rc = 124 ] && echo "[!] colab exec quá 150 giây chưa xong"
  echo "[!] Không chụp được môi trường kernel (colab exec lỗi)"
  return 1
}

# Khoi dong o $1 (tep $2, $3 = ep) chay nen qua ssh. In FZ_PID=/FZ_BAN=; 1 = ssh khong dung duoc.
khoi_dong_ssh() {
  local out rc
  out=$(ssh_fz khoi_dong "$1" "$2" "${3:-}" 2>&1); rc=$?
  if [ $rc = 97 ]; then
    luu_env >&2 || return 1
    out=$(ssh_fz khoi_dong "$1" "$2" "${3:-}" 2>&1)
  fi
  grep -q '^FZ_\(PID\|BAN\)=' <<<"$out" || { echo "$out" | tail -2 >&2; return 1; }
  echo "$out"
}

# Xem log o $1 (pid $2) tu dau va theo tiep den khi o ket thuc (fz_may.py theo_doi).
# Tra ve 0 = o da ket thuc, khac 0 = Ctrl+C (o van chay tiep).
# Rot mang: ssh tra 255 (khac Ctrl+C = 130, o xong = 0) -> tu noi lai moi 5 giay, in tiep 20
# dong cuoi roi theo doi tiep; o tren Colab khong bi anh huong. Chuoi "04 06" vi vay khong bi dut.
# Colab chi cho MOT phien ssh moi may: ket noi cu chet ma phia Colab chua biet -> tu choi ket noi
# moi (HTTP 429) toi khi no tu don -> cho gian dan 5, 10, ... 30 giay; bo sau 10 phut KE TU LUC
# BAT DAU mat ket noi. "Da noi duoc" = nhan duoc it nhat mot byte log (khong dua vao thoi gian:
# mang co wifi ma khong ra internet thi mot lan noi THAT BAI cung co the keo dai > 1 phut).
co_du_lieu() {  # chep stdin -> stdout, byte dau tien thi tao tep $1
  local c
  IFS= read -r -N 1 c || return 0
  : > "$1"; printf '%s' "$c"; exec cat
}
xem() {
  local rc lan=0 them="" cho bd ok
  ok=$(mktemp)
  echo "== Log trực tiếp ô $1 · Ctrl+C để về menu (ô vẫn chạy tiếp) =="
  while true; do
    NGAT=0; rm -f "$ok"
    ssh_colab "python3 $LOGD/fz_may.py theo_doi $1 $2 $them" | co_du_lieu "$ok"
    rc=${PIPESTATUS[0]}
    [ $NGAT = 1 ] && { rm -f "$ok"; return 130; }
    [ $rc = 255 ] || { rm -f "$ok"; return $rc; }
    [ -f "$ok" ] && lan=0                          # vua xem duoc roi moi dut -> dem lai
    [ $lan = 0 ] && bd=$SECONDS
    lan=$((lan + 1))
    if [ $((SECONDS - bd)) -gt 600 ]; then rm -f "$ok"; echo "[!] Mất kết nối hơn 10 phút -- về menu (ô vẫn chạy; xem lại: l)"; return $rc; fi
    cho=$((lan * 5)); [ $cho -gt 30 ] && cho=30
    echo
    echo "[mất kết nối tới máy Colab -- nối lại sau $cho giây (lần $lan) · ô trên Colab VẪN CHẠY, chỉ phần xem bị gián đoạn · Ctrl+C = về menu]"
    sleep $cho || { rm -f "$ok"; return 130; }
    [ $NGAT = 1 ] && { rm -f "$ok"; return 130; }
    # Ban fz_may.py tren may co the cu (khong biet doi so thu 3): gui ban moi truoc. O dang chay
    # khong dung tep nay nen ghi de an toan.
    [ -f "$MAY" ] && ssh_colab "mkdir -p $LOGD && cat > $LOGD/fz_may.py" < "$MAY" 2>/dev/null
    them=20
  done
}

# Chay o tep $1: nhanh thi chay thang; con lai thi chay nen + xem log.
# Tra ve 0 = o ket thuc; 1 = Ctrl+C khi dang xem (o VAN chay nen); 2 = khong khoi dong / huy.
# Gia tri "TEN = ..." dang ghi trong tep o $1.
gia_tri() { doc "$1" | sed -n "s/^$2[[:space:]]*=[[:space:]]*\([^ #]*\).*/\1/p" | head -1; }
so_nguyen() { [[ "$1" =~ ^[0-9]+$ ]] && [ "$((10#$1))" -gt 0 ]; }
# So phut chua lai truoc luc het han muc T4 (van dang do choi not + gom zip + tai ve): hoi moi lan
# chon che do 1 cua o 04, Enter = so go lan truoc (~/.fz_tk/.chua_phut), mac dinh 10.
CHUA_F=$TKG/.chua_phut
chua_phut() { local n; n=$(cat "$CHUA_F" 2>/dev/null); so_nguyen "$n" && echo $((10#$n)) || echo 10; }
# Duoi van khi o 04 dung mem vi het SECS: van dang do van choi not (vuot SECS vai phut; nhieu van
# song song thi lau hon). Moi lan 04 dung vi het SECS, ghi_duoi_log ghi "<song song> <giay vuot>" vao
# $DUOI_F (tu log o 04 tren may). duoi_giay P = lan vuot DAI NHAT trong 10 lan gan nhat cung P; chua
# co lan nao thi so do ban dau (T4, 2026-09-28: 4 van ~1,5 phut, 16 van ~3,4 phut, 24 van ~7 phut).
# SECS = han muc con lai - chua_phut (gom zip + tai ve) - duoi_giay.
DUOI_F=$TKG/.duoi_van
song_song_o04() { local p; p=$(gia_tri "$1" PARALLEL); so_nguyen "$p" && echo $((10#$p)) || echo 4; }
duoi_giay() {
  local p=$1 m
  m=$(awk -v p="$p" '$1 == p { a[n++] = $2 } END { for (i = (n > 10 ? n - 10 : 0); i < n; i++) if (a[i] > m) m = a[i]; print m + 0 }' "$DUOI_F" 2>/dev/null)
  if [ "${m:-0}" -gt 0 ]; then echo "$m"
  elif [ "$p" -le 4 ]; then echo 120
  elif [ "$p" -le 16 ]; then echo 240
  else echo $((p * 20)); fi
}
duoi_phut() { echo $(( ($(duoi_giay "$1") + 59) / 60 )); }
# Doc log o 04 tren may: 04 dung vi het SECS -> ghi so giay vuot. Im lang neu khong co gi de ghi.
ghi_duoi_log() {
  local r p secs x
  r=$(ssh_colab "f=$LOGD/04.log; grep -o -- '--parallel [0-9]*' \$f | head -1; grep -o -- '--max-seconds [0-9]*' \$f | head -1; sed -n 's/^\[selfplay\] Finished [0-9]*\/[0-9]* games in \([0-9]*\)[.0-9]*s (dung som do dat nguong --max-seconds).*/\1/p' \$f | tail -1" 2>/dev/null) || return 0
  p=$(sed -n 's/^--parallel //p' <<<"$r"); secs=$(sed -n 's/^--max-seconds //p' <<<"$r")
  x=$(grep -E '^[0-9]+$' <<<"$r" | tail -1)
  so_nguyen "$p" && so_nguyen "$secs" && so_nguyen "$x" && [ "$x" -gt "$secs" ] || return 0
  echo "$p $((x - secs))" >> "$DUOI_F"
  tail -n 50 "$DUOI_F" > "$DUOI_F.t" 2>/dev/null && mv "$DUOI_F.t" "$DUOI_F"
  echo "[đuôi ván] $p ván song song: vượt SECS $((x - secs)) giây -- đã ghi, lần sau trừ theo số này"
}
# Hoi so phut chua (Enter = giu so cu), luu lai. 1 = go sai.
hoi_chua_phut() {
  local x
  read -rp "Chừa bao nhiêu phút trước khi hết hạn mức (Enter = $(chua_phut)): " x
  [ -z "$x" ] && return 0
  so_nguyen "$x" || { echo "[!] Không phải số" >&2; return 1; }
  mkdir -p "$TKG" && echo $((10#$x)) > "$CHUA_F"
  echo "[đã lưu] chừa $((10#$x)) phút" >&2
}
# Ghi "TEN = so" vao dong "TEN = <so>" DAU TIEN cua tep $1 (giu chu thich va \r cuoi dong neu co):
# lan sau mo fz van la so nay. 0 = ghi duoc.
ghi_bien() {
  sed -i -E "0,/^$2[[:space:]]*=[[:space:]]*[0-9]+/s//$2 = $3/" "$1" 2>/dev/null
  [ "$(gia_tri "$1" "$2")" = "$3" ] && return 0
  local o=${1##*/}; o=${o%%_*}
  echo "[!] Không ghi được $2 = $3 vào ${1##*/} -- tệp thiếu dòng '$2 = <số>' (ô bản cũ? cập nhật: bash ~/lay_ve.sh $o)" >&2
  return 1
}

# Hoi tham so cua o $1 (tep) TRUOC khi chay chuoi va GHI NGAY vao tep o (lan sau mo fz van giu).
# Dong trong o:
#   # fz: che_do_sinh          -> 3 che do SECS / GAMES (o 04)
#   # fz: hoi TEN cau hoi      -> hoi mot so nguyen cho bien TEN (vd GAMES o 08)
# In "SECS=@T4" neu chon "het han muc T4 - <so phut chua>" (hoi so phut ngay luc chon): so giay tinh
# LUC o bat dau chay (chay_o), khong phai luc hoi, roi moi ghi vao tep.
hoi_tham_so() {
  local f=$1 id x g sc ra=() dong ten cau cu kv
  id=$(basename "$f"); id=${id%%_*}
  if [ "$id" = 04 ] && ! doc "$f" | grep -q '^# fz: che_do_sinh'; then
    echo "[!] Ô 04 trên điện thoại là bản CŨ -- chưa có chọn chế độ (hạn mức T4 / số ván / tự đặt)." >&2
    echo "    Cập nhật: bash ~/lay_ve.sh 04  (ghi đè ô 04; tham số khác bạn đã sửa thì sửa lại)" >&2
  fi
  if doc "$f" | grep -q '^# fz: che_do_sinh'; then
    g=$(gia_tri "$f" GAMES); sc=$(gia_tri "$f" SECS)
    {
      echo
      echo "== Ô $id: $(tieu_de "$f") -- chọn chế độ (trong tệp: GAMES=${g:-?}, SECS=${sc:-?}) =="
      echo " 1  Tối đa theo hạn mức T4: GAMES=1000, SECS = lúc hết hạn mức T4 - số phút chừa (hỏi tiếp)"
      echo " 2  Tự chọn số ván, SECS=10000"
      echo " 3  Tự đặt cả số ván và SECS"
      echo " Enter = dùng số trong tệp"
    } >&2
    read -rp "Chọn: " x || { echo >&2; return 1; }      # Ctrl+D = huy
    case "$x" in
      1) hoi_chua_phut || return 1
         ra+=(GAMES=1000 SECS=@T4) ;;
      2) read -rp "Số ván (GAMES): " g; so_nguyen "$g" || { echo "[!] Không phải số" >&2; return 1; }
         ra+=(GAMES=$((10#$g)) SECS=10000) ;;
      3) read -rp "Số ván (GAMES): " g; so_nguyen "$g" || { echo "[!] Không phải số" >&2; return 1; }
         read -rp "Giây (SECS): " sc; so_nguyen "$sc" || { echo "[!] Không phải số" >&2; return 1; }
         ra+=(GAMES=$((10#$g)) SECS=$((10#$sc))) ;;
      "") ;;
      *) echo "[!] Chọn 1, 2, 3 hoặc Enter" >&2; return 1 ;;
    esac
  fi
  # fd 3: read ben trong doc tu ban phim (stdin), khong tu danh sach cau hoi.
  while IFS= read -r dong <&3; do
    ten=${dong%% *}; cau=${dong#* }
    cu=$(gia_tri "$f" "$ten")
    read -rp "Ô $id -- $cau (Enter = $cu): " x
    [ -z "$x" ] && continue
    so_nguyen "$x" || { echo "[!] Không phải số" >&2; return 1; }
    ra+=("$ten=$((10#$x))")
  done 3< <(doc "$f" | sed -n 's/^# fz: hoi \([A-Z_][A-Z0-9_]*\) \(.*\)$/\1 \2/p')
  for kv in "${ra[@]}"; do
    [ "$kv" = SECS=@T4 ] && { echo SECS=@T4; continue; }
    ghi_bien "$f" "${kv%%=*}" "${kv#*=}" || return 1
    echo "[đã lưu] ô $id: ${kv%%=*} = ${kv#*=}" >&2
  done
}

# SECS=@T4 -> so giay: thoi gian T4 con chay duoc (h) - so phut chua (chua_phut) - duoi van (duoi_giay,
# theo so van song song cua o 04 tep $1). Loi -> tra 1.
giay_t4() {
  local may g
  may=$(colab status -s "$S" 2>/dev/null | sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' | head -1)
  g=$(py_colab ~/fz_han_muc.py --may "$may" --giay-t4 2>/dev/null) || return 1
  [[ "$g" =~ ^[0-9]+$ ]] || return 1
  g=$((g - $(chua_phut) * 60 - $(duoi_giay "$(song_song_o04 "$1")")))
  [ $g -gt 0 ] || { echo "[!] Hạn mức T4 còn dưới $(chua_phut) phút + đuôi ván" >&2; return 1; }
  echo $g
}

# Muc g: doi GEN_CURRENT trong 00_cau_hinh.py (ghi thang vao tep -- moi o sau doc dung so do).
doi_doi() {
  local f=$D/00_cau_hinh.py gen x moi
  gen=$(gia_tri "$f" GEN_CURRENT)
  [[ "$gen" =~ ^[0-9]+$ ]] || { echo "[!] Không thấy dòng 'GEN_CURRENT = <số>' trong 00_cau_hinh.py"; return; }
  echo "== Đời mạng hiện tại: GEN_CURRENT = $gen (00_cau_hinh.py) =="
  echo " +      = tăng lên $((gen + 1))"
  echo " -      = giảm xuống $((gen - 1))"
  echo " <số>   = đặt đúng số đó"
  echo " Enter  = giữ nguyên"
  read -rp "Chọn: " x || return                          # Ctrl+D = giu nguyen
  case "$x" in
    "") return ;;
    +) moi=$((gen + 1)) ;;
    -) moi=$((gen - 1)) ;;
    *) [[ "$x" =~ ^[0-9]+$ ]] || { echo "[!] Gõ +, - hoặc một số"; return; }; moi=$((10#$x)) ;;
  esac
  [ $moi -ge 0 ] || { echo "[!] Đời không âm"; return; }
  # Chi thay so (giu chu thich, \r cuoi dong neu tep sua tren dien thoai co).
  sed -i -E "0,/^GEN_CURRENT[[:space:]]*=[[:space:]]*[0-9]+/s//GEN_CURRENT = $moi/" "$f"
  gen=$(gia_tri "$f" GEN_CURRENT)
  if [ "$gen" = "$moi" ]; then
    echo "[xong] GEN_CURRENT = $moi -> ô chạy sau dùng gen$moi.fzw (hoặc .onnx) / gen$moi.pt, sinh vào games_gen$moi, huấn luyện ra gen$((moi + 1))"
  else
    echo "[!] Ghi không được (đang là '$gen') -- sửa tay 00_cau_hinh.py"
  fi
}

# Giu may cua phien $S (~/fz_nhan_may.py + ~/fz_giu_may.py, xem dau hai tep do): Colab CLI XOA phien va TAT keep-alive
# khi colab exec gap loi 404/401 -- ca khi may van song (vd kernel cu chet). kiem_may: phien con
# thi bat lai keep-alive neu no chet + ghi endpoint; cuu_phien: phien vua bi xoa ma may con -> nhan
# lai. 0 = phien dung duoc.
# timeout 90: hoi danh sach may qua mang -- truoc day khong co gioi han (vong lap v goi no truoc moi o).
kiem_may() { [ -f ~/fz_nhan_may.py ] && HOME=$TKH timeout 90 python ~/fz_nhan_may.py kiem "$S"; }
cuu_phien() { [ -f ~/fz_nhan_may.py ] && py_colab ~/fz_nhan_may.py cuu "$S"; }

chay_o() {
  local f=$1 id out pid ban x lan qua g
  if [ "${2:-}" = SECS=@T4 ]; then
    echo "[hạn mức] Tính SECS theo hạn mức T4 còn lại..."
    g=$(giay_t4 "$f") || { echo "[!] Không tính được thời gian T4 còn lại -- không chạy ô"; return 2; }
    ghi_bien "$f" SECS "$g" || return 2
    echo "[hạn mức] SECS = $g (≈ $((g / 60)) phút, đã trừ $(chua_phut) phút gom zip + tải về và $(duoi_phut "$(song_song_o04 "$f")") phút đuôi ván) -- đã lưu vào ô"
  fi
  id=$(basename "$f"); id=${id%%_*}
  echo
  echo "====== Ô $id: $(tieu_de "$f") ======"
  if doc "$f" | grep -q '^# fz: nhanh'; then
    ssh_fz chay_nhanh "$id" "$f"; x=$?
    if [ $x = 97 ]; then luu_env && { ssh_fz chay_nhanh "$id" "$f"; x=$?; }; fi
    [ $x = 255 ] || return 0
    [ $NGAT = 1 ] && return 0
    echo "[ssh lỗi -- chạy ô $id qua colab exec]"
    if ! ghep "$f" | colab exec -s "$S"; then
      if cuu_phien; then ghep "$f" | colab exec -s "$S"
      else echo "[!] colab exec lỗi. 'Connection was lost' = mất kết nối tới kernel (mạng chập chờn) -- chạy lại ô $id."; fi
    fi
    return 0
  fi
  kiem_may >/dev/null
  [ "${2:-}" = SECS=@T4 ] || kiem_secs "$f" || return 2
  lan=1; qua=ssh
  if ! out=$(khoi_dong_ssh "$id" "$f"); then
    qua=exec
    echo "[ssh không khởi động được ô $id -- dùng colab exec]"
  fi
  # colab exec mo websocket toi kernel truoc khi chay ma; mang chap chon -> "Connection was lost"
  # NGAY buoc do (ma khoi dong o chua chay) -> thu lai. Ma khoi dong luon in FZ_PID= / FZ_BAN=,
  # khong co dong nao = chua chay duoc.
  [ $qua = exec ] && for lan in 1 2 3; do
    out=$(khoi_dong "$id" "$f" 2>&1)
    grep -q '^FZ_\(PID\|BAN\)=' <<<"$out" && break
    [ -f "$MAY" ] && [ $lan -lt 3 ] || break
    # CLI co the vua xoa phien (kernel cu 404) du may con -> nhan lai truoc khi thu lai.
    grep -q 'appears to be lost\|not found' <<<"$out" && cuu_phien
    echo "[!] Không kết nối được kernel Colab ($(grep -o 'Connection was lost\|[A-Za-z]*Error: [^│]*' <<<"$out" | tail -1 | sed 's/ *$//'))"
    echo "    thử lại lần $((lan + 1))/3 sau 5 giây... (Ctrl+C = thôi)"
    sleep 5 || return 2
  done
  ban=$(sed -n 's/^FZ_BAN=//p' <<<"$out")
  if [ -n "$ban" ] && [ $lan -gt 1 ] && [ "$ban" = "$id" ]; then
    # Lan truoc mat ket noi SAU khi da khoi dong o -> o dang chay chinh la o nay: xem tiep no.
    out="FZ_PID=$(ssh_colab "cat $LOGD/dang_chay" | awk '{print $2}')"
    ban=
  fi
  if [ -n "$ban" ]; then
    read -rp "Ô $ban vẫn đang chạy nền. Vẫn chạy thêm ô $id song song? (co = chạy): " x
    [ "$x" = co ] || return 2
    if [ $qua = ssh ]; then out=$(khoi_dong_ssh "$id" "$f" ep); else out=$(khoi_dong "$id" "$f" ep); fi
  fi
  pid=$(sed -n 's/^FZ_PID=//p' <<<"$out")
  if [ -z "$pid" ]; then echo "$out"; echo "[!] Không khởi động được ô $id"; return 2; fi
  FZ_O_PID=$pid
  xem "$id" "$pid" || return 1
  [ "$id" = 04 ] && ghi_duoi_log
  tai_theo_o "$id"
  return 0
}

# Muc l: xem tiep log o chay nen gan nhat.
log_truc_tiep() {
  local dc id pid cho con x
  dc=$(ssh_colab "cat $LOGD/dang_chay 2>/dev/null")
  read -r id pid <<<"$dc"
  if [ -z "$id" ]; then echo "(chưa có ô nào chạy nền trên máy này)"; dung; return; fi
  { read -r cho; read -r con; } < "$(CHUOI)" 2>/dev/null
  if [ -n "$con" ] && [ "$cho" != "$id $pid" ]; then
    rm -f "$(CHUOI)"; con=                       # chuoi cu cua o khac -- bo
  fi
  [ -n "$con" ] && echo "(chuỗi đang chờ: ô $id xong thì chạy $con)"
  if xem "$id" "$pid"; then
    [ "$id" = 04 ] && ghi_duoi_log
    tai_theo_o "$id"
    if [ -n "$con" ]; then
      rm -f "$(CHUOI)"
      echo
      read -rp "Ô $id xong. Chạy tiếp chuỗi: $con? (Enter = chạy, n = bỏ): " x || x=n   # Ctrl+D = bo
      if [ "$x" != n ]; then chay_cac_o $con; fi
    fi
  fi
  dung
}

# Truoc khi chay o co "SECS = N" (o 04): SECS lon hon thoi gian han muc con lai -> Colab ngat
# giua chung (het quota), khong kip 06. Chi CANH BAO (khong tu doi SECS). 0 = chay tiep.
kiem_secs() {
  local secs may goi x
  secs=$(gia_tri "$1" SECS)
  [ -n "$secs" ] && [ -f ~/fz_han_muc.py ] || return 0
  may=$(colab status -s "$S" 2>/dev/null | sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' | head -1)
  goi=$(py_colab ~/fz_han_muc.py --may "$may" --chua "$(( $(chua_phut) + $(duoi_phut "$(song_song_o04 "$1")") ))" 2>/dev/null | sed -n 's/^Gợi ý SECS[^:]*: *\([0-9][0-9]*\).*/\1/p')
  [ -n "$goi" ] || return 0
  [ "$secs" -le "$goi" ] && return 0
  echo "[!] SECS = $secs (≈ $((secs / 60)) phút) nhưng hạn mức chỉ còn đủ cho SECS ≈ $goi (≈ $((goi / 60)) phút,"
  echo "    đã trừ $(chua_phut) phút gom zip + tải về và $(duoi_phut "$(song_song_o04 "$1")") phút đuôi ván). Colab sẽ ngắt máy khi hết hạn mức -> 06 không kịp chạy."
  echo "  1   Dùng SECS = $goi (vừa hạn mức) -- lưu vào ô"
  echo "  co  Vẫn chạy với SECS = $secs"
  echo "  Enter = huỷ"
  read -rp "  Chọn: " x || return 1                      # Ctrl+D = huy
  case "$x" in
    1) ghi_bien "$1" SECS "$goi" && echo "[đã lưu] SECS = $goi" ;;
    co) return 0 ;;
    *) return 1 ;;
  esac
}

# Muc a: cac tai khoan Colab. Tai khoan chinh = ~/.config/colab-cli, tai khoan phu <ten> =
# ~/.fz_tk/<ten>/.config/colab-cli (dang nhap rieng, may rieng, han muc rieng). Chon so = cua so
# nay dung tai khoan do; cac cua so Termux khac khong bi anh huong.
tk_dang_nhap() { [ -f "$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME")/.config/colab-cli/token.json" ]; }
# Tom tat nhanh (2026-11-20): vao muc a chi in SO tai khoan theo tung loai; xem tung tai khoan thi bam l. Dem theo lan chup
# han muc gan nhat, KHONG hoi mang va chi MOT tien trinh python cho ca danh sach (truoc day moi lan vao mo mot python rieng
# cho tung tai khoan, cho tai khoan dang giu may con chup han muc qua mang -> cham khi co hang chuc tai khoan).
# Dung bien ds cua tai_khoan(). Loai: cung tieu chi voi vong lap tu dong (fz_tu_dong.py xep).
tom_tat_tk() {
  local ten muc=() chua_dn=0 giu=0 out n
  for ten in "${ds[@]}"; do
    if tk_dang_nhap "$ten"; then
      muc+=("$(ten_tk "$ten")|$([ -n "$ten" ] && echo "$TKG/$ten" || echo "$HOME")|0")
      tk_co_phien "$ten" && giu=$((giu + 1))
    else chua_dn=$((chua_dn + 1)); fi
  done
  echo " ${M_DAM}${#ds[@]} tài khoản${M_HET} · cửa sổ này: ${M_LAM}$(ten_tk "$TK")${M_HET}"
  if [ ${#muc[@]} -gt 0 ] && [ -f ~/fz_tu_dong.py ]; then
    out=$(python ~/fz_tu_dong.py xep "${muc[@]}" 2>/dev/null)
    n=$(awk -F'\t' -v k=xanh '$2==k{n++} END{print n+0}' <<<"$out");        [ "$n" -gt 0 ] && echo "   ${M_XANH}$n${M_HET}  còn đủ hạn mức (>= 1 giờ 15 T4)"
    n=$(awk -F'\t' -v k=nap_lai '$2==k{n++} END{print n+0}' <<<"$out");     [ "$n" -gt 0 ] && echo "   ${M_LAM}$n${M_HET}  đã tới giờ nạp lại"
    n=$(awk -F'\t' -v k=bo '$2==k{n++} END{print n+0}' <<<"$out");          [ "$n" -gt 0 ] && echo "   ${M_VANG}$n${M_HET}  còn ít / hết, chờ giờ nạp"
    n=$(awk -F'\t' -v k=het '$2==k{n++} END{print n+0}' <<<"$out");         [ "$n" -gt 0 ] && echo "   ${M_DO}$n${M_HET}  hết, chưa rõ giờ nạp lại"
    n=$(awk -F'\t' -v k=chua_chup '$2==k{n++} END{print n+0}' <<<"$out");   [ "$n" -gt 0 ] && echo "   ${M_MO}$n  chưa chụp hạn mức${M_HET}"
  fi
  [ "$giu" -gt 0 ] && echo "   ${M_VANG}$giu${M_HET}  đang giữ máy"
  [ "$chua_dn" -gt 0 ] && echo "   ${M_DO}$chua_dn${M_HET}  chưa đăng nhập"
  echo "${M_MO} (theo lần chụp gần nhất, không hỏi mạng)${M_HET}"
}
tai_khoan() {
  local ds i x ten cu e t gc chi_tiet=0
  # Tai khoan da "cat" theo cach cu (~/.config/colab-cli/luu/<ten>) -> tai khoan phu cung ten.
  for x in "$HOME/.config/colab-cli/luu"/*/; do
    [ -f "$x/token.json" ] || continue
    ten=$(basename "$x")
    tk_hop_le "$ten" && ! tk_trung "$ten" || continue
    mkdir -p "$TKG/$ten/.config/colab-cli" && cp "$x"/*.json "$TKG/$ten/.config/colab-cli/"
  done
  local chup=1
  while true; do
    ds=("")
    for x in "$TKG"/*/; do [ -d "$x" ] && ds+=("$(basename "$x")"); done
    if [ $chi_tiet = 1 ] && [ $chup = 1 ]; then
      # Chi khi xem chi tiet (l): man hinh tom tat phai hien ngay, khong cho mang.
      # Tai khoan nao dang giu may thi may chu tra han muc -> chup lai (song song, <= 20 giay).
      # Chi chup tai khoan dang giu may (co phien cuc bo), toi da 8 giay -- khong doi tai khoan khong co gi de chup.
      gc=0
      for ten in "${ds[@]}"; do
        if tk_dang_nhap "$ten" && tk_co_phien "$ten"; then
          [ $gc = 0 ] && echo "[đang chụp hạn mức các tài khoản đang giữ máy...]"
          gc=1; chup_han_muc "$ten" 8 &
        fi
      done
      [ $gc = 1 ] && wait
      chup=0
    fi
    clear
    # Moi dong <= ~38 ky tu: man hinh dien thoai hep, dong dai bi gay xuong dong kho doc.
    echo "${M_DAM}== Tài khoản Colab ==${M_HET}"
    echo "${M_MO}giờ điện thoại $(date '+%H:%M %d/%m') · UTC$(date +%:z)${M_HET}"
    if [ $chi_tiet = 1 ]; then
      for i in "${!ds[@]}"; do
        ten=${ds[$i]}
        echo
        x=""
        [ "$ten" = "$TK" ] && x=" ${M_LAM}◀ đang dùng${M_HET}"
        printf ' %s%d  %s%s%s\n' "$M_DAM" $((i + 1)) "$(ten_tk "$ten")" "$M_HET" \
          "$([ -z "$ten" ] && echo " ${M_MO}(chính)${M_HET}")$x"
        [ -n "$(cua_so_khac "$ten")" ] && echo "    ${M_VANG}đang mở ở cửa sổ khác (pid $(echo $(cua_so_khac "$ten")))${M_HET}"
        if tk_dang_nhap "$ten"; then khoi_han_muc "$ten" | sed 's/^   /    /'
        else echo "    ${M_DO}CHƯA đăng nhập${M_HET}"; fi
      done
      echo
      echo "${M_MO}Hạn mức chỉ đọc được khi đang giữ${M_HET}"
      echo "${M_MO}máy: số trên là lần chụp gần nhất.${M_HET}"
    else
      echo
      tom_tat_tk
    fi
    echo "---"
    if [ $chi_tiet = 1 ]; then
      echo " ${M_DAM}số${M_HET}     cửa sổ này dùng tài khoản đó"
    else
      echo " ${M_DAM}l${M_HET}      xem từng tài khoản (số thứ tự, hạn mức)"
      echo " ${M_DAM}số${M_HET}     cửa sổ này dùng tài khoản số đó (xem số: l)"
    fi
    echo " ${M_DAM}n${M_HET}      thêm tài khoản"
    echo " ${M_DAM}r${M_HET}      đổi tên"
    echo " ${M_DAM}x${M_HET}      đăng xuất/xoá (số hoặc tên)"
    echo " ${M_DAM}d${M_HET}      dò tài khoản trùng token"
    echo " ${M_DAM}e${M_HET}      email Google đầy đủ của từng tài khoản"
    echo " ${M_DAM}t${M_HET}      xuất token (chép sang máy tính)"
    if [ $chi_tiet = 1 ]; then echo " ${M_DAM}Enter${M_HET}  về tóm tắt"
    else echo " ${M_DAM}Enter${M_HET}  về menu"; fi
    echo "${M_MO} Cùng lúc: cửa sổ Termux mới,${M_HET}"
    echo "${M_MO} gõ fz @<tên>${M_HET}"
    read -rp "Chọn: " x || return
    case "$x" in
    "") if [ $chi_tiet = 1 ]; then chi_tiet=0; continue; fi; return ;;
    l|L) chi_tiet=1; chup=1; continue ;;
    n|N)
      read -rp "Tên tài khoản mới (chữ/số/_/-, tối đa 20, vd B hoac phuc2): " ten
      tk_hop_le "$ten" || { echo "[!] Tên không hợp lệ"; dung; continue; }
      tk_trung "$ten" && { echo "[!] Đã có tài khoản $ten"; dung; continue; }
      dat_tk "$ten"; ghi_cua_so
      echo "[cửa sổ này dùng tài khoản $ten] Mở link dưới đây, chọn ĐÚNG tài khoản Google muốn thêm:"
      colab sessions      # chua co token -> CLI in link dang nhap o day
      if tk_dang_nhap "$ten" && doc_email "$ten"; then
        e=$(email_tk "$ten"); t=$(tk_cung_google "$ten")
        echo "Tài khoản Google vừa đăng nhập: $e"
        if [ -n "$t" ]; then
          echo "${M_DO}⚠ Đã có tài khoản Google này ở: $t -- hai tên cùng dùng một tài khoản.${M_HET}"
          read -rp "Gõ 'xoa' để xoá '$ten' vừa thêm (rồi n lại, chọn tài khoản Google khác) · Enter = giữ: " x || x=
          if [ "$x" = xoa ]; then rm -rf "${TKG:?}/$ten"; dat_tk ""; ghi_cua_so; echo "[đã xoá $ten]"; fi
        fi
      fi
      dung; return ;;
    d|D)
      # Tai khoan trung: cung tep token (chep nham giua cac dien thoai). Chi so tep, khong hoi mang.
      if [ ! -f ~/fz_trung_tk.py ]; then echo "[!] Thiếu ~/fz_trung_tk.py -- chạy: bash ~/lay_ve.sh"; dung; continue; fi
      local muc=()
      for ten in "${ds[@]}"; do
        muc+=("$(ten_tk "$ten")|$([ -n "$ten" ] && echo "$TKG/$ten" || echo "$HOME")")
      done
      python ~/fz_trung_tk.py "${muc[@]}"
      dung ;;
    e|E)
      # Email Google DAY DU cua tung ten (token.json khong ghi tai khoan; hoi Google bang fz_colab.py --ai, song song).
      # Chi doc khi chon muc nay -- khong doc luc mo danh sach (cham, can mang).
      echo "[đang đọc tài khoản Google của từng tên từ Google...]"
      for ten in "${ds[@]}"; do tk_dang_nhap "$ten" && doc_email "$ten" & done
      wait
      echo
      for ten in "${ds[@]}"; do
        tk_dang_nhap "$ten" || { echo "  $(ten_tk "$ten"): chưa đăng nhập"; continue; }
        x=$(email_tk "$ten")
        echo "  $(ten_tk "$ten"): ${x:-không đọc được (token hỏng hoặc mất mạng)}"
        t=$(tk_cung_google "$ten"); [ -n "$t" ] && echo "    ${M_DO}⚠ cùng tài khoản Google với: $t${M_HET}"
      done
      dung ;;
    t|T)
      # Xuat token.json cua mot tai khoan ra Download/FairyZero de chep sang may tinh (Colab CLI tren
      # PC/WSL dung dung tep nay). Tep = mat khau tai khoan: chep bang cap USB, khong gui qua
      # chat/Zalo/email; Download doc duoc boi app khac nen menu xoa tep ngay khi chep xong.
      read -rp "Số tài khoản cần xuất token: " i
      [[ "$i" =~ ^[0-9]+$ ]] && [ "$i" -ge 1 ] && [ "$i" -le ${#ds[@]} ] || continue
      ten=${ds[$((i - 1))]}
      if ! tk_dang_nhap "$ten"; then echo "[!] $(ten_tk "$ten") chưa đăng nhập"; dung; continue; fi
      x="$TAI/token_$(ten_tk "$ten").json"
      mkdir -p "$TAI" &&
        cp "$([ -n "$ten" ] && echo "$TKG/$ten" || echo "$HOME")/.config/colab-cli/token.json" "$x" ||
        { dung; continue; }
      echo "[đã xuất] Download/FairyZero/$(basename "$x")"
      echo "${M_VANG}Tệp này = mật khẩu tài khoản.${M_HET}"
      echo "Chép bằng cáp USB sang máy tính,"
      echo "đặt tên D:\\chess_variant\\token.json."
      echo "${M_DO}KHÔNG gửi qua chat/Zalo/email.${M_HET}"
      read -rp "Chép xong Enter = xoá tệp trên ĐT (giu = giữ): " cu
      if [ "$cu" = giu ]; then echo "[giữ] nhớ tự xoá $(basename "$x") sau khi chép"
      else rm -f "$x" && echo "[đã xoá] $(basename "$x")"; fi
      dung ;;
    r|R)
      read -rp "Số tài khoản cần đổi tên: " i
      [[ "$i" =~ ^[0-9]+$ ]] && [ "$i" -ge 1 ] && [ "$i" -le ${#ds[@]} ] || continue
      ten=${ds[$((i - 1))]}
      cua_so_ket "$ten" || { dung; continue; }
      read -rp "Tên mới cho $(ten_tk "$ten") (chữ/số/_/-, tối đa 20): " x
      tk_hop_le "$x" || { echo "[!] Tên không hợp lệ"; dung; continue; }
      cu=$(ten_tk "$ten"); [ "$x" = "$cu" ] && continue
      tk_trung "$x" && { echo "[!] Đã có tài khoản $x"; dung; continue; }
      if [ -z "$ten" ]; then
        mkdir -p "$TKG" && echo "$x" > "$TKG/.ten_chinh"
      else
        mv "$TKG/$ten" "$TKG/$x" || { dung; continue; }
        [ "$TK" = "$ten" ] && { dat_tk "$x"; ghi_cua_so; }
      fi
      echo "[đã đổi tên] $cu -> $x   (mở song song: fz @$x)"
      dung ;;
    x|X)
      read -rp "Số hoặc tên tài khoản cần đăng xuất: " i
      [ -n "$i" ] || continue
      ten=$(tk_so_hoac_ten "$i" "${ds[@]}") || { echo "[!] Không có tài khoản số / tên '$i'"; dung; continue; }
      cu=$TK
      cua_so_ket "$ten" || { dung; continue; }
      dat_tk "$ten"
      if tk_dang_nhap "$ten"; then
        echo "Máy tài khoản $(ten_tk "$ten") đang giữ (đăng xuất rồi vẫn tính hạn mức tới khi Colab thu hồi):"
        # Token hong cung phai xoa duoc: khong hoi ma dang nhap o day (KHONG_HOI), loi thi bo qua buoc tra may.
        if KHONG_HOI=1 COLAB_TO=60 colab sessions; then
          read -rp "Trả máy '$S' của tài khoản này trước? (co = trả, Enter = không): " x
          [ "$x" = co ] && { KHONG_HOI=1 COLAB_TO=60 colab stop -s "$S" || echo "[!] chưa trả được máy -- Colab tự thu hồi khi hết hạn mức"; }
        else
          echo "${M_VANG}[!] Token không dùng được -- bỏ qua bước trả máy (xoá vẫn làm được;${M_HET}"
          echo "${M_VANG}    máy của tài khoản này, nếu còn, tự mất khi Colab thu hồi).${M_HET}"
        fi
      fi
      read -rp "Đăng xuất $(ten_tk "$ten")$([ -n "$ten" ] && echo " và xoá khỏi danh sách")? Gõ 'co': " x
      if [ "$x" = co ]; then
        if [ -n "$ten" ]; then rm -rf "${TKG:?}/$ten"; [ "$cu" = "$ten" ] && cu=
        else rm -f "$HOME/.config/colab-cli/token.json" "$HOME/.config/colab-cli/token.json.bak" "$HOME/.config/colab-cli/sessions.json" "$HOME/.config/colab-cli/fz_email.txt"; fi
        echo "[đã đăng xuất] $(ten_tk "$ten")"
      fi
      dat_tk "$cu"; ghi_cua_so; dung ;;
    *)
      [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#ds[@]} ] || continue
      [ "${ds[$((x - 1))]}" = "$TK" ] && return
      hoi_trung "${ds[$((x - 1))]}" "$S" || continue
      tk_dang_nhap "$TK" && { tra_het_khi_doi "$TK" || continue; }
      dat_tk "${ds[$((x - 1))]}"; ghi_cua_so
      echo "[cửa sổ này dùng tài khoản $(ten_tk "$TK")]"
      if tk_dang_nhap "$TK"; then
        KHONG_HOI=1 COLAB_TO=60 colab sessions ||
          echo "${M_VANG}[!] Token không làm mới được -- đăng nhập lại: a -> x (xoá) -> n (thêm)${M_HET}"
      else
        echo "Chưa đăng nhập -- mở link dưới đây:"
        colab sessions
      fi
      dung; return ;;
    esac
  done
}

# Muc p: cac may cua tai khoan nay; chon may cho cua so nay, hoac dat ten cho may sap xin (m / c).
# Moi may mot ten; hai may cung ten thi `colab new` GHI DE phien cu (may cu thanh "?", keep-alive
# cua no tu dung -> Colab thu hoi) -- nen m / c tu choi ten dang la mot may con chay.
chon_may() {
  local ds i x ten hw ghi an=0
  mapfile -t ds < <(colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')
  clear
  echo "== Máy của tài khoản $(ten_tk "$TK") · cửa sổ này: '$S' =="
  local co=()
  for i in "${!ds[@]}"; do
    ten=${ds[$i]%%]*}; ten=${ten#[}
    [ "$ten" = "?" ] && { an=$((an + 1)); continue; }
    co+=("$ten")
    hw=$(sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' <<<"${ds[$i]}")
    ghi=""
    [ "$ten" = "$S" ] && ghi="<- cửa sổ này"
    [ -n "$(cua_so_khac "$TK" "$ten")" ] && ghi="${ghi:+$ghi, }đang mở ở cửa sổ khác"
    printf " %2d  %-20s %-5s %s\n" ${#co[@]} "$ten" "$hw" "$ghi"
  done
  [ ${#co[@]} -eq 0 ] && echo "  (chưa giữ máy nào có tên)"
  [ $an -gt 0 ] && echo "  (+ $an máy không tên '?': nhận lại ở mục t -> n <số>)"
  echo "---"
  echo " Số = cửa sổ này dùng máy đó · gõ TÊN MỚI (vd may2) = cửa sổ này sẽ xin máy tên đó (rồi m / c)"
  echo " Nhiều máy cùng lúc: mỗi cửa sổ Termux một tên -- mở thẳng: fz ${TK:+@$(ten_tk "$TK") }:<tên>"
  echo " Mỗi máy đang giữ đều tiêu hạn mức (h). Enter = về menu"
  read -rp "Chọn: " x || return
  [ -z "$x" ] && return
  if [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#co[@]} ]; then ten=${co[$((x - 1))]}
  else
    ten_may_hop_le "$x" || { echo "[!] Tên máy chỉ gồm chữ, số, _ và - (tối đa 20)"; dung; return; }
    ten=$x
  fi
  [ "$ten" = "$S" ] && return
  hoi_trung "$TK" "$ten" || return
  S=$ten; ghi_cua_so
  if printf '%s\n' "${co[@]}" | grep -qx -- "$ten"; then echo "[cửa sổ này dùng máy '$S']"
  else echo "[cửa sổ này dùng tên '$S' -- chưa có máy: m = xin T4, c = xin CPU]"; fi
  dung
}

# m / c: xin may ten $S. Ten dang la mot may CON CHAY -> tu choi (colab new se ghi de phien, may cu
# bi thu hoi). 0 = xin duoc.
# Chuyen "ghe lai" (tai khoan, han muc chup, trang thai vong lap, du lieu) giua dien thoai va may tinh: fz_chuyen.py
# (dung chung cv / fz). Xuat xong may nay bi KHOA (~/.fz_tk/.chuyen/da_giao.json): khong xin may, khong chay vong
# lap cho toi khi nhap goi chieu ve -- de khong bao gio co hai noi cung lai mot tai khoan.
da_giao() {
  [ -f "$TKG/.chuyen/da_giao.json" ] || return 1
  echo "${M_DO}[!] Máy này đã GIAO ghế lái sang máy khác (menu z): không xin máy, không chạy vòng lặp ở đây.${M_HET}"
  echo "    Lái lại ở máy này: nhập gói chiều về của máy kia (z -> n)."
  return 0
}
chuyen_may() {
  local x da rc goi=() f i
  if [ ! -f $HOME/fz_chuyen.py ]; then echo "[!] Thiếu $HOME/fz_chuyen.py -- chạy: bash ~/lay_ve.sh"; dung; return; fi
  echo "${M_DAM}== Chuyển ghế lái sang máy khác (điện thoại <-> máy tính) ==${M_HET}"
  python $HOME/fz_chuyen.py tinh_trang
  echo "--------------------------------------"
  echo " x    XUẤT: tài khoản + hạn mức + vòng lặp + dữ liệu -> một gói, rồi KHOÁ máy này"
  echo " n    NHẬP: nhận gói của máy kia (Download/chuyen_*.tar)"
  echo " Enter = về menu"
  read -rp "Chọn: " x || return
  case "$x" in
    x|X)
      echo "Dữ liệu mang theo (gói chiều về tự mang đúng phần đã nhận):"
      read -rp "  Enter = chỉ FairyZero · ca = cả CoVua và FairyZero: " da || return
      case "$da" in ca|CA) da=cv,fz ;; *) da=fz ;; esac
      echo "[đang đóng gói -- dữ liệu lớn có thể mất vài phút]"
      if python $HOME/fz_chuyen.py xuat --du-an "$da" --menu-pid $$; then
        echo "${M_VANG}Gói chứa token = mật khẩu tài khoản: chỉ chép giữa máy của bạn.${M_HET}"
        echo "Chép gói bằng cáp USB sang máy kia (máy tính: D:\\fz_chuyen\\ · điện thoại: thư mục Download), rồi"
        echo "ở máy kia: menu z -> n."
      fi
      dung ;;
    n|N)
      for f in "$HOME"/storage/downloads/chuyen_*_*.tar; do [ -f "$f" ] && goi+=("$f"); done
      [ ${#goi[@]} -eq 0 ] && { echo "[!] Không có gói nào trong Download (chuyen_*.tar)"; dung; return; }
      for i in "${!goi[@]}"; do printf "  %d   %s\n" $((i + 1)) "$(basename "${goi[$i]}")"; done
      read -rp "Số gói cần nhập: " i || return
      [[ "$i" =~ ^[0-9]+$ ]] && [ "$i" -ge 1 ] && [ "$i" -le ${#goi[@]} ] || return
      f=${goi[$((i - 1))]}
      python $HOME/fz_chuyen.py nhap "$f" --menu-pid $$; rc=$?
      if [ $rc = 3 ]; then
        read -rp "Cất ghế lái hiện có của máy này sang chỗ lưu rồi nhận gói? Gõ 'co' (Enter = thôi): " x || x=
        [ "$x" = co ] || { dung; return; }
        python $HOME/fz_chuyen.py nhap "$f" --menu-pid $$ --ep; rc=$?
      fi
      [ $rc = 0 ] || { dung; return; }
      read -rp "Xoá tệp gói vừa nhập ($(basename "$f"))? c = xoá, Enter = giữ: " x || x=
      [ "$x" = c ] && rm -f "$f" && echo "[đã xoá] $(basename "$f")"
      read -rp "Enter = thoát menu (mở lại để đọc tài khoản mới) " x || true
      exit 0 ;;
  esac
}

duoc_xin() {
  local rc
  da_giao && return 1
  [ -f ~/fz_nhan_may.py ] || return 0
  py_colab ~/fz_nhan_may.py con "$S" >/dev/null 2>&1; rc=$?
  [ $rc = 1 ] && return 0
  if [ $rc = 0 ]; then
    echo "[!] Tên '$S' đang là một máy CÒN CHẠY. Xin nữa thì Colab CLI ghi đè phiên và máy đó bị thu hồi."
    echo "    Máy thứ hai: p -> gõ tên mới (vd may2), rồi m / c. Đổi hẳn máy: t (trả) rồi m / c."
    return 1
  fi
  read -rp "[!] Không kiểm được máy '$S' còn chạy không (mạng?). Vẫn xin? Gõ 'co': " rc
  [ "$rc" = co ]
}

# Muc h: han muc mien phi con lai + so du, may dang giu, GPU duoc dung (~/fz_han_muc.py).
# May chu CHI tra han muc khi tai khoan dang giu may -> khong giu may thi in lan chup gan nhat va
# cho xin tam mot may CPU (~30 giay, gan nhu khong ton han muc) de doc han muc + gio nap lai.
han_muc() {
  local may rc x
  [ -f ~/fz_han_muc.py ] || { echo "[!] Thiếu ~/fz_han_muc.py -- chạy: bash ~/lay_ve.sh"; colab usage; return; }
  # Loai may cua phien $S, tu dong "... | Hardware: T4 | ..." cua colab status (CPU / T4 / ...).
  may=$(colab status -s "$S" 2>/dev/null | sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' | head -1)
  py_colab ~/fz_han_muc.py --may "$may"; rc=$?
  [ $rc = 3 ] || return
  echo
  read -rp "d = xin tạm máy CPU ~30 giây để đọc hạn mức + giờ nạp lại (rồi trả ngay) · Enter = thôi: " x
  [ "$x" = d ] || [ "$x" = D ] || return
  do_han_muc
}

# Xin tam may CPU ten rieng, doc (va chup) han muc, tra may ngay. Ctrl+C giua chung van tra may.
# $1 = im: chi chup (khong in bang han muc) -- dung sau khi xin T4 bi tu choi.
do_han_muc() {
  local ten="fzhm$$"
  echo "[xin tạm máy CPU '$ten'...]"
  if ! KHONG_HOI=1 COLAB_TO=120 colab new -s "$ten" >/dev/null 2>&1; then
    echo "[!] Không xin được cả máy CPU -- Colab đang từ chối tài khoản này (thử lại sau)."
    return 1
  fi
  trap 'colab stop -s "'"$ten"'" >/dev/null 2>&1' INT
  if [ "${1:-}" = im ]; then py_colab ~/fz_han_muc.py --may TAM --chup >/dev/null 2>&1
  else py_colab ~/fz_han_muc.py --may TAM; fi
  if colab stop -s "$ten" >/dev/null 2>&1; then echo "[đã trả máy tạm '$ten']"
  else echo "[!] Chưa trả được máy tạm '$ten' -- trả ở mục t"; fi
  bat_ctrl_c               # tra lai bat Ctrl+C cua menu (trap - INT thi Ctrl+C sau do giet ca menu)
}

# Chup han muc (neu dang giu may) cua tai khoan $1 ("" = chinh) -- im lang, toi da 20 giay.
chup_han_muc() {
  [ -f ~/fz_han_muc.py ] || return 1
  HOME=$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME") timeout "${2:-20}" python ~/fz_han_muc.py --chup >/dev/null 2>&1
}
# Tai khoan $1 ("" = chinh) co phien may trong sessions.json cuc bo khong? Khong hoi mang. Han muc chi doc duoc
# khi tai khoan DANG GIU may, nen tai khoan khong co phien thi chup han muc la phi (mo python + doi mang) -- bo qua.
tk_co_phien() {
  local f; f="$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME")/.config/colab-cli/sessions.json"
  [ -s "$f" ] && grep -q '"endpoint"' "$f" 2>/dev/null
}
# Mot dong tu lan chup gan nhat cua tai khoan $1, khong hoi mang.
dong_han_muc() {
  [ -f ~/fz_han_muc.py ] || return
  HOME=$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME") python ~/fz_han_muc.py --dong 2>/dev/null
}
# Vai dong ngan (<= ~38 ky tu, vua man hinh dien thoai), co mau: han muc lan chup gan nhat cua $1.
khoi_han_muc() {
  [ -f ~/fz_han_muc.py ] || return
  HOME=$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME") FZ_MAU=$([ -n "$M_HET" ] && echo 1 || echo 0) \
    python ~/fz_han_muc.py --khoi 2>/dev/null
}

# m / c: xin may $1 (T4, rong = CPU) ten $S. Loi thi in gon (khong in traceback cua CLI); T4 bi tu
# choi (503 Service Unavailable = thuong la HET han muc GPU mien phi) -> ghi nhan, chi cach xem gio
# nap lai va doi tai khoan.
# Endpoint cac may tai khoan dang giu (moi dong mot endpoint).
ds_ep_may() {
  local x
  KHONG_HOI=1 COLAB_TO=60 colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]' |
    while IFS= read -r x; do x=${x#*] }; echo "${x%% *}"; done
}
# Quet MUON (chay nen): may chu co the cap may cham hon ca khoang cho cua xin_may (2026-11-24: nguoi dung mo fz thay tai khoan van con mot T4). Sau
# FZ_XIN_CHO2 giay (mac dinh 100) tra cac phien KHONG TEN "[?]" MOI xuat hien (khong co trong danh sach endpoint $1 luc truoc khi xin) CUA TAI KHOAN NAY
# (TKH da co trong ban sao tien trinh con) -- khong dung toi may CO TEN (may nguoi dung tu xin bang m, may cua vong lap). Ghi vao nhat ky vong lap.
#
# MAY MO COI -- ba lop (2026-11-25; cac lan truoc chi co lop 1, va chi quet MOT lan sau 100 giay):
#  1. xin_may tra may moi xuat hien ngay sau khi lenh xin loi / het gio (xem xin_may).
#  2. GHI NHO BEN: moi lan xin may that bai ghi $TKG/.tu_dong/xin_hong_<tai khoan> = dong 1 gio (epoch), cac dong sau = endpoint cac may
#     tai khoan dang giu luc xin. Tep nay song sot khi cua so chet / bi dung (quet nen o lop 1 thi khong), nen ve sau con quet duoc: quet_mo_coi
#     (moi luot xin may, moi vong cua vong lap, quet nen nhieu moc) tra moi phien KHONG TEN "[?]" khong co trong danh sach luc xin,
#     cho den het FZ_MO_COI_TTL (mac dinh 1800 giay) roi xoa ghi nho.
#  3. KHOA NGOAI: may khac (WSL: chay_t4_thu.py) dat cho truoc bang tep $TKG/.tu_dong/khoa_ngoai_<tai khoan> (dong 1 = epoch); con han
#     FZ_KHOA_NGOAI_TTL (mac dinh 7200 giay) thi vong lap KHONG xin va KHONG quet tai khoan do (neu quet se tra nham may cua ben kia).
xin_hong_tep() { echo "$TKG/.tu_dong/xin_hong_$1"; }
khoa_ngoai_con_han() {          # $1 = ten tai khoan; 0 neu co khoa ngoai con han
  local f t0
  f="$TKG/.tu_dong/khoa_ngoai_$1"; [ -f "$f" ] || return 1
  t0=$(head -1 "$f" 2>/dev/null); [[ "$t0" =~ ^[0-9]+$ ]] || return 1
  [ $(( $(date +%s) - t0 )) -lt "${FZ_KHOA_NGOAI_TTL:-7200}" ]
}
ghi_xin_hong() {                # $1 = cac endpoint luc xin (moi dong mot)
  local f; f=$(xin_hong_tep "$(ten_tk "$TK")"); mkdir -p "$TKG/.tu_dong" 2>/dev/null
  { date +%s; [ -n "$1" ] && echo "$1"; true; } > "$f.tam" 2>/dev/null && mv -f "$f.tam" "$f"
}
# Xin duoc may (o tai khoan co ghi nho xin hong chua het han): KHONG xoa ghi nho (may cap muon cua lan xin hong truoc co the con toi), chi ghi them
# cac endpoint dang giu luc nay vao danh sach "khong phai mo coi" (giu nguyen gio ghi).
nho_may_hien_co() {
  local f t0 truoc
  f=$(xin_hong_tep "$(ten_tk "$TK")"); [ -f "$f" ] || return 0
  t0=$(head -1 "$f"); truoc=$({ tail -n +2 "$f"; ds_ep_may; } | sort -u | grep .)
  { echo "$t0"; [ -n "$truoc" ] && echo "$truoc"; true; } > "$f.tam" 2>/dev/null && mv -f "$f.tam" "$f"
}
# Tai khoan hien tai ($TK): co ghi nho xin hong con han -> tra moi phien "[?]" khong co trong danh sach luc xin (khong dung toi may CO TEN:
# may nguoi dung tu xin bang m, may cua vong lap). Ghi nhat ky vong lap. Luon tra 0.
quet_mo_coi() {
  local ten f t0 l truoc x ep
  ten=$(ten_tk "$TK"); f=$(xin_hong_tep "$ten"); [ -f "$f" ] || return 0
  khoa_ngoai_con_han "$ten" && return 0
  # Dang co lan xin may o tai khoan nay (cua so nay hoac cua so khac): may MOI xuat hien luc nay co the la may cua chinh lan xin do -> khong dung toi.
  l=$(cat "$TKG/.tu_dong/xin_dang_$ten" 2>/dev/null)
  [[ "$l" =~ ^[0-9]+$ ]] && [ $(( $(date +%s) - l )) -lt "${FZ_XIN_DANG_TTL:-400}" ] && return 0
  t0=$(head -1 "$f" 2>/dev/null); truoc=$(tail -n +2 "$f" 2>/dev/null)
  [[ "$t0" =~ ^[0-9]+$ ]] || { rm -f "$f" "$f.quet"; return 0; }
  # Khong hoi may chu qua day (nhieu cua so cung quet): cach nhau it nhat FZ_MO_COI_GAP giay (mac dinh 20).
  l=$(cat "$f.quet" 2>/dev/null)
  [[ "$l" =~ ^[0-9]+$ ]] && [ $(( $(date +%s) - l )) -lt "${FZ_MO_COI_GAP:-20}" ] && return 0
  date +%s > "$f.quet"
  truoc=$truoc$'\n'$(cat "$TKH"/.config/colab-cli/fz_may_*.txt 2>/dev/null)     # may CUA VONG LAP (da ghi endpoint) khong bao gio la mo coi
  while IFS= read -r x; do
    ep=${x#*] }; ep=${ep%% *}
    [ -n "$ep" ] && ! grep -qxF "$ep" <<<"$truoc" || continue
    printf '%s %s %s\n' "$$" "$(date '+%d/%m %H:%M:%S')" "[!] máy chủ cấp T4 $ep muộn (sau khi ta bỏ yêu cầu) -> trả máy đó (tài khoản $ten)" >> "$TKG/.tu_dong/nhat_ky.txt" 2>/dev/null
    tra_mot "$x"
  done < <(KHONG_HOI=1 COLAB_TO=60 colab sessions 2>/dev/null | grep '^\[?\]')
  [ $(( $(date +%s) - t0 )) -gt "${FZ_MO_COI_TTL:-1800}" ] && rm -f "$f" "$f.quet"
  return 0
}
# Moi tai khoan co ghi nho xin hong (chay trong tien trinh con: khong doi TK / HOME cua cua so dang chay).
quet_mo_coi_tat_ca() {
  local f ten tk
  for f in "$TKG"/.tu_dong/xin_hong_*; do
    [ -f "$f" ] || continue
    case "$f" in *.tam|*.quet) continue ;; esac
    ten=${f##*/xin_hong_}
    tk=$(tim_tk "$ten") || continue
    ( dat_tk "$tk"; quet_mo_coi ) >/dev/null 2>&1
  done
  return 0
}
# Quet nen nhieu moc (cach nhau FZ_XIN_CHO2 = 100 giay: 100, 200, 300 giay sau khi bo yeu cau); het ghi nho thi thoi. Moc xa hon do (den 30 phut)
# do quet_mo_coi_tat_ca lo (moi luot xin may va moi vong cua vong lap), ke ca khi cua so nay da chet.
xin_quet_muon() {
  local d=${FZ_XIN_CHO2:-100} m
  (
    for m in 1 2 3; do
      sleep "$d"
      [ -f "$(xin_hong_tep "$(ten_tk "$TK")")" ] || break
      quet_mo_coi
    done
  ) >/dev/null 2>&1 &
}
xin_may() {         # vo boc: danh dau "dang xin" de quet_mo_coi (cua so khac) khong tra nham may cua chinh lan xin nay
  local rc f
  f="$TKG/.tu_dong/xin_dang_$(ten_tk "$TK")"; mkdir -p "$TKG/.tu_dong" 2>/dev/null; date +%s > "$f" 2>/dev/null
  xin_may_that "$@"; rc=$?
  rm -f "$f"
  return $rc
}
xin_may_that() {
  local out rc loi truoc x ep
  # May tai khoan dang giu TRUOC khi xin: lenh xin bao loi ma co may moi -> may do la cua lan xin nay (xem duoi).
  truoc=$(ds_ep_may)
  # KHONG_HOI: dau ra bi bat o day, loi nhac dang nhap khong ai thay (cua so dung hinh) -> khong hoi.
  # COLAB_TO: xin may khong lau qua 3 phut (treo thi bo, vong lap thu tai khoan khac).
  out=$(KHONG_HOI=1 COLAB_TO=${FZ_XIN_TO:-180} colab new -s "$S" ${1:+--gpu "$1"} 2>&1); rc=$?
  grep '^\[colab\]' <<<"$out"
  if [ $rc = 0 ] && colab status -s "$S" 2>/dev/null; then
    nho_may_hien_co
    kiem_may >/dev/null
    [ -f ~/fz_han_muc.py ] && py_colab ~/fz_han_muc.py --het-xoa     # T4 vua duoc cap: xoa dau 'bi tu choi' cu (h khong con in HET)
    chup_han_muc "$TK" &          # dang giu may -> may chu tra han muc: chup nen
    return 0
  fi
  # Lenh xin bao loi (hay gap: treo qua 3 phut) nhung may chu CO THE da cap may (13/11: ba tai khoan bao do ma van
  # giu T4, nguoi dung phai tu dang nhap tung tai khoan de tra). Phien da ghi va dung duoc -> dung luon may do; con
  # lai: tra moi may moi xuat hien (khong dong den may co tu truoc), khong de may mo coi tieu han muc.
  if [ $rc != 0 ] && KHONG_HOI=1 COLAB_TO=60 colab status -s "$S" >/dev/null 2>&1; then
    echo "${M_VANG}[!] Lệnh xin báo lỗi nhưng máy đã được cấp và dùng được -> dùng máy này${M_HET}"
    nho_may_hien_co
    kiem_may >/dev/null
    [ -f ~/fz_han_muc.py ] && py_colab ~/fz_han_muc.py --het-xoa
    chup_han_muc "$TK" &
    return 0
  fi
  # Het gio (rc 124): lenh xin bi GIET giua luc may chu con dang xu ly yeu cau -> may chu co the cap may SAU khi ta da bo di (2026-11-24:
  # tranlongn28 giu mot T4 "[?]" khong ai biet, may khong bi trach ten). Doi mot chut roi quet lai de tra no, khong de no an han muc.
  # GHI NHO truoc moi viec khac (cua so co the bi dung / chet trong luc cho): moi may MOI xuat hien o tai khoan nay sau day deu la cua lan xin nay.
  # (Chi khi ket qua MO HO: het gio, hoac loi la. Bi tu choi ro rang -- het han muc, bi cam, mat mang -- thi may chu khong cap muon, khong can quet.)
  if [ $rc = 124 ] || ! grep -q 'Service Unavailable\|precondition failed\|Backend rejected accelerator\|Forbidden\|Unauthorized\|Too Many Requests\|FZ_CAN_DANG_NHAP\|Name or service not known\|Max retries exceeded' <<<"$out"; then
    ghi_xin_hong "$truoc"
  fi
  if [ $rc = 124 ]; then
    echo "${M_VANG}[!] Xin máy quá giờ -- chờ ${FZ_XIN_CHO:-30} giây xem máy chủ có cấp muộn không (nếu có thì trả ngay)${M_HET}"
    sleep "${FZ_XIN_CHO:-30}"
    xin_quet_muon
  fi
  while IFS= read -r x; do
    ep=${x#*] }; ep=${ep%% *}
    [ -n "$ep" ] && ! grep -qxF "$ep" <<<"$truoc" || continue
    echo "${M_VANG}[!] Lệnh xin báo lỗi nhưng máy chủ đã cấp máy $ep -> trả máy đó${M_HET}"
    tra_mot "$x"
  done < <(KHONG_HOI=1 COLAB_TO=60 colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')
  if grep -q FZ_CAN_DANG_NHAP <<<"$out"; then
    echo "${M_DO}[!] Tài khoản $(ten_tk "$TK"): Colab CLI đòi đăng nhập lại${M_HET}"
    [ -f ~/fz_colab.py ] && py_colab ~/fz_colab.py --token 2>&1 | sed 's/^/    /'
    echo "    FZ_TOKEN=mang -> chỉ là mạng chập chờn, thử lại sau"
    echo "    FZ_TOKEN=hong / thieu -> đăng nhập lại: a -> x (xoá) -> n (thêm lại)"
    return 1
  fi
  [ $rc = 124 ] && { echo "${M_DO}[!] Xin máy treo quá 3 phút -- bỏ (thử lại sau)${M_HET}"; return 1; }
  loi=$(grep -o 'Service Unavailable\|Too Many Requests\|Forbidden\|Unauthorized\|precondition failed\|Backend rejected accelerator\|Max retries exceeded\|Name or service not known' <<<"$out" | head -1)
  echo "${M_DO}[!] Không xin được máy ${1:-CPU}${M_HET}"
  [ -n "$loi" ] && echo "    máy chủ trả: $loi"
  case "$loi" in
  "Service Unavailable"|"precondition failed"|"Backend rejected accelerator")
    if [ -n "$1" ]; then
      [ -f ~/fz_han_muc.py ] && py_colab ~/fz_han_muc.py --het
      echo "    Thường là ${M_DAM}$(ten_tk "$TK")${M_HET} đã ${M_DO}HẾT${M_HET} hạn mức"
      echo "    GPU miễn phí (hoặc Colab tạm hết $1)."
      # Doc han muc + gio nap lai bang may CPU tam (tra ngay): tai khoan hien vang kem gio nap lai
      # thay vi HET khong ro gio. Khong xin duoc ca CPU thi giu nhan HET.
      [ -f ~/fz_han_muc.py ] && { echo -n "    "; do_han_muc im; }
      echo "    Hạn mức:"
      khoi_han_muc "$TK" | sed 's/^   /      /'
      echo "    ${M_DAM}a${M_HET} = đổi tài khoản"
    fi ;;
  "Max retries exceeded"|"Name or service not known") echo "    Mất mạng? Kiểm tra kết nối rồi thử lại." ;;
  "") grep -v '^[│╭╰]' <<<"$out" | grep -v '^\[colab\]' | tail -3 ;;
  esac
  return 1
}

# Kich thuoc de doc (1.2M, 340K).
kich_thuoc() { numfmt --to=iec --suffix=B "$1" 2>/dev/null || echo "${1}B"; }

# Ten chua co trong Download/FairyZero cho tep $1, kieu Windows Explorer ("Giu ca hai"):
# gen0.onnx -> "gen0 (2).onnx" -> "gen0 (3).onnx" ...; khong duoi / tep an: "ten (2)".
ten_trong() {
  local ten=$1 goc duoi n=2
  [ -e "$TAI/$ten" ] || { echo "$ten"; return; }
  if [[ "$ten" == [!.]*.* ]]; then goc=${ten%.*}; duoi=.${ten##*.}; else goc=$ten; duoi=; fi
  while [ -e "$TAI/$goc ($n)$duoi" ]; do n=$((n + 1)); done
  echo "$goc ($n)$duoi"
}

# Ten tich luy cua goi van doi $1: so N lon nhat trong ten games_gen$1_<N>.zip o Download/FairyZero
# (= tong so van doi do da tai ve, qua moi may / moi lan chay). Chua co goi nao -> 0.
tong_tich_luy() {
  local f n m=0
  for f in "$TAI"/games_gen"$1"_*.zip; do
    n=${f##*_}; n=${n%.zip}
    [[ "$n" =~ ^[0-9]+$ ]] && [ $((10#$n)) -gt $m ] && m=$((10#$n))
  done
  echo $m
}
# So van (tep .xz/.gz/.bin) trong zip $1.
dem_van() {
  python - "$1" <<'EOF'
import sys, zipfile
print(sum(n.endswith((".xz", ".gz", ".bin")) for n in zipfile.ZipFile(sys.argv[1]).namelist()))
EOF
}

# Tai tep Colab $1 ve Download/FairyZero. Truyen qua ssh (cat, khong base64, khong giu ca tep
# trong RAM -- hop zip lon); ssh loi thi dung colab download. Tai vao tep tam an, kiem du kich
# thuoc, roi moi dat ten: tep dich luon la ban day du; trung ten -> ten_trong. Chon ten + mv
# nam trong khoa (mkdir la nguyen tu) nen hai cua so tai cung ten cung luc khong de len nhau.
# $2 = van: $1 la goi van /content/games_gen<G>.zip (o 06) -> dat TEN TICH LUY games_gen<G>_<N>.zip,
# N = tong_tich_luy + so van trong goi (tinh trong khoa: hai cua so tai cung luc lay hai so khac nhau).
# TAI_VE_MOC (ten ham, tuy chon) chay NGAY sau khi dat ten, van trong khoa.
tai_ve() {
  local nguon=$1 kieu=${2:-} ten kt tam dich i q g n=
  ten=${nguon##*/}
  q=$(printf %q "$nguon")
  mkdir -p "$TAI"
  tam=$TAI/.dang_tai_${BASHPID}_${RANDOM}_$ten
  kt=$(ssh_colab "stat -c %s $q" 2>/dev/null)
  if [[ "$kt" =~ ^[0-9]+$ ]]; then
    for i in 1 2 3; do
      echo "Tải về: $nguon ($(kich_thuoc "$kt")) ..."
      if command -v pv >/dev/null; then ssh_colab "cat $q" | pv -s "$kt" > "$tam"
      else ssh_colab "cat $q" > "$tam"; fi
      [ "$(stat -c %s "$tam" 2>/dev/null)" = "$kt" ] && break
      rm -f "$tam"
      if [ $i = 3 ]; then echo "[!] Tải dở / lỗi: $nguon (không lưu gì)"; return 1; fi
      echo "[!] Tải dở (mất kết nối?) -- thử lại lần $((i + 1))/3 sau 5 giây... (Ctrl+C = thôi)"
      sleep 5 || return 1
    done
  else
    echo "Tải về: $nguon (qua colab download) ..."
    colab download -s "$S" "$nguon" "$tam" >/dev/null 2>&1 && [ -f "$tam" ] ||
      { rm -f "$tam"; echo "[!] Không tải được: $nguon (không có trên Colab?)"; return 1; }
  fi
  if [ "$kieu" = van ]; then
    g=${ten#games_gen}; g=${g%.zip}
    n=$(dem_van "$tam" 2>/dev/null)
    [[ "$g" =~ ^[0-9]+$ ]] && so_nguyen "$n" || { echo "[!] Không đếm được số ván trong $ten -- lưu tên thường"; kieu=; }
  fi
  for i in $(seq 50); do mkdir "$TAI/.khoa_dat_ten" 2>/dev/null && break; sleep 0.2; done
  if [ "$kieu" = van ]; then dich=$(ten_trong "games_gen${g}_$(( $(tong_tich_luy "$g") + n )).zip")
  else dich=$(ten_trong "$ten"); fi
  mv "$tam" "$TAI/$dich"
  [ -n "${TAI_VE_MOC:-}" ] && "$TAI_VE_MOC"
  rmdir "$TAI/.khoa_dat_ten" 2>/dev/null
  if [ "$kieu" = van ]; then echo "[xong] Download/FairyZero/$dich  ($n ván · tổng tích luỹ đời $g: $(tong_tich_luy "$g"))"
  elif [ "$dich" = "$ten" ]; then echo "[xong] Download/FairyZero/$dich"
  else echo "[xong] Download/FairyZero/$dich  (đã có '$ten' -> lưu tên mới, không ghi đè)"; fi
  # Bao cho Android: tep hien ngay trong Files / trinh chon tep.
  command -v termux-media-scan >/dev/null && termux-media-scan "$TAI/$dich" >/dev/null 2>&1
  return 0
}

# Tai tep dien thoai $1 len Colab $2 (mac dinh /content/<ten>). Qua ssh (cat): colab upload gui CA
# tep base64 trong MOT yeu cau HTTP -> tep lon (~100 MB) bi proxy Colab cat ngang (SSL
# UNEXPECTED_EOF). Ghi tep tam .dang_tai, du kich thuoc moi doi ten; dut giua chung -> thu lai 3 lan.
tai_len() {
  local nguon=$1 dich=${2:-/content/${1##*/}} kt q i
  kt=$(stat -c %s "$nguon" 2>/dev/null) || { echo "[!] Không đọc được $nguon"; return 1; }
  q=$(printf %q "$dich")
  for i in 1 2 3; do
    echo "Tải lên: ${nguon##*/} ($(kich_thuoc "$kt"))  ->  $dich"
    NGAT=0
    if command -v pv >/dev/null; then pv "$nguon"; else cat "$nguon"; fi |
      ssh_colab "mkdir -p \"\$(dirname $q)\" && cat > $q.dang_tai && [ \"\$(stat -c %s $q.dang_tai)\" = $kt ] && mv $q.dang_tai $q"
    [ "${PIPESTATUS[1]}" = 0 ] && { echo "[xong] $dich"; return 0; }
    ssh_colab "rm -f $q.dang_tai" 2>/dev/null
    [ $NGAT = 1 ] && { echo "[huỷ tải lên]"; return 1; }
    [ $i = 3 ] && break
    echo "[!] Tải lên dở (mất kết nối?) -- thử lại lần $((i + 1))/3 sau 5 giây... (Ctrl+C = thôi)"
    sleep 5 || return 1
  done
  echo "[!] Tải lên lỗi: $dich"
  return 1
}

# Sau khi o $1 chay nen xong: tai ve moi tep o do yeu cau bang dong "FZ_TAI_VE=<duong dan>"
# trong log (vd o 06 -> zip van). Nho vay "04 06" = sinh du lieu, gom zip, tai ve dien thoai.
# Moi lan chay o chi tai mot lan: tai xong ghi dong dau log (co gio bat dau) vao <o>.da_tai;
# xem lai bang `l` thi khong tai lai, nhung lan chay truoc chua tai (Ctrl+C, loi ssh) thi tai bu.
tai_theo_o() {
  local ra ds f dau da loi=0 tep err i=1
  TAI_DOC_LOI=0                     # 1 = KHONG doc duoc log o (ssh loi / 429): khac voi "o khong ra tep" -- vong lap lien tuc dung de khong huan luyen lai oan
  TAI_DOC_CHO=0                     # 1 = da phai cho vi 429 (lan doc log nay khong dai dien ve thoi gian)
  # Chi hoi Colab khi o tren dien thoai co FZ_TAI_VE (khoi mot lan ssh cho moi o khac).
  tep=$(ls "$D/$1"_*.py 2>/dev/null | head -1)
  if [ -z "$tep" ] || ! doc "$tep" | grep -q FZ_TAI_VE; then
    if [ "$1" = 06 ]; then
      echo; echo "[!] Ô 06 trên điện thoại là bản CŨ (không tự tải zip). Cập nhật: bash ~/lay_ve.sh 06"
      echo "    Zip vẫn nằm trên Colab -- tải tay: fz -> d"
    fi
    return 0
  fi
  # Colab chi cho MOT phien ssh moi may va tra phien cu CHAM mot luc: ngay sau khi theo doi log o (ssh vua dong) lenh nay hay bi tu choi 429. Truoc day
  # bo ngay -> vong lap lien tuc tuong "huan luyen chua ra mang" va huan luyen LAI tu dau (2026-11-24 17:23: mang gen65 da xong, mat 11 phut). Nay cho
  # gian dan (FZ_CHO_429 giay x lan, toi 5 lan) roi doc lai.
  err=$(mktemp)
  while :; do
    ra=$(ssh_colab "printf '%s\n' \"\$(head -1 $LOGD/$1.log 2>/dev/null)\" \"\$(cat $LOGD/$1.da_tai 2>/dev/null)\"; sed -n 's/^FZ_TAI_VE=//p' $LOGD/$1.log 2>/dev/null" 2>"$err") && break
    if [ $i -le 5 ] && grep -q -E 'Already-active SSH session|HTTP 429' "$err"; then
      echo "[!] Colab từ chối ssh mới (429: phiên ssh trước chưa được giải phóng) -- chờ $((i * ${FZ_CHO_429:-10})) giây rồi đọc lại log ô $1 (lần $i/5)"
      TAI_DOC_CHO=1
      sleep $((i * ${FZ_CHO_429:-10})) || { rm -f "$err"; TAI_DOC_LOI=1; return 1; }
      i=$((i + 1)); continue
    fi
    cat "$err" >&2; rm -f "$err"; TAI_DOC_LOI=1
    echo "[!] Không đọc được log ô $1 qua ssh -- không tải về được. Thử lại: fz -> l"; return 1
  done
  rm -f "$err"
  mapfile -t ds <<<"$ra"
  dau=${ds[0]:-}; da=${ds[1]:-}; ds=("${ds[@]:2}")   # $(..) bo dong trong cuoi -> co the thieu
  [ -z "${ds[*]}" ] && ds=()
  if [ ${#ds[@]} -eq 0 ]; then
    echo; echo "[!] Ô $1 không yêu cầu tải gì (không có dòng FZ_TAI_VE trong log -- ô lỗi?)."
    return 0
  fi
  if [ -n "$dau" ] && [ "$da" = "$dau" ]; then
    echo; echo "(ô $1 lần chạy này đã tải về rồi -- tải lại: fz -> d)"; return 0
  fi
  echo
  echo "== Ô $1 yêu cầu tải về điện thoại: ${#ds[@]} tệp =="
  for f in "${ds[@]}"; do
    if [[ "${f##*/}" =~ ^games_gen[0-9]+\.zip$ ]]; then
      # Goi van cua o 06: ten tich luy, roi cat cac van da tai khoi thu muc van tren Colab.
      if tai_ve "$f" van; then cat_van_da_tai "$f"; else loi=1; fi
    else
      tai_ve "$f" || loi=1
    fi
  done
  if [ $loi = 0 ]; then
    ssh_colab "cat > $LOGD/$1.da_tai" <<<"$dau"
    echo "Tệp ở: bộ nhớ trong -> Download -> FairyZero (Files / MT Manager: /sdcard/Download/FairyZero)"
  fi
}

# Goi van $1 (/content/games_gen<G>.zip) vua tai ve dien thoai: chuyen DUNG cac van trong goi ra
# khoi thu muc van (sang /content/da_tai/<gio>/...) -- o 06 lan sau (vd chay lai 04 06 tren cung
# may) chi gom van MOI, khong dem trung vao tong tich luy. Khong xoa: van con tren may neu can.
cat_van_da_tai() {
  local out
  out=$(ssh_colab "python3 - $(printf %q "$1")" <<'EOF' 2>/dev/null
import os, sys, time, zipfile
z = sys.argv[1]
goc = os.path.dirname(z)
dich = os.path.join(goc, "da_tai", time.strftime("%Y%m%d_%H%M%S"))
n = 0
for m in zipfile.ZipFile(z).namelist():
    f = os.path.join(goc, m)
    if m.endswith((".xz", ".gz", ".bin")) and os.path.isfile(f):
        os.makedirs(os.path.dirname(os.path.join(dich, m)), exist_ok=True)
        os.replace(f, os.path.join(dich, m))
        n += 1
print(f"FZ_DA_CAT={n} {dich}")
EOF
)
  if grep -q '^FZ_DA_CAT=' <<<"$out"; then
    echo "[Colab] $(sed -n 's/^FZ_DA_CAT=\([0-9]*\) \(.*\)/\1 ván đã tải chuyển sang \2 (06 lần sau không gom lại)/p' <<<"$out")"
  else
    echo "[!] Chưa chuyển được các ván đã tải trên Colab -- chạy lại 06 trên máy này sẽ gom lại cả chúng (đếm trùng)."
  fi
}

# Muc d: duyet thu muc tren may Colab (liet ke qua ssh), chon so de vao thu muc / tai tep ve
# Download/FairyZero (colab download).
duyet_colab() {
  local dir=/content x i loai kt ten muc
  while true; do
    clear
    echo "== Tệp trên Colab: $dir =="
    echo "   (đang đọc thư mục...)"
    mapfile -t muc < <(ssh_colab "cd $(printf %q "$dir") 2>/dev/null && find . -mindepth 1 -maxdepth 1 -printf '%y\t%s\t%f\n' | LC_ALL=C sort -t\$'\t' -k1,1 -k3,3")
    clear
    echo "== Tệp trên Colab: $dir =="
    echo "  0   .. (thư mục cha)"
    for i in "${!muc[@]}"; do
      IFS=$'\t' read -r loai kt ten <<<"${muc[$i]}"
      if [ "$loai" = d ]; then printf " %2d   [%s/]\n" $((i + 1)) "$ten"
      else printf " %2d   %s  (%s)\n" $((i + 1)) "$ten" "$(kich_thuoc "$kt")"; fi
    done
    [ ${#muc[@]} -eq 0 ] && echo "      (trống, hoặc không đọc được)"
    echo "---"
    echo " Số = vào thư mục / tải tệp về · /đường/dẫn = nhảy tới · q = về menu"
    read -rp "Chọn: " x || return
    case "$x" in
      q|Q|"") return ;;
      /*) dir=$x ;;
      0) [ "$dir" != / ] && dir=$(dirname "$dir") ;;
      *)
        [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -le ${#muc[@]} ] || continue
        IFS=$'\t' read -r loai kt ten <<<"${muc[$((x - 1))]}"
        if [ "$loai" = d ]; then
          dir=${dir%/}/$ten
        else
          tai_ve "${dir%/}/$ten"
          dung
        fi ;;
    esac
  done
}

# Muc u: tai tep tu dien thoai len /content. Duyet thang thu muc tren dien thoai (find, nhu MT
# Manager -- thay moi tep, giu ten), bat dau o Download/FairyZero; hoac c = trinh chon tep cua
# Android (termux-storage-get: chi tra noi dung, khong tra ten -> phai hoi ten).
duyet_dt() {
  local dir=$TAI x loai kt ten muc an=1 loc
  while true; do
    # an=1: giau ten bat dau bang dau cham (.thumbnails, .nomedia ...); phim "." bat/tat.
    loc=(); [ $an = 1 ] && loc=(-not -name '.*')
    mapfile -t muc < <(cd "$dir" 2>/dev/null && find -L . -mindepth 1 -maxdepth 1 "${loc[@]}" \
                         -printf '%y\t%s\t%f\n' 2>/dev/null | LC_ALL=C sort -t$'\t' -k1,1 -k3,3)
    clear
    echo "== Tải lên Colab (/content) · điện thoại: ${dir/#$HOME/\~} =="
    echo "  0   .. (thư mục cha)"
    for i in "${!muc[@]}"; do
      IFS=$'\t' read -r loai kt ten <<<"${muc[$i]}"
      if [ "$loai" = d ]; then printf " %2d   [%s/]\n" $((i + 1)) "$ten"
      else printf " %2d   %s  (%s)\n" $((i + 1)) "$ten" "$(kich_thuoc "$kt")"; fi
    done
    [ ${#muc[@]} -eq 0 ] && echo "      (trống, hoặc không đọc được)"
    echo "---"
    echo " Số = vào thư mục / tải tệp lên · 0 = lên · . = $([ $an = 1 ] && echo hiện || echo ẩn) tệp ẩn · c = trình chọn tệp Android · q = về menu"
    echo " (~/storage/shared = bộ nhớ trong. Thiếu tệp so với MT Manager: cấp cho Termux quyền"
    echo "  \"Quản lý tất cả các tệp\" -- xem HUONG_DAN_TERMUX.md mục 13)"
    read -rp "Chọn: " x || return
    case "$x" in
      q|Q|"") return ;;
      c|C) chon_android; dung ;;
      .) an=$((1 - an)) ;;
      0) dir=$(dirname "$dir") ;;
      *)
        [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#muc[@]} ] || continue
        IFS=$'\t' read -r loai kt ten <<<"${muc[$((x - 1))]}"
        if [ "$loai" = d ]; then
          dir=${dir%/}/$ten
        else
          tai_len "${dir%/}/$ten"
          dung
        fi ;;
    esac
  done
}

chon_android() {
  local tam ten i
  if ! command -v termux-storage-get >/dev/null; then
    echo "[!] Cần app Termux:API (cùng nguồn cài với Termux: F-Droid/GitHub) và: pkg install termux-api"
    return
  fi
  tam=$TAI/.dang_chon_$$
  rm -f "$tam"
  # Trinh chon tep cua Android (Files by Google) doc danh muc tep cua Android (MediaStore);
  # tep Termux tu ghi ra co the chua co trong do -> an. Bao cho Android truoc.
  command -v termux-media-scan >/dev/null && termux-media-scan -r "$HOME/storage/downloads" >/dev/null 2>&1
  echo "Chọn tệp trong cửa sổ vừa mở... (không thấy tệp: ☰ -> bộ nhớ trong để duyệt thẳng thư mục)"
  termux-storage-get "$tam"
  for i in $(seq 120); do [ -s "$tam" ] && break; sleep 1; done   # cho toi 2 phut
  [ -s "$tam" ] || { echo "[!] Không nhận được tệp (huỷ chọn, hoặc tệp rỗng)"; rm -f "$tam"; return; }
  sleep 1   # cho ghi xong
  echo "Đã nhận tệp ($(kich_thuoc "$(stat -c %s "$tam")")). termux-storage-get không trả về tên gốc."
  read -rp "Tên tệp trên Colab (vd gen1.onnx): " ten
  [ -n "$ten" ] && tai_len "$tam" "/content/$ten"
  rm -f "$tam"
}

# Muc t: liet ke MOI may dang giu tren tai khoan (colab sessions), chon may de tra. May co ten
# -> colab stop -s <ten>; may "?" (khong co ten tren dien thoai nay: tao tu web / thiet bi khac)
# -> goi thang client.unassign(endpoint) -- dung ham colab stop goi ben trong.
tra_may() {
  local ds dong i x chon ten ep hw
  while true; do
    mapfile -t ds < <(colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')
    clear
    echo "== Trả máy (tài khoản $(ten_tk "$TK")) =="
    if [ ${#ds[@]} -eq 0 ]; then echo "  (không giữ máy nào)"; return; fi
    for i in "${!ds[@]}"; do
      dong=${ds[$i]}
      ten=${dong%%]*}; ten=${ten#[}
      ep=${dong#*] }; ep=${ep%% *}
      hw=$(sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' <<<"$dong")
      if [ "$ten" = "?" ]; then printf " %2d   %-4s  %-5s %s   (không có tên ở máy này)\n" $((i + 1)) "?" "$hw" "$ep"
      else printf " %2d   %-4s  %-5s %s\n" $((i + 1)) "$ten" "$hw" "$ep"; fi
    done
    echo "---"
    echo " Số (nhiều số cách nhau) = trả các máy đó · a = trả TẤT CẢ · Enter = về menu"
    echo " n <số> = NHẬN LẠI máy '?' làm phiên '$S' (máy vẫn chạy nhưng mất tên -- vd CLI xoá phiên khi kernel chết)"
    read -rp "Chọn: " -a chon || return
    [ ${#chon[@]} -eq 0 ] && return
    if [ "${chon[0]}" = n ] || [ "${chon[0]}" = N ]; then
      x=${chon[1]:-}
      [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#ds[@]} ] || continue
      dong=${ds[$((x - 1))]}
      ten=${dong%%]*}; ten=${ten#[}
      ep=${dong#*] }; ep=${ep%% *}
      [ "$ten" = "?" ] || { echo "[!] Máy $x đã có tên '$ten'"; dung; continue; }
      if grep -q "^\[$S\]" <<<"$(printf '%s\n' "${ds[@]}")"; then
        read -rp "Phiên '$S' đang là máy khác -- TRẢ máy đó (mất /content của nó) rồi nhận máy $x? Gõ 'co': " x
        [ "$x" = co ] || continue
        colab stop -s "$S"
      elif colab status -s "$S" >/dev/null 2>&1; then
        colab stop -s "$S" >/dev/null 2>&1    # ten con trong sessions.json nhung may da mat
      fi
      [ -f ~/fz_nhan_may.py ] && py_colab ~/fz_nhan_may.py nhan "$S" "$ep" || echo "[!] Thiếu ~/fz_nhan_may.py -- chạy: bash ~/lay_ve.sh"
      dung; continue
    fi
    if [ "${chon[0]}" = a ] || [ "${chon[0]}" = A ]; then chon=($(seq ${#ds[@]})); fi
    local hop=()
    for x in "${chon[@]}"; do
      [[ "$x" =~ ^[0-9]+$ ]] && [ "$x" -ge 1 ] && [ "$x" -le ${#ds[@]} ] && hop+=("$x")
    done
    [ ${#hop[@]} -eq 0 ] && continue
    read -rp "Trả ${#hop[@]} máy (${hop[*]})? Mọi tệp /content trên đó sẽ MẤT. Gõ 'co' để trả: " x
    [ "$x" = co ] || continue
    # Con giu may -> may chu con tra han muc: chup truoc khi tra (muc a hien lai).
    chup_han_muc "$TK" && { echo "[đã chụp hạn mức]"; khoi_han_muc "$TK"; }
    for x in "${hop[@]}"; do tra_mot "${ds[$((x - 1))]}"; done
    dung
  done
}

# Tra mot may -- $1 = mot dong "[ten] endpoint | Hardware: ..." cua colab sessions (ten "?" = may
# khong ten o dien thoai nay: tra thang theo endpoint). Tat tien trinh giu may cua no truoc.
tra_mot() {
  local dong=$1 ten ep
  ten=${dong%%]*}; ten=${ten#[}
  ep=${dong#*] }; ep=${ep%% *}
  [ -f ~/fz_giu_may.py ] && py_colab ~/fz_giu_may.py tat "$ep"
  if [ "$ten" != "?" ]; then
    colab stop -s "$ten"
  else
    echo "[colab] Trả máy không tên $ep..."
    py_colab - "$ep" <<'EOF'
import sys
from colab_cli.common import state
state.client.unassign(sys.argv[1])
print("[colab] Session terminated.")
EOF
  fi
}

# Doi tai khoan (muc a): tai khoan $1 dang giu may -> hoi tra HET truoc khi doi. Colab khong cho
# chay nhieu may cung luc tren mot tai khoan mien phi nua, nen may bo lai chi ngoi tieu han muc.
# 0 = doi tiep (da tra, hoac chon giu), 1 = huy doi.
tra_het_khi_doi() {
  local ds x khac
  mapfile -t ds < <(colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')
  [ ${#ds[@]} -eq 0 ] && return 0
  echo
  echo "${M_DAM}$(ten_tk "$1")${M_HET} đang giữ ${#ds[@]} máy:"
  for x in "${ds[@]}"; do
    echo "   ${x%%]*}] $(sed -n 's/.*Hardware: *\([^ |]*\).*/\1/p' <<<"$x")"
  done
  khac=$(cua_so_khac "$1")
  [ -n "$khac" ] && echo "${M_VANG}[!] Đang mở ở cửa sổ khác -- trả máy${M_HET}" \
    && echo "${M_VANG}    thì ô chạy bên đó cũng MẤT.${M_HET}"
  echo " ${M_DAM}co${M_HET}     TRẢ HẾT rồi đổi"
  echo "        ${M_MO}(/content các máy đó MẤT --${M_HET}"
  echo "        ${M_MO} đã tải về chưa?)${M_HET}"
  echo " ${M_DAM}giu${M_HET}    đổi, GIỮ máy (vẫn tiêu hạn mức)"
  echo " ${M_DAM}Enter${M_HET}  huỷ, không đổi"
  read -rp "Chọn: " x || return 1                        # Ctrl+D = huy
  case "$x" in
  co)
    chup_han_muc "$1" && { echo "[đã chụp hạn mức]"; khoi_han_muc "$1"; }
    for x in "${ds[@]}"; do tra_mot "$x"; done
    return 0 ;;
  giu) return 0 ;;
  *) return 1 ;;
  esac
}

# Chay lan luot cac o $@; dung chuoi khi nguoi dung Ctrl+C / huy.
# Chuoi o dang cho (vd "04 06 07" ma ve menu giua 04 -- Ctrl+C hay mat ket noi lau): ~/.fz_tk/
# .chuoi_<tai khoan>_<phien> = dong 1 "<o> <pid>" o dang chay nen, dong 2 cac o con lai. Menu l
# xem o do toi khi xong roi hoi chay tiep phan con lai.
CHUOI() { echo "$TKG/.chuoi_$(ten_tk "$TK")_$S"; }
chay_cac_o() {
  local id f i=0 con
  local -A gd=()
  rm -f "$(CHUOI)"
  # Hoi het tham so TRUOC (chuoi dai khong phai dung giua chung cho nguoi tra loi).
  for id in "$@"; do
    f=$(ls "$D"/"$id"_*.py 2>/dev/null | head -1)
    [ -n "$f" ] || continue
    gd[$id]=$(hoi_tham_so "$f") || { echo "[dừng -- không chạy ô nào]"; return 1; }
  done
  for id in "$@"; do
    i=$((i + 1))
    f=$(ls "$D"/"$id"_*.py 2>/dev/null | head -1)
    if [ -z "$f" ]; then echo "[!] Không có ô $id"; continue; fi
    chay_o "$f" "${gd[$id]:-}"
    case $? in
      0) ;;
      1) con="${*:i+1}"
         echo
         if [ -n "$con" ]; then
           mkdir -p "$TKG" && printf '%s %s\n%s\n' "$id" "$FZ_O_PID" "$con" > "$(CHUOI)"
           echo "[về -- ô $id vẫn chạy nền. Chuỗi còn: $con -- fz -> l: xem $id tới khi xong rồi chạy tiếp]"
         else
           echo "[về -- ô $id vẫn chạy nền; xem lại: fz -> l]"
         fi
         return 1 ;;
      *) echo; echo "[dừng -- các ô sau không chạy]"; return 1 ;;
    esac
  done
}

# Muc v / `fz tu_dong`: vong lap tu dong sinh du lieu -> huan luyen -> len doi (~/fz_tu_dong.sh, xem
# dau tep do). Moi cua so chay vong lap lo mot may; hai cua so = hai may, tu phoi hop.
tu_dong() {
  da_giao && return
  [ -f ~/fz_tu_dong.sh ] || { echo "[!] Thiếu ~/fz_tu_dong.sh -- chạy: bash ~/lay_ve.sh"; return; }
  # shellcheck source=/dev/null
  source ~/fz_tu_dong.sh
  td_vong
  ghi_cua_so      # ve menu: cua so nay dung lai tai khoan dang dat
}

# Muc w / `fz lien_tuc`: vong lap LIEN TUC (~/fz_lien_tuc.sh, dung lai ham cua ~/fz_tu_dong.sh). Khong chay cung luc voi muc v.
lien_tuc() {
  da_giao && return
  [ -f ~/fz_tu_dong.sh ] && [ -f ~/fz_lien_tuc.sh ] || { echo "[!] Thiếu ~/fz_tu_dong.sh hoặc ~/fz_lien_tuc.sh -- chạy: bash ~/lay_ve.sh"; return; }
  # shellcheck source=/dev/null
  source ~/fz_tu_dong.sh
  # shellcheck source=/dev/null
  source ~/fz_lien_tuc.sh
  lt_vong
  ghi_cua_so
}

# Muc n / `fz nap_som [phut]`: cu moi <phut> phut nhan tai khoan DA TOI GIO NAP LAI ma chua ai dung (xin T4, chup han muc, tra ngay) de gio
# nap lai ke tiep bat dau tinh som (~/fz_nap_som.sh, xem dau tep do). Chay o cua so RIENG, song song vong lap v / w.
nap_som() {
  da_giao && return
  [ -f ~/fz_tu_dong.sh ] && [ -f ~/fz_nap_som.sh ] || { echo "[!] Thiếu ~/fz_tu_dong.sh hoặc ~/fz_nap_som.sh -- chạy: bash ~/lay_ve.sh"; return; }
  # shellcheck source=/dev/null
  source ~/fz_tu_dong.sh
  td_ranh         # cua so nay KHONG giu tai khoan nao (vong lap khong bo qua tai khoan dang dat cua menu)
  # shellcheck source=/dev/null
  source ~/fz_nap_som.sh
  ns_vong "$1"
  ghi_cua_so
}

# Muc b / `fz thien_tai`: quet the co nuoc thien tai (!!) / nuoc hay (!) bang chinh ket qua tim kiem cua mang (1 nut / 200 nut / 8000 nut), giu MOT may T4
# theo dung nguyen tac xin may cua vong lap (~/fz_thien_tai.sh, xem dau tep do; o 04t + python/thien_tai.py), ket qua ve Download/FairyZero/thien_tai
# (app FairyZero xem van doc). Chay o cua so RIENG, song song vong lap v / w.
thien_tai() {                                     # $1 $2 $3 = nam tieu chi (dq:ti_prior:ti_nong:dq_nong:ti_nong_hay), bo sinh van (nong:sau:%), so luot loc (nong:sau) tuy chon: `fz thien_tai 0.2:0.25:25%:0.1:75% 200:8000:25 200:8000`; bo trong = hoi
  da_giao && return
  [ -f ~/fz_tu_dong.sh ] && [ -f ~/fz_thien_tai.sh ] && [ -f ~/fz_thien_tai.py ] || { echo "[!] Thiếu ~/fz_tu_dong.sh, ~/fz_thien_tai.sh hoặc ~/fz_thien_tai.py -- chạy: bash ~/lay_ve.sh"; return; }
  # shellcheck source=/dev/null
  source ~/fz_tu_dong.sh
  td_ranh         # cua so nay KHONG giu tai khoan nao luc dau (vong lap khong bo qua tai khoan dang dat cua menu)
  # shellcheck source=/dev/null
  source ~/fz_thien_tai.sh
  tt_vong "${1:-}" "${2:-}" "${3:-}"
  ghi_cua_so
}

if [ -n "$LE" ]; then tai_len "$2" "${3:-}"; exit; fi
if [ -n "$TUDONG" ]; then tu_dong; exit; fi
if [ -n "$LIENTUC" ]; then lien_tuc; exit; fi
if [ -n "$NAPSOM" ]; then nap_som "${2:-}"; exit; fi
if [ -n "$THIENTAI" ]; then thien_tai "${2:-}" "${3:-}" "${4:-}"; exit; fi
if [ $# -gt 0 ]; then chay_cac_o "$@"; exit; fi

# Mo menu: may cua cua so nay con thi bao dam tien trinh giu may (~/fz_giu_may.py) dang chay --
# vd dien thoai vua khoi dong lai, hoac menu cu (truoc 2026-09-26) chua bat no. Chay nen, im lang.
[ -n "$LE" ] || { kiem_may >/dev/null 2>&1 & }

while true; do
  clear
  gen=$(doc "$D/00_cau_hinh.py" 2>/dev/null | sed -n 's/^GEN_CURRENT *= *\([0-9]*\).*/\1/p')
  echo "======== FairyZero trên Colab ========"
  echo " Tài khoản: $(ten_tk "$TK")   ·   Máy: $S   ·   Đời: ${gen:-?}"
  if [ -f "$(CHUOI)" ]; then
    { read -r x; read -r y; } < "$(CHUOI)"
    echo " Chuỗi đang chờ: ô ${x%% *} xong thì chạy $y  (l = xem rồi chạy tiếp)"
  fi
  echo " Ô lệnh: Download/FairyZero/o_lenh"
  [ -f "$TKG/.chuyen/da_giao.json" ] && echo "${M_DO} ĐÃ GIAO ghế lái sang máy khác: không xin máy, không chạy vòng lặp (z: xem / nhận lại)${M_HET}"
  echo "--------------------------------------"
  files=()
  for f in "$D"/[0-9]*_*.py; do
    [ -f "$f" ] || continue
    id=$(basename "$f"); id=${id%%_*}
    [ "$id" = 00 ] && continue
    files+=("$f")
    printf " %-4s %s\n" "$id" "$(tieu_de "$f")"
  done
  [ ${#files[@]} -eq 0 ] && echo " (chưa có ô nào -- chạy: bash ~/lay_ve.sh)"
  echo "--------------------------------------"
  echo " m    Xin máy T4 (tên '$S')"
  echo " p    Chọn máy / đặt tên máy mới (chạy nhiều máy cùng lúc)"
  echo " g    Đổi đời mạng GEN_CURRENT (hiện ${gen:-?}): + / - / số"
  echo " c    Xin máy CPU (thử nghiệm, không tốn hạn mức T4)"
  echo " l    Log trực tiếp ô đang chạy nền"
  echo " k    Xem máy đang giữ"
  echo " h    Hạn mức còn lại (máy đang giữ + T4)"
  echo " d    Duyệt tệp Colab, tải về điện thoại"
  echo " u    Duyệt tệp điện thoại, tải lên Colab"
  echo " t    Trả máy -- chọn trong mọi máy đang giữ (XOÁ /content)"
  echo " a    Tài khoản Colab (thêm / đổi / đăng xuất; nhiều tài khoản cùng lúc)"
  echo " v    Vòng lặp tự động: sinh -> huấn luyện -> lên đời"
  echo " w    Vòng lặp LIÊN TỤC: engine chơi mãi, huấn luyện chạy chồng (không chạy cùng v)"
  echo " n    Nạp sớm: nhận tài khoản tới giờ nạp lại (xin T4 rồi trả) -- mở ở cửa sổ riêng"
  echo " b    Thế thiên tài: quét thế có nước thiên tài !! / nước hay ! (cửa sổ riêng, chạy cùng v / w)"
  echo " z    Chuyển sang máy khác: xuất / nhập ghế lái (tài khoản, hạn mức, vòng lặp, dữ liệu)"
  echo " q    Thoát"
  echo "--------------------------------------"
  echo " Nhiều ô liền nhau: gõ cách nhau, vd: 01 02"
  read -rp "Chọn: " -a chon || { echo; thoat_hoi; continue; }   # Ctrl+D: hoi thoat
  [ ${#chon[@]} -eq 0 ] && continue

  case "${chon[0]}" in
  q|Q) exit 0 ;;
  z|Z) chuyen_may; continue ;;
  m|M) duoc_xin && xin_may T4; dung; continue ;;
  c|C)
    # Khong --gpu = may CPU. O dung GPU (04, 07, 08: --provider cuda / --amp) se loi tren may nay.
    duoc_xin && xin_may || { dung; continue; }
    echo; echo "[máy CPU] Hợp để thử menu, ô 01/02/03/05/06, tải lên/về. Ô 04/07/08 cần T4."
    echo "          Đổi sang T4: t (trả máy) rồi m."
    dung; continue ;;
  k|K) colab sessions; colab status -s "$S"; dung; continue ;;
  l|L) log_truc_tiep; continue ;;
  h|H) han_muc; dung; continue ;;
  a|A) tai_khoan; continue ;;
  v|V) tu_dong; dung; continue ;;
  w|W) lien_tuc; dung; continue ;;
  n|N) nap_som; dung; continue ;;
  b|B) thien_tai; dung; continue ;;
  t|T) tra_may; continue ;;
  p|P) chon_may; continue ;;
  g|G) doi_doi; dung; continue ;;
  d|D) duyet_colab; continue ;;
  u|U) duyet_dt; continue ;;
  esac

  chay_cac_o "${chon[@]}"
  dung
done
