# fz_thien_tai.sh -- QUET THE THIEN TAI (!!) / NUOC HAY (!) (menu fz -> b, `fz thien_tai`): chay o MOT cua so Termux RIENG, song song vong lap (v / w).
# menu.sh SOURCE ~/fz_tu_dong.sh truoc roi tep nay, va dung lai ham cua chung (xin_may, td_chuan_bi, td_chay, td_xem, td_giay_t4, td_con_may,
# chup_han_muc, tra_mot, cua_so_khac, td_khoa_chon, td_in, ...).
#
# Lam gi: giu MOT may T4 (mot tai khoan), chay o 04t (python/thien_tai.py): sinh van G3 (200 vs 200) / G5 (PCR 75% 200, 25% 8000), roi hoi MOI THE cua van
# ba lan (prior tho / 200 luot / 8000 luot, cung mang) de tim the co nuoc thien tai (!!) hoac nuoc hay (!). Dinh nghia: dau tep python/thien_tai.py.
# Cu ~45 giay tai cac VAN co the !! / ! (ca van + dau hieu: o the nao) ve Download/FairyZero/thien_tai/goi/tt_<run>_<offset>.zip (app FairyZero xem van doc o do,
# mo ca van co danh dau, gom / xoa goi trong app; xoa van trong app -> da_xoa.txt), het gio / dung thi tai not,
# chup han muc, tra may, roi xin tai khoan khac (chay mai tru khi bam Ctrl+C -> d).
#
# NGUYEN TAC XIN MAY -- y het vong lap (fz_tu_dong.sh td_xin_mot_vong), de chay duoc SONG SONG voi cac cua so v / w:
#   * chon tai khoan trong KHOA CHON CHUNG ($TD/.khoa_chon), theo thu tu fz_tu_dong.py xep; kiem + danh dau cua so (ghi_cua_so) roi moi nha khoa;
#   * bo qua tai khoan: dang mo o cua so khac, may khac (WSL) dang muon (khoa ngoai), dang giu bat ky phien may nao;
#   * dung LICH XIN CHUNG ($TD/.xin_sau, fz_tu_dong.py hen) va ghi $TD/thu_<tk> nhu vong lap (hai ben tranh nhau mot tai khoan);
#   * chup han muc truoc khi tra (ledger giong vong lap), tra may khi xong;
#   * KHONG dong den trang thai cua vong lap: dau hieu cua cua so nay la $TD/tt_w_<pid> (vong lap chi doc $TD/w_*), may cua cua so nay la $TD/tt_may_<tk>
#     (vong lap chi nhan lai $TD/may_<tk>), phien Colab ten rieng "$TT_S" (khong trung may nao cua vong lap).
# Dong cua so giua chung: may + o 04t VAN CHAY (tieu han muc) toi het gio cua o; mo lai b se NHAN LAI may do (tai not ket qua, roi tra khi xong).
# Ctrl+C: d = dung mem (o dung ngay sau the dang quet, tai not, tra may, thoat) | q = thoat ngay, may van chay | Enter = tiep tuc.

TT_S=fztt                         # ten phien Colab cua cua so nay
TT_TAI=$TAI/thien_tai             # ket qua tren may bang (app FairyZero xem van doc)
TT_W=$TD/tt_w_$$
TT_CHU_KY=${TT_CHU_KY:-45}        # giay giua hai lan tai ket qua
TT_PHUT_TOI_THIEU=${TT_PHUT_TOI_THIEU:-25}   # han muc T4 con it hon chung nay phut (sau khi tru duoi) thi khong chay, tra may
TT_PHUT_DUOI=${TT_PHUT_DUOI:-8}   # chua lai cuoi han muc: tai not + tra may
TT_DUNG=0                         # 1 = d: dung mem (o dung ngay sau the dang quet)
TT_TRA=0                          # 1 = thoat bang d: truoc khi thoat tai not ket qua va TRA may (q thi giu may)
TT_FASE=                          # xem = dang theo doi o 04t (d la dung mem); khac = dang chuan bi / xin (d thoat ngay)
TT_TIEU_CHI=${FZ_TT_TIEU_CHI:-}  # nam tieu chi gan nhan !! / ! "dq:ti_prior:ti_nong:dq_nong:ti_nong_hay", mac dinh 0.2:0.25:0.25:0.1:0.75 (xem dau python/thien_tai.py)
TT_CHE_DO=${FZ_TT_CHE_DO:-}      # bo sinh van = SO LUOT KHI CHOI: "G3,G5" (mac dinh, xen ke tung dot) hoac cac bo nong:sau:% (vd 200:8000:25 = G5, 100:3000:40)
TT_LOC=${FZ_TT_LOC:-}            # so luot KHI LOC (khac so luot tim nong luc choi): nong:sau, mac dinh 200:8000
TT_TUY_F=$TD/.tt_tuy_chon        # lan chon truoc (mac dinh cua lan hoi sau): moi dong khoa=gia tri
TT_RUN=; TT_PID=; TT_RC=; TT_XONG=; TT_NHAN_LAI=0; TT_LAY_LOI=0; TT_CRASH=0
TT_IN_T=0

