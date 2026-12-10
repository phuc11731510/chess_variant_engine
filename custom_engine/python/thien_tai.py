# -*- coding: utf-8 -*-
"""thien_tai.py -- TU DONG TIM THE CO NUOC THIEN TAI (!!) VA NUOC HAY (!) bang chinh ket qua tim kiem cua engine.

Khong dung hieu biet cua nguoi (khong "thi quan", khong dem vat chat): moi the cua mot van duoc hoi ba lan, CUNG MOT MANG:
  - 1 nut:    prior tho P(a) va gia tri tho V1 (UCI `nneval policy`, khong tim kiem);
  - 200 nut:  MCTS 200 luot (N200, Q200 tung nuoc);
  - 8000 nut: MCTS tiep tuc toi 8000 luot (cay 200 luot duoc giu: `go nodes 8000-N1` tren cung the, ReuseTree) -> N8k, Q8k tung nuoc.
Ky hieu:  a1 = nuoc co prior tho lon nhat;  a200 = nuoc nhieu luot nhat o 200 nut;  a8k = nuoc nhieu luot nhat o 8000 nut (= "nuoc thien tai" theo
dinh nghia cua chu du an);  a8k2 = nuoc nhieu luot thu hai o 8000 nut;  E(q) = 400 log10((1+q)/(1-q)) (dung ham EloOfValue cua engine, kep o +-0,998).
DOI THU = nuoc co Q8k cao nhat trong {a8k2, a200 (chi khi a200 != a8k)}.   Q* = gia tri o 8000 nut, Qn = gia tri o 200 nut (cung phia ben di, cung mang).
NAM TIEU CHI (so chinh duoc luc chay o `fz` -> b, mac dinh trong ngoac; --tieu-chi dq:ti_prior:ti_nong:dq_nong:ti_nong_hay):
  dq        (0,2)   hieu Q sau:   dq   = Q*(a8k) - Q*(doi thu)            phai  >= dq     (hieu diem ky vong = dq / 2 van; tuyen tinh, khong phong dai o the an bai nhu Elo)
  ti_prior  (0,25)  prior tho:    P(a8k) / P(a1)                         phai  <= ti_prior   (mang khong thay nuoc do so voi nuoc no thich nhat)
  ti_nong   (25%)   luot tim nong: N200(a8k) / tong N200                 phai  <  ti_nong    (chi de phan biet !! voi !)
  dq_nong   (0,1)  tim nong mu:   Q*(a8k) - Qn(a200)                    phai  >= dq_nong    (chi de phan biet !! voi !; tim nong tuong the chi hon chut, that ra hon nhieu)
  ti_nong_hay (75%) luot tim nong cho `!`: N200(a8k) / tong N200          phai  <  ti_nong_hay (chi cho !; 100% = bo; phai >= ti_nong)
  DIEU KIEN CHUNG:  co tu 2 nuoc hop le tro len,  a8k != a1,  dq >= dq,  P(a8k)/P(a1) <= ti_prior
  !!  (thien tai):  dieu kien chung,  a8k != a200,  ti_nong < ti_nong,  Q*(a8k) - Qn(a200) >= dq_nong     (tim nong bo sot han nuoc nay)
  !   (nuoc hay):   dieu kien chung, khong du ba dieu kien !!, va ti_nong < ti_nong_hay   (nuoc tim nong da don gan het luot vao -> qua lo, khong tinh)
Vi ti_nong_hay >= ti_nong nen hai cap long nhau: moi the `!!` cung qua dieu kien luot nong cua `!`.
G = E(Q*(a8k)) - E(Q*(doi thu)) (Elo) van duoc tinh va ghi de xem, KHONG con dung de loc (E phong dai o the sap an bai: Q 0,996 vs 0,998 van ra G 121 Elo).
Khong xep hang do "thien tai" cua cac the. Moi the tim duoc ghi: FEN, nhan, a8k, a200, a1, P(a8k), N200(a8k), dq, dq_nong, ti_prior, ti_nong, G (va V1, Q8k, Q200, nuoc canh tranh...).

Cai dat tim kiem KHI QUET = DUNG nhu sinh du lieu huan luyen (04l: cpuct 1,5, cpuct-factor 0, fpu-value 0, hai-lan-hoa off, sticky off, task-workers 0, max-prefetch 0,
minibatch 32, policy-temp 1,0) NHUNG TAT nhieu Dirichlet (noise-epsilon 0: nhan !! / ! khong phu thuoc may rui). Moi tim kiem <= 8000 luot (nut goc).

HAI BO SO LUOT KHAC NHAU (khong nham):
  (a) SO LUOT KHI CHOI (sinh van, "arena" lay du lieu): nguoi dung tu chon  nong : sau : ty le tim sau (%)  -- PCR. Mac dinh co hai bo xen ke:
        G3 = 200:200:0   hai ben deu 200 luot, khong PCR
        G5 = 200:8000:25 hai ben PCR: 75% nuoc tim nong 200 luot, 25% nuoc tim sau 8000 luot
      hoac bat ky `nong:sau:%` (vd 100:3000:40) -- `--che-do G3,G5,100:3000:40` (cac bo xen ke tung dot).
  (b) SO LUOT KHI LOC (quet moi the): 1 nut / LOC_NONG luot (mac dinh 200) / LOC_SAU luot (mac dinh 8000) -- `--loc-nong`, `--loc-sau`. Con "200" trong dieu
      kien "a8k != a200" la LOC_NONG nay, KHONG phai so luot tim nong luc choi o (a).
Chon nuoc: nhu huan luyen (temperature 0,5, loai nuoc kem hon nuoc nhieu luot nhat qua 70,44 Elo), the khoi dau tu sinh_the_khoi_dau_ma.py --cap-doi-mau.
Nhieu Dirichlet KHI SINH VAN: nhu huan luyen (tu 2026-12-10): eps 0,25 / alpha 0,15 o goc cho nuoc tim day du (ca G3), nuoc tim nong cua PCR khong nhieu.
Moi THE cua van (khong chi nuoc da di) duoc quet: muc tieu la tim the CO nuoc thien tai, khong phai nuoc thien tai da duoc di.

Dung:
  python3 thien_tai.py chay --run <ma> --mang <doi> --net <tep> --thu-muc <thu muc> --giay <SECS> [--dung <tep>] [--che-do G3,G5|nong:sau:%,...]
                            [--tieu-chi dq:ti_prior:ti_nong:dq_nong:ti_nong_hay] [--loc-nong 200] [--loc-sau 8000] ...
  python3 thien_tai.py lay <thu muc> <offset>          # (cho may bang) in cac dong ket qua moi tu <offset> + tien do; xem lay_ket_qua()
  python3 thien_tai.py quet-mot --net <tep> --fen <FEN> [--nuoc "m1 m2 ..."]      # kiem thu: mot the, in JSON
  python3 thien_tai.py quet-van <thu muc van> --net <tep>                         # kiem thu: quet cac van trong thu muc (khong sinh van)
"""
import argparse
import json
import math
import os
import queue
import random
import re
import shutil
import subprocess
import sys
import threading
import time

AQ = os.path.dirname(os.path.abspath(__file__))
E_DIR = os.path.dirname(AQ)                       # .../custom_engine
sys.path.insert(0, AQ)

ELO_CAT = 70.44           # Elo: cung hang so loai nuoc sai cua tu dau (--temp-elo-cutoff); cung la moc chia cot cua G_BIN
TC_MAC_DINH = {"dq": 0.2, "ti_prior": 0.25, "ti_nong": 0.25, "dq_nong": 0.1, "ti_nong_hay": 0.75}   # xem docstring dau tep
TC_TEN = ("dq", "ti_prior", "ti_nong", "dq_nong", "ti_nong_hay")
NUT_NONG, NUT_SAU = 200, 8000
NHIEU_SINH = 0.25         # eps nhieu Dirichlet khi SINH VAN (= mac dinh cua `run.sh --selfplay`, nhu du lieu huan luyen); QUET the thi khong nhieu
KEP_S = 0.001             # nhu EloOfValue (selfplay_game.cc): s = (1+q)/2 kep [0,001; 0,999]
SO_UNG_VIEN = 8           # so nuoc ghi kem trong moi the tim duoc

