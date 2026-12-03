# -*- coding: utf-8 -*-
"""do_cau_tuyet_quan.py -- quân nào ở THẾ KHỞI ĐẦU làm lăn cầu tuyết mạnh / yếu đi? (dùng lại 4000 ván của do_cau_tuyet.py)

Bộ quân khởi đầu được bốc NGẪU NHIÊN (4 trong 8 quân nhảy wildebeest / Alibaba / Pháo / Grasshopper, và 1 quân thêm Hậu / Tượng / Xe /
Centaur; hai bên cùng bộ) -- nên khác biệt giữa các nhóm ván theo bộ quân là do bộ quân, không do thứ khác.
  Quân nhảy X: ván có 2 quân X so với ván có 0 quân X (tổng quân nhảy luôn là 4, nên đây là "đổi quân nhảy khác lấy X").
  Quân thêm X: ván có quân thêm là X so với ba loại còn lại.
Số đo: khoảng dẫn lớn thêm / khoảng dẫn sau 20 và 40 nửa nước (thế yên, dẫn 2,5 - 15 Tốt: vùng có lăn cầu tuyết); từ lần đầu một bên dẫn
>= 3,1 Tốt: bị san bằng sau đó, bên đó thắng; độ dài ván.
Ván đi theo CẶP đổi màu (cùng thế khởi đầu): sai số tính theo cặp. Ngưỡng "thật" khi so nhiều quân cùng lúc: xáo ngẫu nhiên bộ quân giữa
các cặp 2000 lần, lấy phân vị 95% của |z| LỚN NHẤT trong 8 phép so.

Dùng:  python do_cau_tuyet_quan.py <van.npz> <thư mục .zip đã dùng để tạo van.npz> [<van.npz> <thư mục> ...]   (nhiều bộ: gộp)
"""
import glob
import os
import sys
import zipfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import do_cau_tuyet as m          # noqa: E402
import trainingdata_reader as tdr  # noqa: E402
import xem_du_lieu as x           # noqa: E402

NHAY = (("v", "wildebeest"), ("y", "Alibaba"), ("c", "Pháo"), ("g", "Grasshopper"))
THEM = (("q", "Hậu"), ("b", "Tượng"), ("r", "Xe"), ("m", "Centaur"))
GOC = {"q": 1, "b": 2, "r": 2, "m": 2}          # số quân luôn có; hơn 1 = là quân thêm


def khoa_cap(thu_muc):
    """Khoá của mỗi ván (theo thứ tự trong van.npz): hai cách xếp (nhìn từ phía mỗi bên), không phân biệt màu."""
    ks = []
    for z in sorted(glob.glob(os.path.join(thu_muc, "*.zip"))):
        with zipfile.ZipFile(z) as zf:
            ms = [n for n in zf.namelist() if tdr.is_game_member(n)]
        for n in ms:
            b = x.ban_co(next(iter(tdr.iter_games([(z, n)], sparse=True))))
            trang = tuple(b[r * 10 + f] for r in range(3) for f in range(10))
            den = tuple(-b[(9 - r) * 10 + f] for r in range(3) for f in range(10))
            ks.append(tuple(sorted((trang, den))))
    return ks


def so_do(du):
    """Mỗi ván: (tử, mẫu) của từng số đo."""
    ten = ("lon20", "lon40", "sanbang", "thang", "dai")
    tu = {t: np.zeros(du.n) for t in ten}
    mau = {t: np.zeros(du.n) for t in ten}
    for g in range(du.n):
        T, L = du.T[g], du.L[g]
        yq = du.yen_quan(g)
        t = yq[(np.abs(L[yq]) >= 2.5) & (np.abs(L[yq]) <= 15)]
        s = np.sign(L[t])
        for H, k in ((20, "lon20"), (40, "lon40")):
            tu[k][g] = np.sum(s * (L[np.minimum(t + H, T)] - L[t]))
            mau[k][g] = np.sum(np.abs(L[t]))
        i = np.nonzero(np.abs(L[yq]) >= 3.1 - 1e-6)[0]
        if len(i):
            s1 = np.sign(L[yq][i[0]])
            mau["sanbang"][g] = mau["thang"][g] = 1
            tu["sanbang"][g] = float(np.any(s1 * L[yq][i[0] + 1:] <= 1e-6))
            tu["thang"][g] = float(s1 * du.z[g] > 0)
        tu["dai"][g] = T
        mau["dai"][g] = 1
    return tu, mau


def ti_so(tu, mau):
    r = tu.sum() / mau.sum()
    n = len(tu)
    se = np.sqrt(np.sum((tu - r * mau) ** 2) * n / (n - 1)) / mau.sum()
    return r, se


def so(tu, mau, a, b):
    ra, sa = ti_so(tu[a], mau[a])
    rb, sb = ti_so(tu[b], mau[b])
    return ra, rb, (ra - rb) / np.hypot(sa, sb), ra - rb, np.hypot(sa, sb)


def cac_phep_so(bo):
    """bo: [cặp, 8] = số quân nhảy v y c g (0..2) rồi chỉ báo quân thêm q b r m (một bên)."""
    ra = []
    for j, (_, ten) in enumerate(NHAY):
        ra.append((f"{ten}: 2 so với 0", bo[:, j] == 2, bo[:, j] == 0))
    for j, (_, ten) in enumerate(THEM):
        ra.append((f"quân thêm {ten} so với loại khác", bo[:, 4 + j] == 1, bo[:, 4 + j] == 0))
    return ra


