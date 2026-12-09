# -*- coding: utf-8 -*-
"""thu_thien_tai_t4.py -- THU TREN T4 THAT o quet the thien tai (04t / python/thien_tai.py), chay bang ~/chay_t4_thu.py trong WSL:

  python3 ~/chay_t4_thu.py custom_engine/scripts/thu_thien_tai_t4.py --can-phut 45 --timeout 3300 --tep /tmp/tt_t4.tgz:/content/tt_t4.tgz

tgz = custom_engine/scripts/colab_cells/*.py + custom_engine/python/thien_tai.py (chua nam tren GitHub).
Ma engine / lay_mang lay that tu nhanh BRANCH (o 02 that); thien_tai.py, o 04t, fz_may.py lay tu tgz.

  A. o 02 that: may moi co mang gen<GEN> (.fzw) va binary Release.
  B. THAM CHIEU: o 04l that (sinh du lieu huan luyen) mot minh ~100 giay -> nps cua huan luyen tren may nay.
  C. o 04t that voi cac cai dat khac nhau (CHE_DO, LUONG, ...), moi lan SECS giay: so THE quet moi giay (on dinh), so luot ~ the x luot loc,
     GPU ban, RAM, so van / the co !! / !, giay moi van; ket qua in bang.
  D. `thien_tai.py lay` tren ket qua that: dinh dang chuyen ve, kich thuoc; in giua dau hieu de dua ve PC chay duong ong that (fz_thien_tai.nhan -> goi -> app).
"""
import base64
import glob
import json
import os
import re
import shutil
import subprocess
import tarfile
import threading
import time

BRANCH = "luat-moi"
GEN = 687   # mang Release con ton tai (vong lap xoa dan mang cu: 684 da bi go sau lan do dau)
C = "/content"
E = f"{C}/chess_variant_engine/custom_engine"
LOGD = f"{C}/fz_log"
T0 = time.time()
SECS = 200
THAM_CHIEU = False    # True: do them nps cua o 04l (Release roi binary moi) truoc khi quet; False: chi chep binary moi
# (ten, che do, luong, giay, so luot loc (nong, sau)); lan do 2026-12-09 (moi lan 200 giay, luong 1/2/3, G5, 100:3000:40) xem Walkthrough
KE_HOACH = [("f_g3_l3", "G3", 3, 420, (200, 8000)), ("g_g5_l3", "G5", 3, 420, (200, 8000)), ("h_g3_l4", "G3", 4, 300, (200, 8000))]
KQ = []
MAU = []


def log(*a):
    print(f"[{time.time() - T0:6.0f}s]", *a, flush=True)


def shq(s):
    return "'" + s.replace("'", "'\"'\"'") + "'"


def sh(cmd, timeout=900):
    p = subprocess.run(["bash", "-c", f"timeout -k 5 {timeout} bash -c {shq(cmd)}"], capture_output=True, text=True, errors="replace")
    return p.returncode, p.stdout + p.stderr


os.makedirs(f"{C}/cells", exist_ok=True)
with tarfile.open(f"{C}/tt_t4.tgz") as t:
    t.extractall(f"{C}/cells")
CELLS = {}
for p in glob.glob(f"{C}/cells/**/*.py", recursive=True):
    b = os.path.basename(p)
    k = b[:2]
    if b.startswith(("02b", "02c", "04l", "04t")):
        k = b[:3]
    CELLS[k] = p


def ghep(ten_o, edits=()):
    src = open(CELLS["00"], encoding="utf-8").read()
    src = re.sub(r"^GEN_CURRENT = .*$", f"GEN_CURRENT = {GEN}", src, flags=re.M)
    body = open(CELLS[ten_o], encoding="utf-8").read()
    if ten_o == "02":
        body = body.replace("-b main", f"-b {BRANCH}").replace("origin main", f"origin {BRANCH}")
    for pat, rep in edits:
        body = re.sub(pat, rep, body, flags=re.M)
    return src + "\n" + body


