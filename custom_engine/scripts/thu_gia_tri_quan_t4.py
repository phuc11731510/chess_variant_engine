# -*- coding: utf-8 -*-
"""thu_gia_tri_quan_t4.py -- mang gen<GEN> danh gia tung LOAI QUAN bao nhieu? (binh phuong nho nhat tren the co thuc chien)

Du lieu: 4000 van GAN NHAT trong du lieu huan luyen (dgl/*.zip trong gtq_dl.tar), moi the cua chung.
Voi moi the (goc nhin BEN DI = "ta"):
    d_i = (so quan loai i cua ta) - (so quan loai i cua dich), 11 loai (khong Hoang gia)
    c   = so lan chieu moi ben CON PHAI thuc hien de thang
    y   = atanh(q), q = P(thang) - P(thua) cua mang (kep |q| <= 0,999)
Mo hinh (chu du an 2026-12-03): y = sum_i b_i d_i + g (c_dich^p - c_ta^p) + sai so   -- KHONG he so tu do, so mu p la AN SO
(b, g, p cung duoc uoc luong). Kem ban CU de so tren cung du lieu / mang: y = b0 + sum b_i d_i + g (c_dich^0,8 - c_ta^0,8) (25/11, gen100).
Sai so chuan: bootstrap 500 lan theo 200 khoi lien tiep ~ 20 van (p duoc tim lai moi lan).
Chay: python3 ~/chay_t4_thu.py thu_gia_tri_quan_t4.py --can-phut 30 --timeout 2400 --tep <gtq_dl.tar>:/content/gtq_dl.tar  (10/12: GEN 710, ban cu chi chay khi GTQ_CU=1)"""
import os
import subprocess
import sys
import time

import numpy as np

GEN = 710
REPO = "https://github.com/phuc11731510/chess_variant_engine"
REL_NN = REPO + "/releases/download/NN_Model"
C = "/content"
E = f"{C}/chess_variant_engine/custom_engine"
LETTERS = "pnrqkbmvyscg"
LOAI = [c for c in LETTERS if c != "k"]
TEN = {"p": "Tot", "n": "Ma", "r": "Xe", "q": "Hau", "b": "Tuong(BmW)", "m": "Centaur", "v": "wildebeest", "y": "Alibaba", "s": "Sergeant",
       "c": "Phao", "g": "Grasshopper"}
T0 = time.time()

KHOI = 200
LUOI = np.round(np.arange(-4.0, 6.0001, 0.05), 4)


def _mu(c, p):
    return np.log(c) if abs(p) < 1e-9 else np.expm1(p * np.log(c)) / p