# Cai dat tim kiem cua engine QUET = sinh du lieu huan luyen (04l), tru nhieu Dirichlet. Ten tuy chon = lc0 passthrough cua engine UCI (search_opts.cc).
TUY_CHON = {
    "ReuseTree": "true", "Threads": "1", "MultiPV": "64", "RootStats": "true", "Temperature": "0",
    "PolicySoftmaxTemp": "1.0", "cpuct": "1.5", "cpuct-factor": "0", "fpu-value": "0",
    "two-fold-draws": "false", "sticky-endgames": "false", "task-workers": "0", "max-prefetch": "0",
    "minibatch-size": "32", "noise-epsilon": "0",
}
NN_CACHE = 400000         # moi tien trinh engine (~0,16 GB/100k o; 04l dung 2 trieu cho MOT tien trinh)


# ---------------------------------------------------------------------------------------------------------------------
# Phan loai (thuan tuy, kiem thu duoc)
# ---------------------------------------------------------------------------------------------------------------------
def elo(q):
    """E(q): Elo cua gia tri q (-1..1) -- y het EloOfValue cua engine."""
    s = min(max(0.5 * (1.0 + q), KEP_S), 1.0 - KEP_S)
    return 400.0 / math.log(10.0) * math.log(s / (1.0 - s))


def doc_tieu_chi(spec):
    """Doc nam tieu chi 'dq:ti_prior:ti_nong:dq_nong:ti_nong_hay' (vd '0.2:0.25:25%:0.1:75%'; dau phay thap phan hay dau cham;
    ti_prior, ti_nong, ti_nong_hay nhan ca phan tram '25%'; de trong mot o hoac thieu o cuoi = mac dinh). Tra dict; sai -> ValueError.
    dq in [0, 2], ti_prior in [0, 1], ti_nong in [0, 1], dq_nong in [-2, 2] (-2 = bo dieu kien nay), ti_nong_hay in [0, 1] (1 = bo) va
    >= ti_nong (`!` phai noi hon `!!`); bo trong ti_nong_hay ma ti_nong > 75% thi lay bang ti_nong."""
    ten = TC_TEN
    if isinstance(spec, dict):
        spec = ":".join("" if spec.get(k) is None else str(spec[k]) for k in ten)
    p = str(spec).replace(" ", "").replace(",", ".").split(":")
    if len(p) > len(ten):
        raise ValueError(f"{spec!r}: can toi da {len(ten)} so {':'.join(ten)}")
    kq = dict(TC_MAC_DINH)
    gioi_han = {"dq": (0.0, 2.0), "ti_prior": (0.0, 1.0), "ti_nong": (0.0, 1.0), "dq_nong": (-2.0, 2.0), "ti_nong_hay": (0.0, 1.0)}
    for k, t in zip(ten, p):
        if t == "":
            continue
        pct = t.endswith("%")
        try:
            v = float(t[:-1] if pct else t)
        except ValueError:
            raise ValueError(f"{k}: {t!r} khong phai so")
        if pct:
            if k not in ("ti_prior", "ti_nong", "ti_nong_hay"):
                raise ValueError(f"{k}: khong dung % (chi ti_prior, ti_nong, ti_nong_hay)")
            v /= 100.0
        lo, hi = gioi_han[k]
        if not lo <= v <= hi or v != v:
            raise ValueError(f"{k} = {t} ngoai khoang [{lo:g}, {hi:g}]")
        kq[k] = round(v, 6)
    if len(p) < 5 or p[4] == "":
        kq["ti_nong_hay"] = max(kq["ti_nong_hay"], kq["ti_nong"])
    elif kq["ti_nong_hay"] < kq["ti_nong"]:
        raise ValueError(f"ti_nong_hay = {kq['ti_nong_hay']:g} phai >= ti_nong = {kq['ti_nong']:g} (dieu kien cua ! phai noi hon cua !!)")
    return kq


def chuan_tieu_chi(tc):
    """'0.2:0.25:0.25:0.1:0.75' (dang luu / dua cho --tieu-chi)."""
    tc = doc_tieu_chi(tc)
    return ":".join(f"{tc[k]:g}" for k in TC_TEN)


def phan_loai(nn, st1, st2, tc=TC_MAC_DINH):
    """Phan loai MOT the.
    nn  = {'q': V1 (phia ben di), 'policy': [(nuoc, P), ...]} (prior tho moi nuoc hop le, nhieu nhat truoc);
    st1 = thong ke goc o LOC_NONG nut, st2 = o LOC_SAU nut: list {'m','n','p','q'} (q: gia tri nuoc do tu phia ben di).
    tc  = nam tieu chi (xem docstring dau tep; dict cua doc_tieu_chi).
    Tra dict. 'ly_do' (neu khong the xet): it_nuoc | hoa_luot | thieu_a200 | thieu_du_lieu. Co 'nhan' = '!!' | '!' | None."""
    ds = nn.get("policy") or []
    if len(ds) < 2:
        return {"ly_do": "it_nuoc", "nhan": None}
    if len(st2) < 2 or not st1:
        return {"ly_do": "thieu_du_lieu", "nhan": None}
    a1, p_a1 = max(ds, key=lambda t: t[1])                    # max() giu phan tu dau khi bang nhau: ds da xep P giam dan
    p = dict(ds)
    s1 = sorted(st1, key=lambda e: -e["n"])
    s2 = sorted(st2, key=lambda e: -e["n"])
    if len(s1) > 1 and s1[0]["n"] == s1[1]["n"]:
        return {"ly_do": "hoa_luot", "nhan": None}            # a200 khong xac dinh
    if s2[0]["n"] == s2[1]["n"]:
        return {"ly_do": "hoa_luot", "nhan": None}            # a8k khong xac dinh
    e200, a8k, hai = s1[0], s2[0], s2[1]
    a200 = e200["m"]
    doi_thu = [hai]
    if a200 != a8k["m"]:
        e200_sau = next((e for e in st2 if e["m"] == a200), None)
        if e200_sau is None:
            return {"ly_do": "thieu_a200", "nhan": None}
        doi_thu.append(e200_sau)
    ref = max(doi_thu, key=lambda e: e["q"])
    dq = a8k["q"] - ref["q"]                                  # hieu Q sau so voi doi thu manh nhat (tieu chi dq)
    g = elo(a8k["q"]) - elo(ref["q"])                         # chi de xem (khong con dung de loc)
    khac_a1 = a8k["m"] != a1
    khac_a200 = a200 != a8k["m"]
    ti_prior = (p.get(a8k["m"], 0.0) / p_a1) if p_a1 > 0 else 1.0
    tong1 = sum(e["n"] for e in st1)
    e8k_nong = next((e for e in st1 if e["m"] == a8k["m"]), None)
    ti_nong = (e8k_nong["n"] / tong1) if (e8k_nong and tong1 > 0) else 0.0
    dq_nong = (a8k["q"] - e200["q"]) if khac_a200 else None   # tim nong tuong the chi hon chut: Q sau cua nuoc thien tai - Q nong cua nuoc tim nong chon
    chung = khac_a1 and dq >= tc["dq"] and ti_prior <= tc["ti_prior"]
    nhan = None
    if chung:
        if khac_a200 and ti_nong < tc["ti_nong"] and dq_nong >= tc["dq_nong"]:
            nhan = "!!"
        elif tc["ti_nong_hay"] >= 1 or ti_nong < tc["ti_nong_hay"]:         # tim nong don gan het luot vao no: qua lo, khong gan !
            nhan = "!"
    return {"ly_do": None, "nhan": nhan, "g": g, "dq": dq, "dq_nong": dq_nong, "ti_prior": ti_prior, "ti_nong": ti_nong,
            "a1": a1, "a200": a200, "a8k": a8k["m"], "a8k2": hai["m"], "khac_a1": khac_a1, "khac_a200": khac_a200,
            "doi_thu": ref["m"], "q_doi_thu": ref["q"], "q8k": a8k["q"], "q200_a200": e200["q"],
            "q200_a8k": e8k_nong["q"] if e8k_nong else None}