def cell_sync(ten_o, edits=(), timeout=1500, ten_log=None):
    f = f"{C}/t_{ten_log or ten_o}.ipy"
    open(f, "w", encoding="utf-8").write(ghep(ten_o, edits))
    t = time.time()
    rc, out = sh(f"cd {C} && python3 -m IPython --no-banner --colors=NoColor {f} 2>&1", timeout=timeout)
    open(f"{C}/t_{ten_log or ten_o}.log", "w").write(out)
    log(f"   o {ten_o}: {time.time() - t:.0f} s, rc {rc}")
    return rc, out


def chuan_bi_fz_may():
    os.makedirs(LOGD, exist_ok=True)
    shutil.copy(glob.glob(f"{C}/cells/**/fz_may.py", recursive=True)[0], f"{LOGD}/fz_may.py")
    json.dump(dict(os.environ), open(f"{LOGD}/env.json", "w"))


def khoi_dong(o, ma):
    r = subprocess.run(["python3", f"{LOGD}/fz_may.py", "khoi_dong", o], input=base64.b64encode(ma.encode()).decode(),
                       capture_output=True, text=True)
    m = re.search(r"FZ_PID=(\d+)", r.stdout)
    return int(m.group(1)) if m else None, r.stdout.strip()


def trang_thai(o):
    try:
        pid = open(f"{LOGD}/{o}.pid").read().strip()
    except OSError:
        return "?"
    return subprocess.run(["python3", f"{LOGD}/fz_may.py", "trang_thai", o, pid], capture_output=True, text=True).stdout.strip()


def nps_log(o):
    try:
        t = open(f"{LOGD}/{o}.log", errors="replace").read()
    except OSError:
        return None
    m = re.findall(r"\[nhip\] t=(\d+)s\s+(\d+) van dang chay\s+(\d+) nps", t)
    return (int(m[-1][2]), int(m[-1][1])) if m else None


# ---- lay mau RAM / GPU + so the da quet theo thoi gian ----
MAU_RUN = True
THU_MUC_DANG = [None]
TIEN_DO = []          # (t, tong the quet, tong van quet)


def lay_mau():
    while MAU_RUN:
        try:
            mem = {k: int(v.split()[0]) for k, v in (l.split(":") for l in open("/proc/meminfo"))}
            used = (mem["MemTotal"] - mem["MemAvailable"]) / 1024
            g = subprocess.run("nvidia-smi --query-gpu=memory.used,utilization.gpu --format=csv,noheader,nounits",
                               shell=True, capture_output=True, text=True).stdout.strip().split(",")
            MAU.append((time.time(), used, int(g[0]), int(g[1])))
            td = THU_MUC_DANG[0]
            if td:
                try:
                    d = json.load(open(os.path.join(td, "tien_do.json")))
                    the = sum(d.get("thong_ke", {}).get("the_quet", {}).values())
                    TIEN_DO.append((time.time(), the, sum(d.get("van_quet", {}).values())))
                except (OSError, ValueError):
                    pass
        except Exception:
            pass
        time.sleep(3)


def tom_tat(t0, t1):
    m = [x for x in MAU if t0 <= x[0] <= t1]
    if not m:
        return None
    return dict(ram_mb=max(x[1] for x in m), gpu_mib=max(x[2] for x in m), gpu_ban=sum(x[3] for x in m) / len(m))


log("may:", sh("nvidia-smi --query-gpu=name,memory.total --format=csv,noheader; free -m | sed -n 2p; nproc")[1].strip().replace("\n", " | "))

# ------------------------------------------------------------------------------------------------------------------- A. o 02
print("\n##### A. o 02 that (nhanh %s)" % BRANCH, flush=True)
rc, out = cell_sync("02")
print("\n".join(out.strip().splitlines()[-6:]), flush=True)
KQ.append(("A 02 xong, FZ_NET=fzw", rc == 0 and "FZ_NET=fzw" in out))
shutil.copy(glob.glob(f"{C}/cells/**/thien_tai.py", recursive=True)[0], f"{E}/python/thien_tai.py")
chuan_bi_fz_may()
threading.Thread(target=lay_mau, daemon=True).start()

