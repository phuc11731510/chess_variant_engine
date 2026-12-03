# -*- coding: utf-8 -*-
"""do_gia_tri_quan_co_vua.py -- công thức S (như thu_gia_tri_quan_t4.py) cho CỜ VUA, chấm bằng một mạng lc0.

Ván: 4000 ván rapid + classical mới nhất của Lichess (Elo hai bên >= 2000), đúng bộ của do_cau_tuyet_co_vua.py.
Mạng: lc0 (bản .onnx do `lc0 leela2onnx` tạo ra), đầu giá trị thắng / hoà / thua; q = P(thắng) - P(thua) của bên đi.
Mô hình: atanh(q) = S = tổng_i beta_i d_i (d_i = số quân loại i của bên đi trừ của địch, i = Tốt, Mã, Tượng, Xe, Hậu), bình phương nhỏ nhất,
không hệ số tự do (cờ vua không đếm chiếu nên không có số hạng chiếu). |q| kẹp 0,999. Sai số: bootstrap theo ván.
Rồi: điểm bên hơn (thắng + nửa hoà) khi S = 2 lần hệ số Tốt -- theo công thức, theo mạng ở các thế đó, và theo kết quả thật.

Dùng:
  python do_gia_tri_quan_co_vua.py doc  <khúc tệp lichess .zst> <van.pkl>
  python do_gia_tri_quan_co_vua.py kiem <van.pkl> <mang.onnx> <lc0.exe> <mang.pb.gz>     (mã hoá đầu vào đúng như lc0?)
  python do_gia_tri_quan_co_vua.py cham <van.pkl> <mang.onnx> <q.npz>
  python do_gia_tri_quan_co_vua.py khop <van.pkl> <q.npz>
  python do_gia_tri_quan_co_vua.py bang <q.npz> <van.npz của cờ biến thể>        (so hai loại cờ theo S / tổng quân)
"""
import io
import math
import os
import pickle
import random
import subprocess
import sys
import time
from multiprocessing import Pool

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import do_cau_tuyet_co_vua as cv   # noqa: E402

LOAI = ("P", "N", "B", "R", "Q")
TEN = ("Tốt", "Mã", "Tượng", "Xe", "Hậu")
KEP = 0.999


# --------------------------------------------------------------------------------------------------
def _nuoc(pgn):
    import chess.pgn
    g = chess.pgn.read_game(io.StringIO(pgn))
    if g is None or g.errors:
        return None
    mv = [m.uci() for m in g.mainline_moves()]
    if len(mv) < 2 or g.board().fen() != __import__("chess").STARTING_FEN:
        return None
    return mv, {"1-0": 1, "0-1": -1, "1/2-1/2": 0}[g.headers["Result"]]


def doc(tep, ra):
    import zstandard
    buf = open(tep, "rb").read()
    d = zstandard.ZstdDecompressor()
    chon, du, dau = [], b"", True
    ks = cv.khung(buf)
    for k, (i, co) in enumerate(ks):
        du += d.stream_reader(io.BytesIO(buf[i:i + co])).read()
        manh = du.split(b"\n[Event ")
        du = manh.pop()
        if dau:
            manh, dau = manh[1:], False
        if k == len(ks) - 1:
            manh.append(du)
        for g in manh:
            x = cv.loc(g)
            if x and x[0] == "rapid":
                chon.append((x[1], g))
    chon.sort(key=lambda t: t[0])
    chon = chon[-(cv.SO_VAN + 100):]
    with Pool(8) as p:
        kq = p.map(_nuoc, [("[Event " + g.decode("utf-8", "replace")) for _, g in chon], chunksize=20)
    tot = [(t, r) for (t, _), r in zip(chon, kq) if r is not None][-cv.SO_VAN:]
    van = [r for _, r in tot]
    pickle.dump(van, open(ra, "wb"))
    print(f"{len(van)} ván, {sum(len(m) for m, _ in van)} thế; thời gian {tot[0][0].decode()} .. {tot[-1][0].decode()} UTC")


