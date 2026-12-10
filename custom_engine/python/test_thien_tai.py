# -*- coding: utf-8 -*-
"""Kiem thu python/thien_tai.py (tim the co nuoc thien tai !! / nuoc hay !) bang engine UCI GIA (fake_uci_thien_tai.py):
  A. elo() = EloOfValue cua engine (kep +-0,998); phan_loai(): !! / ! / khong / hoa luot / it nuoc / thieu a200 / bon tieu chi (dq, ti_prior, ti_nong, dq_nong) + doc_tieu_chi
  B. doc dong engine: stat (co / khong Pnet), nneval policy
  C. quet_the(): hoi 1 nut + 200 nut + tiep toi 8000 nut (go nodes 8000-N1, cay duoc giu), nhan dung theo kich ban; cai dat tim kiem = 04l tru nhieu
  D. Quet(): nhieu luong, ket_qua.jsonl (moi dong JSON hop le, id duy nhat), the trung bi bo, thong ke dung
  E. lay_ket_qua(): chi gui dong DAY DU, offset tiep noi khong mat / khong trung dong
  F. lenh_sinh(): G3 (200 luot, khong PCR) va G5 (8000 luot, PCR 75% 200) giu dung cai dat huan luyen, nhieu goc 0
  G. chay(): vong sinh -> quet -> ghi tien do (selfplay va doc van duoc thay bang ban gia)
Chay:  python test_thien_tai.py
"""
import contextlib
import io
import json
import os
import sys
import tempfile
import time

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


def engine_gia(log=None):
    if log:
        os.environ["FAKE_LOG"] = log
    else:
        os.environ.pop("FAKE_LOG", None)
    e = tt.Engine("-", "-", exe=[sys.executable, FAKE], mo_ta="gia")
    e.khoi_dong()
    return e


def S(m, n, q, p=0.1):
    return {"m": m, "n": n, "q": q, "p": p, "pnet": p}


class VanGia:
    """Mot van gia: FEN dau, n nuoc, va (neu co thu muc `thu_muc_van`) mot tep van gia that tren dia (de kiem tra viec chep tep van)."""

    def __init__(self, fen, n, thu_muc_van=None):
        self.fen = fen
        self.nuoc = [f"x{i}" for i in range(n)]
        self.noi_dung = f"XZ:{fen}:{n}".encode()
        self.entry = None
        if thu_muc_van:
            os.makedirs(thu_muc_van, exist_ok=True)
            duong = os.path.join(thu_muc_van, f"goc_{len(os.listdir(thu_muc_van))}.xz")
            open(duong, "wb").write(self.noi_dung)
            self.entry = (duong, None)

    def ket_qua(self):
        return "1-0"