# ------------------------------------------------------------------------------------------------------------------- B. tham chieu
EXE = f"{E}/build-linux/custom_engine"
NEW = f"{C}/new_engine"


def tham_chieu(run):
    """o 04l (sinh du lieu huan luyen) mot minh ~140 giay -> (nps, so van song song), may."""
    O4 = ghep("04l")
    t = re.sub(r"^SECS = .*$", "SECS = 600", O4, flags=re.M)
    t = re.sub(r"^RUN = .*$", f'RUN = "{run}"', t, flags=re.M)
    t = re.sub(r"^NET_N = .*$", f"NET_N = {GEN}", t, flags=re.M)
    tb0 = time.time()
    pid, o = khoi_dong(f"04_{run}", t)
    log("   04l khoi dong:", pid, o[:100])
    nps = None
    for _ in range(60):
        time.sleep(5)
        n = nps_log(f"04_{run}")
        if n and time.time() - tb0 > 100:
            nps = n
            break
    time.sleep(25)
    nps = nps_log(f"04_{run}") or nps
    mt = tom_tat(tb0 + 60, time.time())
    log(f"   THAM CHIEU {run} nps (huan luyen, nhieu van song song):", nps, mt)
    open(f"{LOGD}/dung_{run}", "w").close()
    tw = time.time()
    while trang_thai(f"04_{run}") == "chay" and time.time() - tw < 300:
        time.sleep(3)
    log("   04l thoat sau", f"{time.time() - tw:.0f} s")
    if trang_thai(f"04_{run}") == "chay":
        sh("pkill -f 'custom_engine.*--selfplay' || true")
    return nps


print("\n##### B. THAM CHIEU: o 04l (sinh du lieu huan luyen) mot minh", flush=True)
print("   binary Release:", sh(f"sha256sum {EXE} | cut -c1-8")[1].strip(), flush=True)
nps_ref = tham_chieu("ref") if THAM_CHIEU else None
if os.path.exists(NEW):
    shutil.copy(NEW, EXE)
    os.chmod(EXE, 0o755)
    print("   binary MOI (dung cho scan va tham chieu thu hai):", sh(f"sha256sum {EXE} | cut -c1-8")[1].strip(), flush=True)
    nps_ref2 = tham_chieu("ref2") if THAM_CHIEU else None
else:
    nps_ref2 = None

# ------------------------------------------------------------------------------------------------------------------- C. o 04t
print("\n##### C. o 04t that, nhieu cai dat", flush=True)
O4T = ghep("04t")
BANG = []


def chay_04t(ten, che_do, luong, so_van=16, secs=SECS, loc=(200, 8000)):
    run = "t" + ten
    td = f"{C}/thien_tai_{run}"
    edits = [(r"^SECS = .*$", f"SECS = {secs}"), (r"^RUN = .*$", f'RUN = "{run}"'), (r"^NET_N = .*$", f"NET_N = {GEN}"),
             (r'^CHE_DO = .*$', f'CHE_DO = "{che_do}"'), (r"^LUONG = .*$", f"LUONG = {luong}"), (r"^SO_VAN = .*$", f"SO_VAN = {so_van}"),
             (r"^LOC_NONG = .*$", f"LOC_NONG = {loc[0]}"), (r"^LOC_SAU = .*$", f"LOC_SAU = {loc[1]}")]
    src = ghep("04t", edits)
    f = f"{C}/t_{run}.ipy"
    open(f, "w", encoding="utf-8").write(src)
    THU_MUC_DANG[0] = td
    del TIEN_DO[:]
    t0 = time.time()
    rc, out = sh(f"cd {C} && python3 -m IPython --no-banner --colors=NoColor {f} 2>&1", timeout=secs + 420)
    t1 = time.time()
    THU_MUC_DANG[0] = None
    open(f"{C}/t_{run}.log", "w").write(out)
    try:
        d = json.load(open(os.path.join(td, "tien_do.json")))
    except (OSError, ValueError):
        d = {}
    tk = d.get("thong_ke", {})
    the = sum(tk.get("the_quet", {}).values())
    # toc do on dinh: giua luc co the quet dau tien va luc cuoi
    tp = [x for x in TIEN_DO if x[1] > 0]
    toc = None
    if len(tp) >= 3:
        a, b = tp[0], tp[-1]
        if b[0] > a[0]:
            toc = (b[1] - a[1]) / (b[0] - a[0])
    mt = tom_tat(t0, t1)
    tim = tk.get("tim_duoc", {})
    row = dict(ten=ten, che_do=che_do, luong=luong, rc=rc, giay=round(t1 - t0), the=the, van=sum(d.get("van_quet", {}).values()),
               van_dh=sum(d.get("van_co_dau_hieu", {}).values()), toc_the_s=None if toc is None else round(toc, 2),
               the_h=None if toc is None else round(toc * 3600), tim={k: v for k, v in tim.items()}, giay_van=d.get("giay_van"),
               giay_sinh=round(d.get("giay_sinh", 0)), van_sinh=d.get("van_sinh"), loi=d.get("loi"), may=mt, giai_doan=d.get("giai_doan"))
    BANG.append(row)
    log("   ->", json.dumps(row, ensure_ascii=False))
    tail = [l for l in out.strip().splitlines() if "[thien_tai]" in l][-4:]
    print("\n".join("      " + l[:230] for l in tail), flush=True)
    return row


