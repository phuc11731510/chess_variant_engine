# -*- coding: utf-8 -*-
"""thu_tt_do_loi_t4.py -- DO LOI quet the thien tai tren T4 that: engine Release tra loi the nao cho `fen` / `nneval policy` / `go nodes`?
  python3 ~/chay_t4_thu.py custom_engine/scripts/thu_tt_do_loi_t4.py --can-phut 15 --timeout 900 --tep /tmp/tt_t4.tgz:/content/tt_t4.tgz
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import tarfile
import time
import traceback

BRANCH = "luat-moi"
GEN = 684
C = "/content"
E = f"{C}/chess_variant_engine/custom_engine"
T0 = time.time()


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
    CELLS[b[:3] if b.startswith(("02b", "02c", "04l", "04t")) else b[:2]] = p

src = open(CELLS["00"], encoding="utf-8").read()
src = re.sub(r"^GEN_CURRENT = .*$", f"GEN_CURRENT = {GEN}", src, flags=re.M)
body = open(CELLS["02"], encoding="utf-8").read().replace("-b main", f"-b {BRANCH}").replace("origin main", f"origin {BRANCH}")
open(f"{C}/t_02.ipy", "w", encoding="utf-8").write(src + "\n" + body)
rc, out = sh(f"cd {C} && python3 -m IPython --no-banner --colors=NoColor {C}/t_02.ipy 2>&1", timeout=1500)
log("o 02 rc", rc, "|", " ".join(out.strip().splitlines()[-3:])[:200])
shutil.copy(glob.glob(f"{C}/cells/**/thien_tai.py", recursive=True)[0], f"{E}/python/thien_tai.py")
EXE = f"{E}/build-linux/custom_engine"
log("binary:", sh(f"ls -la {EXE}; sha256sum {EXE} | cut -c1-8; grep -c -a 'nneval' {EXE}; grep -c -a 'RootStats' {EXE}; grep -c -a 'temp-elo-cutoff' {EXE}")[1].replace("\n", " | "))

sys.path.insert(0, f"{E}/python")
import thien_tai as tt  # noqa: E402

NET = f"{C}/gen{GEN}.fzw"
sach = f"{C}/sach.txt"
tt.sinh_the_khoi_dau(sach, 2)
fen = open(sach).readline().strip()
log("the khoi dau:", fen)
eng = tt.Engine(NET, "fzcuda", mo_ta="do")


def doc(han, toi_da=40):
    out, t0 = [], time.time()
    while time.time() - t0 < han and len(out) < toi_da:
        try:
            l = eng.q.get(timeout=0.5)
        except Exception:
            continue
        if l is None:
            out.append("<engine dong>")
            break
        out.append(l)
    return out


try:
    eng.gui("uci")
    u = doc(8, 200)
    log("uci ->", len(u), "dong; cac option co lien quan:", [l[:90] for l in u if any(k in l for k in ("RootStats", "MultiPV", "nn-cache", "cpuct", "Reuse", "minibatch", "task-workers", "max-prefetch", "noise", "TempEloCutoff"))])
    eng.gui("isready")
    log("isready ->", [l[:100] for l in doc(60, 5)])
    eng.the_moi(fen, "")
    eng.gui("fen")
    log("fen ->", [l[:160] for l in doc(5, 3)])
    eng.gui("nneval policy")
    log("nneval policy ->", [l[:260] for l in doc(15, 3)])
    eng.gui("go nodes 200")
    r = doc(60, 400)
    log("go nodes 200 ->", len(r), "dong; cuoi:", [l[:160] for l in r[-4:]])
    log("   so dong 'info string stat':", sum(1 for l in r if l.startswith("info string stat")), "; vd:", [l[:140] for l in r if l.startswith("info string stat")][:2])
    log("   cac dong khac:", [l[:140] for l in r if not l.startswith("info string stat")][:8])
except Exception:    # noqa: BLE001
    traceback.print_exc()
finally:
    try:
        eng.dong()
    except Exception:    # noqa: BLE001
        pass

# quet_the that tren mot the (ca ba lan hoi) -- in loi day du neu co
log("quet_the that:")
e2 = tt.Engine(NET, "fzcuda", mo_ta="quet")
try:
    e2.khoi_dong()
    t = time.time()
    kq, the = tt.quet_the(e2, fen, "", tt.TC_MAC_DINH, None, 200, 8000)
    log(f"   OK {time.time() - t:.1f} s:", {k: kq[k] for k in kq if k in ("ly_do", "nhan", "a8k", "a200", "a1", "g")}, "n1/n2:", the and (the["n1"], the["n2"]))
    for k in range(1, 6):
        t = time.time()
        nuoc = ""
        e2.the_moi(fen, nuoc)
        break
except Exception:    # noqa: BLE001
    traceback.print_exc()
finally:
    try:
        e2.dong()
    except Exception:    # noqa: BLE001
        pass
log("xong")