# ---------------------------------------------------------------------------------------------------------------------
# Doc dong cua engine UCI
# ---------------------------------------------------------------------------------------------------------------------
_RE_STAT = re.compile(r"^info string stat (\S+) N (\d+) P (-?[\d.]+) Q (-?[\d.]+)(?: Pnet (-?[\d.]+))?")
_RE_NODES = re.compile(r" nodes (\d+) ")


def doc_stat(dong):
    m = _RE_STAT.match(dong)
    if not m:
        return None
    return {"m": m.group(1), "n": int(m.group(2)), "p": float(m.group(3)), "q": float(m.group(4)),
            "pnet": float(m.group(5)) if m.group(5) else None}


def doc_nneval(dong):
    """'nneval q <q> d <d> m <m> policy <nuoc> <P> ...' -> {'q','d','policy':[(nuoc,P)...]}; 'nneval none' -> None."""
    t = dong.split()
    if len(t) < 5 or t[0] != "nneval" or t[1] != "q":
        return None
    kq = {"q": float(t[2]), "d": float(t[4]), "policy": []}
    if "policy" in t:
        r = t[t.index("policy") + 1:]
        kq["policy"] = [(r[i], float(r[i + 1])) for i in range(0, len(r) - 1, 2)]
    return kq


class LoiEngine(RuntimeError):
    pass


class Engine:
    """Mot tien trinh engine UCI (`run.sh --uci-nn`). Doc stdout bang luong nen: moi lenh co thoi han (khong treo vo han)."""

    def __init__(self, net, provider, mo_ta="engine", exe=None, nn_cache=NN_CACHE):
        self.mo_ta = mo_ta
        self.nn_cache = nn_cache
        lenh = exe or ["bash", os.path.join(E_DIR, "run.sh"), "--uci-nn", "--weights", net, "--provider", provider]
        if not exe and provider == "fzcuda":
            lenh += ["--fixed-batch", "32"]
        self.p = subprocess.Popen(lenh, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, bufsize=1, errors="replace")
        self.q = queue.Queue()
        threading.Thread(target=self._doc, daemon=True).start()

    def _doc(self):
        for l in self.p.stdout:
            self.q.put(l.rstrip("\n"))
        self.q.put(None)

    def gui(self, s):
        try:
            self.p.stdin.write(s + "\n")
            self.p.stdin.flush()
        except (BrokenPipeError, OSError, ValueError) as e:
            raise LoiEngine(f"{self.mo_ta}: khong ghi duoc ({e})")

    def cho(self, dk, han):
        out, t0 = [], time.time()
        while time.time() - t0 < han:
            try:
                l = self.q.get(timeout=1)
            except queue.Empty:
                continue
            if l is None:
                raise LoiEngine(f"{self.mo_ta} da dong: " + " | ".join(out[-4:]))
            out.append(l)
            if dk(l):
                return out
        raise LoiEngine(f"{self.mo_ta} khong tra loi sau {han}s: " + " | ".join(out[-4:]))

    def khoi_dong(self):
        self.gui("uci")
        self.cho(lambda l: l.startswith("uciok"), 180)
        for k, v in dict(TUY_CHON, **{"nn-cache-size": str(self.nn_cache)}).items():
            self.gui(f"setoption name {k} value {v}")
        self.gui("isready")
        self.cho(lambda l: l.startswith("readyok"), 240)

    def the_moi(self, fen, nuoc):
        """Dat the (cay MOI, khong dung lai cay cua the truoc)."""
        self.gui("ucinewgame")
        self.gui(f"position fen {fen}" + (f" moves {nuoc}" if nuoc else ""))

    def fen(self):
        self.gui("fen")
        return self.cho(lambda l: l.startswith("fen "), 60)[-1][4:].strip()

    def nneval(self):
        self.gui("nneval policy")
        out = self.cho(lambda l: l.startswith("nneval"), 120)
        l = out[-1]
        kq = doc_nneval(l)
        if kq is None:
            truoc = " | ".join(x[:160] for x in out[:-1][-3:])
            raise LoiEngine(f"{self.mo_ta}: nneval khong dung duoc: {l[:100]}" + (f" (engine noi truoc do: {truoc})" if truoc else ""))
        return kq

    def tim(self, nut):
        """`go nodes <nut>` tren the hien tai (cay giu nguyen neu da tim truoc do). -> (thong ke goc [nhieu luot nhat truoc], nut goc)."""
        self.gui(f"go nodes {nut}")
        out = self.cho(lambda l: l.startswith("bestmove"), 900 + nut)
        st = [s for s in (doc_stat(l) for l in out) if s]
        goc = 0
        for l in out:
            m = _RE_NODES.search(l)
            if l.startswith("info depth") and m:
                goc = int(m.group(1))
        return sorted(st, key=lambda e: -e["n"]), goc

    def dong(self):
        try:
            self.gui("quit")
            self.p.wait(timeout=10)
        except Exception:      # noqa: BLE001
            self.p.kill()


# ---------------------------------------------------------------------------------------------------------------------
# Quet mot the
# ---------------------------------------------------------------------------------------------------------------------
def quet_the(eng, fen_dau, nuoc, tc=TC_MAC_DINH, da_thay=None, loc_nong=NUT_NONG, loc_sau=NUT_SAU):
    """Hoi the (fen_dau + nuoc) 1 nut / 200 nut / 8000 nut va phan loai. Tra (kq phan loai, the) -- the = None neu khong quet (it nuoc, hoac
    `da_thay(fen)` bao the nay da quet roi: kq['ly_do'] = 'the_trung')."""
    eng.the_moi(fen_dau, nuoc)
    fen = eng.fen()
    eng.fen_dang = fen
    if da_thay is not None and da_thay(fen):
        return {"ly_do": "the_trung", "nhan": None}, None
    nn = eng.nneval()
    if len(nn["policy"]) < 2:
        return {"ly_do": "it_nuoc", "nhan": None}, None
    st1, n1 = eng.tim(loc_nong)
    eng.gui(f"position fen {fen_dau}" + (f" moves {nuoc}" if nuoc else ""))      # cung the: engine giu cay 200 luot
    st2, n2 = eng.tim(max(1, loc_sau - n1))
    kq = phan_loai(nn, st1, st2, tc)
    the = {"fen": fen, "nn": nn, "st1": st1, "st2": st2, "n1": n1, "n2": n2}
    return kq, the


