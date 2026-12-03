# -*- coding: utf-8 -*-
"""do_cau_tuyet.py -- cờ biến thể có "lăn cầu tuyết" không? (lợi thế đang có có làm cho việc giành thêm lợi thế dễ hơn)

Đo trên thứ đếm được trên bàn (quân, số lần chiếu), không trên điểm của mạng (dự đoán kết quả thì trung bình không trôi).
  Quân:  L_t = tổng giá trị quân Trắng - Đen (giá trị: hồi quy 2026-12-03, mạng gen436, đơn vị Tốt). Tại thế "yên" (số quân không đổi
         trong 2 nửa nước trước) có L != 0: bên dẫn, mức dẫn x = |L|, thay đổi của khoảng dẫn sau H nửa nước (ván hết sớm: lấy thế cuối).
  Chiếu: k = chênh số lần chiếu đã thực hiện, tại thế yên (số chiếu không đổi trong 2 nửa nước trước): lần chiếu KẾ TIẾP thuộc về ai,
         và mỗi bên chiếu thêm bao nhiêu trong H nửa nước (chiếu đôi tính 2).
  Phụ:   kết quả ván theo mức dẫn; bên thua còn giữ q >= 0 tới phần nào của ván; số lần đổi bên dẫn.
Khoảng tin cậy: bootstrap theo VÁN (các thế trong một ván tương quan).

Dùng:  python do_cau_tuyet.py doc  <thư mục .zip> <custom_engine.exe> <ra.npz>     (giải mã; thế sau nước cuối hỏi engine)
       python do_cau_tuyet.py do   <ra.npz>
"""
import glob
import os
import sys
import zipfile
from multiprocessing import Pool

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import trainingdata_reader as tdr   # noqa: E402
import xem_du_lieu as x             # noqa: E402

LETTERS = "pnrqkbmvyscg"
GIA = {"p": 1.0, "n": 3.03, "r": 5.43, "q": 10.49, "k": 0.0, "b": 4.47, "m": 5.23, "v": 5.58, "y": 2.95, "s": 2.03, "c": 5.13, "g": 4.95}
V = np.array([GIA[c] for c in LETTERS])


def _dem_ban(b):
    c = np.zeros((2, 12), np.int8)
    for pc in b:
        if pc:
            c[0 if pc > 0 else 1, abs(pc) - 1] += 1
    return c


def _dem_fen(placement):
    c = np.zeros((2, 12), np.int8)
    for ch in placement:
        if ch.isalpha():
            c[0 if ch.isupper() else 1, LETTERS.index(ch.lower())] += 1
    return c


def doc_goi(args):
    zp, exe = args
    may = x.May(exe)
    ra, loi = [], []
    with zipfile.ZipFile(zp) as zf:
        ms = [m for m in zf.namelist() if tdr.is_game_member(m)]
    for m in ms:
        v = x.doc_van((zp, m))
        e = v.kiem()
        if e:
            loi.append(f"{os.path.basename(zp)}/{m}: {e[0]}")
            continue
        fen, so_hop_le, kq = may.the_cuoi(v.fen, v.nuoc)
        kq_dl = v.ket_qua()
        ly_do = x.ly_do(fen, kq, so_hop_le, len(v.nuoc), x.MA_KET_QUA[kq_dl])
        khop = {"white": "Trắng thắng", "black": "Đen thắng", "draw": "Hoà"}.get(kq)
        if khop is not None and khop != kq_dl:
            loi.append(f"{os.path.basename(zp)}/{m}: engine {kq}, dữ liệu {kq_dl}")
            continue
        p = fen.split()
        cuoi = _dem_fen(p[0])
        if not np.array_equal(cuoi, _dem_ban(v.ban_cuoi())):
            loi.append(f"{os.path.basename(zp)}/{m}: thế cuối của engine khác dựng lại")
            continue
        cnt = np.stack([_dem_ban(b) for b in v.boards] + [cuoi])
        ck = []
        for r in v.recs:
            cu, ct = r["checks_remaining_us"], r["checks_remaining_them"]
            ck.append((ct, cu) if r["side_to_move"] == 1 else (cu, ct))
        ck.append(tuple(max(0, int(a)) for a in p[4].split("+")))
        q = [(-1 if r["side_to_move"] == 1 else 1) * float(r["root_q"]) for r in v.recs]
        z = {"Trắng thắng": 1, "Đen thắng": -1, "Hoà": 0}[kq_dl]
        ra.append((cnt, np.array(ck, np.int8), np.array(q, np.float32), z, ly_do))
    may.dong()
    return ra, loi