def main():
    # ---- A. elo + phan loai ----
    print("[A] elo / phan_loai")
    check(abs(tt.elo(0.0)) < 1e-9, "elo(0) = 0")
    check(abs(tt.elo(0.5) - 400 * 0.47712125) < 0.01, f"elo(0,5) = 400 log10(3) = {tt.elo(0.5):.2f}")
    check(tt.elo(1.0) == tt.elo(0.9999) and abs(tt.elo(1.0) - 400 * 2.99956) < 0.1, f"elo kep o q = 0,998: {tt.elo(1.0):.1f}")
    check(abs(tt.elo(0.3) + tt.elo(-0.3)) < 1e-9, "elo le")
    nn = {"q": 0.1, "policy": [("a", .6), ("b", .3), ("c", .1)]}          # a1 = a (P .6); P(c)/P(a1) = 0,167 <= 0,25
    st1 = [S("a", 120, .1), S("b", 60, .1), S("c", 20, .1)]               # a200 = a; c chiem 20/200 = 10% luot tim nong
    sau = [S("c", 5000, .6), S("a", 2000, .1), S("b", 1000, .2)]
    k = tt.phan_loai(nn, st1, sau)
    check(k["nhan"] == "!!" and k["a8k"] == "c" and k["a200"] == "a" and k["a1"] == "a", f"!! : a8k khac a1 va a200, dq {k['dq']:.2f}")
    check(abs(k["dq"] - 0.5) < 1e-9 and k["doi_thu"] == "a" and abs(k["dq_nong"] - 0.5) < 1e-9, "dq = Q8k(a8k) - Q8k(doi thu); dq_nong = Q8k(a8k) - Q200(a200)")
    check(abs(k["ti_prior"] - 1 / 6) < 1e-9 and abs(k["ti_nong"] - 0.1) < 1e-9, "ti_prior = P(a8k)/P(a1); ti_nong = N200(a8k) / tong N200")
    check(abs(k["g"] - (tt.elo(.6) - tt.elo(.1))) < 1e-9, "G (Elo) van duoc tinh de xem")
    check(abs(k["q200_a200"] - .1) < 1e-9 and abs(k["q200_a8k"] - .1) < 1e-9, "ghi Q nong cua a200 va a8k")
    st1b = [S("c", 120, .4), S("a", 60, .1), S("b", 20, .1)]
    k = tt.phan_loai(nn, st1b, sau)
    check(k["nhan"] == "!" and k["a8k"] == "c" and k["a200"] == "c" and k["dq_nong"] is None, "! : a8k = a200 (khac a1), khong co dq_nong")
    check(abs(k["dq"] - 0.5) < 1e-9 and k["doi_thu"] == "a", "! : doi thu la a8k2 (a200 trung a8k)")
    k = tt.phan_loai(nn, st1, [S("a", 5000, .6), S("c", 2000, .1), S("b", 1000, .2)])
    check(k["nhan"] is None and k["khac_a1"] is False, "a8k = a1 -> khong gan nhan")
    # --- tieu chi dq: hieu Q SAU so voi doi thu manh nhat
    k = tt.phan_loai(nn, st1, [S("c", 5000, .28), S("a", 2000, .1), S("b", 1000, .2)])
    check(k["nhan"] is None and abs(k["dq"] - 0.18) < 1e-9, f"dq 0,18 < 0,2 (doi thu a: Q 0,1) -> khong ({k['dq']:.3f})")
    k = tt.phan_loai(nn, st1, [S("c", 5000, .32), S("a", 2000, .1), S("b", 1000, .2)])
    check(k["nhan"] == "!!" and abs(k["dq"] - 0.22) < 1e-9, f"dq 0,22 >= 0,2 -> nhan ({k['dq']:.3f})")
    k = tt.phan_loai(nn, st1, [S("c", 5000, .3), S("b", 2000, .0), S("a", 1000, .29)])
    check(k["nhan"] is None and k["doi_thu"] == "a" and k["dq"] < 0.02, f"a200 la doi thu manh nhat (Q8k 0,29) -> dq nho {k['dq']:.3f}")
    # the an bai: G lon nhung dq nho -> khong con duoc nhan (diem sai cua cach tinh bang Elo)
    nn2 = {"q": 0.9, "policy": [("a", .6), ("b", .3), ("c", .1)]}
    k = tt.phan_loai(nn2, st1, [S("c", 5000, .996), S("a", 2000, .96), S("b", 1000, .9)])
    check(k["nhan"] is None and k["g"] > 70.44 and k["dq"] < 0.05, f"the an bai: G {k['g']:.0f} Elo (vuot 70,44) nhung dq {k['dq']:.3f} -> khong nhan")
    check(tt.phan_loai(nn2, st1, [S("c", 5000, .996), S("a", 2000, .96), S("b", 1000, .9)], {**tt.TC_MAC_DINH, "dq": 0.03})["nhan"] == "!!", "...ha dq xuong 0,03 thi nhan")
    # --- tieu chi ti_prior: nuoc ma mang khong thay
    nn3 = {"q": 0.1, "policy": [("a", .6), ("b", .1), ("c", .3)]}                # P(c)/P(a1) = 0,5
    k = tt.phan_loai(nn3, st1, sau)
    check(k["nhan"] is None and abs(k["ti_prior"] - 0.5) < 1e-9, "P(a8k)/P(a1) = 0,5 > 0,25 -> khong")
    check(tt.phan_loai(nn3, st1, sau, {**tt.TC_MAC_DINH, "ti_prior": 0.5})["nhan"] == "!!", "ti_prior = 0,5 (bang dung) -> nhan")
    check(tt.phan_loai(nn3, st1, sau, {**tt.TC_MAC_DINH, "ti_prior": 0.49})["nhan"] is None, "ti_prior = 0,49 -> khong")
    # --- ti_nong va dq_nong chi phan biet !! voi !  (cac the nay < 75% luot nong nen VAN duoc !)
    st1c = [S("a", 100, .1), S("c", 80, .1), S("b", 20, .1)]                     # c chiem 80/200 = 40% luot nong, nhung tim nong chon a
    k = tt.phan_loai(nn, st1c, sau)
    check(k["nhan"] == "!" and k["khac_a200"] is True and abs(k["ti_nong"] - 0.4) < 1e-9, "tim nong suyt chon (40% luot) -> ! chu khong roi khoi danh sach")
    check(tt.phan_loai(nn, st1c, sau, {**tt.TC_MAC_DINH, "ti_nong": 0.5})["nhan"] == "!!", "ti_nong = 50% -> !!")
    check(tt.phan_loai(nn, st1c, sau, {**tt.TC_MAC_DINH, "ti_nong": 0.4})["nhan"] == "!", "ti_nong = 40% (so sanh < nghiem ngat) -> !")
    st1d = [S("a", 120, .55), S("b", 60, .1), S("c", 20, .1)]                    # tim nong da thay the dang hon (Q nong 0,55) -> hon cua tim sau chi 0,05
    k = tt.phan_loai(nn, st1d, sau)
    check(k["nhan"] == "!" and abs(k["dq_nong"] - 0.05) < 1e-9, "tim nong mu it (dq_nong 0,05 < 0,1) -> !")
    check(tt.phan_loai(nn, st1d, sau, {**tt.TC_MAC_DINH, "dq_nong": 0.04})["nhan"] == "!!", "dq_nong = 0,04 <= 0,05 -> !!")
    check(tt.phan_loai(nn, st1d, sau, {**tt.TC_MAC_DINH, "dq_nong": -2})["nhan"] == "!!", "dq_nong = -2 = bo dieu kien nay")
    check(all(tt.phan_loai(nn, x, sau)["nhan"] in ("!!", "!") for x in (st1, st1b, st1c, st1d)), "luot nong cua a8k duoi 75%: the nao cung co nhan")
    # --- ti_nong_hay: dieu kien RIENG cua ! -- tim nong don tu 75% luot tro len vao a8k thi qua lo, khong gan nhan
    st1e = [S("c", 160, .4), S("a", 30, .1), S("b", 10, .1)]                     # 80%
    st1f = [S("c", 150, .4), S("a", 40, .1), S("b", 10, .1)]                     # dung 75%
    st1g = [S("c", 149, .4), S("a", 41, .1), S("b", 10, .1)]                     # 74,5%
    k = tt.phan_loai(nn, st1e, sau)
    check(k["nhan"] is None and abs(k["ti_nong"] - 0.8) < 1e-9 and k["dq"] >= 0.2, "80% luot nong -> khong gan ! (du qua het dieu kien chung)")
    check(tt.phan_loai(nn, st1f, sau)["nhan"] is None and tt.phan_loai(nn, st1g, sau)["nhan"] == "!", "nguong nghiem ngat: 75% -> khong, 74,5% -> !")
    check(tt.phan_loai(nn, st1e, sau, {**tt.TC_MAC_DINH, "ti_nong_hay": 0.81})["nhan"] == "!", "ti_nong_hay = 81% -> 80% duoc !")
    st1h = [S("c", 200, .4), S("a", 0, .1), S("b", 0, .1)]                       # 100% luot nong
    check(tt.phan_loai(nn, st1h, sau, {**tt.TC_MAC_DINH, "ti_nong_hay": 1.0})["nhan"] == "!" and tt.phan_loai(nn, st1h, sau, {**tt.TC_MAC_DINH, "ti_nong_hay": 0.999})["nhan"] is None,
          "ti_nong_hay = 100% = bo dieu kien (ke ca khi tim nong don het 100%)")
    check(tt.phan_loai(nn, st1, sau)["nhan"] == "!!" and tt.phan_loai(nn, st1, sau, {**tt.TC_MAC_DINH, "ti_nong_hay": 0.25})["nhan"] == "!!", "!! khong bi anh huong")
    check(tt.phan_loai({"q": 0, "policy": [("a", 1.0)]}, st1, [S("a", 9, .1)])["ly_do"] == "it_nuoc", "1 nuoc hop le -> it_nuoc")
    check(tt.phan_loai(nn, st1, [S("c", 3000, .6), S("a", 3000, .1), S("b", 500, .2)])["ly_do"] == "hoa_luot", "a8k hoa luot -> hoa_luot")
    check(tt.phan_loai(nn, [S("a", 100, .1), S("b", 100, .1)], [S("c", 5000, .6), S("a", 2000, .1)])["ly_do"] == "hoa_luot", "a200 hoa luot -> hoa_luot")
    check(tt.phan_loai(nn, st1, [S("c", 5000, .6), S("b", 2000, .1)])["ly_do"] == "thieu_a200", "a200 khong co trong thong ke 8000 -> thieu_a200")
    check(tt.phan_loai(nn, st1, sau, {**tt.TC_MAC_DINH, "dq": 0.6})["nhan"] is None, "dq tuy chinh 0,6 > 0,5 -> khong")

    print("[A2] doc_tieu_chi / chuan_tieu_chi")
    check(tt.doc_tieu_chi("0.2:0.25:25%:0.1:75%") == tt.TC_MAC_DINH and tt.doc_tieu_chi("") == tt.TC_MAC_DINH and tt.doc_tieu_chi("0.2:0.25:25%:0.1") == tt.TC_MAC_DINH,
          "mac dinh 0,2 : 0,25 : 25% : 0,1 : 75%; chuoi 4 so kieu cu van doc duoc")
    check(tt.doc_tieu_chi("0,15:20%::") == {"dq": 0.15, "ti_prior": 0.2, "ti_nong": 0.25, "dq_nong": 0.1, "ti_nong_hay": 0.75}, "dau phay thap phan, o trong = mac dinh, ti_prior nhan %")
    check(tt.doc_tieu_chi("::::90%")["ti_nong_hay"] == 0.9 and tt.doc_tieu_chi("::::1")["ti_nong_hay"] == 1.0, "o thu nam: 90% / 1")
    check(tt.doc_tieu_chi("::80%")["ti_nong_hay"] == 0.8 and tt.doc_tieu_chi({"ti_nong": 0.9})["ti_nong_hay"] == 0.9, "bo trong o 5 ma ti_nong > 75% -> lay bang ti_nong")
    check(tt.doc_tieu_chi("0.3") == {**tt.TC_MAC_DINH, "dq": 0.3} and tt.doc_tieu_chi(" 0.3 : 0.1 ")["ti_prior"] == 0.1, "thieu o cuoi / khoang trang")
    check(tt.doc_tieu_chi("::10%:-0.5") == {**tt.TC_MAC_DINH, "ti_nong": 0.1, "dq_nong": -0.5}, "ti_nong 10% = 0,1; dq_nong am duoc")
    check(tt.doc_tieu_chi({"dq": 0.5}) == {**tt.TC_MAC_DINH, "dq": 0.5}, "doc tu dict")
    for xau in ("3", "-0.1", "0.2:2", "0.2:0.2:1.5", "0.2:0.2:0.2:3", "10%", "0.2:0.2:0.2:0.1:5", "0.2:0.25:0.5:0.1:0.4", "::::20%", "0.2:0.25:0.25:0.1:0.75:1", "abc", "0.2:x", "nan"):
        try:
            tt.doc_tieu_chi(xau)
            check(False, f"{xau!r} phai bi tu choi")
        except ValueError:
            check(True, f"{xau!r} bi tu choi")
    check(tt.chuan_tieu_chi(tt.TC_MAC_DINH) == "0.2:0.25:0.25:0.1:0.75" and tt.chuan_tieu_chi("0,15:20%") == "0.15:0.2:0.25:0.1:0.75", "chuan_tieu_chi")

    # ---- B. doc dong ----
    print("[B] doc dong engine")
    s = tt.doc_stat("info string stat e2e4 N 123 P 0.1234 Q -0.123 Pnet 0.1100")
    check(s == {"m": "e2e4", "n": 123, "p": 0.1234, "q": -0.123, "pnet": 0.11}, "stat day du")
    s = tt.doc_stat("info string stat e7e8q N 0 P 0.0010 Q 0.050")
    check(s["m"] == "e7e8q" and s["pnet"] is None and s["n"] == 0, "stat khong Pnet, N = 0")
    check(tt.doc_stat("info depth 3 multipv 1 nodes 10") is None and tt.doc_stat("bestmove a1a2") is None, "dong khac -> None")
    n = tt.doc_nneval("nneval q -0.25000 d 0.1 m 33.5 policy a1a2 0.6 b2b3 0.4")
    check(n["q"] == -0.25 and n["policy"] == [("a1a2", .6), ("b2b3", .4)], "nneval policy")
    check(tt.doc_nneval("nneval none") is None, "nneval none -> None")

    # ---- C. quet_the ----
    print("[C] quet_the voi engine gia")
    with tempfile.TemporaryDirectory() as d:
        log = os.path.join(d, "log.txt")
        e = engine_gia(log)
        try:
            kq, the = tt.quet_the(e, "FEN0", "x0 x1 x2")          # 3 nuoc -> kich ban 0: !!
            check(kq["nhan"] == "!!" and kq["a8k"] == "m2" and kq["a200"] == "m0" and kq["a1"] == "m0", f"kich ban !!: {kq['nhan']} a8k={kq['a8k']}")
            kq, the = tt.quet_the(e, "FEN0", "x0")                  # 1 nuoc -> kich ban 1: !
            check(kq["nhan"] == "!" and kq["a8k"] == "m2" and kq["a200"] == "m2", "kich ban !")
            kq, the = tt.quet_the(e, "FEN0", "x0 x1")               # 2 nuoc -> kich ban 2: khong
            check(kq["nhan"] is None and kq["ly_do"] is None, "kich ban khong co gi")
            check(the["n1"] == 231 and the["n2"] == 8000, f"nut goc sau 200 va 8000: n1={the['n1']} n2={the['n2']}")
            go = [l for l in open(log).read().splitlines() if l.startswith("go nodes")]
            check(go[:2] == ["go nodes 200", "go nodes 7769"], f"lenh tim: {go[:2]} (200 roi 8000 - N1)")
            lines = open(log).read().splitlines()
            check(lines.count("position-giu-cay") == 3, "cay 200 luot duoc giu khi tim tiep (khong dat lai the)")
            check(lines.count("ucinewgame") == 3, "moi the bat dau bang ucinewgame (khong dung lai cay cua the truoc)")
            op = {l.split()[2]: l.split()[4] for l in lines if l.startswith("setoption")}
            check(op["noise-epsilon"] == "0" and op["cpuct"] == "1.5" and op["cpuct-factor"] == "0" and op["fpu-value"] == "0", "cai dat: noise 0, cpuct 1,5, cpuct-factor 0, fpu 0")
            check(op["two-fold-draws"] == "false" and op["sticky-endgames"] == "false" and op["task-workers"] == "0" and op["max-prefetch"] == "0", "cai dat: hoa 2 lan / sticky tat, task-workers 0, max-prefetch 0")
            check(op["minibatch-size"] == "32" and op["PolicySoftmaxTemp"] == "1.0" and op["MultiPV"] == "64" and op["RootStats"] == "true", "cai dat: minibatch 32, policy-temp 1,0, MultiPV 64, RootStats")
            check(kq["ly_do"] is None and the["fen"].startswith("FEN0/2"), f"FEN lay tu engine: {the['fen']}")
            kq, the = tt.quet_the(e, "FEN0", "x0 x1 x2")
            ban = tt.ban_ghi(kq, the, "FEN0", "x0 x1 x2", "G5", 7, "r1", 3)
            check(ban["nhan"] == "!!" and ban["a8k"] == "m2" and ban["a200"] == "m0" and ban["a1"] == "m0" and ban["p_a8k"] == 0.1 and ban["che_do"] == "G5", "ban ghi: nhan, a8k, a200, a1, P(a8k), che do")
            check(ban["n200_a8k"] > 0 and ban["n8k_a8k"] > 4000 and ban["g"] > 70 and ban["v1"] == 0.1 and ban["ben"] == "w", "ban ghi: N200(a8k), N8k, G, V1, ben di")
            check(ban["top"][0][0] == "m2" and {t[0] for t in ban["top"]} >= {"m2", "m0"} and json.loads(json.dumps(ban)) == ban, "ban ghi: top nuoc ung vien + JSON thuan")
            # the trung
            e.the_moi("FEN0", "x0 x1 x2")
            kq, the = tt.quet_the(e, "FEN0", "x0 x1 x2", da_thay=lambda f: True)
            check(kq["ly_do"] == "the_trung" and the is None, "the da quet -> the_trung, khong tim kiem")
        finally:
            e.dong()
            os.environ.pop("FAKE_LOG", None)

    # ---- D. Quet nhieu luong ----
    print("[D] Quet: nhieu luong, ket_qua.jsonl (mot dong / van), tep van, the trung, thong ke")
    with tempfile.TemporaryDirectory() as d:
        tk = tt.ThongKe()
        q = tt.Quet(lambda: tt.Engine("-", "-", exe=[sys.executable, FAKE]), d, "r1", 5, tk, lambda: None, lambda: False)
        nguon = os.path.join(d, "nguon")
        van = [VanGia("FENA", 9, nguon), VanGia("FENB", 6, nguon), VanGia("FENA", 9, nguon)]      # van 3 trung van 1 (cung FEN, cung nuoc) -> the trung
        q.chay(van, "G3", 2)
        dong = open(os.path.join(d, "ket_qua.jsonl")).read().splitlines()
        bg = [json.loads(l) for l in dong]
        # 2 luong: neu van 2 (6 the) xong truoc van 1 (9 the) thi van 3 (trung van 1) chay song song voi van 1 va CHIA cac the trung voi no
        # (the nao den truoc thi quet) -> 2 hoac 3 van co dau hieu tuy thoi diem; tong dau hieu / the quet / the trung ben duoi van co dinh.
        check(len(bg) in (2, 3), f"{len(bg)} van co dau hieu (2, hoac 3 neu van trung chay song song va chia the voi van 1)")
        check(len({b["id"] for b in bg}) == len(bg) and all(b["id"].startswith("r1-") and b["v"] == 2 for b in bg), "id dong duy nhat, v = 2")
        ma = [v.id for v in van]
        check(all(m.startswith("r1-") for m in ma) and len(set(ma)) == 3, f"ma van duy nhat: {ma}")
        check(all(b["van"] in ma for b in bg) and all(b["mang"] == 5 and b["run"] == "r1" and b["che_do"] == "G3" and b["ket_qua"] == "1-0" for b in bg), "dong van: ma, mang gen5, run r1, che do G3, ket qua")
        # van 9 nuoc: ply 0..8 -> kich ban k%3: 0,3,6 = !! ; 1,4,7 = ! ; van 6: ply 0..5: 2 !! + 2 !  (FENA/FENB co FEN rieng nen khong trung nhau)
        dem = {}
        for b in bg:
            for x in b["dau_hieu"]:
                dem[x["nhan"]] = dem.get(x["nhan"], 0) + 1
        check(dem == {"!!": 5, "!": 5}, f"dem nhan trong cac dong van: {dem}")
        check(all("ply" in x and "fen" in x and "a8k" in x and "g" in x and "nuoc" not in x and "fen_dau" not in x for b in bg for x in b["dau_hieu"]), "dau hieu: co ply/fen/a8k/g, khong lap truong cua ca van")
        check(all(b["so_nuoc"] == b["da_quet"] and b["fen_dau"] in ("FENA", "FENB") for b in bg), "van quet het: so_nuoc = da_quet, co fen_dau")
        for b in bg:
            p = os.path.join(d, "van", b["van"] + ".xz")
            goc = next(v for v in van if v.id == b["van"])
            check(os.path.exists(p) and open(p, "rb").read() == goc.noi_dung, f"tep van {b['van']} da chep nguyen ven")
        check(sorted(os.listdir(os.path.join(d, "van"))) == sorted(b["van"] + ".xz" for b in bg), "chi chep van co dau hieu (khong tep .tmp du)")
        t = tk.chup()
        check(t["the_quet"]["G3"] == 9 + 6, f"the_quet = the khac nhau da quet ({t['the_quet']}); 9 the trung khong quet lai")
        check(t["bo_qua"]["G3:the_trung"] == 9, f"9 the cua van trung bi bo ({t['bo_qua']})")
        check(t["tim_duoc"] == {"G3:!!": 5, "G3:!": 5}, f"tim_duoc: {t['tim_duoc']}")
        check(t["khac_a1"]["G3:co"] == 10 and t["khac_a1"]["G3:khong"] == 5, f"khac_a1: {t['khac_a1']}")
        check(sum(v for k2, v in t["theo_v1"].items() if k2.endswith(":quet")) == 15, "theo_v1 dem 15 the da quet that")
        check(q.van_quet == {"G3": 3} and q.van_co_dau_hieu == {"G3": len(bg)}, f"dem van: {q.van_quet} / {q.van_co_dau_hieu}")
        check(q.giay_van > 0, "do duoc giay quet moi van")

    # D2. dung giua chung (het gio): van dang quet do duoc luu voi cac the da quet; van chua quet bi bo
    print("[D2] Quet: het gio giua chung / van khong co tep goc")
    with tempfile.TemporaryDirectory() as d:
        tk = tt.ThongKe()
        dem_go = [0]

        def het_gio():
            dem_go[0] += 1
            return dem_go[0] > 6                      # chi cho quet ~6 lan kiem tra: van 1 dung giua chung
        q = tt.Quet(lambda: tt.Engine("-", "-", exe=[sys.executable, FAKE]), d, "r2", 5, tk, lambda: None, het_gio)
        nguon = os.path.join(d, "nguon")
        v1 = VanGia("FENC", 30, nguon)
        v2 = VanGia("FEND", 30, nguon)
        q.chay([v1, v2], "G5", 1)
        bg = [json.loads(l) for l in open(os.path.join(d, "ket_qua.jsonl")).read().splitlines()] if os.path.exists(os.path.join(d, "ket_qua.jsonl")) else []
        check(len(bg) == 1 and bg[0]["van"] == v1.id and 0 < bg[0]["da_quet"] < 30 and bg[0]["so_nuoc"] == 30, f"van dung giua chung van duoc luu: {[(b['van'], b['da_quet']) for b in bg]}")
        check(os.path.exists(os.path.join(d, "van", v1.id + ".xz")) and not os.path.exists(os.path.join(d, "van", v2.id + ".xz")), "chi van da quet duoc chep; van chua quet bi bo")
    with tempfile.TemporaryDirectory() as d:
        q = tt.Quet(lambda: tt.Engine("-", "-", exe=[sys.executable, FAKE]), d, "r3", 5, tt.ThongKe(), lambda: None, lambda: False)
        q.chay([VanGia("FENE", 6)], "G3", 1)                  # khong co tep goc de chep
        check(not os.path.exists(os.path.join(d, "ket_qua.jsonl")) or open(os.path.join(d, "ket_qua.jsonl")).read() == "", "van co dau hieu nhung khong co tep goc: khong ghi dong (app khong mo duoc)")
        check(q.van_quet == {"G3": 1} and not q.van_co_dau_hieu, f"van van duoc tinh la da quet: {q.van_quet}")

    # ---- E. lay_ket_qua ----
    print("[E] lay_ket_qua: offset, dong do, van kem theo")
    with tempfile.TemporaryDirectory() as d:
        tep = os.path.join(d, "ket_qua.jsonl")
        os.makedirs(os.path.join(d, "van"))
        for m in ("a-1", "a-2", "a-3", "a-4"):
            open(os.path.join(d, "van", m + ".xz"), "wb").write(bytes(range(200)) + m.encode())
        d1, d2 = '{"id":"1","van":"a-1"}\n', '{"id":"2","van":"a-2"}\n'
        open(tep, "w", newline="\n").write(d1 + d2 + '{"id":"3","van":"a-3"')       # dong 3 chua xong
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, ra=o)
        ls = o.getvalue().splitlines()
        check(ls[0] == f"FZ_TT_OFF {len(d1) + len(d2)}" and ls[1:3] == d1.splitlines() + d2.splitlines() and '"a-3"' not in o.getvalue(), "chi gui dong day du; offset = het dong 2")
        check([l for l in ls if l.startswith("FZ_TT_VAN ")] == ["FZ_TT_VAN a-1 203", "FZ_TT_VAN a-2 203"] and ls.count("FZ_TT_VAN_HET") == 2, "moi van co khoi FZ_TT_VAN ... FZ_TT_VAN_HET")
        check(ls[-2].startswith("FZ_TT_TIEN_DO ") and ls[-1] == "FZ_TT_XONG chay", "co tien do + trang thai chay")
        i0 = ls.index("FZ_TT_VAN a-1 203")
        import base64 as b64
        check(b64.b64decode("".join(ls[i0 + 1:ls.index("FZ_TT_VAN_HET", i0)])) == bytes(range(200)) + b"a-1" and all(len(x) <= 76 for x in ls[i0 + 1:i0 + 5]), "base64 giai ma ra dung tep van, dong <= 76 ky tu")
        open(tep, "a", newline="\n").write('}\n{"id":"4","van":"a-4"}\n')
        o = io.StringIO()
        tt.lay_ket_qua(d, len(d1) + len(d2), ra=o)
        ls = o.getvalue().splitlines()
        check(ls[1:3] == ['{"id":"3","van":"a-3"}', '{"id":"4","van":"a-4"}'] and ls[0] == f"FZ_TT_OFF {4 * len(d1)}", f"lan sau noi tiep tu offset cu: {ls[:3]}")
        o = io.StringIO()
        tt.lay_ket_qua(d, 4 * len(d1), ra=o)
        check(o.getvalue().splitlines()[0] == f"FZ_TT_OFF {4 * len(d1)}", "het du lieu: offset giu nguyen")
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, toi_da=10, ra=o)
        check(o.getvalue().splitlines()[0] == "FZ_TT_OFF 0", "toi_da nho hon mot dong: khong gui nua dong")
        # gioi han so dong / so byte van moi lan
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, ra=o, toi_dong=1)
        ls = o.getvalue().splitlines()
        check(ls[0] == f"FZ_TT_OFF {len(d1)}" and ls[1] == d1.rstrip() and sum(1 for l in ls if l.startswith("FZ_TT_VAN ")) == 1, "toi_dong = 1: chi mot van, offset sau dong 1")
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, ra=o, toi_byte_van=100)
        ls = o.getvalue().splitlines()
        check(ls[0] == f"FZ_TT_OFF {len(d1)}" and sum(1 for l in ls if l.startswith("FZ_TT_VAN ")) == 1, "van vuot gioi han byte: van dau van duoc gui (it nhat mot), van sau de lan sau")
        # van thieu tep: bao thieu, van gui dong
        os.remove(os.path.join(d, "van", "a-2.xz"))
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, ra=o)
        check("FZ_TT_VAN_THIEU a-2" in o.getvalue().splitlines() and "FZ_TT_VAN a-1 203" in o.getvalue().splitlines(), "tep van thieu: bao FZ_TT_VAN_THIEU")
        open(os.path.join(d, "xong"), "w").write("1")
        json.dump({"run": "x", "the": 1}, open(os.path.join(d, "tien_do.json"), "w"))
        o = io.StringIO()
        tt.lay_ket_qua(d, 0, ra=o)
        ls = o.getvalue().splitlines()
        check(ls[-1] == "FZ_TT_XONG xong" and json.loads(ls[-2].split(" ", 1)[1]) == {"run": "x", "the": 1}, "tien do + xong")
        o = io.StringIO()
        tt.lay_ket_qua(os.path.join(d, "khong_co"), 0, ra=o)
        check(o.getvalue().splitlines()[0] == "FZ_TT_OFF 0", "thu muc chua co: offset 0, khong loi")

    # ---- F. lenh_sinh ----
    print("[F] lenh_sinh: G3 / G5")
    c3 = tt.lenh_sinh("G3", 12, "/c/gen1.fzw", "fzcuda", "/c/ra", "/c/sach.txt", "/c/dung")
    c5 = tt.lenh_sinh("G5", 12, "/c/gen1.fzw", "fzcuda", "/c/ra", "/c/sach.txt", "/c/dung", elo_cat=70.44)

    def arg(c, k):
        return c[c.index(k) + 1]
    check(arg(c3, "--visits") == "200" and arg(c3, "--fast-prob") == "0" and "--fast-visits" not in c3, "G3: 200 luot, PCR tat")
    check(arg(c5, "--visits") == "8000" and arg(c5, "--fast-visits") == "200" and arg(c5, "--fast-prob") == "0.75", "G5: 8000 luot, 75% nuoc nong 200")
    for c in (c3, c5):
        check(arg(c, "--noise-epsilon") == "0.25" and arg(c, "--noise-alpha") == "0.15" and arg(c, "--temperature") == "0.5" and arg(c, "--temp-elo-cutoff") == "70.44",
              "sinh van nhu huan luyen: nhieu goc eps 0,25 / alpha 0,15, temperature 0,5, loai nuoc sai 70,44")
        check("max-prefetch=0" in c and "minibatch-size=32" in c and arg(c, "--start-fen") == "/c/sach.txt" and arg(c, "--stop-file") == "/c/dung", "search-opt + the khoi dau + tep dung")
        check("--batch-aggregate" in c and arg(c, "--fixed-batch") == "64" and arg(c, "--provider") == "fzcuda" and arg(c, "--max-moves") == "400", "bo chay fzcuda nhu 04l")
    check("--fast-cpuct" in c5 and arg(c5, "--fast-cpuct") == "1.5" and arg(c5, "--fast-noise-eps") == "0", "G5: nuoc nong cpuct 1,5, khong nhieu (nhu huan luyen)")
    c = tt.lenh_sinh("G3", 4, "n.onnx", "cuda", "r", "s", "", elo_cat=0, phien_phu=True)
    check("--fixed-batch" not in c and arg(c, "--extra-batches") == "16,32,48" and "--temp-elo-cutoff" not in c and "--stop-file" not in c, "onnx: khong fixed-batch, co extra-batches; elo_cat 0 khong cat")
    try:
        tt.lenh_sinh("G9", 1, "n", "p", "r", "s", "")
        check(False, "che do la phai bao loi")
    except ValueError:
        check(True, "che do la -> ValueError")

    # ---- G. chay ----
    print("[G] chay(): sinh -> quet -> tien do (selfplay va doc van la ban gia)")
    with tempfile.TemporaryDirectory() as d:
        goi = []
        thuc = {"run": tt.subprocess.run, "sinh": tt.sinh_the_khoi_dau, "doc": tt.doc_cac_van, "eng": tt.Engine}
        tt.subprocess.run = lambda c, **kw: (goi.append(c), os.makedirs(c[c.index("--out") + 1], exist_ok=True), type("R", (), {"returncode": 0})())[2]
        tt.sinh_the_khoi_dau = lambda duong, n: open(duong, "w").write("x\n" * n)
        tt.doc_cac_van = lambda thu_muc: ([VanGia(f"FEN{len(goi)}", 6, os.path.join(d, "goc")), VanGia(f"FEN{len(goi)}Z", 6, os.path.join(d, "goc"))], 1)
        tt.Engine = lambda net, prov, mo_ta="", exe=None, nn_cache=0: thuc["eng"](net, prov, mo_ta=mo_ta, exe=[sys.executable, FAKE])
        try:
            a = tt.main(["chay", "--run", "t1", "--mang", "3", "--net", "n.fzw", "--thu-muc", d, "--giay", "200", "--che-do", "G3,G5", "--so-van", "2", "--luong", "2"])
        finally:
            tt.subprocess.run, tt.sinh_the_khoi_dau, tt.doc_cac_van, tt.Engine = thuc["run"], thuc["sinh"], thuc["doc"], thuc["eng"]
        check(a == 0, "chay tra 0")
        ti = json.load(open(os.path.join(d, "tien_do.json")))
        check(ti["giai_doan"] == "xong" and os.path.exists(os.path.join(d, "xong")), "tien do: giai doan xong, co tep xong")
        che = [c[c.index("--visits") + 1] for c in goi]
        check(len(goi) >= 2 and che[0] == "200" and che[1] == "8000", f"cac dot xen G3 / G5 (--visits: {che})")
        check(ti["van_sinh"].get("G3", 0) >= 2 and ti["van_sinh"].get("G5", 0) >= 2 and ti["van_hong"] >= 2, f"dem van: {ti['van_sinh']}, hong {ti['van_hong']}")
        t = ti["thong_ke"]
        check(t["the_quet"]["G3"] >= 12 and t["the_quet"]["G5"] >= 12, f"the_quet theo che do: {t['the_quet']}")
        bg = [json.loads(l) for l in open(os.path.join(d, "ket_qua.jsonl"))]
        n = sum(len(b["dau_hieu"]) for b in bg)
        check(n == sum(t["tim_duoc"].values()) and n > 0 and len(bg) == sum(ti["van_co_dau_hieu"].values()), f"ket_qua.jsonl: {len(bg)} van / {n} dau hieu khop thong ke")
        check(all(os.path.exists(os.path.join(d, "van", b["van"] + ".xz")) for b in bg) and ti["cho_quet"] == 0, "moi van co dau hieu co tep van; khong con van cho quet")
        check(not any(x.startswith("van_") for x in os.listdir(d)), "thu muc van da xoa sau khi quet")
        # dung som bang tep dung
        dung = os.path.join(d, "dung")
        open(dung, "w").write("1")
        tt.subprocess.run, tt.sinh_the_khoi_dau, tt.doc_cac_van, tt.Engine = (lambda c, **kw: (_ for _ in ()).throw(AssertionError("khong duoc sinh")), thuc["sinh"], thuc["doc"], thuc["eng"])
        try:
            a = tt.main(["chay", "--run", "t2", "--mang", "3", "--net", "n.fzw", "--thu-muc", d + "/b", "--giay", "500", "--dung", dung])
        finally:
            tt.subprocess.run = thuc["run"]
        check(a == 0 and json.load(open(os.path.join(d, "b", "tien_do.json")))["giai_doan"] == "xong", "co tep dung ngay tu dau: khong sinh van, thoat sach")

    # ---- H. kiem engine truoc khi chay ----
    print("[H] chay(): engine cu (nneval none) -> bao loi ro, KHONG sinh van, tra 4")
    with tempfile.TemporaryDirectory() as d:
        thuc = {"run": tt.subprocess.run, "sinh": tt.sinh_the_khoi_dau, "eng": tt.Engine}
        tt.subprocess.run = lambda c, **kw: (_ for _ in ()).throw(AssertionError("khong duoc sinh van"))
        tt.sinh_the_khoi_dau = lambda duong, n: open(duong, "w").write("x\n" * n)
        tt.Engine = lambda net, prov, mo_ta="", exe=None, nn_cache=0: thuc["eng"](net, prov, mo_ta=mo_ta, exe=[sys.executable, FAKE])
        os.environ["FAKE_KHONG_NNEVAL"] = "1"
        buf = io.StringIO()
        try:
            with contextlib.redirect_stdout(buf):
                a = tt.main(["chay", "--run", "t3", "--mang", "3", "--net", "n.fzw", "--thu-muc", d, "--giay", "200", "--che-do", "G3"])
        finally:
            del os.environ["FAKE_KHONG_NNEVAL"]
            tt.subprocess.run, tt.sinh_the_khoi_dau, tt.Engine = thuc["run"], thuc["sinh"], thuc["eng"]
        ti = json.load(open(os.path.join(d, "tien_do.json")))
        check(a == 4 and ti["giai_doan"] == "loi", f"tra 4, giai doan loi (a={a}, {ti['giai_doan']})")
        check("nneval khong dung duoc" in ti.get("loi_engine", "") and "failed to load backend" in ti.get("loi_engine", ""), f"loi_engine co ly do cua engine: {ti.get('loi_engine')!r}")
        check("Can binary custom_engine moi hon" in buf.getvalue() and not os.path.exists(os.path.join(d, "kiem_engine.txt")), "in huong dan, don tep kiem")

    print("\n" + "=" * 60)
    print(f"RESULT: {PASS} passed, {FAIL} failed")
    print("=" * 60)
    sys.exit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
