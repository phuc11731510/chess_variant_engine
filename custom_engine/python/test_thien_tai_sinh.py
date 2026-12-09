# -*- coding: utf-8 -*-
"""Test cua phan "tu chon" cua thien_tai.py (2026-12-09): bo sinh van nong:sau:% (so luot KHI CHOI -- PCR), so luot KHI LOC (loc_nong / loc_sau,
khac so luot tim nong luc choi) va nguong G. Dung engine UCI gia (fake_uci_thien_tai.py): khong can GPU / mang.
Chay:  python python/test_thien_tai_sinh.py      (ma thoat 0 = het kiem tra deu dat)
"""
import json
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import thien_tai as tt  # noqa: E402

PASS = FAIL = 0
FAKE = os.path.join(HERE, "fake_uci_thien_tai.py")


def check(cond, msg):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  [ok] {msg}")
    else:
        FAIL += 1
        print(f"  [FAIL] {msg}")


def arg(c, k):
    return c[c.index(k) + 1]


class VanGia:
    def __init__(self, fen, n, thu_muc_van=None):
        self.fen = fen
        self.nuoc = [f"x{i}" for i in range(n)]
        self.entry = None
        if thu_muc_van:
            os.makedirs(thu_muc_van, exist_ok=True)
            duong = os.path.join(thu_muc_van, f"goc_{len(os.listdir(thu_muc_van))}.xz")
            open(duong, "wb").write(b"XZ" + fen.encode())
            self.entry = (duong, None)

    def ket_qua(self):
        return "0-1"


def engine_gia(log):
    os.environ["FAKE_LOG"] = log
    e = tt.Engine("-", "-", exe=[sys.executable, FAKE], mo_ta="gia")
    e.khoi_dong()
    return e


