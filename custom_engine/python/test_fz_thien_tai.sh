#!/bin/bash
# Test of scripts/colab_cells/fz_thien_tai.sh (menu fz -> b, 2026-12-09): the "the thien tai" window that holds ONE T4 next to the fz loop windows.
# It checks the machine-asking rules (same as the loop: shared account lock, windows / loop machines / WSL borrows / held sessions are skipped, the shared
# schedule is written), that the window never touches the loop's own files (w_*, may_*), the sed-filled cell, the fetch of results to the tablet
# (immutable batch files, offsets), the soft stop, and a whole run of tt_vong with a fake Colab (rent -> run the cell -> fetch -> return the machine).
# Colab is faked: no network.     Linux / WSL / Termux:   bash python/test_fz_thien_tai.sh      (exit code 0 = all checks passed)
CELLS="$(cd "$(dirname "$0")/../scripts/colab_cells" && pwd)"
ENGINE="$(cd "$(dirname "$0")/.." && pwd)"
N=$(mktemp -d)
for f in menu.sh fz_tu_dong.sh fz_thien_tai.sh; do tr -d '\r' < "$CELLS/$f" > "$N/$f"; done
PASS=0; FAIL=0
check() { if eval "$1"; then PASS=$((PASS + 1)); echo "  [ok] $2"; else FAIL=$((FAIL + 1)); echo "  [FAIL] $2"; fi; }
bash -n "$N/fz_thien_tai.sh" && bash -n "$N/menu.sh"; check '[ $? = 0 ]' "bash syntax of fz_thien_tai.sh and menu.sh"

T=$(mktemp -d); export HOME=$T/home; TKG=$HOME/.fz_tk; TD=$TKG/.tu_dong; CS=$TKG/.cua_so; mkdir -p "$TD" "$CS"
TAI=$HOME/storage/downloads/FairyZero; D=$TAI/o_lenh; mkdir -p "$D"
tr -d '\r' < "$CELLS/fz_tu_dong.py" > "$HOME/fz_tu_dong.py"
tr -d '\r' < "$CELLS/fz_thien_tai.py" > "$HOME/fz_thien_tai.py"
printf 'GEN_CURRENT = 12\nE = "/content/chess_variant_engine/custom_engine"\n' > "$D/00_cau_hinh.py"
printf '# 04t\nSECS = 3600  # seconds\nRUN = "x"\nNET_N = 0\nCHE_DO = "G3,G5"      # modes\nLOC_NONG = 200       # filter shallow\nLOC_SAU = 8000        # filter deep\nTIEU_CHI = "0.2:0.25:0.25:0.1:0.75"   # criteria\nprint("cell")\n' > "$D/04t_thien_tai.py"
now=$(date +%s)
mk() {   # name  snapshot-json
  mkdir -p "$TKG/$1/.config/colab-cli"
  echo "$2" > "$TKG/$1/.config/colab-cli/fz_han_muc.json"
  echo '{}' > "$TKG/$1/.config/colab-cli/token.json"
}
DUE="{\"luc\": $((now - 90000)), \"con\": 100, \"nap_lai\": $((now - 600)), \"tieu\": 1.07, \"so_may\": 0}"
GREEN="{\"luc\": $now, \"con\": 20000, \"nap_lai\": $((now + 36000)), \"tieu\": 1.07, \"so_may\": 0}"
mk b1 "$DUE"                                                       # due and free: asked first
mk b2 "$GREEN"; echo "[fz] ep2 T4" > "$TKG/b2/sess"; date +%s > "$TD/may_b2"   # the loop holds a machine there (and has the window)
mk b3 "$GREEN"; echo "@b3:fz" > "$CS/self_b3"                                    # open in another live window (set below)
mk b4 "$GREEN"; date +%s > "$TD/khoa_ngoai_b4"                    # borrowed by WSL
mk b5 "$GREEN"; echo "[fz] ep5 T4" > "$TKG/b5/sess"                # holds a session but no window
mk b6 "$GREEN"                                                     # free, green
bash -c 'exec -a menu.sh sleep 300' & LOOP=$!                      # a live loop window: holds b2 ...
bash -c 'exec -a menu.sh sleep 300' & OTHER=$!                     # ... and another window that has b3 open
sleep 0.3; echo "@b2:fz" > "$CS/$LOOP"; mv "$CS/self_b3" "$CS/$OTHER"
printf 'gen=12\nbuoc=sinh\nvan=7\n' > "$TD/w_$LOOP"
cp "$TD/w_$LOOP" "$T/w_truoc"; cp "$TD/may_b2" "$T/may_b2_truoc"