for _ten, _cd, _lg, _gi, _loc in KE_HOACH:
    chay_04t(_ten, _cd, _lg, secs=_gi, loc=_loc)

MAU_RUN = False

# ------------------------------------------------------------------------------------------------------------------- D. lay
print("\n##### D. thien_tai.py lay tren ket qua that", flush=True)
cu = [r for r in BANG if r["van_dh"]]
chon = max(cu, key=lambda r: r["van_dh"]) if cu else None
if chon:
    td = f"{C}/thien_tai_t{chon['ten']}"
    t = time.time()
    p = subprocess.run(["python3", f"{E}/python/thien_tai.py", "lay", td, "0"], capture_output=True, text=True, errors="replace")
    dt = time.time() - t
    log(f"   lay: {dt:.1f} s, rc {p.returncode}, {len(p.stdout)} byte, dong dau: {p.stdout[:120]!r}")
    heads = [l[:80] for l in p.stdout.splitlines() if l.startswith("FZ_TT_")]
    log("   cac dong FZ_TT_:", heads[:12])
    if len(p.stdout) < 3_500_000:
        print("=====LAY_BEGIN " + chon["ten"], flush=True)
        print(p.stdout, flush=True)
        print("=====LAY_END", flush=True)
else:
    log("   khong co van nao co dau hieu trong cac lan chay: khong thu `lay`")

# ------------------------------------------------------------------------------------------------------------------- tong ket
print("\n" + "=" * 100)
print(f"THAM CHIEU 04l (huan luyen): nps {nps_ref} (binary Release), {nps_ref2} (binary moi)")
print(f"{'cai dat':<16}{'luong':>6}{'giay':>6}{'van':>5}{'the':>6}{'the/s':>7}{'the/h':>8}{'~luot/s':>9}{'!!':>4}{'!':>4}{'GPU%':>6}{'RAM MB':>8}{'giay/van':>9}")
for r in BANG:
    luot = None if r["toc_the_s"] is None else r["toc_the_s"] * (3000 if r["che_do"] == "100:3000:40" else 8000)
    m = r["may"] or {}
    print(f"{r['ten']:<16}{r['luong']:>6}{r['giay']:>6}{r['van']:>5}{r['the']:>6}{str(r['toc_the_s']):>7}{str(r['the_h']):>8}{str(None if luot is None else round(luot)):>9}"
          f"{sum(v for k, v in r['tim'].items() if k.endswith(':!!')):>4}{sum(v for k, v in r['tim'].items() if k.endswith(':!')):>4}"
          f"{m.get('gpu_ban', 0):>6.0f}{m.get('ram_mb', 0):>8.0f}{str(r['giay_van']):>9}")
print("=" * 100)
print(f"TONG: {time.time() - T0:.0f} s; KQ {KQ}")
