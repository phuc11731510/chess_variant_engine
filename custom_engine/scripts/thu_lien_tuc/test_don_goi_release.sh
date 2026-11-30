#!/bin/bash
# test_don_goi_release.sh -- thu lt_don_goi (giu 100 trieu the, chuyen goi cu sang the nho) va td_don_release (go mang cu khoi Release)
# bang `gh` gia, khong can may Colab / dien thoai / GitHub.   bash test_don_goi_release.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SC=$HERE/../colab_cells
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export TD=$T/td TAI=$T/tai HOME=$T/home
mkdir -p "$TD" "$TAI/goi" "$HOME" "$T/the"
ln -s "$SC/fz_tu_dong.py" "$HOME/fz_tu_dong.py"
command -v python >/dev/null || python() { python3 "$@"; }
PASS=0; FAIL=0
td_muc() { echo 1000; }
td_cac_cua_so() { :; }
M_VANG=; M_HET=; M_DO=; M_XANH=; M_DAM=; M_MO=
# shellcheck disable=SC1090
source "$SC/fz_lien_tuc.sh"
# fz_tu_dong.sh can nhieu bien luc nap (TKG...): chi lay cac ham can thu, nhu test_fz_nap_som.sh.
TD_GEN_CUOI=990; TD_DON_REL_F=$TD/.don_release
lay_ham() {   # in dung dinh nghia ham $1 (mot dong, hoac nhieu dong toi dong "}" dau tien)
  local dong; dong=$(grep -m1 "^$1() " "$SC/fz_tu_dong.sh")
  if [[ "$dong" == *"}" ]]; then echo "$dong"; else sed -n "/^$1() {/,/^}/p" "$SC/fz_tu_dong.sh"; fi
}
for fn in td_don_release_bat td_gen_cuoi td_don_release; do eval "$(lay_ham "$fn")"; done
ck() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  [ok] $1 = $2"; else FAIL=$((FAIL + 1)); echo "  [FAIL] $1: duoc '$2', mong '$3'"; fi; }
NHATKY=$T/nhat_ky.txt; : > "$NHATKY"
td_in() { echo "$*" >> "$NHATKY"; }

echo "A. lt_don_goi"
for i in $(seq 1 10); do : > "$TAI/goi/goi_$(printf %05d $i)_n60_10_1000.zip"; done
LT_THE_HL=1000; LT_GOI_TRONG=3000; LT_GOI_TOI_DA=7000000; LT_THE_NHO=$T/the     # toi da 7000000 -> khong xoa; trong 3000 -> 3 goi
lt_don_goi
ck "bo nho trong con 3 goi" "$(ls "$TAI/goi" | grep -c '^goi_')" "3"
ck "the nho co 7 goi" "$(ls "$T/the/FairyZero/goi" | grep -c '^goi_')" "7"
ck "nhat ky bao chuyen 7 goi" "$(grep -c 'chuyển 7 gói cũ sang thẻ nhớ' "$NHATKY")" "1"
ck "nhat ky bao tong 10000 the" "$(grep -c 'tổng 10000 thế' "$NHATKY")" "1"
: > "$NHATKY"; LT_THE_NHO=$T/khong_co_the; LT_GOI_TRONG=1000; LT_GOI_TOI_DA=2000
lt_don_goi
ck "khong co the nho + toi da 2000: bo nho trong con 2 goi (xoa phan vuot toi da)" "$(ls "$TAI/goi" | grep -c '^goi_')" "2"
ck "canh bao the nho chua gan" "$(grep -c 'thẻ nhớ chưa gắn' "$NHATKY")" "1"
ck "khong tao the nho khi the khong gan" "$([ -e "$T/khong_co_the" ] && echo co || echo khong)" "khong"

echo "B. td_don_release (gh gia)"
rm -rf "$T/gh"; mkdir -p "$T/gh"; : > "$T/gh/da_xoa"
td_rel_nn() { echo "chu/kho NN_Model"; }
gh() {
  case "$*" in
    "auth status") return 0 ;;
    "api repos/chu/kho/releases/tags/NN_Model --jq .id") echo 777 ;;
    "api --paginate repos/chu/kho/releases/777/assets?per_page=100 --jq "*)
      local i; for i in 0 1 2 3 4 5 6 7 8 9 10 11; do printf 'gen%s.pt\t%s\n' "$i" "$((1000 + i))"; done; printf 'custom_engine\t5000\n' ;;
    "api -X DELETE repos/chu/kho/releases/assets/"*) echo "${4##*/}" >> "$T/gh/da_xoa" ;;
    *) echo "gh la: $*" >&2; return 1 ;;
  esac
}
td_ar_day() { echo "3 7"; }
: > "$NHATKY"
td_don_release 11 10
ck "mac dinh TAT: khong go gi" "$(grep -c . "$T/gh/da_xoa")" "0"
ck "mac dinh TAT: gioi han doi van 990" "$(td_gen_cuoi)" "$TD_GEN_CUOI"
echo bat > "$TD_DON_REL_F"
ck "bat: bo gioi han doi 990" "$(td_gen_cuoi)" "99999"
td_don_release 11 10
ck "go 8 mang (0,1,2,4,5,6,8,9) = id 1000 1001 1002 1004 1005 1006 1008 1009" "$(sort -n "$T/gh/da_xoa" | tr '\n' ' ')" "1000 1001 1002 1004 1005 1006 1008 1009 "
ck "nhat ky bao go 8 mang" "$(grep -c 'gỡ 8 mạng cũ' "$NHATKY")" "1"
echo "tat" > "$TD_DON_REL_F"; : > "$T/gh/da_xoa"
td_don_release 11 10
ck "tat lai: khong go gi" "$(grep -c . "$T/gh/da_xoa")" "0"

echo
echo "KET QUA: $PASS pass, $FAIL fail"
[ $FAIL = 0 ]