# ---- fakes of what touches Colab / the phone's other tools ----
LOG=$T/calls; : > "$LOG"
M_DAM= M_XANH= M_VANG= M_DO= M_LAM= M_MO= M_HET=; NGAT=0; S=fz; TK=; KHONG_HOI=; TD_THOAT=0
python() { python3 "$@"; }
colab() { case "$1" in sessions) cat "$TKH/sess" 2>/dev/null ;; status) [ -f "$TKH/sess" ] && echo "Hardware: T4 | ok" ;; *) : ;; esac; }
xin_may() { echo "xin $(basename "$TKH") $1 $S" >> "$LOG"; echo "[$S] ep_$(basename "$TKH") T4" > "$TKH/sess"; }
tra_mot() { echo "tra $(basename "$TKH")" >> "$LOG"; rm -f "$TKH/sess"; }
chup_han_muc() { echo "chup $1" >> "$LOG"; }
td_token_ok() { return 0; }
bat_ctrl_c() { :; }
quet_mo_coi_tat_ca() { :; }
py_colab() { return "${FAKE_KIEM_RC:-0}"; }                       # fz_nhan_may.py kiem
td_con_may() { [ "${FAKE_MAY_CON:-1}" = 1 ]; }
td_giay_t4() { [ -n "${FAKE_GIAY-3000}" ] && echo "${FAKE_GIAY-3000}"; }
ssh_colab() {                                                       # runs the "remote" command on this machine, /content -> $T/content
  echo "ssh ${1:0:60}" >> "$LOG"
  local c=${1//\/content\//$T/content/}
  ( cd "$T" && eval "$c" )
}
FAKE_SSH=$(declare -f ssh_colab)       # (the eval of menu.sh functions below can drag the REAL ssh_colab in: doc() is a one-liner, so its sed range runs on to the end of ssh_colab)
khoi_dong_ssh() {
  echo "khoi_dong $1" >> "$LOG"; cp "$2" "$T/cell_$1.py"
  local run=${1#04_tt} d="$T/content/thien_tai_${1#04_tt}"
  mkdir -p "$d/van" "$T/content/fz_log"
  mk_van "$d" "$run-00001" '!!' fenA; mk_van "$d" "$run-00002" '!' fenB
  echo '{"run":"x","giai_doan":"quet","che_do":"G3","thong_ke":{"the_quet":{"G3":50},"tim_duoc":{"G3:!!":1,"G3:!":1}}}' > "$d/tien_do.json"
  ( sleep "${FAKE_CELL_GIAY:-2}"
    mk_van "$d" "$run-00003" '!!' fenC
    # a soft stop file asked for by the window ends the cell too
    echo '{"run":"x","giai_doan":"xong","che_do":"G3","thong_ke":{"the_quet":{"G3":90},"tim_duoc":{"G3:!!":2,"G3:!":1}}}' > "$d/tien_do.json"
    date +%s > "$d/xong"; echo 0 > "$T/content/fz_log/04_tt$run.rc" ) &
  echo "FZ_PID=4242"
}
mk_van() {   # dir  game-id  label  fen : one game with ONE mark, as thien_tai.py writes it (game file first, then the line)
  mkdir -p "$1/van"; head -c 700 /dev/urandom > "$1/van/$2.xz"
  printf '{"v":2,"id":"%s","van":"%s","che_do":"G3","so_nuoc":80,"da_quet":80,"ket_qua":"1-0","fen_dau":"sf","dau_hieu":[{"nhan":"%s","ply":7,"fen":"%s","a8k":"a1a2","g":99.5}]}\n' "x-$2" "$2" "$3" "$4" >> "$1/ket_qua.jsonl"
}
for fn in dat_tk ten_chinh ten_tk tk_hop_le tim_tk ghi_cua_so cua_so_khac khoa_ngoai_con_han tk_dang_nhap doc so_nguyen; do
  eval "$(sed -n "/^$fn() {/,/^}/p; /^$fn() { .*}$/p" "$N/menu.sh")"
done
for fn in td_in td_home td_song td_ranh td_ds_tk td_mo_khoa_chon td_khoa_chon td_lich td_ghi td_pha td_may_bat_dau td_gen td_ctrl_d td_ngu td_doc; do
  eval "$(sed -n "/^$fn() {/,/^}/p; /^$fn() { .*}$/p" "$N/fz_tu_dong.sh")"
done
eval "$(sed -n '/^declare -gA TD_PH_TONG/p' "$N/fz_tu_dong.sh")"
eval "$FAKE_SSH"
TD_XIN_SAU=$TD/.xin_sau; TD_HB=0; TD_CO_MAY=0; LOGD=/content/fz_log; E_CL=$ENGINE
source "$N/fz_thien_tai.sh"; TD_W=$TT_W
for fn in tt_in tt_xin_mot_vong tt_lay tt_bat_run tt_theo_doi tt_tra tt_nhan_lai tt_vong tt_chay_may td_hoi_ngat td_int; do declare -F $fn >/dev/null; check '[ $? = 0 ]' "$fn defined"; done
check 'declare -f td_hoi_ngat | grep -q "Thế thiên tài"' "td_hoi_ngat is the window's own menu (no 's = stop the whole loop')"
check '! declare -f td_hoi_ngat | grep -q dung_tay' "...and it never touches the loop's global stop file"

echo "[1] asking for a machine: same rules as the loop"
: > "$LOG"
td_ranh; S=$TT_S
tt_xin_mot_vong > "$T/out1" 2>&1; rc=$?
sed 's/^/    /' "$T/out1"
check '[ $rc = 0 ] && [ "$TD_CO_MAY" = 1 ]' "a machine was obtained (rc $rc)"
check 'grep -qx "xin b1 T4 fztt" "$LOG"' "b1 (due for refill, free) is asked, under the window's own session name fztt"
check '[ "$(grep -c "^xin" "$LOG")" = 1 ]' "exactly one rental"
check '[ -f "$TD/tt_may_b1" ] && [ ! -f "$TD/may_b1" ]' "the window marks ITS machine as tt_may_b1 (the loop's may_ files are not used)"
check '[ -f "$TD/thu_b1" ]' "...and writes the shared last-try time thu_b1 like the loop"
check '[ ! -d "$TD/.khoa_chon" ]' "the shared account lock is released"
check '[ "$(cat "$CS/$$")" = "@b1:fztt" ]' "this window now holds b1 (loop windows see it as open elsewhere)"
check 'cmp -s "$TD/w_$LOOP" "$T/w_truoc" && [ "$(cat "$TD/may_b2")" = "$(cat "$T/may_b2_truoc")" ]' "the loop's w_<pid> and may_b2 files are untouched"
check '! ls "$TD"/w_* 2>/dev/null | grep -q "w_$$"' "...and this window writes no w_<pid> (it has tt_w_<pid>)"

echo "[2] nothing to take: every other account is skipped, the shared schedule is written"
tt_tra >/dev/null 2>&1                                              # give b1 back
check '[ ! -f "$TD/tt_may_b1" ] && [ ! -f "$TKG/b1/sess" ] && grep -q "^chup b1" "$LOG" && grep -q "^tra b1" "$LOG"' "returning: quota snapshot, session removed, tt_may_b1 removed"
mk b1 "$GREEN"; echo "[fz] ep1 T4" > "$TKG/b1/sess"                  # b1 is now held by someone else
mk b6 "$GREEN"; echo "[fz] ep6 T4" > "$TKG/b6/sess"
: > "$LOG"; rm -f "$TD/.xin_sau"; td_ranh
tt_xin_mot_vong > "$T/out2" 2>&1; rc=$?
check '[ $rc = 1 ] && ! grep -q "^xin" "$LOG"' "no rental when each account is open elsewhere / held / borrowed"
check 'grep -q "b3: đang mở ở cửa sổ khác" "$T/out2" && grep -q "b4: máy khác (WSL)" "$T/out2" && grep -q "b5: đang giữ máy" "$T/out2"' "the reasons are printed (window, WSL, held session)"
check '[ -s "$TD/.xin_sau" ] && [ ! -d "$TD/.khoa_chon" ]' "the shared schedule .xin_sau is written, the lock released"
: > "$LOG"
tt_xin_mot_vong > /dev/null 2>&1; rc=$?
check '[ $rc = 1 ] && ! grep -q "^xin" "$LOG"' "...and a second try before that time does not ask again"
rm -f "$TKG/b1/sess" "$TKG/b5/sess" "$TKG/b6/sess" "$TD/.xin_sau"

echo "[3] taking a machine back after the window died"
echo "$(date +%s)" > "$TD/tt_may_b6"; echo "[fztt] ep6 T4" > "$TKG/b6/sess"; td_ranh
ds=(); td_khoa_chon; td_ds_tk
tt_nhan_lai; rc=$?
td_mo_khoa_chon
check '[ $rc = 0 ] && [ "$TD_CO_MAY" = 1 ] && [ "$TT_NHAN_LAI" = 1 ] && [ "$(cat "$CS/$$")" = "@b6:fztt" ]' "tt_may_b6 + a live session: taken back, this window holds b6"
TT_NHAN_LAI=0; td_ranh; rm -f "$TD/tt_may_b6" "$TKG/b6/sess"
echo "$(date +%s)" > "$TD/tt_may_b6"; FAKE_KIEM_RC=1; td_khoa_chon; td_ds_tk
tt_nhan_lai; rc=$?; td_mo_khoa_chon; FAKE_KIEM_RC=0
check '[ $rc = 1 ] && [ ! -f "$TD/tt_may_b6" ]' "the machine is gone: not taken, the stale marker is removed"
echo "$(date +%s)" > "$TD/may_b6"; td_khoa_chon; td_ds_tk
tt_nhan_lai; rc=$?; td_mo_khoa_chon; rm -f "$TD/may_b6"
check '[ $rc = 1 ]' "a loop machine (may_b6) is never taken by this window"

echo "[3b] the three options: five criteria, generator (play-time visits), filter visits"
td_ranh
tt_hoi_tuy_chon > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 0 ] && [ "$TT_TIEU_CHI" = 0.2:0.25:0.25:0.1:0.75 ] && [ "$TT_CHE_DO" = G3,G5 ] && [ "$TT_LOC" = 200:8000 ]' "no arguments, not a terminal: the defaults 0.2:0.25:0.25:0.1:0.75 / G3,G5 / 200:8000"
tt_hoi_tuy_chon "0.15:20%:30%:0.05" "200:8000:25, 100:3000:40" "150:4000" > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 0 ] && [ "$TT_TIEU_CHI" = 0.15:0.2:0.3:0.05:0.75 ] && [ "$TT_CHE_DO" = "200:8000:25,100:3000:40" ]' "arguments: criteria 0.15:20%:30%:0.05 (percent read as a fraction), generator 200:8000:25 + 100:3000:40, filter 150:4000 (got $TT_TIEU_CHI / $TT_CHE_DO / $TT_LOC)"
check '[ "$TT_LOC" = 150:4000 ] && [ "$(tt_cu tieu_chi x)" = 0.15:0.2:0.3:0.05:0.75 ] && [ "$(tt_cu loc x)" = 150:4000 ]' "...and they are remembered in .tt_tuy_chon for the next prompt"
tt_hoi_tuy_chon "0,3" G3 > "$T/o3b" 2>&1
check '[ "$TT_TIEU_CHI" = 0.3:0.25:0.25:0.1:0.75 ] && [ "$TT_CHE_DO" = G3 ] && [ "$TT_LOC" = 150:4000 ]' "a Vietnamese decimal comma (0,3) is accepted, missing criteria take the defaults; an empty filter keeps the current one"
tt_hoi_tuy_chon "::10%" G3 > "$T/o3b" 2>&1
check '[ "$TT_TIEU_CHI" = 0.2:0.25:0.1:0.1:0.75 ]' "empty fields = defaults (::10% sets only the shallow-visit share)"
tt_hoi_tuy_chon "0.2:0.25:0.25:0.1:90%" G3 > "$T/o3b" 2>&1
check '[ "$TT_TIEU_CHI" = 0.2:0.25:0.25:0.1:0.9 ]' "the fifth number (shallow-visit share for !) can be chosen: 90%"
tt_hoi_tuy_chon "::10%" G3 > "$T/o3b" 2>&1
for bad in "abc" "-0.5" "3" "0.2:x" "0.2:2" "10%" "1:2:3:4:5" "0.2:0.25:0.5:0.1:40%"; do
  tt_hoi_tuy_chon "$bad" > "$T/o3b" 2>&1; rc=$?
  check '[ $rc = 1 ] && grep -q "tiêu chí sai" "$T/o3b" && [ "$TT_TIEU_CHI" = 0.2:0.25:0.1:0.1:0.75 ]' "criteria=$bad is refused with a reason and changes nothing"