def ban_ghi(kq, the, fen_dau, nuoc, che_do, mang, run, ply, tc=TC_MAC_DINH, loc=(NUT_NONG, NUT_SAU)):
    """Dong JSON cua mot the tim duoc (kq['nhan'] khac None). `tc` = bon tieu chi da dung de gan nhan the nay (ghi kem de doc lai / chinh nguong)."""
    nn, st1, st2 = the["nn"], the["st1"], the["st2"]
    p = dict(nn["policy"])
    n200 = {e["m"]: e["n"] for e in st1}
    q200 = {e["m"]: e["q"] for e in st1}
    cac = {e["m"]: e for e in st2}
    chon = [e["m"] for e in st2[:SO_UNG_VIEN]]
    for m in (kq["a200"], kq["a1"]):
        if m not in chon:
            chon.append(m)
    top = [[m, round(p.get(m, 0.0), 5), n200.get(m, 0), cac[m]["n"] if m in cac else 0,
            round(cac[m]["q"], 4) if m in cac else None, round(q200[m], 4) if m in q200 else None] for m in chon]   # [nuoc, P, N200, N8k, Q8k, Q200]
    return {
        "v": 1, "nhan": kq["nhan"], "tieu_chi": dict(tc), "loc": list(loc), "che_do": che_do, "mang": mang, "run": run, "ply": ply, "t": int(time.time()),
        "ben": "b" if the["fen"].split()[1:2] == ["b"] else "w",
        "fen": the["fen"], "fen_dau": fen_dau, "nuoc": nuoc,
        "a8k": kq["a8k"], "a200": kq["a200"], "a1": kq["a1"],
        "p_a8k": round(p.get(kq["a8k"], 0.0), 5), "n200_a8k": n200.get(kq["a8k"], 0),
        "n8k_a8k": cac[kq["a8k"]]["n"], "g": round(kq["g"], 2), "v1": round(the["nn"]["q"], 4),
        "q8k": round(kq["q8k"], 4), "doi_thu": kq["doi_thu"], "q_doi_thu": round(kq["q_doi_thu"], 4),
        "dq": round(kq["dq"], 4), "dq_nong": None if kq["dq_nong"] is None else round(kq["dq_nong"], 4),
        "ti_prior": round(kq["ti_prior"], 4), "ti_nong": round(kq["ti_nong"], 4),
        "q200_a200": round(kq["q200_a200"], 4), "q200_a8k": None if kq["q200_a8k"] is None else round(kq["q200_a8k"], 4),
        "n1": the["n1"], "n2": the["n2"], "top": top,
    }


# ---------------------------------------------------------------------------------------------------------------------
# So lieu tong hop (cho may bang xem: da quet bao nhieu, tim duoc bao nhieu, o dau)
# ---------------------------------------------------------------------------------------------------------------------
V1_BIN = [(-9, -0.5, "v<-0.5"), (-0.5, -0.2, "-0.5..-0.2"), (-0.2, 0.2, "-0.2..0.2"), (0.2, 0.5, "0.2..0.5"), (0.5, 9, "v>0.5")]
G_BIN = [(-1e9, 0, "<0"), (0, 35.22, "0..35"), (35.22, ELO_CAT, "35..70"), (ELO_CAT, 140.88, "70..141"), (140.88, 1e9, ">141")]
DQ_BIN = [(-9, 0, "<0"), (0, 0.1, "0..0.1"), (0.1, 0.2, "0.1..0.2"), (0.2, 0.3, "0.2..0.3"), (0.3, 0.5, "0.3..0.5"), (0.5, 9, ">0.5")]


def _bin(v, bins):
    for lo, hi, ten in bins:
        if lo <= v < hi:
            return ten
    return bins[-1][2]


class ThongKe:
    """Bo dem co khoa (nhieu luong). Moi bo dem theo che do G3 / G5 de so sanh hai bo sinh van."""

    def __init__(self, tc=TC_MAC_DINH):
        self.khoa = threading.Lock()
        self.d = {}
        self.tc = tc

    def cong(self, nhom, khoa, n=1):
        with self.khoa:
            c = self.d.setdefault(nhom, {})
            c[khoa] = c.get(khoa, 0) + n

    def ghi_the(self, che_do, kq, the, ply):
        cd = che_do
        self.cong("the_quet", cd)
        self.cong("theo_nua_nuoc", f"{cd}:{min(ply // 40, 9) * 40}")
        if the is None:
            self.cong("bo_qua", f"{cd}:it_nuoc")
            return
        v1 = the["nn"]["q"]
        self.cong("theo_v1", f"{cd}:{_bin(v1, V1_BIN)}:quet")
        if kq["ly_do"]:
            self.cong("bo_qua", f"{cd}:{kq['ly_do']}")
            return
        self.cong("khac_a1", f"{cd}:{'co' if kq['khac_a1'] else 'khong'}")
        if kq["khac_a1"]:
            self.cong("g_hist", f"{cd}:{_bin(kq['g'], G_BIN)}")
            self.cong("dq_hist", f"{cd}:{_bin(kq['dq'], DQ_BIN)}")            # phan bo hieu Q sau (de chon tieu chi dq)
            self.cong("khac_a200", f"{cd}:{'co' if kq['khac_a200'] else 'khong'}")
            tc = self.tc
            for ten, dat in (("dq", kq["dq"] >= tc["dq"]), ("ti_prior", kq["ti_prior"] <= tc["ti_prior"]),
                             ("ti_nong", kq["ti_nong"] < tc["ti_nong"]),
                             ("ti_nong_hay", tc["ti_nong_hay"] >= 1 or kq["ti_nong"] < tc["ti_nong_hay"]),
                             ("dq_nong", kq["dq_nong"] is not None and kq["dq_nong"] >= tc["dq_nong"])):
                if dat:
                    self.cong("dat_tieu_chi", f"{cd}:{ten}")                  # so the (khac a1) dat tung tieu chi rieng le
        if kq["nhan"]:
            self.cong("tim_duoc", f"{cd}:{kq['nhan']}")
            self.cong("theo_v1", f"{cd}:{_bin(v1, V1_BIN)}:{kq['nhan']}")
            self.cong("theo_nua_nuoc", f"{cd}:{min(ply // 40, 9) * 40}:{kq['nhan']}")

    def chup(self):
        with self.khoa:
            return json.loads(json.dumps(self.d))


def ghi_nguyen_tu(duong, noi_dung):
    tam = f"{duong}.tmp{os.getpid()}"
    with open(tam, "w", encoding="utf-8") as f:
        f.write(noi_dung)
    os.replace(tam, duong)


# ---------------------------------------------------------------------------------------------------------------------
# Sinh van (G3 / G5) va doc van
# ---------------------------------------------------------------------------------------------------------------------
def doc_sinh(spec):
    """Bo sinh van: 'G3' | 'G5' | 'nong:sau:%' (so luot tim NONG, so luot tim SAU, ty le nuoc tim sau theo %, 0 = khong PCR).
    -> {'nhan': ten ngan (khoa thong ke / truong che_do), 'nong', 'sau', 'pct'}. Sai -> ValueError."""
    spec = str(spec).strip()
    if spec in ("G3", "G5"):
        nong, sau, pct = (200, 200, 0.0) if spec == "G3" else (200, 8000, 25.0)
    else:
        t = spec.replace(",", ".").split(":")
        if len(t) != 3:
            raise ValueError(f"bo sinh van khong hieu: {spec!r} (G3, G5 hoac nong:sau:%)")
        try:
            nong, sau, pct = int(t[0]), int(t[1]), float(t[2])
        except ValueError:
            raise ValueError(f"bo sinh van khong hieu: {spec!r} (G3, G5 hoac nong:sau:%)")
        if nong < 1 or not 0 <= pct <= 100 or (0 < pct and sau < nong):
            raise ValueError(f"bo sinh van sai: {spec!r}: can nong >= 1, 0 <= % <= 100, sau >= nong khi % > 0")
        if pct == 0:
            sau = nong
    if (nong, sau, pct) == (200, 200, 0.0):
        nhan = "G3"
    elif (nong, sau, pct) == (200, 8000, 25.0):
        nhan = "G5"
    elif pct == 0:
        nhan = f"N{nong}"
    else:
        nhan = f"N{nong}-S{sau}-P{pct:g}"
    return {"nhan": nhan, "nong": nong, "sau": sau, "pct": pct}