# Lan chon truoc cua mot tuy chon: tt_cu <khoa> <mac dinh>.
tt_cu() { local v; v=$(sed -n "s/^$1=//p" "$TT_TUY_F" 2>/dev/null | tail -1); echo "${v:-$2}"; }
tt_luu() { local t=$TT_TUY_F.tmp; { grep -v "^$1=" "$TT_TUY_F" 2>/dev/null; echo "$1=$2"; } > "$t" 2>/dev/null && mv "$t" "$TT_TUY_F"; }

# Ba nhom tuy chon cua lan chay: nam tieu chi, bo sinh van (SO LUOT KHI CHOI), so luot KHI LOC. $1 $2 $3 = tu dong lenh `fz thien_tai <tieu chi> <bo sinh> <loc>`
# (rong = lay tu bien FZ_TT_*, khong co thi HOI neu dang o terminal, khong thi mac dinh). 1 = sai (da in ly do).
tt_hoi_tuy_chon() {
  local g=${1:-} sinh=${2:-} loc=${3:-} hoi=0 x n s p mg ms ml ra d1 d2 d3 d4 d5 c1 c2 c3 c4 c5
  [ -z "$g$sinh$loc$TT_TIEU_CHI$TT_CHE_DO$TT_LOC" ] && [ -t 0 ] && hoi=1
  g=${g:-$TT_TIEU_CHI}; sinh=${sinh:-$TT_CHE_DO}; loc=${loc:-$TT_LOC}
  if [ $hoi = 1 ]; then
    mg=$(tt_cu tieu_chi 0.2:0.25:0.25:0.1:0.75); ms=$(tt_cu che_do G3,G5); ml=$(tt_cu loc 200:8000)
    echo "${M_DAM}Bộ sinh ván${M_HET} (SỐ LƯỢT KHI CHƠI -- hai bên tự chơi bằng cài đặt này, rồi mọi thế của ván được lọc):"
    echo "  Enter = $ms (nếu nhiều bộ thì chạy xen kẽ từng đợt; G3 = 200 lượt không PCR, G5 = PCR 75% 200 / 25% 8000)."
    echo "  Gõ c để tự chọn số lượt tìm nông, số lượt tìm sâu và tỉ lệ nước tìm sâu (PCR)."
    read -rp "Chọn (Enter / c): " x || x=
    if [ "$x" = c ] || [ "$x" = C ]; then
      read -rp "  Số lượt tìm NÔNG khi chơi (Enter = 200): " n || n=; n=${n:-200}
      read -rp "  Số lượt tìm SÂU khi chơi (Enter = 8000): " s || s=; s=${s:-8000}
      read -rp "  Tỉ lệ nước tìm SÂU, % (0 = không PCR như G3; 25 = như G5; Enter = 25): " p || p=; p=${p:-25}
      sinh="$n:$s:${p//,/.}"
    elif [ -n "$x" ]; then
      sinh=$x                                   # gõ thẳng, vd 200:8000:25 hoặc G3,100:3000:40
    else
      sinh=$ms
    fi
    IFS=: read -r d1 d2 d3 d4 d5 <<<"$mg"; d5=${d5:-0.75}
    echo "${M_DAM}Năm tiêu chí gắn !! / !${M_HET} (mọi tiêu chí đều tính trên CÙNG mạng, Q là giá trị phía bên đi, từ -1 đến +1; Enter = giữ số trong ngoặc):"
    echo "  Nước thiên tài a8k = nước nhiều lượt nhất ở lần tìm SÂU; a1 = nước có prior thô cao nhất; a200 = nước tìm NÔNG chọn; đối thủ = nước tìm sâu"
    echo "  tốt nhất trong {nước nhiều lượt thứ hai, a200 nếu khác a8k}. Thế phải có a8k khác a1 và qua hai tiêu chí chung (1, 2) mới được gắn."
    echo "  ${M_DAM}1. Hiệu Q sâu${M_HET}: Q(a8k) - Q(đối thủ), cùng ở lần tìm sâu, phải >= số này (0,2 = hơn 0,1 ván điểm; tuyến tính nên không phình ở thế đã an bài như Elo)."
    read -rp "     Hiệu Q sâu tối thiểu (Enter = $d1): " c1 || c1=; c1=${c1:-$d1}
    echo "  ${M_DAM}2. Prior thô${M_HET}: P(a8k) / P(a1) phải <= số này (mạng không thấy nước đó; có thể gõ 25%)."
    read -rp "     Tỉ lệ prior tối đa (Enter = $d2): " c2 || c2=; c2=${c2:-$d2}
    echo "  ${M_DAM}3. Lượt tìm nông${M_HET} (chỉ để phân biệt !! với !): lượt tìm nông của a8k / tổng lượt tìm nông phải < số này mới là !! (gõ 25% hoặc 0,25)."
    read -rp "     Tỉ lệ lượt nông tối đa cho !! (Enter = $d3): " c3 || c3=; c3=${c3:-$d3}
    echo "  ${M_DAM}4. Tìm nông mù${M_HET} (chỉ để phân biệt !! với !): Q sâu(a8k) - Q nông(a200) phải >= số này mới là !! (-2 = bỏ điều kiện này)."
    read -rp "     Hiệu Q nông tối thiểu cho !! (Enter = $d4): " c4 || c4=; c4=${c4:-$d4}
    echo "  ${M_DAM}5. Quá lộ${M_HET} (chỉ cho !): lượt tìm nông của a8k / tổng lượt tìm nông phải < số này mới được ! (75% = tìm nông dồn từ 75% lượt vào nó thì bỏ;"
    echo "     gõ 100% để tắt; không được thấp hơn số 3)."
    read -rp "     Tỉ lệ lượt nông tối đa cho ! (Enter = $d5): " c5 || c5=; c5=${c5:-$d5}
    g="$c1:$c2:$c3:$c4:$c5"
    echo "${M_DAM}Số lượt khi LỌC${M_HET} (quét mỗi thế: 1 nút, rồi tìm nông, rồi tìm sâu -- KHÁC số lượt tìm nông lúc chơi ở trên):"
    echo "  điều kiện 'tìm nông cũng không thấy nước đó' dùng số lượt LỌC nông; nước thiên tài = nước nhiều lượt nhất ở số lượt LỌC sâu."
    read -rp "Số lượt lọc nông:sâu (Enter = $ml): " loc || loc=; loc=${loc:-$ml}
  fi
  g=${g:-0.2:0.25:0.25:0.1:0.75}; sinh=${sinh:-G3,G5}; loc=${loc:-200:8000}; loc=${loc// /:}
  ra=$(python ~/fz_thien_tai.py kiem_tieu_chi "$g" 2>&1) || { echo "${M_DO}[!] tiêu chí sai: $ra (cần dq:ti_prior:ti_nong:dq_nong:ti_nong_hay, ví dụ 0.2:0.25:25%:0.1:75%; ô trống = mặc định)${M_HET}"; return 1; }
  g=$ra
  ra=$(python ~/fz_thien_tai.py kiem_sinh "$sinh" 2>&1) || { echo "${M_DO}[!] bộ sinh ván sai: $ra${M_HET}"; return 1; }
  sinh=$ra
  if ! [[ "$loc" =~ ^[0-9]+:[0-9]+$ ]] || [ $((10#${loc%%:*})) -lt 1 ] || [ $((10#${loc%%:*})) -ge $((10#${loc##*:})) ]; then
    echo "${M_DO}[!] số lượt lọc phải là nông:sâu với 1 <= nông < sâu, ví dụ 200:8000; nhận được: $loc${M_HET}"; return 1
  fi
  TT_TIEU_CHI=$g; TT_CHE_DO=$sinh; TT_LOC=$((10#${loc%%:*})):$((10#${loc##*:}))
  tt_luu tieu_chi "$TT_TIEU_CHI"; tt_luu che_do "$TT_CHE_DO"; tt_luu loc "$TT_LOC"
  return 0
}

tt_in() {
  echo "${M_LAM}[thiên tài $(date +%H:%M)]${M_HET} $*"
  printf '%s %s %s\n' "$$" "$(date '+%d/%m %H:%M:%S')" "[thiên tài] $*" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' >> "$TD/nhat_ky.txt" 2>/dev/null
  return 0
}

# Ghi de ham cung ten cua fz_tu_dong.sh (cac ham dung chung nhu td_xem / td_ngu / td_khoa_chon goi chung): menu Ctrl+C cua vong lap co muc `s` dung CA vong lap,
# khong duoc de lot vao cua so nay.
td_hoi_ngat() {
  local x
  NGAT=0
  echo
  echo "${M_DAM}== Thế thiên tài ==${M_HET}"
  if [ "$TD_CO_MAY" = 1 ] && [ "$TT_FASE" = xem ]; then
    echo " ${M_DAM}d${M_HET}      dừng mềm: ô dừng ngay sau thế đang quét, tải nốt các ván tìm được"
    echo "        kết quả, trả máy, thoát"
    echo " ${M_DAM}q${M_HET}      thoát NGAY -- máy và ô trên Colab VẪN CHẠY"
    echo "        (tiêu hạn mức); mở lại b để nhận lại"
  elif [ "$TD_CO_MAY" = 1 ]; then
    echo " ${M_DAM}d${M_HET}      thoát: trả máy (chưa có gì để tải)"
    echo " ${M_DAM}q${M_HET}      thoát NGAY, máy VẪN giữ; mở lại b để nhận lại"
  else
    echo " ${M_DAM}d${M_HET} / ${M_DAM}q${M_HET}  thoát (chưa giữ máy)"
  fi
  echo " ${M_DAM}Enter${M_HET}  tiếp tục"
  read -rp "Chọn: " x || x=
  case "$x" in
    d|D) TT_DUNG=1; TT_TRA=1
         if [ "$TD_CO_MAY" = 1 ] && [ "$TT_FASE" = xem ]; then tt_in "đã yêu cầu dừng mềm"; else TD_THOAT=1; fi ;;
    q|Q)
      if [ "$TD_CO_MAY" = 1 ]; then
        echo "${M_VANG}Máy của $(ten_tk "$TK") VẪN CHẠY và tiêu hạn mức tới khi bạn trả (menu t) hoặc Colab thu hồi.${M_HET}"
        read -rp "Thoát thật? Gõ 'co' (Enter = ở lại): " x || x=
        [ "$x" = co ] && TD_THOAT=1
      else
        TD_THOAT=1
      fi ;;
  esac
  NGAT=0
}
TT_INT_LUC=-99
td_int() {                                   # Ctrl+C hai lan trong 3 giay = thoat ngay
  NGAT=1
  if [ $((SECONDS - TT_INT_LUC)) -le 3 ]; then
    echo; echo "${M_DO}[thoát ngay]${M_HET}"
    [ "${TD_CO_MAY:-0}" = 1 ] && echo "${M_VANG}máy của $(ten_tk "$TK") VẪN CHẠY (tiêu hạn mức): mở lại b để nhận lại, hoặc menu t để trả${M_HET}"
    [ "$(cat "$TD/.khoa_chon/pid" 2>/dev/null)" = $$ ] && rm -rf "$TD/.khoa_chon"
    exit 130
  fi
  TT_INT_LUC=$SECONDS
}

# Tra may cua cua so nay (chup han muc truoc: con giu may thi may chu con tra han muc).
tt_tra() {
  local ds x ep
  [ "$TD_CO_MAY" = 1 ] || return 0
  chup_han_muc "$TK"
  mapfile -t ds < <(colab sessions 2>/dev/null | grep "^\[$S\]")
  if [ ${#ds[@]} -eq 0 ]; then
    ep=$(cat "$TKH/.config/colab-cli/fz_may_$S.txt" 2>/dev/null)
    [ -n "$ep" ] && mapfile -t ds < <(colab sessions 2>/dev/null | grep "^\[?\] $ep ")
  fi
  for x in "${ds[@]}"; do tra_mot "$x"; done
  rm -f "$TD/tt_may_$(ten_tk "$TK")"
  tt_in "đã trả máy của $(ten_tk "$TK")"
  td_ranh
}
tt_mat_may() {
  tt_in "${M_DO}máy của $(ten_tk "$TK") đã mất${M_HET} (Colab thu hồi / hết hạn mức -- kết quả chưa tải về của máy đó mất)"
  rm -f "$TD/tt_may_$(ten_tk "$TK")"
  td_ranh
}

# Nhan lai may cua cua so nay ma cua so da chet (Termux bi giet / dong cua so): tai khoan co $TD/tt_may_<tk>, khong cua so nao dang mo no, phien $TT_S con song.
# Goi khi da giu khoa chon va da co ds. 0 = da nhan.
tt_nhan_lai() {
  local tk ten rc
  for tk in "${ds[@]}"; do
    ten=$(ten_tk "$tk")
    [ -f "$TD/tt_may_$ten" ] && tk_dang_nhap "$tk" && [ -z "$(cua_so_khac "$tk")" ] || continue
    S=$TT_S; dat_tk "$tk"
    py_colab ~/fz_nhan_may.py kiem "$S" >/dev/null 2>&1; rc=$?
    if [ $rc = 0 ]; then
      ghi_cua_so; TD_CO_MAY=1; TT_NHAN_LAI=1; td_may_bat_dau
      tt_in "nhận lại máy của cửa sổ thiên tài trước: $ten"
      return 0
    fi
    [ $rc = 1 ] && rm -f "$TD/tt_may_$ten"
  done
  return 1
}

# Mot vong xin may (nhu td_xin_mot_vong). 0 = co may (cua so nay da chuyen sang tai khoan do), 1 = chua.
tt_xin_mot_vong() {
  local ds=() muc=() tk ten loai mo_ta
  mkdir -p "$TD"
  declare -F quet_mo_coi_tat_ca >/dev/null && quet_mo_coi_tat_ca
  td_khoa_chon || return 1
  td_ds_tk
  if tt_nhan_lai; then td_mo_khoa_chon; return 0; fi
  if [ "$(date +%s)" -lt "$(td_lich)" ]; then td_mo_khoa_chon; return 1; fi
  for tk in "${ds[@]}"; do
    tk_dang_nhap "$tk" && muc+=("$(ten_tk "$tk")|$(td_home "$tk")|$(cat "$TD/thu_$(ten_tk "$tk")" 2>/dev/null)")
  done
  while IFS=$'\t' read -r -u 3 ten loai mo_ta; do
    if [ "$loai" = bo ]; then echo "   ${M_MO}bỏ qua $ten: $mo_ta${M_HET}"; continue; fi
    tk=$(tim_tk "$ten")
    touch "$TD/.khoa_chon" 2>/dev/null
    if [ -n "$(cua_so_khac "$tk")" ]; then echo "   ${M_MO}bỏ qua $ten: đang mở ở cửa sổ khác${M_HET}"; continue; fi
    if khoa_ngoai_con_han "$ten"; then echo "   ${M_MO}bỏ qua $ten: máy khác (WSL) đang dùng thử tài khoản này${M_HET}"; continue; fi
    S=$TT_S; dat_tk "$tk"
    td_token_ok "$ten" || { td_ranh; continue; }
    if [ -n "$(COLAB_TO=60 colab sessions 2>/dev/null | grep '^\[' | grep -v '^\[colab\]')" ]; then
      echo "   ${M_MO}bỏ qua $ten: đang giữ máy (không phải của cửa sổ này)${M_HET}"; continue
    fi
    ghi_cua_so
    date +%s > "$TD/thu_$ten"
    tt_in "xin T4: ${M_DAM}$ten${M_HET} ($mo_ta)"
    if xin_may T4; then
      TD_CO_MAY=1; td_may_bat_dau
      date +%s > "$TD/tt_may_$ten"
      td_mo_khoa_chon; return 0
    fi
    td_ranh
    if [ $NGAT = 1 ]; then
      td_mo_khoa_chon; td_hoi_ngat
      [ $TD_THOAT = 1 ] && return 1
      td_khoa_chon || return 1
    fi
  done 3< <(python ~/fz_tu_dong.py xep "${muc[@]}")
  muc=()
  for tk in "${ds[@]}"; do
    tk_dang_nhap "$tk" && muc+=("$(ten_tk "$tk")|$(td_home "$tk")|$(cat "$TD/thu_$(ten_tk "$tk")" 2>/dev/null)")
  done
  if ! python ~/fz_tu_dong.py hen "${muc[@]}" > "$TD_XIN_SAU.t" 2>/dev/null || [ ! -s "$TD_XIN_SAU.t" ]; then
    printf '%s\t%s\n' $(( $(date +%s) + 600 )) "10 phút (không tính được lịch)" > "$TD_XIN_SAU.t"
  fi
  mv "$TD_XIN_SAU.t" "$TD_XIN_SAU"
  td_mo_khoa_chon
  return 1
}
# Cho toi lich xin may chung. 1 = nguoi dung chon thoat.
tt_cho_lich() {
  local t bao=0
  while :; do
    [ $TD_THOAT = 1 ] && return 1
    t=$(td_lich)
    [ "$(date +%s)" -ge "$t" ] && return 0
    if [ $bao = 0 ]; then
      tt_in "chưa xin được máy -- xin lại lúc ${M_DAM}$(date -d "@$t" +%H:%M 2>/dev/null || echo "?")${M_HET} ($(cut -f2 "$TD_XIN_SAU" 2>/dev/null))"
      bao=1
    fi
    td_ngu 10 || return 1
  done
}

# Tai ket qua moi cua RUN $TT_RUN ve may bang. 0 = tai duoc (TT_RC = ma thoat cua o neu o da ket thuc, TT_XONG = xong | chay), 1 = loi (ssh / may chua co ma moi).
tt_lay() {
  # Tai ket qua tu may Colab ve may bang: moi lan toi da ~30 van (kem tep van); con nua thi tai tiep (toi da 20 lan trong mot goi tt_lay).
  local tam=$TD/.tt_lay_$$ off off_moi r n hai mot dong nd st con lan=0 nd_t=0 hai_t=0 mot_t=0 co=0
  while :; do
    lan=$((lan + 1))
    off=$(python ~/fz_thien_tai.py off "$TT_TAI" "$TT_RUN" 2>/dev/null); off=${off:-0}
    ssh_colab "python3 $E_CL/python/thien_tai.py lay /content/thien_tai_$TT_RUN $off; echo FZ_TT_RC=\$(cat $LOGD/04_tt$TT_RUN.rc 2>/dev/null)" < /dev/null > "$tam" 2>/dev/null
    if ! grep -q '^FZ_TT_XONG' "$tam"; then
      rm -f "$tam"
      TT_LAY_LOI=$((TT_LAY_LOI + 1))
      return 1
    fi
    TT_RC=$(sed -n 's/^FZ_TT_RC=//p' "$tam" | tail -1)
    TT_XONG=$(sed -n 's/^FZ_TT_XONG //p' "$tam" | head -1)
    con=$(sed -n 's/^FZ_TT_CON //p' "$tam" | head -1)
    r=$(grep -v '^FZ_TT_RC=' "$tam" | python ~/fz_thien_tai.py nhan "$TT_TAI" "$TT_RUN" 2>&1)
    rm -f "$tam"
    n=$(sed -n 's/^FZ_TT_NHAN //p' <<<"$r")
    if [ -z "$n" ]; then
      TT_LAY_LOI=$((TT_LAY_LOI + 1))
      tt_in "${M_VANG}[!] chưa lưu được kết quả tải về${M_HET}: $(tail -1 <<<"$r")"
      return 1
    fi
    TT_LAY_LOI=0
    read -r nd hai mot off_moi st <<<"$n"
    nd_t=$((nd_t + ${nd:-0})); hai_t=$((hai_t + ${hai:-0})); mot_t=$((mot_t + ${mot:-0}))
    dong=$(sed -n 's/^FZ_TT_DONG //p' <<<"$r")
    # con du lieu chua tai (bi cat theo gioi han moi lan) va offset da nhich len: tai tiep
    if [ "${con:-0}" -gt 0 ] && [ "${off_moi:-0}" -gt "$off" ] && [ "$lan" -lt 20 ]; then continue; fi
    break
  done
  if [ "$nd_t" -gt 0 ] || [ $((SECONDS - TT_IN_T)) -ge 300 ]; then
    TT_IN_T=$SECONDS
    tt_in "${nd_t} ván mới (${hai_t} !!, ${mot_t} !) · ${dong:-...} · $(python ~/fz_thien_tai.py tom_tat "$TT_TAI" 2>/dev/null)"
  fi
  td_ghi buoc=quet
  return 0
}

# Khoi dong o 04t tren may cua cua so nay (SECS theo han muc con lai). 0 = dang chay (TT_RUN, TT_PID), 1 = loi tam, 2 = het han muc (chua tra may), 3 = mat may, 4 = q.
tt_bat_run() {
  local g=$1 secs o04t f out pid run ng=${TT_TIEU_CHI:-0.2:0.25:0.25:0.1:0.75} cd=${TT_CHE_DO:-G3,G5} lc=${TT_LOC:-200:8000}
  secs=$(td_giay_t4)
  if [ -z "$secs" ]; then
    td_con_may || return 3
    tt_in "không đọc được hạn mức -- thử lại sau 1 phút"; td_ngu 60 || return 4; return 1
  fi
  secs=$((secs - TT_PHUT_DUOI * 60))
  if [ $secs -lt $((TT_PHUT_TOI_THIEU * 60)) ]; then
    tt_in "$(ten_tk "$TK"): hạn mức còn $(( (secs + TT_PHUT_DUOI * 60) / 60 )) phút T4 (< $((TT_PHUT_TOI_THIEU + TT_PHUT_DUOI)) phút) -> trả máy"
    return 2
  fi
  o04t=$(ls "$D"/04t_*.py 2>/dev/null | head -1)
  [ -n "$o04t" ] || { tt_in "${M_DO}[!] thiếu ô 04t trên điện thoại (bash ~/lay_ve.sh)${M_HET}"; TD_LOI=1; return 1; }
  run=$(date +%m%d%H%M%S)
  f=$TD/o_$$/$(basename "$o04t")
  mkdir -p "$TD/o_$$"
  q='"'
  sed -E "0,/^CHE_DO = .*/s//CHE_DO = $q$cd$q/; 0,/^LOC_NONG = .*/s//LOC_NONG = ${lc%%:*}/; 0,/^LOC_SAU = .*/s//LOC_SAU = ${lc##*:}/; 0,/^SECS = [0-9]+.*/s//SECS = $secs/; 0,/^RUN = .*/s//RUN = \"$run\"/; 0,/^NET_N = .*/s//NET_N = $g/; 0,/^TIEU_CHI = .*/s//TIEU_CHI = $q$ng$q/" "$o04t" > "$f"
  tt_in "04t trên $(ten_tk "$TK"): mạng gen$g, mã $run, tiêu chí $ng, sinh ván $cd, lọc $lc, chạy tối đa $((secs / 60)) phút"
  out=$(khoi_dong_ssh "04_tt$run" "$f") || { td_con_may || return 3; return 1; }
  pid=$(sed -n 's/^FZ_PID=//p' <<<"$out")
  [ -n "$pid" ] || { echo "$out" | tail -3; td_con_may || return 3; return 1; }
  TT_RUN=$run; TT_PID=$pid; TT_RC=; TT_XONG=; TT_LAY_LOI=0
  td_ghi gen="$g" buoc=quet run="$run"
  return 0
}

# Theo doi o 04t: moi $TT_CHU_KY giay tai ket qua moi. 0 = o ket thuc (da tai not), 3 = mat may, 4 = q.
tt_theo_doi() {
  local dung_gui=0 ket=0 i
  TT_FASE=xem
  while :; do
    if [ $NGAT = 1 ]; then td_hoi_ngat; [ $TD_THOAT = 1 ] && return 4; fi
    if [ $TT_DUNG = 1 ] && [ $dung_gui = 0 ]; then
      if ssh_colab "touch $LOGD/dung_tt_$TT_RUN" < /dev/null 2>/dev/null; then dung_gui=1; tt_in "đã gửi lệnh dừng mềm tới ô 04t (dừng ngay sau thế đang quét)"; fi
    fi
    if tt_lay; then
      if [ -n "$TT_RC" ] || [ "$TT_XONG" = xong ]; then ket=1; fi
    elif [ $TT_LAY_LOI -ge 3 ]; then
      td_con_may || return 3
      if [ $TT_LAY_LOI -ge 6 ]; then
        tt_in "${M_DO}[!] $TT_LAY_LOI lần liền không tải được kết quả (máy còn): xem log ô 04t trên máy -- ssh: tail $LOGD/04_tt$TT_RUN.log${M_HET}"
        TT_LAY_LOI=0
      fi
    fi
    if [ $ket = 1 ]; then
      for i in 1 2 3; do tt_lay && break; sleep 5; done          # lan cuoi: o da xong nen ket_qua.jsonl khong con doi
      if [ -n "$TT_RC" ] && [ "$TT_RC" != 0 ]; then
        TT_CRASH=$((TT_CRASH + 1))
        tt_in "${M_DO}[!] ô 04t thoát lỗi (mã $TT_RC)${M_HET} -- xem: ssh tail $LOGD/04_tt$TT_RUN.log (lần $TT_CRASH/3)"
        if [ "$TT_RC" = 4 ]; then       # python/thien_tai.py chay: engine khong dung duoc (binary Release cu): thu lai cung vo ich, dung ngay
          tt_in "${M_DO}[!] Mã 4 = engine trên máy không quét được (binary Release cũ, chưa có nneval policy / chạy mạng .fzw ở --uci-nn): cần binary mới (bien_dich_linux_cuda.bat rồi đưa lên Release).${M_HET}"
          TD_LOI=1
        fi
        [ $TT_CRASH -ge 3 ] && TD_LOI=1
      else
        TT_CRASH=0
      fi
      return 0
    fi
    td_ngu "$TT_CHU_KY" || return 4
  done
}

# May vua nhan lai: tai not moi lan chay con tren may; con o dang chay thi theo doi tiep. In ra (qua bien) TT_RUN / TT_PID cua o dang chay.
tt_khoi_phuc() {
  local out l kieu run pid
  out=$(ssh_colab "for d in /content/thien_tai_*; do [ -d \"\$d\" ] || continue; r=\${d##*_}; if [ -f \$d/xong ]; then echo FZ_TT_RUN xong \$r; else echo FZ_TT_RUN chay \$r \$(cat $LOGD/04_tt\$r.pid 2>/dev/null); fi; done; echo FZ_TT_DS_XONG" < /dev/null 2>/dev/null)
  grep -q FZ_TT_DS_XONG <<<"$out" || return 1
  TT_RUN=; TT_PID=
  while read -r _ kieu run pid; do
    [ -n "$run" ] || continue
    TT_RUN=$run
    tt_lay
    if [ "$kieu" = chay ] && [ -n "$pid" ] && [ "$(ssh_colab "python3 $LOGD/fz_may.py trang_thai 04_tt$run $pid" < /dev/null 2>/dev/null)" = chay ]; then
      TT_PID=$pid; TT_RC=; TT_XONG=; DANG_RUN=$run
    fi
  done < <(grep '^FZ_TT_RUN ' <<<"$out")
  TT_RUN=${DANG_RUN:-}
  return 0
}

# Mot may: chuan bi (02) -> o 04t -> theo doi -> tai not -> tra may. 0 = xong (may da tra), 2 = loi khong tu sua duoc, 3 = mat may, 4 = q.
tt_chay_may() {
  local g rc ra tt
  TD_THOAT=${TD_THOAT:-0}
  g=$(td_gen)
  [[ "$g" =~ ^[0-9]+$ ]] || { tt_in "${M_DO}[!] không đọc được GEN_CURRENT trong 00_cau_hinh.py${M_HET}"; return 2; }
  DANG_RUN=
  if [ $TT_NHAN_LAI = 1 ]; then
    TT_NHAN_LAI=0; TT_FASE=chuan_bi
    tt_khoi_phuc || { td_con_may || return 3; tt_in "không đọc được các lần chạy trên máy -- trả máy"; tt_tra; return 0; }
    if [ -z "$TT_RUN" ]; then tt_tra; return 0; fi
    tt_theo_doi; rc=$?
    case $rc in 0) tt_tra; return 0 ;; *) return $rc ;; esac
  fi
  while :; do
    TT_FASE=chuan_bi
    td_ghi gen="$g" buoc=chuan_bi
    td_chuan_bi "$g"; rc=$?
    case $rc in
      0) break ;;
      1) td_chuan_bi_loi; [ "$TD_CO_MAY" = 0 ] && { rm -f "$TD/tt_may_$(ten_tk "$TK")"; return 0; }
         [ $TD_THOAT = 1 ] && return 4 ;;
      2) return 2 ;;
      3) tt_mat_may; return 3 ;;
      *) return 4 ;;
    esac
  done
  while :; do
    if [ $TT_DUNG = 1 ]; then tt_tra; return 0; fi
    tt_bat_run "$g"; rc=$?
    case $rc in
      0) break ;;
      1) [ "${TD_LOI:-0}" = 1 ] && return 2
         td_ngu 20 || return 4 ;;
      2) tt_tra; return 0 ;;
      3) tt_mat_may; return 3 ;;
      *) return 4 ;;
    esac
  done
  tt_theo_doi; rc=$?
  case $rc in
    0) tt_tra; return 0 ;;
    3) tt_mat_may; return 3 ;;
    *) return $rc ;;
  esac
}