done
tt_hoi_tuy_chon 0.2 G7 > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 1 ] && grep -q "bộ sinh ván sai" "$T/o3b" && [ "$TT_CHE_DO" = G3 ]' "an unknown generator (G7) is refused, the old one kept"
tt_hoi_tuy_chon 0.2 G3 "8000:200" > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 1 ] && grep -q "số lượt lọc phải là nông:sâu" "$T/o3b" && [ "$TT_LOC" = 150:4000 ]' "a filter with shallow >= deep (8000:200) is refused"
tt_hoi_tuy_chon 0.2 G3 "0:100" > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 1 ]' "a filter with shallow = 0 is refused"
tt_hoi_tuy_chon 0 100:3000:0 "05:08000" > "$T/o3b" 2>&1; rc=$?
check '[ $rc = 0 ] && [ "$TT_TIEU_CHI" = 0:0.25:0.25:0.1:0.75 ] && [ "$TT_CHE_DO" = 100:100:0 ] && [ "$TT_LOC" = 5:8000 ]' "dq = 0 is allowed (every better move), 100:3000:0 is normalised to 100:100:0 (no PCR: the deep count is unused), 05:08000 is read as 5:8000 (not octal)"
# the cell is filled from them
tt_hoi_tuy_chon "0.15:20%:30%:0.05" "200:8000:25,100:3000:40" "150:4000" > /dev/null 2>&1
TK=b1; dat_tk b1; S=$TT_S; echo "[fztt] ep T4" > "$TKH/sess"; TD_CO_MAY=1; FAKE_GIAY=3000
tt_bat_run 12 > /dev/null 2>&1; rc=$?
f=$T/cell_04_tt$TT_RUN.py
check '[ $rc = 0 ] && grep -q "^CHE_DO = \"200:8000:25,100:3000:40\"" "$f"' "the cell gets CHE_DO from the chosen generator"
check 'grep -q "^LOC_NONG = 150" "$f" && grep -q "^LOC_SAU = 4000" "$f" && grep -q "^TIEU_CHI = \"0.15:0.2:0.3:0.05:0.75\"$" "$f" && grep -q "^SECS = 2520" "$f"' "...LOC_NONG / LOC_SAU / TIEU_CHI, and SECS are filled in (the comments on those lines are dropped)"
check 'grep -c "^CHE_DO\|^LOC_NONG\|^LOC_SAU\|^TIEU_CHI\|^SECS\|^RUN\|^NET_N" "$f" | grep -q "^7$"' "...exactly one line each (no duplicate assignment)"
TT_TIEU_CHI=; TT_CHE_DO=; TT_LOC=
tt_bat_run 12 > /dev/null 2>&1; rc=$?
f=$T/cell_04_tt$TT_RUN.py
check '[ $rc = 0 ] && grep -q "^CHE_DO = \"G3,G5\"" "$f" && grep -q "^LOC_NONG = 200" "$f" && grep -q "^LOC_SAU = 8000" "$f" && grep -q "^TIEU_CHI = \"0.2:0.25:0.25:0.1:0.75\"$" "$f"' "options never chosen (empty): tt_bat_run falls back to G3,G5 / 200:8000 / 0.2:0.25:0.25:0.1:0.75 instead of writing empty values"
rm -f "$TKH/sess"; TD_CO_MAY=0; TT_RUN=; TK=
td_ranh