def doc(thu_muc, exe, ra):
    zs = sorted(glob.glob(os.path.join(thu_muc, "*.zip")))
    with Pool(8) as p:
        kq = p.map(doc_goi, [(z, os.path.abspath(exe)) for z in zs])
    van = [v for r, _ in kq for v in r]
    loi = [s for _, ls in kq for s in ls]
    print(f"{len(zs)} gói, {len(van)} ván đọc được, {len(loi)} ván lỗi")
    for s in loi[:10]:
        print("  ", s)
    T = np.array([len(v[2]) for v in van])
    np.savez_compressed(ra, T=T, cnt=np.concatenate([v[0] for v in van]), ck=np.concatenate([v[1] for v in van]),
                        q=np.concatenate([v[2] for v in van]), z=np.array([v[3] for v in van]), ly_do=np.array([v[4] for v in van]))
    ld, n = np.unique([v[4] for v in van], return_counts=True)
    print("lý do kết thúc:", dict(zip(ld.tolist(), n.tolist())))
    st = np.array([v[1][0] for v in van])
    print("số chiếu còn lại ở thế đầu (Trắng, Đen):", np.unique(st, axis=0).tolist())
    d = np.concatenate([-np.diff(v[1].astype(int), axis=0).ravel() for v in van])
    print("số chiếu giảm trong một nửa nước:", dict(zip(*[a.tolist() for a in np.unique(d, return_counts=True)])))


# --------------------------------------------------------------------------------------------------
def boot(tu, mau, lan=2000, seed=0):
    """Tỉ số tổng tu / tổng mau (mỗi mảng: một số mỗi ván) và sai số chuẩn bootstrap theo ván."""
    rng = np.random.RandomState(seed)
    n = len(tu)
    w = rng.multinomial(n, np.full(n, 1.0 / n), size=lan)
    m = w @ mau
    r = (w @ tu)[m > 0] / m[m > 0]
    return tu.sum() / mau.sum(), r.std()


class Du:
    def __init__(self, tep):
        d = np.load(tep)
        self.T = d["T"]
        self.z = d["z"]
        self.n = len(self.T)
        dau = np.concatenate([[0], np.cumsum(self.T + 1)])
        qd = np.concatenate([[0], np.cumsum(self.T)])
        cnt, ck, q = d["cnt"], d["ck"].astype(int), d["q"]
        self.L, self.cnt, self.ck, self.q = [], [], [], []
        for g in range(self.n):
            c = cnt[dau[g]:dau[g + 1]]
            self.cnt.append(c)
            self.L.append((c[:, 0].astype(float) - c[:, 1]) @ V)
            self.ck.append(ck[dau[g]:dau[g + 1]])
            self.q.append(q[qd[g]:qd[g + 1]])

    def yen_quan(self, g):
        """Các t trong [2, T) mà số quân từng loại của hai bên không đổi ở t-2, t-1, t."""
        c = self.cnt[g]
        doi = np.any((c[1:] != c[:-1]).reshape(len(c) - 1, -1), axis=1)      # doi[i]: đổi giữa i và i+1
        t = np.arange(2, self.T[g])
        return t[~doi[t - 1] & ~doi[t - 2]]

    def yen_chieu(self, g):
        k = self.ck[g]
        doi = np.any(k[1:] != k[:-1], axis=1)
        t = np.arange(2, self.T[g])
        return t[~doi[t - 1] & ~doi[t - 2]]