def lenh_sinh(che_do, so_van, net, provider, ra, sach, tep_dung, song_song=16, elo_cat=ELO_CAT, phien_phu=False, max_giay=0):
    """Lenh `run.sh --selfplay` cua bo sinh van (`che_do` = ten / chuoi `nong:sau:%` cua doc_sinh, hoac dict do no tra). Giong 04l (cac tham so tim
    kiem y het, ke ca nhieu Dirichlet o goc: eps 0,25 / alpha 0,15 cho nuoc tim day du, nuoc nong cua PCR khong nhieu), khac: so luot / PCR theo bo sinh van."""
    s = che_do if isinstance(che_do, dict) else doc_sinh(che_do)
    c = ["bash", os.path.join(E_DIR, "run.sh"), "--selfplay", "--games", str(so_van), "--max-moves", "400"]
    if s["pct"] == 0:
        c += ["--visits", str(s["nong"]), "--fast-prob", "0"]
    elif s["pct"] == 100:
        c += ["--visits", str(s["sau"]), "--fast-prob", "0"]
    else:
        c += ["--visits", str(s["sau"]), "--fast-visits", str(s["nong"]), "--fast-prob", f"{1 - s['pct'] / 100:g}",
              "--fast-cpuct", "1.5", "--fast-noise-eps", "0"]
    c += ["--noise-epsilon", str(NHIEU_SINH), "--noise-alpha", "0.15", "--temperature", "0.5", "--start-fen", sach,
          "--parallel", str(song_song), "--provider", provider]
    if provider == "fzcuda":
        c += ["--fixed-batch", "64", "--batch-aggregate"]
    c += ["--show-nps", "--search-opt", "max-prefetch=0", "--search-opt", "minibatch-size=32",
          "--search-opt", "nn-cache-size=2000000", "--weights", net, "--out", ra]
    if tep_dung:
        c += ["--stop-file", tep_dung]
    if phien_phu:
        c += ["--extra-batches", "16,32,48"]
    if elo_cat > 0:
        c += ["--temp-elo-cutoff", str(elo_cat)]
    if max_giay > 0:
        c += ["--max-seconds", str(int(max_giay))]
    return c


def sinh_the_khoi_dau(duong, n):
    """Tep n the khoi dau (3 Ma, cap doi mau) -- nhu 04l."""
    gen = os.path.join(AQ, "sinh_the_khoi_dau_ma.py")
    subprocess.run([sys.executable, gen, "--n", str(n), "--out", duong, "--cap-doi-mau"], check=True)


def doc_cac_van(thu_muc):
    """Cac van (xem_du_lieu.Van) da sinh trong thu_muc; van hong bi bo. -> (list Van, so van hong)."""
    import xem_du_lieu as x
    ds, hong = [], 0
    for entry in x.liet_ke_van(thu_muc):
        try:
            v = x.doc_van(entry)
            if v.kiem():
                hong += 1
                continue
        except Exception:      # noqa: BLE001
            hong += 1
            continue
        v.entry = entry                  # (duong dan, thanh vien zip hoac None): de chep tep van khi co dau hieu
        ds.append(v)
    return ds, hong


# ---------------------------------------------------------------------------------------------------------------------
# Quet cac van bang nhieu tien trinh engine
# ---------------------------------------------------------------------------------------------------------------------
GON_BO = ("v", "che_do", "mang", "run", "tieu_chi", "loc", "fen_dau", "nuoc", "t")   # truong cua `ban_ghi` da co o dong cua CA VAN


def gon_dau_hieu(ban):
    """Mot dau hieu (!! / !) nam trong dong cua van: bo cac truong chung cua ca van (GON_BO); con ply, nhan, fen, a8k, a200, a1, g, ..."""
    return {k: v for k, v in ban.items() if k not in GON_BO}