echo "[4] the cell for the machine"
td_ranh; TK=b1; dat_tk b1; S=$TT_S; echo "[fztt] ep T4" > "$TKH/sess"; TD_CO_MAY=1
: > "$LOG"; FAKE_GIAY=3000
tt_bat_run 12 > "$T/out4" 2>&1; rc=$?
check '[ $rc = 0 ] && [ "$TT_PID" = 4242 ] && [[ "$TT_RUN" =~ ^[0-9]{10}$ ]]' "started: run id $TT_RUN, pid $TT_PID"
check 'grep -qx "khoi_dong 04_tt$TT_RUN" "$LOG"' "the cell is named 04_tt<run> (found by ls on the machine)"
check 'grep -q "^SECS = 2520" "$T/cell_04_tt$TT_RUN.py" && grep -q "^RUN = \"$TT_RUN\"" "$T/cell_04_tt$TT_RUN.py" && grep -q "^NET_N = 12" "$T/cell_04_tt$TT_RUN.py"' "SECS = 3000 s quota - 8 min tail, RUN and NET_N are filled in"
check 'grep -q "^buoc=quet" "$TT_W" && grep -q "^run=$TT_RUN" "$TT_W"' "the window state file records the step and the run"
FAKE_GIAY=900
tt_bat_run 12 > /dev/null 2>&1; rc=$?
check '[ $rc = 2 ]' "15 min of quota left: not enough to be worth a run -> 2 (the caller returns the machine)"
FAKE_GIAY=; FAKE_MAY_CON=0
tt_bat_run 12 > /dev/null 2>&1; rc=$?
check '[ $rc = 3 ]' "quota unreadable and the machine is gone -> 3 (lost)"
FAKE_MAY_CON=1; FAKE_GIAY=3000

