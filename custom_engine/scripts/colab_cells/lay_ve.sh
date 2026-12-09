#!/data/data/com.termux/files/usr/bin/bash
# lay_ve.sh -- tai cac o lenh FairyZero ve thu muc CHUNG cua dien thoai
# (Download/FairyZero/o_lenh, mo/sua duoc bang MT Manager), tai menu ve ~/fz_menu.sh,
# va them hai lenh vao ~/.bashrc:  fz (mo menu)  va  o <so> [<so> ...] (chay o thang).
#   bash lay_ve.sh        # chi tai o nao CHUA co (khong ghi de o ban da sua)
#   bash lay_ve.sh -f     # tai lai TAT CA o, GHI DE o ban da sua
#   bash lay_ve.sh 05 07  # tai lai RIENG o 05 va 07 (ghi de hai o do), giu nguyen cac o khac
set -euo pipefail

# raw.githubusercontent.com luu dem tep theo ten nhanh (main) ~5 phut: vua day ban moi len ma tai
# ngay thi van nhan ban CU. Tai theo ma commit moi nhat cua main (hoi GitHub API) thi luon moi;
# API loi (gioi han 60 lan/gio) thi dung main.
REPO=phuc11731510/chess_variant_engine
if [ -n "${FZ_LAY_VE_URL:-}" ]; then      # chi de kiem thu (python/test_lay_ve.py): may chu gia thay GitHub
  SHA=thu; URL=$FZ_LAY_VE_URL