class Quet:
    """Quet MOI THE cua cac van. Ket qua ghi vao `ket_qua.jsonl`: MOT DONG cho moi van co it nhat mot the !! / ! (van co dau hieu), kem tep van
    `<thu muc>/van/<ma van>.xz` (ban sao tep van cua selfplay: app xem van mo ca van, danh dau o the nao co nuoc hay). Dong chi duoc ghi SAU KHI tep van da duoc
    chep xong va van da quet het (hoac bi dung giua chung: ghi nhung the da quet), nen ben nhan khong bao gio thay dau hieu ma chua co van.
    Cac luong engine BEN VUNG (khong khoi dong lai giua cac dot, tranh ton thoi gian nap mang va CUDA) lay tung VAN tu mot hang doi chung
    (thu tu nuoc di trong van: nn-cache dung lai cac nut cua the truoc); sinh van chay song song voi quet va dua van moi vao hang doi."""

    def __init__(self, tao_engine, thu_muc, run, mang, tk, ghi_tien_do, het_gio, tc=TC_MAC_DINH, loc=(NUT_NONG, NUT_SAU)):
        self.tao_engine, self.thu_muc, self.run, self.mang = tao_engine, thu_muc, run, mang
        self.tc = tc                          # bon tieu chi de gan nhan !! / ! (xem docstring dau tep)
        self.loc = tuple(loc)                 # (LOC_NONG, LOC_SAU): so luot khi LOC (khac so luot tim nong luc choi)
        self.tk, self.ghi_tien_do, self.het_gio = tk, ghi_tien_do, het_gio
        self.tep = os.path.join(thu_muc, "ket_qua.jsonl")
        self.thu_muc_van = os.path.join(thu_muc, "van")
        self.khoa_ghi = threading.Lock()
        self.da_thay = set()                  # FEN da quet (trong lan chay nay): bo qua the trung
        self.n_loi = 0
        self.hong = False                     # engine quet loi qua nhieu: dung het
        self.so_stt = 0
        self.so_id = 0
        self.hang = queue.Queue()             # (van, che_do) cho quet
        self.ls = []
        self.dang_quet = 0
        self.van_quet = {}                    # che do -> so van da quet het
        self.van_co_dau_hieu = {}             # che do -> so van co it nhat mot the !! / !
        self.giay_van = 0.0                   # giay quet moi van tren MOT luong (trung binh truot); 0 = chua do
        self.khi_xong_van = None              # goi voi moi van da xu ly xong (quet het, dung giua chung hoac bi bo): de don dep

    def _ghi(self, ban):
        with self.khoa_ghi:
            self.so_stt += 1
            ban["id"] = f"{self.run}-{self.so_stt}"
            with open(self.tep, "a", encoding="utf-8", newline="\n") as f:
                f.write(json.dumps(ban, ensure_ascii=True, separators=(",", ":")) + "\n")
                f.flush()
                os.fsync(f.fileno())

    def _da_thay(self, fen):
        """True neu the (FEN) da quet; chua thi danh dau da quet (nguyen tu giua cac luong)."""
        with self.khoa_ghi:
            if fen in self.da_thay:
                return True
            self.da_thay.add(fen)
            return False

    def _luu_van(self, van):
        """Chep tep van cua selfplay vao `<thu muc>/van/<ma van>.xz`. True neu co ban sao."""
        entry = getattr(van, "entry", None)
        if not entry:
            return False
        duong, mem = entry
        dich = os.path.join(self.thu_muc_van, f"{van.id}.xz")
        try:
            os.makedirs(self.thu_muc_van, exist_ok=True)
            if mem is None:
                if not duong.endswith(".xz"):
                    return False
                shutil.copyfile(duong, dich + ".tmp")
            else:
                if not mem.endswith(".xz"):
                    return False
                import zipfile
                with zipfile.ZipFile(duong) as zf, open(dich + ".tmp", "wb") as f:
                    f.write(zf.read(mem))
            os.replace(dich + ".tmp", dich)
            return True
        except OSError as e:
            print(f"[thien_tai] khong chep duoc van {van.id}: {e}", flush=True)
            return False

    def _xong_van(self, van, che_do, dau_hieu, da_quet, giay):
        with self.khoa_ghi:
            if da_quet >= len(van.nuoc):                       # chi tinh van quet het vao toc do (van bi dung giua chung lam lech)
                self.giay_van = giay if self.giay_van == 0 else 0.8 * self.giay_van + 0.2 * giay
            self.van_quet[che_do] = self.van_quet.get(che_do, 0) + 1
        if not dau_hieu:
            return
        if not self._luu_van(van):
            print(f"[thien_tai] van {van.id} co {len(dau_hieu)} dau hieu nhung khong co tep van de luu -- bo", flush=True)
            return
        try:
            kq = van.ket_qua()
        except Exception:      # noqa: BLE001
            kq = ""
        self._ghi({"v": 2, "van": van.id, "che_do": che_do, "mang": self.mang, "run": self.run, "tieu_chi": self.tc,
                   "loc": list(self.loc), "t": int(time.time()), "so_nuoc": len(van.nuoc), "da_quet": da_quet, "ket_qua": kq,
                   "fen_dau": van.fen, "dau_hieu": dau_hieu})
        with self.khoa_ghi:
            self.van_co_dau_hieu[che_do] = self.van_co_dau_hieu.get(che_do, 0) + 1

    def _the(self, eng, van, k, che_do, dau_hieu):
        nuoc = " ".join(van.nuoc[:k])
        kq, the = quet_the(eng, van.fen, nuoc, self.tc, self._da_thay, *self.loc)
        if kq["ly_do"] == "the_trung":
            self.tk.cong("bo_qua", f"{che_do}:the_trung")
            return
        self.tk.ghi_the(che_do, kq, the, k)
        if kq.get("nhan"):
            dau_hieu.append(gon_dau_hieu(ban_ghi(kq, the, van.fen, nuoc, che_do, self.mang, self.run, k, self.tc, self.loc)))

    def _quet_van(self, eng, van, che_do):
        """Quet tung the cua mot van (the thu k = sau k nuoc). Tra engine (None neu vua chet: lan sau tao lai)."""
        t0 = time.time()
        k, loi_lien, dau_hieu = 0, 0, []
        while k < len(van.nuoc) and not self.het_gio() and not self.hong:
            try:
                if eng is None:
                    eng = self.tao_engine()
                    eng.khoi_dong()
                self._the(eng, van, k, che_do, dau_hieu)
                k += 1
                loi_lien = 0
            except (LoiEngine, ValueError, OSError) as e:
                loi_lien += 1
                self.n_loi += 1
                print(f"[thien_tai] loi the {k}: {str(e)[:200]}", flush=True)
                if eng is not None:
                    with self.khoa_ghi:                       # the dang quet do dang: cho phep quet lai
                        self.da_thay.discard(getattr(eng, "fen_dang", None))
                try:
                    if eng:
                        eng.dong()
                except Exception:      # noqa: BLE001
                    pass
                eng = None
                if loi_lien >= 3:
                    k += 1             # the nay khong quet duoc (engine chet lien): bo, sang the sau
                    loi_lien = 0
                if self.n_loi >= 30:
                    self.hong = True
        self._xong_van(van, che_do, dau_hieu, k, time.time() - t0)
        return eng

    def _luong(self):
        eng = None
        while True:
            muc = self.hang.get()
            if muc is None:
                break
            try:
                if self.het_gio() or self.hong:
                    continue                               # het gio / dung mem: van chua quet bi bo
                with self.khoa_ghi:
                    self.dang_quet += 1
                try:
                    eng = self._quet_van(eng, *muc)
                finally:
                    with self.khoa_ghi:
                        self.dang_quet -= 1
            finally:
                if self.khi_xong_van:
                    try:
                        self.khi_xong_van(muc[0])
                    except Exception:      # noqa: BLE001
                        pass
        if eng:
            eng.dong()

    # ---- giao dien cho vong chay ----
    def khoi_dong(self, so_luong):
        self.ls = [threading.Thread(target=self._luong, daemon=True) for _ in range(so_luong)]
        for t in self.ls:
            t.start()

    def them(self, van, che_do):
        with self.khoa_ghi:
            self.so_id += 1
            van.id = f"{self.run}-{self.so_id:05d}"
        self.hang.put((van, che_do))

    def cho_xu_ly(self):
        """So van dang cho quet + dang quet."""
        return self.hang.qsize() + self.dang_quet

    def het_dau_vao(self):
        """Khong con van moi: bao cac luong thoat khi het hang."""
        for _ in self.ls:
            self.hang.put(None)

    def doi(self, nhip=2):
        """Doi cac luong thoat, ghi tien do moi `nhip` giay."""
        while any(t.is_alive() for t in self.ls):
            time.sleep(nhip)
            self.ghi_tien_do()
        for t in self.ls:
            t.join()

    def chay(self, cac_van, che_do, so_luong):
        """(kiem thu, quet-van) Quet xong cac van roi tra ve."""
        self.khoi_dong(so_luong)
        for v in cac_van:
            self.them(v, che_do)
        self.het_dau_vao()
        self.doi()


# ---------------------------------------------------------------------------------------------------------------------
# Kiem engine truoc khi chay
# ---------------------------------------------------------------------------------------------------------------------
def kiem_engine(tao, thu_muc):
    """Khoi dong MOT engine va hoi thu o mot the khoi dau: `nneval policy` (prior tho) + `go nodes 8` (thong ke goc). Tra None neu dung duoc,
    khong thi chuoi giai thich. Phai kiem truoc vi engine cu (binary Release truoc 2026-11-27) khong co `nneval policy`, truoc 2026-11-25 khong
    chay duoc mang .fzw o che do --uci-nn: khi do MOI the deu loi va cua so quet bo ca gio ra sinh van vo ich."""
    sach = os.path.join(thu_muc, "kiem_engine.txt")
    eng = None
    try:
        sinh_the_khoi_dau(sach, 2)
        with open(sach) as f:
            fen = f.readline().strip()
        eng = tao()
        eng.khoi_dong()
        eng.the_moi(fen, "")
        nn = eng.nneval()
        if len(nn["policy"]) < 1:
            return "nneval policy khong tra prior cua nuoc nao"
        st, _ = eng.tim(8)
        if not st:
            return "engine khong in thong ke goc (`info string stat`, tuy chon RootStats)"
        return None
    except (LoiEngine, OSError, ValueError, subprocess.SubprocessError) as e:
        return str(e)[:700]
    finally:
        if eng is not None:
            try:
                eng.dong()
            except Exception:      # noqa: BLE001
                pass
        try:
            os.remove(sach)
        except OSError:
            pass