echo "[5] fetching results to the tablet (one pack zip per fetch, with the games)"
RUN=0101000001; TT_RUN=$RUN; rm -rf "$TT_TAI" "$T/content"
d=$T/content/thien_tai_$RUN; mkdir -p "$d/van" "$T/content/fz_log"
mk_van "$d" g1 '!!' f1; mk_van "$d" g2 '!' f2
echo '{"giai_doan":"quet","che_do":"G5","thong_ke":{"the_quet":{"G5":70},"tim_duoc":{"G5:!!":1,"G5:!":1}}}' > "$d/tien_do.json"
tt_lay > "$T/out5" 2>&1; rc=$?; sed "s/^/    out5: /" "$T/out5"
check '[ $rc = 0 ] && [ -z "$TT_RC" ] && [ "$TT_XONG" = chay ]' "first fetch ok, the cell still runs"
check '[ -f "$TT_TAI/goi/tt_${RUN}_0000000000.zip" ] && python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^2 ván · 1 !!  1 !  (1 gói)"' "2 games (1 !!, 1 !) stored in goi/tt_<run>_0000000000.zip"
check 'python3 -c "import sys,zipfile; z=zipfile.ZipFile(sys.argv[1]); n=sorted(z.namelist()); sys.exit(0 if n==[\"dau_hieu.jsonl\",\"g1.xz\",\"g2.xz\"] and len(z.read(\"g1.xz\"))==700 else 1)" "$TT_TAI/goi/tt_${RUN}_0000000000.zip"' "...holding both game files (700 bytes each) and dau_hieu.jsonl"
off1=$(cat "$TT_TAI/.off_$RUN")
check '[ "$off1" -gt 0 ] && [ -f "$TT_TAI/thong_ke_$RUN.json" ]' "the offset ($off1) and the statistics file are saved"
mk_van "$d" g3 '!!' f3
printf '{"v":2,"id":"x-g4","van":"g4","dau_hieu":[{"nha' >> "$d/ket_qua.jsonl"        # a half-written line: must wait
tt_lay > /dev/null 2>&1
check '[ -f "$TT_TAI/goi/tt_${RUN}_$(printf %010d "$off1").zip" ] && python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^3 ván"' "second fetch: a NEW pack with only the complete game (the half-written line waits)"
check 'python3 -c "import sys,zipfile; sys.exit(0 if sorted(zipfile.ZipFile(sys.argv[1]).namelist())==[\"dau_hieu.jsonl\",\"g1.xz\",\"g2.xz\"] else 1)" "$TT_TAI/goi/tt_${RUN}_0000000000.zip"' "...and the first pack was not rewritten"
head -c 700 /dev/urandom > "$d/van/g4.xz"
printf 'n":"!","ply":2,"fen":"f4"}]}\n' >> "$d/ket_qua.jsonl"
tt_lay > /dev/null 2>&1
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^4 ván"' "the half-written line is stored whole once it is finished (4 games in all)"
echo 7 > "$d/xong"; echo 3 > "$T/content/fz_log/04_tt$RUN.rc"
tt_lay > /dev/null 2>&1
check '[ "$TT_RC" = 3 ] && [ "$TT_XONG" = xong ]' "the cell's exit code (3) and 'xong' are read"
ssh_colab_goc=$(declare -f ssh_colab); ssh_colab() { echo "Connection refused"; return 255; }
n_antes=$(ls "$TT_TAI/goi" | wc -l); TT_LAY_LOI=0
tt_lay > /dev/null 2>&1; rc=$?
check '[ $rc = 1 ] && [ "$TT_LAY_LOI" = 1 ] && [ "$(ls "$TT_TAI/goi" | wc -l)" = "$n_antes" ]' "an ssh failure: nothing stored, the failure counter rises"
eval "$ssh_colab_goc"
printf 'g3\n' > "$TT_TAI/da_xoa.txt"
rm -f "$TT_TAI/.off_$RUN"; rm -rf "$TT_TAI/goi"
tt_lay > /dev/null 2>&1
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^3 ván"' "a game deleted in the app (da_xoa.txt) is not stored again, the other 3 are"
rm -f "$TT_TAI/da_xoa.txt"
# many games: more than one fetch is needed (30 games a fetch); all of them arrive in one tt_lay
rm -rf "$TT_TAI"; RUN=0303000003; TT_RUN=$RUN; d=$T/content/thien_tai_$RUN; mkdir -p "$d/van"; echo '{}' > "$d/tien_do.json"
for i in $(seq 1 75); do mk_van "$d" "m$i" '!' "fm$i"; done
tt_lay > /dev/null 2>&1
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^75 ván.*(3 gói)"' "75 games: tt_lay fetches again until nothing is left (3 packs of 30 + 30 + 15)"
tt_lay > /dev/null 2>&1
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^75 ván.*(3 gói)"' "...and a repeated fetch adds nothing"