def gop(cap):
    """cap: [(van.npz, thư mục zip)] -> (một đối tượng như do_cau_tuyet.Du gồm mọi ván, khoá cặp)."""
    du, ks = None, []
    for npz, thu_muc in cap:
        d = m.Du(npz)
        k = khoa_cap(thu_muc)
        assert len(k) == d.n, (len(k), d.n)
        ks += k
        if du is None:
            du = d
        else:
            for t in ("L", "cnt", "ck", "q"):
                getattr(du, t).extend(getattr(d, t))
            du.T = np.concatenate([du.T, d.T]); du.z = np.concatenate([du.z, d.z]); du.n += d.n
    return du, ks


def main(cap):
    du, ks = gop(cap)
    dau = np.stack([du.cnt[g][0] for g in range(du.n)])             # [n, 2, 12]
    assert np.array_equal(dau[:, 0], dau[:, 1]), "hai bên khác bộ quân"
    bo = np.zeros((du.n, 8), int)
    for j, (c, _) in enumerate(NHAY):
        bo[:, j] = dau[:, 0, m.LETTERS.index(c)]
    for j, (c, _) in enumerate(THEM):
        bo[:, 4 + j] = dau[:, 0, m.LETTERS.index(c)] - GOC[c]
    assert np.all(bo[:, :4].sum(1) == 4) and np.all(bo[:, 4:].sum(1) == 1)
    cum = {}
    idx = np.array([cum.setdefault(k, len(cum)) for k in ks])
    nc = len(cum)
    so_van_cap = np.bincount(idx)
    print(f"{du.n} ván, {nc} thế khởi đầu khác nhau (số ván mỗi thế: " +
          ", ".join(f"{a}: {b} thế" for a, b in zip(*np.unique(so_van_cap, return_counts=True))) + ")")
    bo_c = np.zeros((nc, 8), int)
    bo_c[idx] = bo
    assert np.array_equal(bo_c[idx], bo)
    tu, mau = so_do(du)
    # từng khối liền nhau ~4000 ván (khác đời mạng): chênh lệch có cùng chiều không
    so_khoi = max(1, du.n // 4000)
    if so_khoi > 1:
        bien = np.linspace(0, du.n, so_khoi + 1).astype(int)
        print(f"\n=== chênh lệch từng khối ván ({so_khoi} khối, theo thứ tự đầu vào): lớn thêm sau 40 | san bằng | thắng (điểm %)")
        theo_van = cac_phep_so(bo)
        for ten, a, b in theo_van:
            dong = []
            for k in ("lon40", "sanbang", "thang"):
                ds = []
                for i in range(so_khoi):
                    sl = np.zeros(du.n, bool); sl[bien[i]:bien[i + 1]] = True
                    ds.append(f"{(ti_so(tu[k][a & sl], mau[k][a & sl])[0] - ti_so(tu[k][b & sl], mau[k][b & sl])[0]) * 100:+5.1f}")
                dong.append(" ".join(ds))
            print(f"  {ten:<36} " + " | ".join(dong))
    tu = {k: np.bincount(idx, weights=v, minlength=nc) for k, v in tu.items()}
    mau = {k: np.bincount(idx, weights=v, minlength=nc) for k, v in mau.items()}

    # ngưỡng khi so 8 quân cùng lúc: xáo bộ quân giữa các thế
    rng = np.random.RandomState(0)
    nguong = {}
    for k in tu:
        mz = []
        for _ in range(2000):
            p = bo_c[rng.permutation(nc)]
            mz.append(max(abs(so(tu[k], mau[k], a, b)[2]) for _, a, b in cac_phep_so(p)))
        nguong[k] = float(np.percentile(mz, 95))

    DOC = (("lon20", "Khoảng dẫn lớn thêm / khoảng dẫn, sau 20 nửa nước (%)", 100),
           ("lon40", "Khoảng dẫn lớn thêm / khoảng dẫn, sau 40 nửa nước (%)", 100),
           ("sanbang", "Từ lần đầu dẫn >= 3,1 Tốt: bị san bằng sau đó (%)", 100),
           ("thang", "Từ lần đầu dẫn >= 3,1 Tốt: bên đó cuối cùng thắng (%)", 100),
           ("dai", "Độ dài ván (nửa nước)", 1))
    for k, tieu_de, he in DOC:
        r, se = ti_so(tu[k], mau[k])
        print(f"\n=== {tieu_de}; chung {r * he:.1f} ± {se * he:.1f}   (ngưỡng |z| khi so 8 quân: {nguong[k]:.2f})")
        for ten, a, b in cac_phep_so(bo_c):
            ra, rb, z, d, sd = so(tu[k], mau[k], a, b)
            sao = "  <== vượt ngưỡng" if abs(z) > nguong[k] else ""
            print(f"  {ten:<36} {ra * he:7.1f} so với {rb * he:7.1f}   chênh {d * he:+6.1f} ± {sd * he:.1f}  z = {z:+5.2f}  (số thế {a.sum()} / {b.sum()}){sao}")
    print("\n=== theo số quân nhảy (0 / 1 / 2): lớn thêm sau 20 | sau 40 | san bằng | thắng")
    for j, (_, ten) in enumerate(NHAY):
        dong = []
        for k in ("lon20", "lon40", "sanbang", "thang"):
            dong.append(" / ".join(f"{ti_so(tu[k][bo_c[:, j] == c], mau[k][bo_c[:, j] == c])[0] * 100:.1f}" for c in (0, 1, 2)))
        print(f"  {ten:<12} " + " | ".join(dong))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main(list(zip(sys.argv[1::2], sys.argv[2::2])))