# --------------------------------------------------------------------------------------------------
# Mã hoá đầu vào lc0 "classical 112 planes": 8 thế lịch sử x (6 quân ta, 6 quân địch, 1 lặp thế), nhìn từ BÊN ĐI HIỆN TẠI (Đen: lật
# hàng); rồi nhập thành (ta hậu, ta vua, địch hậu, địch vua), bên đi là Đen, đếm luật 50 nước, toàn 0, toàn 1. Trước thế đầu: toàn 0.
def ma_hoa_van(moves, chi_so=None):
    """-> (planes [n, 112, 8, 8] float32 cho các thế t trong chi_so (mặc định mọi thế trước mỗi nước), đếm quân [n, 5] ta - địch)."""
    import chess
    b = chess.Board()
    bits, lap, thay = [], [], {}
    luu = []

    def ghi():
        bits.append([b.pieces_mask(pt, c) for c in (chess.WHITE, chess.BLACK) for pt in range(1, 7)])
        k = b._transposition_key()
        lap.append(thay.get(k, 0) > 0)
        thay[k] = thay.get(k, 0) + 1

    ghi()
    for t, mv in enumerate(moves):
        den = b.turn == chess.BLACK
        ta, dich = (chess.BLACK, chess.WHITE) if den else (chess.WHITE, chess.BLACK)
        luu.append((t, den, (b.has_queenside_castling_rights(ta), b.has_kingside_castling_rights(ta),
                             b.has_queenside_castling_rights(dich), b.has_kingside_castling_rights(dich)), b.halfmove_clock))
        b.push_uci(mv)
        ghi()
    ds = range(len(moves)) if chi_so is None else chi_so
    X = np.zeros((len(ds), 112, 8, 8), np.float32)
    D = np.zeros((len(ds), 5), np.int8)
    bb = np.array(bits, np.uint64)                                             # [T+1, 12]
    o = ((bb[:, :, None] >> np.arange(64, dtype=np.uint64)) & np.uint64(1)).astype(np.float32).reshape(len(bits), 12, 8, 8)
    for n, t in enumerate(ds):
        _, den, nt, r50 = luu[t]
        for h in range(8):
            if t - h < 0:
                break
            p = o[t - h]
            if den:
                p = np.concatenate([p[6:], p[:6]])[:, ::-1, :]
            X[n, h * 13:h * 13 + 12] = p
            X[n, h * 13 + 12] = float(lap[t - h])
        for j in range(4):
            X[n, 104 + j] = float(nt[j])
        X[n, 108] = float(den)
        X[n, 109] = float(r50)
        X[n, 111] = 1.0
        c = X[n, :12].sum((1, 2))
        D[n] = np.round(c[:5] - c[6:11])
    return X, D


def phien(onnx_tep):
    import onnxruntime as ort
    so = ort.SessionOptions()
    so.intra_op_num_threads = 0
    nc = [p for p in ("CUDAExecutionProvider", "CPUExecutionProvider") if p in ort.get_available_providers()]
    return ort.InferenceSession(onnx_tep, so, providers=nc)


def chay(s, X):
    wdl = s.run(["/output/wdl"], {"/input/planes": X})[0]
    assert np.allclose(wdl.sum(1), 1, atol=1e-3), "đầu ra wdl không phải xác suất"
    return wdl


