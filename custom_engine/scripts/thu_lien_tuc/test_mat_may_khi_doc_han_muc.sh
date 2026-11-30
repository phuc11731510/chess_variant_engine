#!/bin/bash
# test_mat_may_khi_doc_han_muc.sh -- cua so KHONG ket khi may Colab da mat luc doc han muc (30/11 20:38: hai cua so thu lai "khong doc duoc han muc" mai
# vi `colab status` khong con phien nao). Thu lt_bat_run + lt_sinh bang ham gia, khong can may Colab / dien thoai.   bash test_mat_may_khi_doc_han_muc.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SC=$HERE/../colab_cells
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export TD=$T/td TAI=$T/tai HOME=$T/home
mkdir -p "$TD" "$TAI/goi" "$HOME"
M_VANG=; M_HET=; M_DO=; M_XANH=; M_DAM=; M_MO=
td_muc() { echo 1000; }
td_cac_cua_so() { :; }
# shellcheck disable=SC1090
source "$SC/fz_lien_tuc.sh"
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  [ok] $1 = $2"; else FAIL=$((FAIL + 1)); echo "  [FAIL] $1: duoc '$2', mong '$3'"; fi; }
NHATKY=$T/nhat_ky.txt
td_in() { echo "$*" >> "$NHATKY"; }
NGU=0; td_ngu() { NGU=$((NGU + 1)); return 0; }

echo "A. lt_bat_run: khong doc duoc han muc"
td_giay_t4() { :; }                                  # khong doc duoc (khong con phien Colab)
: > "$NHATKY"; NGU=0; LT_RUN=
td_con_may() { return 1; }                           # may da mat
lt_bat_run 342; rc=$?
ck "may da mat -> return 3 (bao mat may, xin may khac)" "$rc" "3"
ck "  khong ngu / khong in 'thu lai'" "$NGU/$(grep -c 'thử lại' "$NHATKY")" "0/0"
: > "$NHATKY"; NGU=0
td_con_may() { return 0; }                           # may con (loi mang tam)
lt_bat_run 342; rc=$?
ck "may con -> return 1 (thu lai sau 1 phut nhu cu)" "$rc" "1"
ck "  ngu 1 lan, in 'thu lai'" "$NGU/$(grep -c 'không đọc được hạn mức' "$NHATKY")" "1/1"

echo "B. lt_sinh: loi tam lap lai ma may da mat -> bao mat may, KHONG ket"
lt_nap_lai() { :; }
td_dung_ca() { return 1; }
td_gen() { echo 342; }
td_ar_viec() { return 1; }
MAT=0; td_mat_may() { MAT=$((MAT + 1)); }
LT_O=; LT_NET=; TD_THOAT=0; TD_LOI=0; NGU=0
LAN=0; lt_bat_run() { LAN=$((LAN + 1)); [ $LAN -gt 20 ] && { TD_THOAT=1; }; return 1; }   # luon loi tam (loi la chua luong toi)
td_con_may() { return 1; }
lt_sinh; rc=$?
ck "may mat: dung sau 3 lan loi, goi td_mat_may 1 lan" "$LAN/$MAT/$rc" "3/1/0"
LAN=0; MAT=0; TD_THOAT=0; LT_O=
td_con_may() { return 0; }                           # may con: van thu lai den khi het (TD_THOAT) -- khong bao mat
lt_sinh >/dev/null; rc=$?
ck "may con: khong bao mat, thu lai tiep" "$([ $LAN -gt 3 ] && echo nhieu_lan)/$MAT" "nhieu_lan/0"
LAN=0; MAT=0; TD_THOAT=0; LT_O=
lt_bat_run() { LAN=$((LAN + 1)); [ $LAN = 2 ] && return 0; [ $LAN -gt 20 ] && TD_THOAT=1; return 1; }
td_con_may() { return 1; }
lt_xem() { TD_THOAT=1; return 9; }                   # sau khi khoi dong xong: thoat vong (thu bo dem loi khi thanh cong)
lt_sinh >/dev/null; rc=$?
ck "1 lan loi roi thanh cong: KHONG bao mat (dem loi lien tiep, moi ban thanh cong xoa dem)" "$MAT" "0"

echo
echo "KET QUA: $PASS pass, $FAIL fail"
[ $FAIL = 0 ]