else
  SHA=$(curl -fsSL -H 'Accept: application/vnd.github.sha' "https://api.github.com/repos/$REPO/commits/main" 2>/dev/null) || SHA=
  [[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || SHA=main
  URL=https://raw.githubusercontent.com/$REPO/$SHA/custom_engine/scripts/colab_cells
fi
CELLS="00_cau_hinh 01_kiem_gpu 02_khoi_dong 02b_bien_dich 02c_chuan_bi_huan_luyen 03_tao_gen0 04_sinh_du_lieu 04l_sinh_lien_tuc 04t_thien_tai
05_xem_log 06_dong_goi 07_huan_luyen 08_arena 09_dung_viec_nen 09b_dung_mem"
DIR=$HOME/storage/downloads/FairyZero/o_lenh

# Tu cap nhat: lay ban moi nhat cua CHINH tep nay truoc, roi chay lai bang ban moi -- ban cu
# khong biet cac tep moi them sau no (vd fz_may.py).
if [ -z "${FZ_LAY_VE_MOI:-}" ]; then
  moi=$(mktemp)
  if curl -fsSL -o "$moi" "$URL/lay_ve.sh" && ! cmp -s "$moi" "$0"; then
    cp "$moi" "$0" && rm -f "$moi"
    echo "[cap nhat]   $0 -> ban moi, chay lai"
    FZ_LAY_VE_MOI=1 exec bash "$0" "$@"
  fi
  rm -f "$moi"
fi

if [ ! -d "$HOME/storage/downloads" ]; then
  echo "[loi] Termux chua co quyen bo nho: chay termux-setup-storage, chon Cho phep, roi chay lai." >&2
  exit 1
fi
mkdir -p "$DIR"

# O LENH (2026-11-20): cap nhat TUNG O, CHI doi cai da doi, khong ghi de cho ban da sua. May nho ban goc cua tung o
# (~/.fz_lay_ve/co_so/); o ban chua sua ma co ban moi thi thay, o ban da sua ma ban moi doi cho khac thi TRON ba ben, cung sua
# mot cho thi de ban moi o <o>.py.moi (khong ghi de). Chi tiet va quy tac: dau tep fz_lay_ve.py.
#   bash lay_ve.sh          cap nhat cac o co ban moi (nhu tren)
#   bash lay_ve.sh --xem    chi cho biet se doi gi, khong ghi gi
#   bash lay_ve.sh -f       ep thay TAT CA cac o bang ban moi (ghi de ca phan ban da sua)
#   bash lay_ve.sh 08 07    ep thay RIENG cac o do
# Cach cu (khi khong tai duoc fz_lay_ve.py): chi tai o CHUA co; -f hoac so o = ghi de.
ghi_de() {
  local a
  for a in "$@"; do [ "$a" = -f ] || [ "$a" = "${c%%_*}" ] && return 0; done
  return 1
}
lay_o_lenh_cu() {
  for c in $CELLS; do
    f=$DIR/$c.py
    if [ -f "$f" ] && ! ghi_de "$@"; then
      echo "[giu nguyen] $f"
    else
      curl -fsSL -o "$f" "$URL/$c.py" && echo "[tai]        $f"
    fi
  done
}
lay_o_lenh() {
  if curl -fsSL -o ~/fz_lay_ve.py "$URL/fz_lay_ve.py" && python3 ~/fz_lay_ve.py --kiem-tra >/dev/null 2>&1; then
    python3 ~/fz_lay_ve.py --url "$URL" --dir "$DIR" --state "$HOME/.fz_lay_ve" --cells "$CELLS" "$@"
  else
    echo "[!] khong co / loi fz_lay_ve.py -> dung cach cu"
    lay_o_lenh_cu "$@"
  fi
}
if [ "${1:-}" = "--xem" ]; then lay_o_lenh "$@"; exit 0; fi
lay_o_lenh "$@"
# Menu + phan chay tren may Colab khong phai thu ban sua -> luon lay ban moi.
curl -fsSL -o ~/fz_menu.sh "$URL/menu.sh" && echo "[tai]        ~/fz_menu.sh"
curl -fsSL -o ~/fz_may.py "$URL/fz_may.py" && echo "[tai]        ~/fz_may.py"
curl -fsSL -o ~/fz_han_muc.py "$URL/fz_han_muc.py" && echo "[tai]        ~/fz_han_muc.py"
curl -fsSL -o ~/fz_nhan_may.py "$URL/fz_nhan_may.py" && echo "[tai]        ~/fz_nhan_may.py"
curl -fsSL -o ~/fz_trung_tk.py "$URL/fz_trung_tk.py" && echo "[tai]        ~/fz_trung_tk.py"
curl -fsSL -o ~/fz_giu_may.py "$URL/fz_giu_may.py" && echo "[tai]        ~/fz_giu_may.py"
curl -fsSL -o ~/fz_colab.py "$URL/fz_colab.py" && echo "[tai]        ~/fz_colab.py"
curl -fsSL -o ~/fz_chuyen.py "$URL/fz_chuyen.py" && echo "[tai]        ~/fz_chuyen.py"
curl -fsSL -o ~/fz_tu_dong.sh "$URL/fz_tu_dong.sh" && echo "[tai]        ~/fz_tu_dong.sh"
curl -fsSL -o ~/fz_tu_dong.py "$URL/fz_tu_dong.py" && echo "[tai]        ~/fz_tu_dong.py"
curl -fsSL -o ~/fz_lien_tuc.sh "$URL/fz_lien_tuc.sh" && echo "[tai]        ~/fz_lien_tuc.sh (vong lap lien tuc: menu w)"
curl -fsSL -o ~/fz_nap_som.sh "$URL/fz_nap_som.sh" && echo "[tai]        ~/fz_nap_som.sh (nap som han muc: menu n)"
curl -fsSL -o ~/fz_thien_tai.sh "$URL/fz_thien_tai.sh" && echo "[tai]        ~/fz_thien_tai.sh (the thien tai: menu b)"
curl -fsSL -o ~/fz_thien_tai.py "$URL/fz_thien_tai.py" && echo "[tai]        ~/fz_thien_tai.py"
curl -fsSL -o ~/fz_nhat_ky.py "$URL/fz_nhat_ky.py" && echo "[tai]        ~/fz_nhat_ky.py (nhat ky tung cua so -> ~/fz_nhat_ky/)"

# Thay hai dong cu (neu co) trong ~/.bashrc.
#   fz            : mo menu.
#   o 04 [05 ...] : chay o 04 (roi 05 ...) nhu khi chon trong menu, khong hien menu.
touch ~/.bashrc
sed -i '/^o() /d; /^fz() /d' ~/.bashrc
cat >> ~/.bashrc <<'EOF'
fz() { bash ~/fz_menu.sh "$@"; }
o() { bash ~/fz_menu.sh "$@"; }
EOF

# Xem log truc tiep can ssh + khoa ca nhan (colab ssh dua khoa len may Colab).
command -v ssh >/dev/null || { command -v pkg >/dev/null && pkg install -y openssh; } || echo "[!] thieu ssh: cai bang trinh quan ly goi cua may (WSL: apt install openssh)"
# Thanh tien do (%, toc do, con bao lau) khi tai len / tai ve qua menu.
command -v pv >/dev/null || { command -v pkg >/dev/null && pkg install -y pv; } || echo "[!] thieu pv: cai bang trinh quan ly goi cua may (WSL: apt install pv)"
[ -f ~/.ssh/id_ed25519 ] || ssh-keygen -t ed25519 -N "" -q -f ~/.ssh/id_ed25519

# Chia se tep tu ung dung khac (MT Manager, Files) -> Termux -> "Edit": Termux chep tep vao
# ~/downloads roi goi ~/bin/termux-file-editor <tep>. Moc nay tai tep do len /content (giu ten).
# Khong ghi de neu ban da co termux-file-editor cua rieng minh.
mkdir -p ~/bin
if [ ! -f ~/bin/termux-file-editor ] || grep -q 'fz: tai len Colab' ~/bin/termux-file-editor; then
  cat > ~/bin/termux-file-editor <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# fz: tai len Colab -- tep chia se vao Termux ("Edit") duoc tai len /content cua phien Colab.
# Tai qua menu (ssh, chiu duoc tep lon), dung tai khoan ban chon.
f=$1; n=$(basename "$f")
echo "Tải '$n' lên Colab: /content/$n"
read -rp "Tài khoản (Enter = chính, hoặc tên tài khoản phụ; n = không tải): " x
if [ "$x" != n ]; then bash ~/fz_menu.sh ${x:+"@$x"} --tai-len "$f"; fi
read -rp "--- Enter để đóng ---" _
EOF
  chmod +x ~/bin/termux-file-editor
  echo "[them] chia se tep -> Termux -> Edit = tai len Colab (~/bin/termux-file-editor)"
else
  echo "[giu nguyen] ~/bin/termux-file-editor cua ban (khong them moc tai len Colab)"
fi
echo "[xong] ban ${SHA:0:7}. Chay: source ~/.bashrc   roi go:  fz"
