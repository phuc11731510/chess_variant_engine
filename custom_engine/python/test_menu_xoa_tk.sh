#!/bin/bash
# Test of menu item a -> x in scripts/colab_cells/menu.sh: an account can be removed by its NUMBER or its NAME (2026-12-11).
# Fake accounts, no network, no real colab.   Linux / WSL / Termux:   bash python/test_menu_xoa_tk.sh   (exit 0 = passed)
set -u
CELLS="$(cd "$(dirname "$0")/../scripts/colab_cells" && pwd)"
N=$(mktemp -d); tr -d '\r' < "$CELLS/menu.sh" > "$N/menu.sh"      # a Windows checkout has CRLF line ends
T=$(mktemp -d); export HOME=$T/home; TKG=$HOME/.fz_tk; mkdir -p "$TKG"
fail=0
check() { if eval "$1"; then echo "[ok] $2"; else echo "[FAIL] $2"; fail=1; fi; }
check 'bash -n "$N/menu.sh"' "menu.sh: bash syntax"
for f in ten_chinh ten_tk tk_hop_le; do eval "$(grep "^$f() " "$N/menu.sh")"; done
for f in tim_tk tk_so_hoac_ten tai_khoan; do eval "$(sed -n "/^$f() {/,/^}/p" "$N/menu.sh")"; done
mk() { mkdir -p "$TKG/$1/.config/colab-cli"; echo '{}' > "$TKG/$1/.config/colab-cli/token.json"; }
mk _abc4_; mk _abc5_; mk 25031006; mk lan
ds=("" 25031006 _abc4_ _abc5_ lan)

check '[ "$(tk_so_hoac_ten 3 "${ds[@]}")" = _abc4_ ]' "number 3 -> third account"
check '[ "$(tk_so_hoac_ten _abc4_ "${ds[@]}")" = _abc4_ ]' "full name"
check '[ "$(tk_so_hoac_ten abc5 "${ds[@]}")" = _abc5_ ]' "name without the surrounding underscores"
check '[ "$(tk_so_hoac_ten @lan "${ds[@]}")" = lan ]' "name with @"
check '[ "$(tk_so_hoac_ten 25031006 "${ds[@]}")" = 25031006 ]' "an all-digit name larger than the list is a name"
check 'x=$(tk_so_hoac_ten chinh "${ds[@]}") && [ -z "$x" ]' "chinh = the main account"
for bad in abc _abc_ 0 99 "" "../x" "a b"; do
  check '! tk_so_hoac_ten "$bad" "${ds[@]}" >/dev/null' "'$bad' matches no account"
done

# the whole menu flow: a -> x -> name -> co
M_DAM= M_XANH= M_VANG= M_DO= M_LAM= M_MO= M_HET=
TK=lan; S=fz
clear() { :; }; tom_tat_tk() { :; }; dung() { :; }; ghi_cua_so() { :; }; cua_so_ket() { return 0; }
dat_tk() { TK=$1; }
tk_dang_nhap() { [ -f "$([ -n "$1" ] && echo "$TKG/$1" || echo "$HOME")/.config/colab-cli/token.json" ]; }
colab() { return 1; }                                   # a refused account (401): `colab sessions` fails
out=$(printf 'x\nkhong_co\n\n' | tai_khoan 2>&1)
check 'grep -q "Không có tài khoản" <<<"$out" && [ -d "$TKG/_abc4_" ] && [ -d "$TKG/_abc5_" ]' "unknown name: says so, removes nothing"
out=$(printf 'x\nabc4\nkhong\n\n' | tai_khoan 2>&1)
check '[ -d "$TKG/_abc4_" ]' "not typing co keeps the account"
out=$(printf 'x\nabc4\nco\n\n' | tai_khoan 2>&1)
check '[ ! -e "$TKG/_abc4_" ] && [ -d "$TKG/_abc5_" ] && [ -d "$TKG/lan" ] && [ -d "$TKG/25031006" ]' "by name: removes exactly that account"
check 'grep -q "đã đăng xuất.*_abc4_" <<<"$out"' "...and says which one"
printf 'x\n3\nco\n\n' | tai_khoan >/dev/null 2>&1       # list now: main, 25031006, _abc5_, lan
check '[ ! -e "$TKG/_abc5_" ] && [ -d "$TKG/lan" ] && [ -d "$TKG/25031006" ]' "by number still works"
rm -rf "$T" "$N"
exit $fail