echo "[6] following the cell: to its end, with a soft stop"
RUN=0202000002; TT_RUN=$RUN; rm -rf "$TT_TAI" "$T/content"; TT_CHU_KY=1; TT_DUNG=0; TT_FASE=
d=$T/content/thien_tai_$RUN; mkdir -p "$d" "$T/content/fz_log"; : > "$d/ket_qua.jsonl"; echo '{}' > "$d/tien_do.json"
( sleep 3; mk_van "$d" z1 '!!' zf1; date +%s > "$d/xong"; echo 0 > "$T/content/fz_log/04_tt$RUN.rc" ) &
TT_DUNG=1
tt_theo_doi > "$T/out6" 2>&1; rc=$?
check '[ $rc = 0 ] && [ -f "$T/content/fz_log/dung_tt_$RUN" ]' "d (TT_DUNG=1): the stop file dung_tt_<run> is created on the machine; the window waits for the cell to end"
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^1 ván"' "...and the last result written while stopping is fetched before returning"
TT_DUNG=0
echo 1 > "$T/content/fz_log/04_tt$RUN.rc"; rm -f "$d/xong"; TT_CRASH=0; TD_LOI=0
tt_theo_doi > "$T/out6b" 2>&1; rc=$?
check '[ $rc = 0 ] && [ "$TT_CRASH" = 1 ] && grep -q "ô 04t thoát lỗi (mã 1)" "$T/out6b"' "a cell that exits with a non-zero code is reported (and counted)"