NHOM_QUAN = [(0.0, 0.75, "tới 0,75"), (0.75, 1.5, "0,75 - 1,5"), (1.5, 2.5, "1,5 - 2,5"), (2.5, 4.0, "2,5 - 4"),
             (4.0, 6.0, "4 - 6"), (6.0, 9.0, "6 - 9"), (9.0, 15.0, "9 - 15"), (15.0, 1e9, "trên 15")]
NHOM_CHIEU = [(1, 1, "1"), (2, 2, "2"), (3, 3, "3"), (4, 5, "4 - 5"), (6, 9, "6 trở lên")]


def do_quan(du, H, con_du=False):
    """con_du: chỉ lấy thế mà ván còn đi đủ H nửa nước nữa (để so với cách "ván hết sớm: lấy thế cuối")."""
    K = len(NHOM_QUAN)
    ten = ["n", "x", "d", "tang", "giu", "co", "dao", "thang", "hoa", "chieu_dan", "chieu_co"]
    S = {t: np.zeros((du.n, K)) for t in ten}
    for g in range(du.n):
        t = du.yen_quan(g)
        L = du.L[g]
        t = t[np.abs(L[t]) > 1e-6]
        if con_du:
            t = t[t + H <= du.T[g]]
        if not len(t):
            continue
        s = np.sign(L[t]); xx = np.abs(L[t])
        cuoi = np.minimum(t + H, du.T[g])
        D = s * (L[cuoi] - L[t])
        nh = np.searchsorted([a[1] for a in NHOM_QUAN], xx - 1e-6)
        kq = s * du.z[g]
        # lần chiếu kế tiếp (bất kỳ lúc nào sau t) thuộc về bên dẫn quân hay không
        k = du.ck[g]
        giam = k[:-1] - k[1:]                                     # [T, 2] số lần chiếu Trắng / Đen vừa thực hiện ở nửa nước i
        co = np.any(giam > 0, axis=1)
        ke = np.full(du.T[g] + 1, -1)
        for i in range(du.T[g] - 1, -1, -1):
            ke[i] = i if co[i] else ke[i + 1]
        j = ke[t]
        ai = np.where(j >= 0, np.where(giam[np.maximum(j, 0), 0] > 0, 1, -1), 0)
        for name, val in (("n", np.ones(len(t))), ("x", xx), ("d", D), ("tang", D > 0.5), ("giu", np.abs(D) <= 0.5), ("co", D < -0.5),
                          ("dao", s * L[cuoi] < -1e-6), ("thang", kq > 0), ("hoa", kq == 0),
                          ("chieu_dan", ai == s), ("chieu_co", ai != 0)):
            S[name][g] = np.bincount(nh, weights=val.astype(float), minlength=K)
    return S


def in_quan(du, H):
    S = do_quan(du, H)
    print(f"\n=== QUÂN, sau {H} nửa nước (thế yên, bên dẫn) ===")
    print(f"{'mức dẫn (Tốt)':<13}{'số thế':>9}{'dẫn tb':>8}{'đổi tb':>9}{'±':>6}{'%dẫn':>8}{'±':>6}{'nới':>7}{'giữ':>7}{'co':>7}{'đảo':>7}")
    for i, (_, _, nh) in enumerate(NHOM_QUAN):
        n = S["n"][:, i]
        if n.sum() < 100:
            continue
        d, sd = boot(S["d"][:, i], n)
        pc, spc = boot(S["d"][:, i], S["x"][:, i])
        tl = {a: S[a][:, i].sum() / n.sum() * 100 for a in ("tang", "giu", "co", "dao")}
        print(f"{nh:<13}{int(n.sum()):>9}{S['x'][:, i].sum() / n.sum():>8.2f}{d:>+9.2f}{sd:>6.2f}{pc * 100:>+7.1f}%{spc * 100:>6.1f}"
              f"{tl['tang']:>6.0f}%{tl['giu']:>6.0f}%{tl['co']:>6.0f}%{tl['dao']:>6.0f}%")
    d, sd = boot(S["d"].sum(1), S["n"].sum(1))
    pc, spc = boot(S["d"].sum(1), S["x"].sum(1))
    print(f"{'mọi mức':<13}{int(S['n'].sum()):>9}{S['x'].sum() / S['n'].sum():>8.2f}{d:>+9.2f}{sd:>6.2f}{pc * 100:>+7.1f}%{spc * 100:>6.1f}")
    return S