tt_bat_dau() {
  local hai mot lan
  mkdir -p "$TD" "$TT_TAI"
  clear
  echo "${M_DAM}== Thế thiên tài (!! nước thiên tài, ! nước hay) ==${M_HET}"
  echo "Mạng: gen$(td_gen) · hai bộ sinh ván G3 (200 vs 200) và G5 (PCR 75% 200 / 25% 8000), quét MỌI thế bằng 1 nút / 200 nút / 8000 nút."
  echo "Kết quả: $TT_TAI (app FairyZero xem ván -> Thế thiên tài). Hiện có: $(python ~/fz_thien_tai.py tom_tat "$TT_TAI" 2>/dev/null)"
  echo "Chạy cùng lúc với vòng lặp v / w được: dùng tài khoản chưa ai mở, theo cùng lịch xin máy. Ctrl+C = d (dừng mềm) / q (thoát, máy vẫn chạy)."
  echo
  [ -f ~/fz_thien_tai.py ] || { echo "[!] Thiếu ~/fz_thien_tai.py -- chạy: bash ~/lay_ve.sh"; return 1; }
  tt_hoi_tuy_chon "${1:-}" "${2:-}" "${3:-}" || return 1
  echo "Lần chạy này: tiêu chí ${M_DAM}$TT_TIEU_CHI${M_HET} (hiệu Q sâu : prior : lượt nông !! : hiệu Q nông !! : lượt nông !) · bộ sinh ván ${M_DAM}$TT_CHE_DO${M_HET} (nong:sau:%) · lọc ${M_DAM}$TT_LOC${M_HET} lượt (nông:sâu)."
  echo "  (đổi: chạy lại b, hoặc đặt thẳng: fz thien_tai <tiêu chí> <bộ sinh ván> <lọc>, ví dụ fz thien_tai 0.2:0.25:25%:0.1:75% 200:8000:25 200:8000)"
  [ -n "$(ls "$D"/04t_*.py 2>/dev/null)" ] || { echo "[!] Thiếu ô 04t_thien_tai.py -- chạy: bash ~/lay_ve.sh"; return 1; }
  return 0
}