# ---------------------------------------------------------------------------------------------------------------------
# Vong chay theo thoi gian (o 04t tren may Colab)
# ---------------------------------------------------------------------------------------------------------------------
def chay(a):
    """Hai viec chay SONG SONG: (1) mot luong SINH van (selfplay, uu tien thap) theo tung dot, dua van vao hang doi; (2) cac luong QUET ben vung lay van
    tu hang doi. Sinh them van khi hang doi con it viec va con kip quet; het gio thi thoi sinh, quet not the dang quet."""
    run, thu_muc = a.run, a.thu_muc
    os.makedirs(thu_muc, exist_ok=True)
    t_bd = time.time()
    het = t_bd + a.giay

    def sap_het(chua=0):
        return time.time() >= het - chua or bool(a.dung and os.path.exists(a.dung))

    tc = doc_tieu_chi(getattr(a, "tieu_chi", None) or TC_MAC_DINH)
    loc = (getattr(a, "loc_nong", NUT_NONG), getattr(a, "loc_sau", NUT_SAU))
    tk = ThongKe(tc)
    ti = {"run": run, "mang": a.mang, "tieu_chi": tc, "loc": list(loc), "giai_doan": "khoi_dong", "che_do": "", "t_bat_dau": int(t_bd), "van_sinh": {},
          "van_quet": {}, "van_co_dau_hieu": {}, "giay_sinh": 0.0, "van_hong": 0, "loi": 0, "luong": a.luong, "cho_quet": 0, "dang_sinh": False}
    ten_f = os.path.join(thu_muc, "tien_do.json")
    khoa_ti = threading.Lock()

    def ghi_ti():
        with khoa_ti:
            ti["t_cap_nhat"] = int(time.time())
            ti["thong_ke"] = tk.chup()
            ti["loi"] = q.n_loi
            ti["van_quet"] = dict(q.van_quet)
            ti["van_co_dau_hieu"] = dict(q.van_co_dau_hieu)
            ti["cho_quet"] = q.cho_xu_ly()
            ti["giay_van"] = round(q.giay_van, 1)
            ghi_nguyen_tu(ten_f, json.dumps(ti, ensure_ascii=True))

    q = Quet(lambda: Engine(a.net, a.provider, mo_ta="quet"), thu_muc, run, a.mang, tk, ghi_ti, lambda: sap_het(), tc, loc)
    if not sap_het():
        loi = kiem_engine(lambda: Engine(a.net, a.provider, mo_ta="kiem"), thu_muc)
        if loi:
            print(f"[thien_tai] [!] engine khong dung duoc de quet: {loi}", flush=True)
            print("[thien_tai] [!] Can binary custom_engine moi hon (co `nneval policy`, them 2026-11-27, va --uci-nn chay mang .fzw, them 2026-11-25): "
                  "dung bien_dich_linux_cuda.bat roi dua binary len Release (chu du an quyet), hoac chay mang ONNX.", flush=True)
            ti.update(giai_doan="loi", loi_engine=loi)
            ghi_ti()
            return 4
    sinhs = [doc_sinh(c) for c in a.che_do.split(",") if c.strip()]
    che_dos = [s["nhan"] for s in sinhs]
    print(f"[thien_tai] chay {run}: mang gen{a.mang}, bo sinh van {[(s['nhan'], s['nong'], s['sau'], s['pct']) for s in sinhs]}, "
          f"loc {loc[0]}/{loc[1]} luot, {a.giay} giay, {a.luong} luong quet, "
          f"tieu chi dq>={tc['dq']:g} ti_prior<={tc['ti_prior']:g} ti_nong<{tc['ti_nong']:g} dq_nong>={tc['dq_nong']:g} ti_nong_hay<{tc['ti_nong_hay']:g}", flush=True)
    con_lai, khoa_dem = {}, threading.Lock()

    def don_dot(van):
        """Moi van quet xong: thu muc cua dot sinh khong con van nao cho quet thi xoa (tep van co dau hieu da duoc chep)."""
        ra = getattr(van, "thu_muc_sinh", None)
        if not ra:
            return
        with khoa_dem:
            con_lai[ra] = con_lai.get(ra, 1) - 1
            het_dot = con_lai[ra] <= 0
        if het_dot:
            shutil.rmtree(ra, ignore_errors=True)

    q.khi_xong_van = don_dot
    q.khoi_dong(a.luong)
    ti.update(giai_doan="quet")
    ghi_ti()

    def sinh_luong():
        lan = 0
        giay_van_sinh = 0.0                                # giay selfplay moi van (trung binh truot)
        try:
            while not sap_het():
                con = het - time.time()
                gv = q.giay_van
                cho = q.cho_xu_ly()
                if cho > a.luong * 2:
                    time.sleep(2)                          # hang doi con nhieu viec: chua sinh them (ke ca luc chua biet gv: van dau mat ~3 phut moi quet xong)
                    continue
                if gv > 0:
                    kip = int((con - 60) * a.luong / gv) - cho   # so van con quet kip truoc khi het gio
                    if kip < 1:
                        break
                    n_van = max(1, min(a.so_van, kip))
                else:
                    n_van = min(a.so_van, 4)               # dot dau nho de do toc do
                if giay_van_sinh > 0 and con < giay_van_sinh * n_van + gv + 45:
                    n_van = max(1, int((con - gv - 45) / giay_van_sinh))
                    if con < giay_van_sinh * n_van + gv + 45:
                        break
                sinh = sinhs[lan % len(sinhs)]
                cd = sinh["nhan"]
                lan += 1
                ti.update(che_do=cd, dang_sinh=True)
                sach = os.path.join(thu_muc, f"the_khoi_dau_{lan}.txt")
                ra = os.path.join(thu_muc, f"van_{cd}_{lan}")
                sinh_the_khoi_dau(sach, max(2, n_van + n_van % 2))
                c = lenh_sinh(sinh, n_van, a.net, a.provider, ra, sach, a.dung, song_song=min(16, n_van), elo_cat=a.elo_cat,
                              phien_phu=a.phien_phu, max_giay=max(60, (het - time.time()) * 0.3))
                print(f"[thien_tai] dot {lan}: sinh {n_van} van {cd}", flush=True)
                t0 = time.time()
                uu_tien = {"preexec_fn": lambda: os.nice(10)} if hasattr(os, "nice") else {}      # nhuong CPU cho cac luong quet
                rc = subprocess.run(c, stdout=subprocess.DEVNULL if not a.hien_sinh else None, stderr=subprocess.STDOUT, **uu_tien).returncode
                dt = time.time() - t0
                ti["giay_sinh"] += dt
                van, hong = doc_cac_van(ra)
                ti["van_hong"] += hong
                ti["van_sinh"][cd] = ti["van_sinh"].get(cd, 0) + len(van)
                if van:
                    gs = dt / len(van)
                    giay_van_sinh = gs if giay_van_sinh == 0 else 0.7 * giay_van_sinh + 0.3 * gs
                print(f"[thien_tai] dot {lan}: sinh xong rc={rc} trong {dt:.0f}s, {len(van)} van doc duoc ({hong} hong), "
                      f"{sum(len(v.nuoc) for v in van)} the", flush=True)
                with khoa_dem:
                    con_lai[ra] = len(van)
                if not van:
                    shutil.rmtree(ra, ignore_errors=True)
                for v in van:
                    v.thu_muc_sinh = ra
                    q.them(v, cd)
                try:
                    os.remove(sach)
                except OSError:
                    pass
                if not van:
                    if sap_het():
                        break
                    time.sleep(5)
        except Exception as e:      # noqa: BLE001
            print(f"[thien_tai] [!] luong sinh van loi: {e!r}", flush=True)
        finally:
            ti.update(dang_sinh=False)
            q.het_dau_vao()

    ls = threading.Thread(target=sinh_luong, daemon=True)
    ls.start()
    q.doi()
    ls.join()
    # xoa thu muc van cua selfplay (da quet / bo); tep van co dau hieu da duoc chep sang <thu muc>/van/
    for x in os.listdir(thu_muc):
        if x.startswith("van_") and os.path.isdir(os.path.join(thu_muc, x)):
            shutil.rmtree(os.path.join(thu_muc, x), ignore_errors=True)
    if q.hong:
        print(f"[thien_tai] [!] engine quet loi {q.n_loi} lan -- dung (xem log phia tren)", flush=True)
        ti.update(giai_doan="loi")
        ghi_ti()
        return 3
    ti.update(giai_doan="xong")
    ghi_ti()
    open(os.path.join(thu_muc, "xong"), "w").write(str(int(time.time())))
    print(f"[thien_tai] xong: quet {sum(q.van_quet.values())} van, {sum(q.van_co_dau_hieu.values())} van co dau hieu", flush=True)
    return 0