def kiem(van_tep, onnx_tep, exe, pb):
    """So q của (mã hoá này + onnx) với q mạng do chính lc0 tính (go nodes 1) trên các thế ngẫu nhiên."""
    van = pickle.load(open(van_tep, "rb"))
    rng = random.Random(1)
    mau = []
    for _ in range(120):
        g = rng.randrange(len(van))
        mau.append((g, rng.randrange(len(van[g][0]))))
    mau += [(0, 0), (1, 1)]
    s = phien(onnx_tep)
    p = subprocess.Popen([exe, f"--weights={pb}", "--backend=blas", "--verbose-move-stats=true"], stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)

    def gui(c):
        p.stdin.write(c + "\n"); p.stdin.flush()

    def cho(dk):
        dong = []
        while True:
            l = p.stdout.readline()
            if not l:
                raise RuntimeError("lc0 đã đóng: " + " | ".join(dong[-5:]))
            dong.append(l.strip())
            if dk(dong[-1]):
                return dong

    gui("uci"); cho(lambda l: l == "uciok")
    lech = []
    for g, t in mau:
        moves = van[g][0]
        X, _ = ma_hoa_van(moves, [t])
        q = float(chay(s, X)[0] @ [1, 0, -1])
        gui("ucinewgame"); gui("position startpos" + (" moves " + " ".join(moves[:t]) if t else "")); gui("go nodes 1")
        dong = cho(lambda l: l.startswith("bestmove"))
        node = [l for l in dong if l.startswith("info string node ")]
        assert node, dong[-6:]
        v = float(node[-1].split("(V:")[1].split(")")[0])
        lech.append(abs(q - v))
    gui("quit"); p.wait(timeout=10)
    lech = np.array(lech)
    print(f"{len(mau)} thế: |q của ta - V của lc0| trung bình {lech.mean():.5f}, lớn nhất {lech.max():.5f}")


def _lo(args):
    return ma_hoa_van(args)


def _tung_van(p, ds, truoc=12):
    """Như p.imap nhưng chỉ mã hoá trước tối đa `truoc` ván: imap không chờ bên chấm, nên các mảng mã hoá dồn lại trong RAM
    (đủ 4000 ván là ~8 GB, máy phải tráo ra đĩa)."""
    cho = []
    for d in ds:
        cho.append(p.apply_async(_lo, (d,)))
        if len(cho) >= truoc:
            yield cho.pop(0).get()
    for c in cho:
        yield c.get()


def cham(van_tep, onnx_tep, ra):
    van = pickle.load(open(van_tep, "rb"))
    s = phien(onnx_tep)
    Q, D, T0 = [], [], time.time()
    du, so = [], 0
    with Pool(3) as p:
        for k, (X, d) in enumerate(_tung_van(p, [m for m, _ in van])):
            du.append(X); D.append(d); so += len(X)
            if so >= 256 or k == len(van) - 1:
                x = np.concatenate(du)
                for a in range(0, len(x), 256):
                    Q.append(chay(s, x[a:a + 256]))
                du, so = [], 0
            if (k + 1) % 400 == 0:
                print(f"[{time.time() - T0:6.0f}s] {k + 1} ván", flush=True)
    wdl = np.concatenate(Q)
    np.savez_compressed(ra, wdl=wdl, D=np.concatenate(D), T=np.array([len(m) for m, _ in van]), z=np.array([z for _, z in van]))
    print(f"đã chấm {len(wdl)} thế trong {time.time() - T0:.0f} s")