tt_vong() {                                  # $1 $2 $3 = nam tieu chi, bo sinh van, so luot loc (tuy chon, rong = hoi)
  local rc S0=$S TK0=$TK W0=$TD_W
  TD_W=$TT_W
  TD_THOAT=0; TD_LOI=0; TT_DUNG=0; TT_TRA=0; TD_CO_MAY=0; TT_NHAN_LAI=0; TT_CRASH=0; TD_TRONG_LA=0
  KHONG_HOI=1; bat_ctrl_c
  trap 'rm -f "$CS/$$" "$TT_W" "$TD/.w_$$.tmp" "$TD/.luong_$$" "$TD/.tt_lay_$$"; rm -rf "$TD/o_$$"' EXIT
  tt_bat_dau "${1:-}" "${2:-}" "${3:-}" || { KHONG_HOI=; bat_ctrl_c; TD_W=$W0; return 1; }
  NGAT=0
  S=$TT_S
  td_ranh
  td_ghi buoc=xin
  while [ $TD_THOAT = 0 ] && [ $TD_LOI = 0 ] && [ $TT_DUNG = 0 ]; do
    if [ $NGAT = 1 ]; then td_hoi_ngat; [ $TD_THOAT = 1 ] || [ $TT_DUNG = 1 ] && break; fi
    if [ "$TD_CO_MAY" = 0 ]; then
      TT_FASE=xin
      td_ghi buoc=xin
      tt_xin_mot_vong || { tt_cho_lich || break; continue; }
    fi
    tt_chay_may; rc=$?
    case $rc in
      2) TD_LOI=1 ;;
      4) TD_THOAT=1 ;;
    esac
  done
  # Dung vi loi hoac bang d ma con giu may: tai not ket qua con tren may roi tra (khong de may mo coi tieu han muc). q: giu may.
  if [ "$TD_CO_MAY" = 1 ] && { [ $TD_THOAT = 0 ] || [ $TT_TRA = 1 ]; }; then
    [ -n "$TT_RUN" ] && tt_lay >/dev/null 2>&1
    tt_tra
  fi
  rm -f "$TT_W"
  echo
  if [ $TD_THOAT = 1 ] && [ "$TD_CO_MAY" = 1 ]; then
    tt_in "${M_VANG}thoát -- máy của $(ten_tk "$TK") VẪN CHẠY${M_HET} (mở lại b để nhận lại, hoặc t để trả)"
  elif [ $TD_LOI = 1 ]; then
    tt_in "${M_DO}dừng vì lỗi ở trên${M_HET}"
    [ "$TD_CO_MAY" = 1 ] && tt_in "máy của $(ten_tk "$TK") vẫn giữ (t để trả)"
  else
    tt_in "đã dừng"
  fi
  td_ranh
  KHONG_HOI=; bat_ctrl_c
  TD_W=$W0; S=$S0; dat_tk "$TK0"
  return 0
}