class HoiQuy:
    def __init__(self, D, c_ta, c_dich, y, khoi=KHOI):
        n, self.nd = D.shape
        assert c_ta.min() >= 1 and c_dich.min() >= 1, "con the co so chieu con lai = 0"
        ma = c_ta.astype(np.int64) * 1000 + c_dich.astype(np.int64)
        cap, k = np.unique(ma, return_inverse=True)
        self.cap = np.stack([cap // 1000, cap % 1000], 1).astype(np.float64)       # [K, 2] = (c_ta, c_dich)
        self.so_the_cap = np.bincount(k, minlength=len(cap))
        m = self.nd + len(cap) + 1
        bien = np.linspace(0, n, khoi + 1).astype(int)                              # khoi lien tiep: the cung van tuong quan
        self.G = np.zeros((khoi, m, m)); self.h = np.zeros((khoi, m)); self.s = np.zeros(khoi)
        self.sy = np.zeros(khoi); self.n = np.diff(bien).astype(np.float64)
        for b in range(khoi):
            a, z = bien[b], bien[b + 1]
            Z = np.zeros((z - a, m))
            Z[:, :self.nd] = D[a:z]
            Z[np.arange(z - a), self.nd + k[a:z]] = 1.0
            Z[:, -1] = 1.0
            yb = y[a:z]
            self.G[b] = Z.T @ Z; self.h[b] = Z.T @ yb; self.s[b] = yb @ yb; self.sy[b] = yb.sum()

    def gop(self, w=None):
        w = np.ones(len(self.s)) if w is None else w
        return np.tensordot(w, self.G, 1), w @ self.h, w @ self.s, w @ self.sy, w @ self.n

    def giai(self, tong, p, b0):
        G, h, s, sy, n = tong
        m, K = G.shape[0], len(self.cap)
        e = _mu(self.cap[:, 1], p) - _mu(self.cap[:, 0], p)
        cot = self.nd + 1 + (1 if b0 else 0)
        M = np.zeros((m, cot))
        M[:self.nd, :self.nd] = np.eye(self.nd)
        M[self.nd:self.nd + K, self.nd] = e
        if b0:
            M[-1, -1] = 1.0
        XtX = M.T @ G @ M; Xty = M.T @ h
        beta = np.linalg.solve(XtX, Xty)
        sse = s - beta @ Xty
        return beta, sse, 1 - sse / (s - sy * sy / n)

    def tim_p(self, tong, b0, quanh=None):
        luoi = LUOI if quanh is None else LUOI[np.abs(LUOI - quanh) <= 1.5]
        sse = [self.giai(tong, p, b0)[1] for p in luoi]
        i = int(np.argmin(sse))
        lo, hi = luoi[max(i - 1, 0)], luoi[min(i + 1, len(luoi) - 1)]
        phi = (5 ** 0.5 - 1) / 2
        a, b = float(lo), float(hi)
        for _ in range(40):
            c, d = b - phi * (b - a), a + phi * (b - a)
            if self.giai(tong, c, b0)[1] < self.giai(tong, d, b0)[1]:
                b = d
            else:
                a = c
        return (a + b) / 2

    def khop(self, p=None, b0=False, lan=500, seed=0):
        """p = None: p la an so. Tra dict: p, beta (b_i, g dang c^p, [b0]), r2, va cac mau bootstrap theo khoi."""
        rng = np.random.RandomState(seed)
        tong = self.gop()
        ph = self.tim_p(tong, b0) if p is None else p

        def dang_mu(beta, q):
            beta = beta.copy()
            if abs(q) > 1e-9:
                beta[self.nd] /= q                                                 # g (c^p - 1)/p -> (g/p)(c^p diff)
            return beta

        beta, sse, r2 = self.giai(tong, ph, b0)
        ps, bs, gbc = [], [], []
        for _ in range(lan):
            w = np.bincount(rng.randint(0, len(self.s), len(self.s)), minlength=len(self.s)).astype(np.float64)
            t = self.gop(w)
            q = self.tim_p(t, b0, quanh=ph) if p is None else p
            bq = self.giai(t, q, b0)[0]
            ps.append(q); gbc.append(bq[self.nd]); bs.append(dang_mu(bq, q))
        return dict(p=ph, beta=dang_mu(beta, ph), g_bc=beta[self.nd], r2=r2, ps=np.array(ps), bs=np.array(bs), g_bcs=np.array(gbc))


def bao_cao(ten, hq, kq, b0):
    tot = LOAI.index("p")
    beta, bs = kq["beta"], kq["bs"]
    nd = len(LOAI)
    print(f"\n=== {ten}   (R^2 = {kq['r2']:.4f}, N = {int(hq.n.sum())}) ===")
    print(f"{'quan':<14}{'he so (atanh)':>15}{'sai so':>9}{'quy ra Tot':>13}{'sai so':>9}")
    for j, c in enumerate(LOAI):
        print(f"{TEN[c]:<14}{beta[j]:>15.4f}{bs[:, j].std():>9.4f}{beta[j] / beta[tot]:>13.2f}{(bs[:, j] / bs[:, tot]).std():>9.2f}")
    p, ps = kq["p"], kq["ps"]
    print(f"so mu p = {p:.3f}  (sai so {ps.std():.3f}; 95%: {np.percentile(ps, 2.5):.3f} .. {np.percentile(ps, 97.5):.3f})")
    print(f"g = {beta[nd]:.4f} (sai so {bs[:, nd].std():.4f})")
    if b0:
        print(f"b0 = {beta[nd + 1]:.4f} (sai so {bs[:, nd + 1].std():.4f}) = {beta[nd + 1] / beta[tot]:.2f} Tot")
    gia = lambda b, q, c: b[nd] * (c ** q - (c - 1) ** q) / b[tot]
    cmax = int(hq.cap.max())
    print("gia (Tot) cua MOT lan chieu, tu 'con c' xuong 'con c-1':")
    for c in range(cmax, 1, -1):
        v = np.array([gia(bs[i], ps[i], c) for i in range(len(ps))])
        print(f"  {c} -> {c - 1}: {gia(beta, p, c):6.2f}  +- {v.std():.2f}")


def main():
    def log(*a):
        print(f"[{time.time() - T0:6.0f}s]", *a, flush=True)

    def shq(s):
        return "'" + s.replace("'", "'\"'\"'") + "'"

    def sh(cmd, timeout=900):
        p = subprocess.run(["bash", "-c", f"timeout -k 5 {timeout} bash -c {shq(cmd)}"], capture_output=True, text=True, errors="replace")
        return p.returncode, p.stdout + p.stderr

    log("may:", sh("nvidia-smi --query-gpu=name,memory.total --format=csv,noheader")[1].strip())
    sh(f"cd {C} && rm -rf chess_variant_engine && timeout 150 git clone -q --depth 1 --filter=blob:none --sparse -b main {REPO}.git "
       f"chess_variant_engine && cd chess_variant_engine && git sparse-checkout set custom_engine", timeout=250)
    sh(f"cd {C} && rm -rf dgl && tar xf gtq_dl.tar && ls dgl | wc -l")
    pt = f"{C}/gen{GEN}.pt"
    sh(f"python3 {E}/python/lay_mang.py pt {pt} --rel {REL_NN} 2>&1 | tail -n 1", timeout=300)
    assert os.path.exists(pt), f"khong co gen{GEN}.pt"

    sys.path.insert(0, f"{E}/python")
    import torch
    from torch.utils.data import DataLoader
    from dataset import FairyDataset, collate_packed, unpack_batch
    from model import FairyNet
    from nn_layout import AUX_BASE, AUX_CHECKS_THEM, AUX_CHECKS_US

    dev = "cuda"
    net = FairyNet(); net.load_state_dict(torch.load(pt, map_location="cpu")); net.to(dev).eval()
    ds = FairyDataset(f"{C}/dgl", q_ratio=1.0, cache=True, sparse=True, packed=True, label="4000 van gan nhat")
    log(f"{ds.num_games} van, {len(ds)} the")
    dl = DataLoader(ds, batch_size=1024, shuffle=False, num_workers=2, collate_fn=collate_packed)
    CNT, CHK, QN = [], [], []
    with torch.no_grad():
        for batch in dl:
            x, _, _ = unpack_batch(batch, dev)
            v = torch.softmax(net(x)[1].float(), 1)
            QN.append((v[:, 0] - v[:, 2]).cpu().numpy())
            CNT.append(x[:, :24].sum((2, 3)).round().to(torch.int16).cpu().numpy())
            CHK.append(torch.stack([x[:, AUX_BASE + AUX_CHECKS_US, 0, 0], x[:, AUX_BASE + AUX_CHECKS_THEM, 0, 0]], 1).mul(10).round().to(torch.int16).cpu().numpy())
    CNT = np.concatenate(CNT); CHK = np.concatenate(CHK); QN = np.concatenate(QN).astype(np.float64)
    N = len(QN)
    log(f"da chay mang gen{GEN} tren {N} the; q: tb {QN.mean():+.3f}, |q| tb {np.abs(QN).mean():.3f}; bi kep |q| > 0,999: {np.mean(np.abs(QN) > 0.999) * 100:.2f}%")
    for ten, cot in (("ta", 0), ("dich", 1)):
        v, n = np.unique(CHK[:, cot], return_counts=True)
        log(f"so chieu con lai cua {ten}: " + "  ".join(f"{a}:{b / N * 100:.1f}%" for a, b in zip(v, n)))

    idx = [LETTERS.index(c) for c in LOAI]
    D = (CNT[:, idx] - CNT[:, [12 + i for i in idx]]).astype(np.float64)           # [N,11]
    y = np.arctanh(np.clip(QN, -0.999, 0.999))
    hq = HoiQuy(D, CHK[:, 0].astype(np.float64), CHK[:, 1].astype(np.float64), y)
    moi = hq.khop(p=None, b0=False)
    bao_cao(f"MOI, mang gen{GEN}: khong b0, so mu p la an so", hq, moi, False)
    log("ban moi xong")
    import json
    nd = len(LOAI)
    print("KETQUA_JSON " + json.dumps({"gen": GEN, "n_the": int(hq.n.sum()), "n_van": int(ds.num_games), "r2": float(moi["r2"]), "p": float(moi["p"]),
        "p_sai_so": float(moi["ps"].std()), "g_mu": float(moi["beta"][nd]), "b": {c: float(moi["beta"][j]) for j, c in enumerate(LOAI)},
        "b_sai_so": {c: float(moi["bs"][:, j].std()) for j, c in enumerate(LOAI)}, "q_tb_abs": float(np.abs(QN).mean())}), flush=True)
    if os.environ.get("GTQ_CU") == "1":
        cu = hq.khop(p=0.8, b0=True)
        bao_cao(f"CU, mang gen{GEN}: co b0, so mu co dinh 0,8", hq, cu, True)
    tong = hq.gop()
    print("\nR^2 cua ban MOI (khong b0) khi ep so mu: " + "  ".join(f"p={q:g}: {hq.giai(tong, q, False)[2]:.4f}" for q in (0.2, 0.5, 0.8, 1.0, 1.5, 2.0, 3.0)))
    log("xong")


if __name__ == "__main__":
    main()