def main():
    print("[1] doc_sinh: ten bo sinh van")
    d5 = tt.doc_sinh("200:8000:25")
    check(d5["nhan"] == "G5" and (d5["nong"], d5["sau"], d5["pct"]) == (200, 8000, 25.0), "200:8000:25 chinh la G5")
    check(tt.doc_sinh("G3")["pct"] == 0 and tt.doc_sinh("G5")["pct"] == 25.0, "G3 / G5 la hai bo san")
    check(tt.doc_sinh("200:200:0")["nhan"] == "G3" and tt.doc_sinh("200:9999:0")["nhan"] == "G3", "200:*:0 la G3 (khong PCR thi so luot sau khong dung)")
    dk = tt.doc_sinh("100:3000:40")
    check(dk["nhan"] == "N100-S3000-P40" and dk["sau"] == 3000, f"bo khac co ten rieng: {dk['nhan']}")
    check(":" not in dk["nhan"] and tt.doc_sinh("150:150:0")["nhan"] == "N150", "ten bo sinh khong chua dau hai cham (khoa thong ke 'ten:!!')")
    check(tt.doc_sinh("100:3000:12,5")["pct"] == 12.5, "dau phay thap phan cua tieng Viet: 12,5 %")
    for xau in ("G9", "1:2", "a:b:c", "0:100:10", "200:100:10", "200:8000:101", "200:8000:-1", ""):
        try:
            tt.doc_sinh(xau)
            check(False, f"{xau!r} phai bao loi")
        except ValueError:
            check(True, f"{xau!r} -> ValueError")

    print("[2] lenh_sinh voi bo sinh van tu chon")
    ck = tt.lenh_sinh("100:3000:40", 6, "n.fzw", "fzcuda", "r", "s", "")
    check(arg(ck, "--visits") == "3000" and arg(ck, "--fast-visits") == "100" and arg(ck, "--fast-prob") == "0.6",
          f"100:3000:40 -> 3000 luot, nong 100, 40% nuoc sau = fast-prob 0.6 (nhan {arg(ck, '--fast-prob')})")
    check(arg(ck, "--fast-cpuct") == "1.5" and arg(ck, "--fast-noise-eps") == "0" and arg(ck, "--noise-epsilon") == "0", "...nuoc nong cpuct 1,5, khong nhieu")
    c100 = tt.lenh_sinh("400:400:100", 2, "n", "cuda", "r", "s", "")
    check(arg(c100, "--visits") == "400" and "--fast-visits" not in c100 and arg(c100, "--fast-prob") == "0", "100% nuoc sau: mot muc luot, khong PCR")
    c0 = tt.lenh_sinh("50:9000:0", 2, "n", "cuda", "r", "s", "")
    check(arg(c0, "--visits") == "50" and arg(c0, "--fast-prob") == "0", "0%: chi dung so luot nong")
    g5 = tt.lenh_sinh("G5", 2, "n", "cuda", "r", "s", "")
    check(arg(g5, "--visits") == "8000" and arg(g5, "--fast-visits") == "200" and arg(g5, "--fast-prob") == "0.75", "G5 van la 200 / 8000, 75% nuoc nong")

    print("[3] so luot khi LOC khac mac dinh (khong lien quan so luot luc choi)")
    with tempfile.TemporaryDirectory() as d:
        log = os.path.join(d, "log.txt")
        e = engine_gia(log)
        try:
            kq, the = tt.quet_the(e, "FEN0", "x0 x1 x2", 70.44, None, 100, 3000)
        finally:
            e.dong()
            os.environ.pop("FAKE_LOG", None)
        go = [l for l in open(log).read().splitlines() if l.startswith("go nodes")]
        check(go[:2] == ["go nodes 100", "go nodes 2900"], f"loc 100 / 3000: {go[:2]}")
        check(kq["nhan"] == "!!" and the["n2"] == 3000, f"phan loai theo cay 100 / 3000: {kq['nhan']}, n2 = {the['n2']}")
        ban = tt.ban_ghi(kq, the, "FEN0", "x0 x1 x2", "G3", 1, "r", 3, 70.44, (100, 3000))
        check(ban["loc"] == [100, 3000] and ban["nguong"] == 70.44, "ban ghi ghi lai so luot loc va nguong G")
        ban = tt.ban_ghi(kq, the, "FEN0", "x0 x1 x2", "G3", 1, "r", 3)
        check(ban["loc"] == [200, 8000] and ban["nguong"] == 70.44, "mac dinh: loc 200 / 8000, nguong 70,44")

    print("[4] nguong G")
    nn = {"q": 0.1, "policy": [("a", .5), ("b", .3), ("c", .2)]}
    st1 = [{"m": "a", "n": 120, "q": .1, "p": .5}, {"m": "b", "n": 60, "q": .1, "p": .3}, {"m": "c", "n": 20, "q": .1, "p": .2}]
    st2 = [{"m": "c", "n": 5000, "q": .12, "p": .2}, {"m": "a", "n": 2000, "q": .1, "p": .5}, {"m": "b", "n": 1000, "q": .05, "p": .3}]
    g = tt.phan_loai(nn, st1, st2)["g"]
    check(0 < g < 70.44, f"mot the co G = {g:.1f} Elo: duoi 70,44 nen khong duoc nhan")
    check(tt.phan_loai(nn, st1, st2)["nhan"] is None and tt.phan_loai(nn, st1, st2, 70.44)["nhan"] is None, "nguong mac dinh 70,44: khong nhan")
    check(tt.phan_loai(nn, st1, st2, 5.0)["nhan"] == "!!" and tt.phan_loai(nn, st1, st2, g)["nhan"] == "!!", "nguong 5 (hoac dung bang G): !! ")
    check(tt.phan_loai(nn, st1, st2, g + 0.01)["nhan"] is None, "nguong ngay tren G: khong nhan")

    print("[5] chay(): bo sinh 100:3000:40, loc 150/4000, nguong G 30")
    with tempfile.TemporaryDirectory() as d:
        goi = []
        thuc = {"run": tt.subprocess.run, "sinh": tt.sinh_the_khoi_dau, "doc": tt.doc_cac_van, "eng": tt.Engine}
        tt.subprocess.run = lambda c, **kw: (goi.append(c), os.makedirs(c[c.index("--out") + 1], exist_ok=True), type("R", (), {"returncode": 0})())[2]
        tt.sinh_the_khoi_dau = lambda duong, n: open(duong, "w").write("x\n" * n)
        tt.doc_cac_van = lambda thu_muc: ([VanGia(f"HEN{len(goi)}", 6, os.path.join(d, "goc")), VanGia(f"HEN{len(goi)}Z", 6, os.path.join(d, "goc"))], 0)
        tt.Engine = lambda net, prov, mo_ta="", exe=None, nn_cache=0: thuc["eng"](net, prov, mo_ta=mo_ta, exe=[sys.executable, FAKE])
        os.environ["FAKE_LOG"] = os.path.join(d, "fake.log")
        try:
            a = tt.main(["chay", "--run", "h1", "--mang", "3", "--net", "n.fzw", "--thu-muc", d, "--giay", "156", "--che-do", "100:3000:40",
                         "--loc-nong", "150", "--loc-sau", "4000", "--nguong", "30", "--so-van", "2", "--luong", "2"])
        finally:
            tt.subprocess.run, tt.sinh_the_khoi_dau, tt.doc_cac_van, tt.Engine = thuc["run"], thuc["sinh"], thuc["doc"], thuc["eng"]
            go = [l for l in open(os.environ.pop("FAKE_LOG")).read().splitlines() if l.startswith("go nodes") and l != "go nodes 8"]
        check(a == 0 and goi and arg(goi[0], "--visits") == "3000" and arg(goi[0], "--fast-visits") == "100" and arg(goi[0], "--fast-prob") == "0.6",
              "selfplay duoc goi voi 100:3000:40")
        ti = json.load(open(os.path.join(d, "tien_do.json")))
        check(ti["nguong"] == 30 and ti["loc"] == [150, 4000] and list(ti["van_sinh"]) == ["N100-S3000-P40"],
              f"tien do ghi nguong, so luot loc, ten bo sinh: {ti['nguong']} {ti['loc']} {list(ti['van_sinh'])}")
        check(go and go[0] == "go nodes 150" and go[1].startswith("go nodes 38"), f"loc 150 roi 4000 - N1: {go[:2]}")
        bg = [json.loads(l) for l in open(os.path.join(d, "ket_qua.jsonl"))]
        check(bg and all(b["nguong"] == 30 and b["loc"] == [150, 4000] and b["che_do"] == "N100-S3000-P40" and b["dau_hieu"] for b in bg),
              "moi dong van mang nguong G, so luot loc, ten bo sinh va cac dau hieu")
        check(set(ti["thong_ke"]["the_quet"]) == {"N100-S3000-P40"}, "thong ke theo ten bo sinh van")

    print("[6] dong lenh sai bi tu choi truoc khi chay")
    for loi in (["--che-do", "G7"], ["--che-do", "200:100:50"], ["--loc-nong", "500", "--loc-sau", "500"], ["--loc-nong", "0"], ["--nguong", "-1"]):
        try:
            tt.main(["chay", "--run", "x", "--mang", "1", "--net", "n", "--thu-muc", os.path.join(tempfile.gettempdir(), "tt_khong_dung"), "--giay", "1"] + loi)
            check(False, f"{loi} phai bi tu choi")
        except SystemExit as e:
            check(e.code == 2, f"{loi}: argparse thoat voi ma 2")

    print("[7] o 04t: ma thoat cua thien_tai.py thanh ma thoat cua o (vo bao o ghi vao <o>.rc)")
    cell = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "colab_cells", "04t_thien_tai.py"), encoding="utf-8").read()
    check("os._exit(subprocess.call(cmd))" in cell and "sys.exit(subprocess" not in cell,
          "04t thoat bang os._exit(ma): IPython coi moi sys.exit la loi va tra ma 1 (T4 that: xong that van ra rc 1)")

    print("\n" + "=" * 60)
    print(f"RESULT: {PASS} passed, {FAIL} failed")
    print("=" * 60)
    sys.exit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