def in_ket_qua_quan(du, S):
    print("\n=== KẾT QUẢ VÁN theo mức dẫn quân (thế yên) ===   (và: lần chiếu kế tiếp thuộc bên dẫn quân)")
    for i, (_, _, nh) in enumerate(NHOM_QUAN):
        n = S["n"][:, i]
        if n.sum() < 100:
            continue
        t, st = boot(S["thang"][:, i], n)
        h, _ = boot(S["hoa"][:, i], n)
        c, sc = boot(S["chieu_dan"][:, i], S["chieu_co"][:, i])
        print(f"{nh:<13} thắng {t * 100:5.1f} ± {st * 100:.1f}%   hoà {h * 100:4.1f}%   thua {(1 - t - h) * 100:5.1f}%   | chiếu kế tiếp: {c * 100:5.1f} ± {sc * 100:.1f}%")


def do_chieu(du, H, quan_toi_da=None):
    """quan_toi_da: chỉ lấy thế mà số quân cũng yên và |L| <= mức này (tách số chiếu khỏi chênh lệch quân)."""
    K = len(NHOM_CHIEU)
    ten = ["n", "ke_dan", "ke_co", "gd", "gt", "thang", "hoa"]
    S = {t: np.zeros((du.n, K)) for t in ten}
    for g in range(du.n):
        k = du.ck[g]
        t = du.yen_chieu(g)
        lech = k[t, 1] - k[t, 0]                                   # > 0: Trắng dẫn (còn phải chiếu ít hơn)
        chon = lech != 0
        if quan_toi_da is not None:
            chon &= np.isin(t, du.yen_quan(g)) & (np.abs(du.L[g][t]) <= quan_toi_da)
        t, lech = t[chon], lech[chon]
        if not len(t):
            continue
        s = np.sign(lech); kk = np.abs(lech)
        dan = np.where(s > 0, 0, 1)
        cuoi = np.minimum(t + H, du.T[g])
        gd = k[t, dan] - k[cuoi, dan]
        gt = k[t, 1 - dan] - k[cuoi, 1 - dan]
        giam = k[:-1] - k[1:]
        co = np.any(giam > 0, axis=1)
        ke = np.full(du.T[g] + 1, -1)
        for i in range(du.T[g] - 1, -1, -1):
            ke[i] = i if co[i] else ke[i + 1]
        j = ke[t]
        ke_dan = (j >= 0) & (giam[np.maximum(j, 0), dan] > 0)
        nh = np.searchsorted([a[1] for a in NHOM_CHIEU], kk)
        kq = s * du.z[g]
        for name, val in (("n", np.ones(len(t))), ("ke_dan", ke_dan), ("ke_co", j >= 0), ("gd", gd), ("gt", gt),
                          ("thang", kq > 0), ("hoa", kq == 0)):
            S[name][g] = np.bincount(nh, weights=val.astype(float), minlength=K)
    return S


def in_chieu(du, H, quan_toi_da=None):
    S = do_chieu(du, H, quan_toi_da)
    them = "" if quan_toi_da is None else f"; chỉ thế quân gần cân, |L| <= {quan_toi_da}"
    print(f"\n=== CHIẾU (thế yên{them}; chiếu thêm trong {H} nửa nước) ===")
    print(f"{'dẫn k lần':<11}{'số thế':>9}{'kế tiếp: bên dẫn':>20}{'bên dẫn +':>11}{'bên kia +':>11}{'phần bên dẫn':>14}{'±':>6}{'thắng':>8}{'hoà':>6}")
    for i, (_, _, nh) in enumerate(NHOM_CHIEU):
        n = S["n"][:, i]
        if n.sum() < 100:
            continue
        a, sa = boot(S["ke_dan"][:, i], S["ke_co"][:, i])
        gd, gt = S["gd"][:, i].sum() / n.sum(), S["gt"][:, i].sum() / n.sum()
        ph, sph = boot(S["gd"][:, i], S["gd"][:, i] + S["gt"][:, i])
        w, _ = boot(S["thang"][:, i], n)
        h, _ = boot(S["hoa"][:, i], n)
        print(f"{nh:<11}{int(n.sum()):>9}{a * 100:>13.1f} ± {sa * 100:.1f}%{gd:>11.2f}{gt:>11.2f}{ph * 100:>13.1f}%{sph * 100:>6.1f}{w * 100:>7.1f}%{h * 100:>5.1f}%")