# ---------------------------------------------------------------------------------------------------------------------
# Lay ket qua ve may bang
# ---------------------------------------------------------------------------------------------------------------------
def lay_ket_qua(thu_muc, offset, toi_da=3_000_000, ra=None, toi_dong=30, toi_byte_van=8_000_000):
    """In: `FZ_TT_OFF <offset moi>`, cac dong JSON day du (moi dong = MOT VAN co dau hieu) tu <offset>, `FZ_TT_CON <so byte chua gui>`, voi moi van: `FZ_TT_VAN <ma> <so byte>` + tep van
    .xz ma hoa base64 (dong 76 ky tu) + `FZ_TT_VAN_HET`, roi `FZ_TT_TIEN_DO <json>`, `FZ_TT_XONG chay|xong`.
    Moi lan toi da `toi_dong` van va khoang `toi_byte_van` byte van (it nhat mot van): phan con lai lay o lan sau. Chi gui dong DAY DU (het bang '\\n');
    ben nhan cong offset moi chi sau khi luu xong (thay FZ_TT_XONG)."""
    import base64
    ra = ra or sys.stdout
    tep = os.path.join(thu_muc, "ket_qua.jsonl")
    data = b""
    try:
        with open(tep, "rb") as f:
            f.seek(offset)
            data = f.read(toi_da)
    except OSError:
        pass
    data = data[:data.rfind(b"\n") + 1]
    try:
        kich_thuoc_tep = os.path.getsize(tep)
    except OSError:
        kich_thuoc_tep = 0
    giu, tong_van, cac_van = [], 0, []
    for dong in data.splitlines(keepends=True):
        if len(giu) >= toi_dong:
            break
        ma, b = None, b""
        try:
            ma = json.loads(dong).get("van")
        except ValueError:
            pass
        if ma:
            try:
                with open(os.path.join(thu_muc, "van", f"{ma}.xz"), "rb") as f:
                    b = f.read()
            except OSError:
                b = b""
        if giu and tong_van + len(b) > toi_byte_van:
            break
        giu.append(dong)
        tong_van += len(b)
        if ma:
            cac_van.append((ma, b))
    data = b"".join(giu)
    ra.write(f"FZ_TT_OFF {offset + len(data)}\n")
    ra.write(data.decode("ascii", "replace"))
    ra.write(f"FZ_TT_CON {max(0, kich_thuoc_tep - offset - len(data))}\n")      # so byte ket_qua.jsonl chua gui (co the gom nua dong dang ghi): > 0 -> tai tiep
    for ma, b in cac_van:
        if not b:
            ra.write(f"FZ_TT_VAN_THIEU {ma}\n")
            continue
        ra.write(f"FZ_TT_VAN {ma} {len(b)}\n")
        t = base64.b64encode(b).decode("ascii")
        ra.write("\n".join(t[i:i + 76] for i in range(0, len(t), 76)) + "\n")
        ra.write("FZ_TT_VAN_HET\n")
    try:
        ti = json.dumps(json.load(open(os.path.join(thu_muc, "tien_do.json"), encoding="utf-8")), separators=(",", ":"))
    except (OSError, ValueError):
        ti = "{}"
    ra.write(f"FZ_TT_TIEN_DO {ti}\n")
    ra.write(f"FZ_TT_XONG {'xong' if os.path.exists(os.path.join(thu_muc, 'xong')) else 'chay'}\n")
    ra.flush()
    return 0


# ---------------------------------------------------------------------------------------------------------------------
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = ap.add_subparsers(dest="lenh", required=True)
    c = sp.add_parser("chay")
    c.add_argument("--run", required=True)
    c.add_argument("--mang", type=int, required=True)
    c.add_argument("--net", required=True)
    c.add_argument("--provider", default="fzcuda")
    c.add_argument("--thu-muc", required=True)
    c.add_argument("--giay", type=int, required=True)
    c.add_argument("--dung", default="")
    c.add_argument("--che-do", default="G3,G5", help="bo sinh van xen ke tung dot: G3, G5 hoac nong:sau:%% (vd 100:3000:40), cach nhau dau phay")
    c.add_argument("--loc-nong", type=int, default=NUT_NONG, help="so luot khi LOC (tim nong, dung cho dieu kien a200): mac dinh 200 -- khac so luot tim nong luc choi")
    c.add_argument("--loc-sau", type=int, default=NUT_SAU, help="so luot khi LOC (tim sau, dinh nghia nuoc thien tai a8k): mac dinh 8000")
    c.add_argument("--so-van", type=int, default=16, help="so van toi da moi dot")
    c.add_argument("--luong", type=int, default=2, help="so tien trinh engine quet cung luc")
    c.add_argument("--elo-cat", type=float, default=ELO_CAT, help="loai nuoc sai khi BOC nuoc luc sinh van (nhu --temp-elo-cutoff cua huan luyen)")
    c.add_argument("--tieu-chi", default=chuan_tieu_chi(TC_MAC_DINH),
                   help="nam tieu chi dq:ti_prior:ti_nong:dq_nong:ti_nong_hay (mac dinh 0.2:0.25:0.25:0.1:0.75; xem docstring dau tep). dq cang thap / ti_prior cang cao = nhieu the hon, nhe hon")
    c.add_argument("--phien-phu", action="store_true")
    c.add_argument("--hien-sinh", action="store_true", help="in dau ra cua selfplay")
    l = sp.add_parser("lay")
    l.add_argument("thu_muc")
    l.add_argument("offset", type=int)
    m = sp.add_parser("quet-mot")
    m.add_argument("--net", required=True)
    m.add_argument("--provider", default="fzcuda")
    m.add_argument("--fen", required=True)
    m.add_argument("--nuoc", default="")
    m.add_argument("--tieu-chi", default=chuan_tieu_chi(TC_MAC_DINH))
    v = sp.add_parser("quet-van")
    v.add_argument("thu_muc")
    v.add_argument("--net", required=True)
    v.add_argument("--provider", default="fzcuda")
    v.add_argument("--luong", type=int, default=2)
    v.add_argument("--toi-da", type=int, default=0, help="chi quet chung nay van dau")
    v.add_argument("--tieu-chi", default=chuan_tieu_chi(TC_MAC_DINH))
    a = ap.parse_args(argv)
    if getattr(a, "loc_nong", 1) < 1 or getattr(a, "loc_sau", 2) <= getattr(a, "loc_nong", 1):
        ap.error("can 1 <= --loc-nong < --loc-sau")
    if a.lenh == "chay":
        try:
            [doc_sinh(c) for c in a.che_do.split(",") if c.strip()] or ap.error("--che-do rong")
        except ValueError as e:
            ap.error(str(e))
    if hasattr(a, "tieu_chi"):
        try:
            a.tieu_chi = doc_tieu_chi(a.tieu_chi)
        except ValueError as e:
            ap.error(f"--tieu-chi: {e}")
    if a.lenh == "chay":
        return chay(a)
    if a.lenh == "lay":
        return lay_ket_qua(a.thu_muc, a.offset)
    if a.lenh == "quet-mot":
        eng = Engine(a.net, a.provider)
        try:
            eng.khoi_dong()
            t0 = time.time()
            kq, the = quet_the(eng, a.fen, a.nuoc, a.tieu_chi)
            print(json.dumps({"kq": kq, "giay": round(time.time() - t0, 2), "the": the}, ensure_ascii=True))
        finally:
            eng.dong()
        return 0
    if a.lenh == "quet-van":
        van, hong = doc_cac_van(a.thu_muc)
        if a.toi_da:
            van = van[:a.toi_da]
        os.makedirs("/tmp/thien_tai_thu", exist_ok=True)
        tk = ThongKe(a.tieu_chi)
        q = Quet(lambda: Engine(a.net, a.provider), "/tmp/thien_tai_thu", "thu", 0, tk, lambda: None, lambda: False, a.tieu_chi)
        t0 = time.time()
        q.chay(van, "thu", a.luong)
        print(json.dumps({"van": len(van), "hong": hong, "giay": round(time.time() - t0, 1), "thong_ke": tk.chup()}, ensure_ascii=True))
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