# --------------------------------------------------------------------------------------------------
def khop(van_tep, q_tep, lan=1000):
    d = np.load(q_tep)
    wdl, D, T, z = d["wdl"].astype(np.float64), d["D"].astype(np.float64), d["T"], d["z"]
    q = wdl[:, 0] - wdl[:, 2]
    n_van, N = len(T), len(q)
    dau = np.concatenate([[0], np.cumsum(T)])
    print(f"{n_van} ván, {N} thế; q mạng: tb {q.mean():+.3f}, |q| tb {np.abs(q).mean():.3f}; hoà mạng tb {wdl[:, 1].mean() * 100:.1f}%")
    rng = np.random.RandomState(0)
    W = rng.multinomial(n_van, np.full(n_van, 1.0 / n_van), size=lan).astype(np.float64)
    for kep in (KEP, 0.99):
        y = np.arctanh(np.clip(q, -kep, kep))
        G = np.stack([D[a:b].T @ D[a:b] for a, b in zip(dau[:-1], dau[1:])])
        h = np.stack([D[a:b].T @ y[a:b] for a, b in zip(dau[:-1], dau[1:])])
        beta = np.linalg.solve(G.sum(0), h.sum(0))
        r = y - D @ beta
        r2 = 1 - r @ r / ((y - y.mean()) @ (y - y.mean()))
        bs = np.linalg.solve(np.tensordot(W, G, 1), (W @ h)[..., None])[..., 0]
        diem = (1 + math.tanh(2 * beta[0])) / 2
        dbs = (1 + np.tanh(2 * bs[:, 0])) / 2
        print(f"\n=== kẹp |q| <= {kep} (số thế bị kẹp {np.mean(np.abs(q) > kep) * 100:.2f}%); R^2 = {r2:.4f}")
        for j, ten in enumerate(TEN):
            print(f"  {ten:<7} beta {beta[j]:7.4f} ± {bs[:, j].std():.4f}   quy ra Tốt {beta[j] / beta[0]:6.2f} ± {(bs[:, j] / bs[:, 0]).std():.2f}")
        print(f"  S = 2 Tốt = {2 * beta[0]:.4f}  ->  điểm bên hơn theo công thức (1 + tanh S)/2 = {diem * 100:.1f} ± {dbs.std() * 100:.1f}%")
        # thế thật có S quanh 2 Tốt, quân không đổi trong 2 nửa nước trước
        S = D @ beta / beta[0]
        tu = np.zeros((n_van, 5)); mau = np.zeros(n_van)
        for g in range(n_van):
            a, b = dau[g], dau[g + 1]
            tong = D[a:b]
            # D theo bên đi: đổi dấu mỗi nửa nước để so được giữa các thế liền nhau
            dau_ben = np.where(np.arange(b - a) % 2 == 0, 1, -1)[:, None]
            trang = tong * dau_ben
            yen = np.zeros(b - a, bool)
            if b - a > 2:
                yen[2:] = np.all(trang[2:] == trang[1:-1], 1) & np.all(trang[1:-1] == trang[:-2], 1)
            c = np.nonzero(yen & (np.abs(np.abs(S[a:b]) - 2) <= 0.25))[0]
            if not len(c):
                continue
            s = np.sign(S[a:b][c])
            kq = z[g] * dau_ben[c, 0] * s                                   # kết quả nhìn từ bên hơn
            w, dr, l = wdl[a:b][c, 0], wdl[a:b][c, 1], wdl[a:b][c, 2]
            tu[g] = ((kq > 0).sum() + 0.5 * (kq == 0).sum(), (kq > 0).sum(), (kq == 0).sum(),
                     np.sum(0.5 + 0.5 * s * (w - l)), np.sum(dr))
            mau[g] = len(c)
        tl = tu.sum(0) / mau.sum()
        m = W @ mau
        se = ((W @ tu) / m[:, None]).std(0)
        print(f"  thế yên có |S| trong 1,75 .. 2,25 Tốt: {int(mau.sum())} thế của {int((mau > 0).sum())} ván")
        print(f"    kết quả THẬT: điểm bên hơn {tl[0] * 100:.1f} ± {se[0] * 100:.1f}%  (thắng {tl[1] * 100:.1f}%, hoà {tl[2] * 100:.1f}%, "
              f"thua {(1 - tl[1] - tl[2]) * 100:.1f}%)")
        print(f"    MẠNG chấm các thế đó: điểm bên hơn {tl[3] * 100:.1f} ± {se[3] * 100:.1f}%  (hoà theo mạng {tl[4] * 100:.1f}%)")


# --------------------------------------------------------------------------------------------------
# Giá trị quân của cờ biến thể (thu_gia_tri_quan_t4.py, mạng gen436, 2026-12-03): hệ số atanh, rồi số hạng chiếu g (c_địch^p - c_ta^p).
BETA_BT = dict(p=0.1359, n=0.4117, r=0.7371, q=1.4259, k=0.0, b=0.6074, m=0.7110, v=0.7583, y=0.4015, s=0.2755, c=0.6964, g=0.6730)
G_BT, P_BT = 6.1600, 0.135


def _he_so_vua(wdl, D):
    y = np.arctanh(np.clip(wdl[:, 0] - wdl[:, 2], -KEP, KEP))
    return np.linalg.solve(D.T @ D, D.T @ y)


