# Quet THE THIEN TAI (!!) / NUOC HAY (!) -- o cua cua so "thien tai" (menu fz -> b, `fz thien_tai`, fz_thien_tai.sh)
# Moi lan chay mot RUN rieng (o tren may ten "04_tt<RUN>", chay nen). Ma nguon: python/thien_tai.py (doc dau tep do: dinh nghia !! / !, cach hoi mang
# o 1 nut / 200 nut / 8000 nut, hai bo sinh van G3 = 200 vs 200 va G5 = PCR 75% 200 / 25% 8000, cai dat tim kiem = 04l, sinh van co nhieu Dirichlet nhu huan luyen, quet thi khong nhieu).
# Cua so tren dien thoai dien ba dong SECS / RUN / NET_N bang sed (nhu 04l), dinh ky tai ket_qua.jsonl ve (python/thien_tai.py lay), roi tra may.
# Tu chay tay: de nguyen (RUN theo gio, mang = GEN_CURRENT cua o 00, SECS 1 gio).
# Dung mem: tao tep /content/fz_log/dung_tt_<RUN> -- khong sinh them van, chi quet not cac van da sinh.
import os, subprocess, sys, time
SECS = 3600           # tong thoi gian cua lan chay (giay): het gio thi thoi bat dau dot moi
RUN = time.strftime("%m%d%H%M%S")     # ma lan chay, duy nhat tren mot may
NET_N = GEN_CURRENT   # doi mang (gen<NET_N>.fzw / .onnx da co tren may: o 02 / python/lay_mang.py)
CHE_DO = "G3,G5"      # bo sinh van = SO LUOT KHI CHOI: G3 (200 luot, khong PCR), G5 (PCR 75% 200 / 25% 8000) hoac nong:sau:% (vd 100:3000:40); nhieu bo cach nhau dau phay: xen ke tung dot
SO_VAN = 16           # so van toi da moi dot (dot dau 4 van de do toc do, ve sau tu co theo thoi gian con lai)
LUONG = 3             # so tien trinh engine quet cung luc (do T4: 1 luong 9,0k luot/s, 2 luong 12,1k, 3 luong 13,1k; moi luong ~1,1 GB RAM, T4 co 2 CPU)
ELO_CAT = 70.44       # loai nuoc kem hon nuoc nhieu luot nhat qua chung nay Elo khi BOC nuoc (nhu 04l)
LOC_NONG = 200       # so luot KHI LOC, tim nong (dieu kien "tim nong cung khong thay": a8k != a200) -- KHAC so luot tim nong luc choi (CHE_DO)
LOC_SAU = 8000        # so luot KHI LOC, tim sau (nuoc thien tai = nuoc nhieu luot nhat o day)
TIEU_CHI = "0.2:0.25:0.25:0.1:0.75"   # dq:ti_prior:ti_nong:dq_nong:ti_nong_hay de gan nhan !! / ! (cua so tren dien thoai hoi nguoi dung roi dien dong nay; xem dau python/thien_tai.py)

CURRENT_NET = f"/content/gen{NET_N}.{NET_EXT}"
THU_MUC = f"/content/thien_tai_{RUN}"
DUNG = f"/content/fz_log/dung_tt_{RUN}"
if os.path.exists(DUNG):
    os.remove(DUNG)
try:
    _bin = open(f"{E}/build-linux/custom_engine", "rb").read()
except OSError:
    _bin = b""
co_dung_mem = b"--stop-file" in _bin
co_elo_cat = b"--temp-elo-cutoff" in _bin
co_phien_phu = b"--extra-batches" in _bin and NET_EXT == "onnx"
del _bin
print("FZ_RUN=" + RUN)
print("FZ_NET_N=" + str(NET_N))
print("FZ_NET=" + NET_EXT)
print(f"FZ_TIEU_CHI={TIEU_CHI} FZ_CHE_DO={CHE_DO} FZ_LOC={LOC_NONG}/{LOC_SAU}")
if not (os.path.exists(CURRENT_NET) and os.path.getsize(CURRENT_NET) > 0):
    raise SystemExit(f"[!] Khong co {CURRENT_NET} -- chay o 02 truoc (tai gen{NET_N}.pt tu Release NN_Model va chuyen)")
if not os.path.exists(f"{E}/python/thien_tai.py"):
    raise SystemExit(f"[!] May chua co {E}/python/thien_tai.py -- chay o 02 (lay ma tu git main) roi chay lai")
if not co_dung_mem:
    raise SystemExit("[!] Binary chua co --stop-file (ban cu): chay o 02b, dua binary moi len Release.")
if ELO_CAT > 0 and not co_elo_cat:
    print("[!] Binary chua co --temp-elo-cutoff: van sinh KHONG loai nuoc sai (khac huan luyen). Chay o 02 / dua binary moi len Release.")
    ELO_CAT = 0
_provider = "fzcuda" if NET_EXT == "fzw" else "cuda"
cmd = [sys.executable, f"{E}/python/thien_tai.py", "chay", "--run", RUN, "--mang", str(NET_N), "--net", CURRENT_NET,
       "--provider", _provider, "--thu-muc", THU_MUC, "--giay", str(SECS), "--dung", DUNG, "--che-do", CHE_DO,
       "--so-van", str(SO_VAN), "--luong", str(LUONG), "--elo-cat", str(ELO_CAT), "--tieu-chi", TIEU_CHI, "--loc-nong", str(LOC_NONG), "--loc-sau", str(LOC_SAU)]
if co_phien_phu:
    cmd.append("--phien-phu")
print(" ".join(cmd), flush=True)
# Ma thoat cua python/thien_tai.py (0 = xong, 4 = engine khong dung duoc, khac = loi) phai thanh ma thoat cua IPython: vo bao o (fz_may.py) ghi no vao <o>.rc,
# cua so tren dien thoai doc de biet o xong hay loi. `sys.exit(...)` KHONG dung duoc: IPython coi moi SystemExit la loi va thoat ma 1 (do tren T4: xong that
# van ra rc 1).
sys.stdout.flush()
sys.stderr.flush()
os._exit(subprocess.call(cmd))