def in_phu(du):
    print("\n=== VÁN ĐƯỢC ĐỊNH ĐOẠT LÚC NÀO ===")
    print(f"ván: {du.n}; Trắng thắng {np.mean(du.z > 0) * 100:.1f}%, Đen {np.mean(du.z < 0) * 100:.1f}%, hoà {np.mean(du.z == 0) * 100:.1f}%; "
          f"dài (nửa nước): trung vị {np.median(du.T):.0f}, tứ phân vị {np.percentile(du.T, 25):.0f} - {np.percentile(du.T, 75):.0f}")
    for nguong, ten in ((0.0, "còn q >= 0 (không kém)"), (-0.5, "còn q > -0,5 (chưa thua rõ)")):
        ph = []
        for g in range(du.n):
            if du.z[g] == 0:
                continue
            qt = du.q[g] * (-du.z[g])                              # q nhìn từ bên cuối cùng THUA
            i = np.nonzero(qt >= nguong if nguong == 0 else qt > nguong)[0]
            ph.append((i[-1] + 1) / du.T[g] if len(i) else 0.0)
        ph = np.array(ph)
        print(f"lần cuối bên thua {ten}: ở phần ván trung vị {np.median(ph) * 100:.0f}% (tứ phân vị {np.percentile(ph, 25) * 100:.0f} - "
              f"{np.percentile(ph, 75) * 100:.0f}%); ván định đoạt trong nửa đầu {np.mean(ph <= 0.5) * 100:.0f}%, chỉ ở 20% cuối {np.mean(ph > 0.8) * 100:.0f}%")
    dq, dm = [], []
    for g in range(du.n):
        s = np.sign(du.q[g]) * (np.abs(du.q[g]) > 0.2)
        s = s[s != 0]
        dq.append(int(np.sum(s[1:] != s[:-1])))
        L = du.L[g][du.yen_quan(g)]
        s = np.sign(L[np.abs(L) > 0.75])
        dm.append(int(np.sum(s[1:] != s[:-1])))
    for ten, a in (("theo điểm tìm kiếm (|q| > 0,2)", np.array(dq)), ("theo quân (dẫn trên 0,75 Tốt, thế yên)", np.array(dm))):
        print(f"số lần đổi bên dẫn {ten}: trung bình {a.mean():.2f}, trung vị {np.median(a):.0f}; ván không đổi lần nào {np.mean(a == 0) * 100:.0f}%, "
              f"đổi từ 3 lần trở lên {np.mean(a >= 3) * 100:.0f}%")
    # bên thắng từng bị dẫn quân bao nhiêu
    sau = []
    for g in range(du.n):
        if du.z[g] == 0:
            continue
        t = du.yen_quan(g)
        sau.append(np.max(-du.z[g] * du.L[g][t], initial=0.0))
    sau = np.array(sau)
    print("bên cuối cùng THẮNG từng bị dẫn quân (thế yên): " + ", ".join(f"từ {m} Tốt: {np.mean(sau >= m) * 100:.0f}% số ván" for m in (2, 5, 10)))


def do(tep):
    du = Du(tep)
    S = in_quan(du, 20)
    in_quan(du, 10)
    in_quan(du, 40)
    in_ket_qua_quan(du, S)
    in_chieu(du, 20)
    in_chieu(du, 20, 1.5)
    in_phu(du)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if sys.argv[1] == "doc":
        doc(*sys.argv[2:5])
    else:
        do(sys.argv[2])
