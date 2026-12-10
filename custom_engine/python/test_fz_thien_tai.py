# -*- coding: utf-8 -*-
"""Test of scripts/colab_cells/fz_thien_tai.py (the tablet-side helper of the "the thien tai" window, menu fz -> b).
Run:  python python/test_fz_thien_tai.py      (exit code 0 = all checks passed)
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import zipfile

CELLS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "colab_cells")
sys.path.insert(0, CELLS)
import fz_thien_tai as ft  # noqa: E402

PASS = FAIL = 0
ENV8 = dict(os.environ, PYTHONIOENCODING="utf-8")


def check(ok, msg):
    global PASS, FAIL
    if ok:
        PASS += 1
        print(f"  [ok] {msg}")
    else:
        FAIL += 1
        print(f"  [FAIL] {msg}")


def noi_dung_van(ma):
    """Noi dung gia cua tep van .xz (khong can la xz that: ben nhan chi chep byte)."""
    return bytes(range(256)) + f"van:{ma}".encode()


def dh(ply, nhan="!!", g=100.5):
    return {"ply": ply, "nhan": nhan, "fen": f"fen-{ply}", "a8k": "a1a2", "a200": "b1b2", "a1": "c1c2", "g": g, "p_a8k": 0.01, "n200_a8k": 3}


def van(ma, dau_hieu=None, **kw):
    b = {"v": 2, "id": f"id-{ma}", "van": ma, "che_do": "G3", "mang": 5, "run": "r", "nguong": 70.44, "loc": [200, 8000], "so_nuoc": 80, "da_quet": 80,
         "ket_qua": "1-0", "fen_dau": "startfen", "dau_hieu": dau_hieu if dau_hieu is not None else [dh(10)]}
    b.update(kw)
    return b


def khoi(ma, b=None):
    b = noi_dung_van(ma) if b is None else b
    t = base64.b64encode(b).decode("ascii")
    return [f"FZ_TT_VAN {ma} {len(b)}"] + [t[i:i + 76] for i in range(0, len(t), 76)] + ["FZ_TT_VAN_HET"]


def dau_ra(off, vans, xong="chay", tien_do=None, truoc=(), sau=(), kem=True, them=()):
    d = list(truoc) + [f"FZ_TT_OFF {off}"] + [json.dumps(b) for b in vans]
    if kem:
        for b in vans:
            d += khoi(b["van"])
    d += list(them)
    d.append("FZ_TT_TIEN_DO " + json.dumps(tien_do if tien_do is not None else {}))
    d.append(f"FZ_TT_XONG {xong}")
    return "\n".join(d + list(sau)) + "\n"


def goi_cua(t):
    g = os.path.join(t, "goi")
    return sorted(os.listdir(g)) if os.path.isdir(g) else []


def doc_goi(t, ten):
    """-> ({ma van: bytes}, [dong dau_hieu.jsonl])"""
    with zipfile.ZipFile(os.path.join(t, "goi", ten)) as zf:
        vans = {n[:-3]: zf.read(n) for n in zf.namelist() if n.endswith(".xz")}
        dong = [json.loads(l) for l in zf.read(ft.DAU_HIEU).decode("utf-8").splitlines() if l.strip()]
    return vans, dong


with tempfile.TemporaryDirectory() as t:
    print("[1] receiving a batch: one pack zip with the games and their marks")
    ti = {"giai_doan": "quet", "che_do": "G3", "tieu_chi": {"dq": 0.2, "ti_prior": 0.25, "ti_nong": 0.25, "dq_nong": 0.1, "ti_nong_hay": 0.75}, "cho_quet": 4, "dang_sinh": True,
          "van_quet": {"G3": 40, "G5": 10}, "van_co_dau_hieu": {"G3": 2, "G5": 1},
          "thong_ke": {"the_quet": {"G3": 120, "G5": 30}, "tim_duoc": {"G3:!!": 2, "G3:!": 1, "G5:!": 1}}}
    check(ft.doc_off(t, "r") == 0, "no offset yet: 0")
    v1, v2 = van("r-00001", [dh(10), dh(31, "!", 80.2)]), van("r-00002", [dh(5, "!!", 300.0)])
    r = ft.nhan(t, "r", dau_ra(300, [v1, v2], "chay", ti))
    check(r is not None and r[:5] == (2, 2, 1, 300, "chay"), f"2 games (2 !!, 1 !), offset 300, still running: {r and r[:5]}")
    check(ft.doc_off(t, "r") == 300, "...the offset is saved")
    check(sorted(os.listdir(t)) == [".off_r", "goi", "thong_ke_r.json"] and goi_cua(t) == ["tt_r_0000000000.zip"], f"...files: {sorted(os.listdir(t))} {goi_cua(t)}")
    vans, dong = doc_goi(t, "tt_r_0000000000.zip")
    check(vans == {"r-00001": noi_dung_van("r-00001"), "r-00002": noi_dung_van("r-00002")}, "...the zip holds each game file byte for byte")
    check([b["van"] for b in dong] == ["r-00001", "r-00002"] and [len(b["dau_hieu"]) for b in dong] == [2, 1] and dong[0]["dau_hieu"][1]["ply"] == 31, "...dau_hieu.jsonl: one line per game with its marks")
    check(dong[0]["fen_dau"] == "startfen" and dong[0]["so_nuoc"] == 80 and dong[0]["ket_qua"] == "1-0", "...with the game-level fields (start FEN, number of moves, result)")
    check("· !: nông < 75%" in r[5], f"...including the extra condition of !: {r[5]!r}")
    check("ΔQ ≥ 0.2" in r[5] and "P ≤ 0.25·P1" in r[5] and "nông < 25%" in r[5] and "ΔQ nông ≥ 0.1" in r[5] and "150 thế / 50 ván (3 ván có dấu hiệu)" in r[5] and "chờ quét 4 ván" in r[5] and "đang chạy" in r[5], f"...a one-line progress text: {r[5]!r}")
    check(r[6] == 0, "...nothing skipped")
    check(not [f for f in os.listdir(os.path.join(t, "goi")) if ".tmp" in f], "...no temporary file left")

    print("[2] the next batch is a NEW pack, nothing is overwritten")
    r = ft.nhan(t, "r", dau_ra(500, [van("r-00003")], "chay", ti))
    check(r[0] == 1 and ft.doc_off(t, "r") == 500, "second batch: 1 game, offset 500")
    check(goi_cua(t) == ["tt_r_0000000000.zip", "tt_r_0000000300.zip"], f"...a second, separate pack: {goi_cua(t)}")
    check(doc_goi(t, "tt_r_0000000000.zip")[1][0]["van"] == "r-00001", "...the first pack is untouched")

    print("[3] an empty batch changes nothing but the progress")
    antes = goi_cua(t)
    r = ft.nhan(t, "r", dau_ra(500, [], "chay", ti))
    check(r[0] == 0 and goi_cua(t) == antes, "no new pack for an empty fetch")
    r = ft.nhan(t, "r", dau_ra(500, [], "xong", ti))
    check(r[4] == "xong", "the end marker is reported")

with tempfile.TemporaryDirectory() as t:
    print("[4] incomplete or noisy output stores nothing and does not move the offset")
    check(ft.nhan(t, "r", "FZ_TT_OFF 10\n" + json.dumps(van("a")) + "\n") is None, "no FZ_TT_XONG line: nothing stored")
    check(ft.doc_off(t, "r") == 0 and not goi_cua(t), "...offset and packs untouched")
    check(ft.nhan(t, "r", "") is None and ft.nhan(t, "r", "Warning: banner\n") is None, "empty / banner-only output: None")
    cat = dau_ra(10, [van("a")], "chay").replace("FZ_TT_VAN_HET\n", "")
    check(ft.nhan(t, "r", cat) is None and not goi_cua(t), "a game block that never ends: None, no pack")
    hong = dau_ra(10, [van("a")], "chay").replace("FZ_TT_VAN a ", "FZ_TT_VAN a 9")
    check(ft.nhan(t, "r", hong) is None, "a game block whose byte count does not match: None")
    r = ft.nhan(t, "r", dau_ra(40, [van("b")], "xong", {}, truoc=["Warning: Permanently added host", ""], sau=["Connection closed"]))
    check(r is not None and r[0] == 1 and r[4] == "xong", f"ssh banner before and trailer after are ignored: {r and r[:5]}")
    check(ft.nhan(t, "r2", "FZ_TT_OFF abc\nFZ_TT_XONG chay\n") is None, "a non-numeric offset: None")

with tempfile.TemporaryDirectory() as t:
    print("[5] lines without a usable game are skipped, the good ones kept")
    sinh = ["not json", json.dumps({"van": "x1", "dau_hieu": []}), json.dumps({"dau_hieu": [dh(1)]}), json.dumps(van("x2", [dh(3, "?")])),
            json.dumps(van("x3", [dh(4), dh(5, "?")])), json.dumps(van("x4"))]
    nd = "\n".join(["FZ_TT_OFF 12"] + sinh + khoi("x1") + khoi("x2") + khoi("x3") + ["FZ_TT_VAN_THIEU x4", "FZ_TT_TIEN_DO {}", "FZ_TT_XONG chay"]) + "\n"
    r = ft.nhan(t, "r3", nd)
    check(r[0] == 1 and r[1:3] == (1, 0), f"only x3 stored, with its good mark only: {r and r[:5]}")
    vans, dong = doc_goi(t, goi_cua(t)[0])
    check(list(vans) == ["x3"] and [d["ply"] for d in dong[0]["dau_hieu"]] == [4], "...the unknown label '?' was dropped from x3")
    check(r[6] >= 4, f"...the skipped lines are counted: {r[6]}")

with tempfile.TemporaryDirectory() as t:
    print("[6] games the user deleted in the app (da_xoa.txt) never come back")
    open(os.path.join(t, "da_xoa.txt"), "w", encoding="utf-8", newline="\n").write("r-00001\n\nr-00003\n")
    r = ft.nhan(t, "r", dau_ra(100, [van("r-00001"), van("r-00002"), van("r-00003"), van("r-00004", [dh(2, "!")])], "chay", {}))
    vans, dong = doc_goi(t, goi_cua(t)[0])
    check(r[0] == 2 and sorted(vans) == ["r-00002", "r-00004"], f"a scan that finds a deleted game again does not store it: {sorted(vans)}")
    check(ft.tom_tat(t)[:3] == (2, 1, 1), f"summary: 2 games, 1 !!, 1 !: {ft.tom_tat(t)}")
    open(os.path.join(t, "da_xoa.txt"), "a", encoding="utf-8", newline="\n").write("r-00002\n")
    check(ft.tom_tat(t)[:3] == (1, 0, 1), "deleting r-00002 in the app: the summary drops it at once")
    r = ft.nhan(t, "r", dau_ra(150, [van("r-00001"), van("r-00003")], "chay", {}))
    check(r[0] == 0 and len(goi_cua(t)) == 1, "a batch of only deleted games makes no pack")

with tempfile.TemporaryDirectory() as t:
    print("[7] a game found in two packs counts once; command line")
    ft.nhan(t, "a", dau_ra(10, [van("m1"), van("m2")], "chay", {}))
    ft.nhan(t, "b", dau_ra(10, [van("m1"), van("m3", [dh(1, "!")])], "chay", {}))
    check(ft.tom_tat(t)[:3] == (3, 2, 1) and ft.tom_tat(t)[3] == 2, f"the same game in two packs is one game: {ft.tom_tat(t)}")
    me = os.path.join(CELLS, "fz_thien_tai.py")
    p = subprocess.run([sys.executable, me, "off", t, "a"], capture_output=True, text=True, encoding="utf-8", env=ENV8)
    check(p.stdout.strip() == "10", f"`off` prints the offset: {p.stdout.strip()!r}")
    p = subprocess.run([sys.executable, me, "nhan", t, "a"], input=dau_ra(30, [van("m9")], "chay", {"giai_doan": "sinh", "che_do": "G5"}), capture_output=True, text=True, encoding="utf-8", env=ENV8)
    check(p.returncode == 0 and p.stdout.startswith("FZ_TT_NHAN 1 1 0 30 chay"), f"`nhan` reads stdin and prints FZ_TT_NHAN: {p.stdout.splitlines()[:1]}")
    p = subprocess.run([sys.executable, me, "nhan", t, "a"], input="junk\n", capture_output=True, text=True, encoding="utf-8", env=ENV8)
    check(p.returncode == 1 and "FZ_TT_LOI" in p.stdout, "`nhan` on junk: exit 1, FZ_TT_LOI")
    p = subprocess.run([sys.executable, me, "tom_tat", t], capture_output=True, text=True, encoding="utf-8", env=ENV8)
    check("ván" in p.stdout and "!!" in p.stdout and "gói" in p.stdout, f"`tom_tat`: {p.stdout.strip()!r}")

print("[8] kiem_sinh / chuan_sinh agree with thien_tai.doc_sinh")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import thien_tai as tt  # noqa: E402
for spec in ("G3", "G5", "G3,G5", "200:200:0", "200:8000:25", "100:3000:40", "150:150:0", "100:3000:12.5", "300:100:0", " G3 , 200:8000:25 "):
    try:
        goc = [tt.doc_sinh(x)["nhan"] for x in spec.replace(" ", "").split(",")]
    except ValueError:
        goc = None
    try:
        ra = ft.chuan_sinh(spec.replace(" ", ""))
        ra = [tt.doc_sinh(x)["nhan"] for x in ra.split(",")]
    except ValueError:
        ra = None
    check(goc == ra, f"{spec!r}: same verdict and same labels ({goc})")
for spec in ("G7", "200:100:50", "0:100:10", "200:8000:101", "", "1:2", "a:b:c"):
    try:
        ft.chuan_sinh(spec)
        ok = False
    except ValueError:
        ok = True
    try:
        tt.doc_sinh(spec)
        ok2 = False
    except ValueError:
        ok2 = True
    check(ok and ok2, f"{spec!r}: rejected by both")
p = subprocess.run([sys.executable, os.path.join(CELLS, "fz_thien_tai.py"), "kiem_sinh", "G3, 200:8000:25"], capture_output=True, text=True, encoding="utf-8", env=ENV8)
check(p.returncode == 0 and p.stdout.strip() == "G3,200:8000:25", f"`kiem_sinh` prints the normalised list: {p.stdout.strip()!r}")
p = subprocess.run([sys.executable, os.path.join(CELLS, "fz_thien_tai.py"), "kiem_sinh", "G7"], capture_output=True, text=True, encoding="utf-8", env=ENV8)
check(p.returncode == 1, "`kiem_sinh` on a bad list: exit 1")

print("[9] kiem_tieu_chi / chuan_tieu_chi agree with thien_tai.doc_tieu_chi")
for spec in ("", "0.2:0.25:25%:0.1", "0,15:20%::", "0.3", " 0.3 : 0.1 ", "::10%:-0.5", "0:1:1:-2", "2:0:0:2", "3", "-0.1", "0.2:2", "0.2:0.2:1.5", "0.2:0.2:0.2:3", "10%",
             "0.2:0.2:0.2:0.1:5", "0.2:0.25:25%:0.1:75%", "::::90%", "::::1", "::80%", "0.2:0.25:0.5:0.1:0.4", "::::20%", "0.2:0.25:0.25:0.1:0.75:1", "abc", "0.2:x", "nan"):
    try:
        goc = tt.chuan_tieu_chi(spec)
    except ValueError:
        goc = None
    try:
        ra = ft.chuan_tieu_chi(spec)
    except ValueError:
        ra = None
    check(goc == ra, f"{spec!r}: same verdict and same normalised text ({ra})")
p = subprocess.run([sys.executable, os.path.join(CELLS, "fz_thien_tai.py"), "kiem_tieu_chi", "0,15:20%"], capture_output=True, text=True, encoding="utf-8", env=ENV8)
check(p.returncode == 0 and p.stdout.strip() == "0.15:0.2:0.25:0.1:0.75", f"`kiem_tieu_chi` prints the normalised criteria: {p.stdout.strip()!r}")
p = subprocess.run([sys.executable, os.path.join(CELLS, "fz_thien_tai.py"), "kiem_tieu_chi", "7"], capture_output=True, text=True, encoding="utf-8", env=ENV8)
check(p.returncode == 1, "`kiem_tieu_chi` on a bad value: exit 1")
check(ft.TC_MAC_DINH == tt.TC_MAC_DINH, "the defaults of the helper equal thien_tai.TC_MAC_DINH")
r = ft.mo_ta({"tieu_chi": {"dq": 0.2, "ti_prior": 0.25, "ti_nong": 0.25, "dq_nong": 0.1}, "che_do": "G3", "thong_ke": {}})
check("ΔQ ≥ 0.2" in r and "· !: nông" not in r, "a run with the four criteria of 2026-12-09 is still described (no ! condition)")
r = ft.mo_ta({"nguong": 70.44, "che_do": "G3", "thong_ke": {}})
check("G ≥ 70.44" in r, "a run from before the change (field `nguong`) is still described")

print(f"\nRESULT: {PASS} passed, {FAIL} failed")
sys.exit(1 if FAIL else 0)