echo "[7] a whole window: rent -> cell -> fetch -> return -> stop"
rm -rf "$TT_TAI" "$T/content" "$TD/tt_may_"* "$TD/.xin_sau" "$TD/nhat_ky.txt"
for b in b1 b2 b3 b4 b5 b6; do rm -f "$TKG/$b/sess"; done
rm -f "$CS/$OTHER" "$CS/$LOOP"; mk b1 "$DUE"
tt_tra_goc=$(declare -f tt_tra | sed '1s/tt_tra/tt_tra_goc/'); eval "$tt_tra_goc"
tt_tra() { tt_tra_goc; TT_DUNG=1; }                                   # end the window after the first machine is returned
td_chuan_bi() { echo "chuan_bi $1" >> "$LOG"; return 0; }
TT_CHU_KY=1; FAKE_CELL_GIAY=3; FAKE_GIAY=3000
: > "$LOG"; TD_W=$TD/w_neutral; S=fz; TK=
( tt_vong > "$T/out7" 2>&1 ) ; rc=$?
sed 's/^/    /' "$T/out7" | tail -25
check '[ $rc = 0 ]' "tt_vong returned"
check 'grep -qx "xin b1 T4 fztt" "$LOG" && grep -q "^chuan_bi 12" "$LOG" && grep -q "^khoi_dong 04_tt" "$LOG"' "b1 rented, prepared for gen12, cell started"
check 'python3 ~/fz_thien_tai.py tom_tat "$TT_TAI" | grep -q "^3 ván"' "all 3 games (2 + 1 found during the run) are on the tablet"
check 'grep -q "^chup b1" "$LOG" && grep -q "^tra b1" "$LOG" && [ ! -f "$TKG/b1/sess" ] && [ ! -f "$TD/tt_may_b1" ]' "the machine is returned after the quota snapshot, the marker removed"
check '[ ! -d "$TD/.khoa_chon" ] && [ -z "$(ls "$TD"/tt_w_* 2>/dev/null)" ]' "no lock and no state file left behind"
check 'grep -q "thiên tài" "$TD/nhat_ky.txt"' "the shared journal nhat_ky.txt gets the lines (tagged [thiên tài])"
check 'grep -q "ván mới" "$T/out7"' "the window printed the running totals"

kill "$LOOP" "$OTHER" 2>/dev/null
rm -rf "$T" "$N"
echo "RESULT: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]