def bang(q_tep, van_bien_the):
    """So hai loại cờ theo S tính bằng PHẦN TRĂM tổng giá trị quân một bên ở thế đầu (không tính số chiếu)."""
    import do_cau_tuyet as m
    d = np.load(q_tep)
    wdl, D, T, z = d["wdl"].astype(np.float64), d["D"].astype(np.float64), d["T"], d["z"]
    beta = _he_so_vua(wdl, D)
    gia_vua = beta / beta[0]
    tong_vua = float(gia_vua @ [8, 2, 2, 2, 1])
    du = m.Du(van_bien_the)
    B = np.array([BETA_BT[c] for c in m.LETTERS])
    tong_bt = float(np.mean([du.cnt[g][0, 0] @ B for g in range(du.n)])) / BETA_BT["p"]
    # mỗi ván: S (đơn vị Tốt, nhìn từ một bên cố định) ở các thế yên và kết quả nhìn từ bên đó
    vua = []
    dau = np.concatenate([[0], np.cumsum(T)])
    for g in range(len(T)):
        a, b = dau[g], dau[g + 1]
        doi = np.where(np.arange(b - a) % 2 == 0, 1, -1)
        trang = D[a:b] * doi[:, None]
        yen = np.zeros(b - a, bool)
        if b - a > 2:
            yen[2:] = np.all(trang[2:] == trang[1:-1], 1) & np.all(trang[1:-1] == trang[:-2], 1)
        vua.append(((trang[yen] @ beta) / beta[0], z[g]))
    bt = []
    for g in range(du.n):
        yq = np.intersect1d(du.yen_quan(g), du.yen_chieu(g))
        ck = du.ck[g].astype(float)
        yq = yq[(ck[yq, 0] > 0) & (ck[yq, 1] > 0)]
        S = (du.cnt[g][yq, 0].astype(float) - du.cnt[g][yq, 1]) @ B + G_BT * (ck[yq, 1] ** P_BT - ck[yq, 0] ** P_BT)
        bt.append((S / BETA_BT["p"], du.z[g]))

    def that(ds, muc, nua):
        tu = np.zeros(len(ds)); mau = np.zeros(len(ds))
        for g, (S, kq) in enumerate(ds):
            c = np.abs(np.abs(S) - muc) <= nua
            r = np.sign(S[c]) * kq
            tu[g] = (r > 0).sum() + 0.5 * (r == 0).sum()
            mau[g] = c.sum()
        if mau.sum() < 300:
            return None, None, int(mau.sum())
        r, se = cv.m.boot(tu, mau)
        return r * 100, se * 100, int(mau.sum())

    print(f"tổng giá trị quân một bên ở thế đầu (đơn vị Tốt của chính loại cờ): cờ biến thể {tong_bt:.1f}, cờ vua {tong_vua:.2f}")
    print("giá trị quân cờ vua (Tốt): " + ", ".join(f"{t} {v:.2f}" for t, v in zip(TEN, gia_vua)))
    ct = lambda muc, bp: (1 + math.tanh(muc * bp)) * 50
    print(f"\n{'S/tổng':>7} | {'cờ biến thể: S':>14}{'công thức':>11}{'ván thật':>15}{'số thế':>9} | {'cờ vua: S':>10}{'công thức':>11}{'ván thật':>15}{'số thế':>9}")
    for tl in (0.01, 2 / tong_bt, 0.03, 0.05, 2 / tong_vua, 0.10, 0.15, 0.20):
        dong = f"{tl * 100:6.1f}% |"
        for ds, tong, bp, rong in ((bt, tong_bt, BETA_BT["p"], 14), (vua, tong_vua, beta[0], 10)):
            muc = tl * tong
            r, se, n = that(ds, muc, max(0.25, 0.10 * muc))
            kq = "  (quá ít thế)" if r is None else f"{r:8.1f} ± {se:.1f}"
            dong += f"{muc:>{rong}.2f}{ct(muc, bp):>10.1f}%{kq:>15}{n:>9} |"
        print(dong)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    {"doc": doc, "kiem": kiem, "cham": cham, "khop": khop, "bang": bang}[sys.argv[1]](*sys.argv[2:])
