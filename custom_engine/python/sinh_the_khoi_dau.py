"""Bộ sinh thế cờ khởi đầu ngẫu nhiên (luật 2026-12-05: 8 Tốt + 4 Sergeant).

Bản CŨ (10 Tốt + 5 Sergeant, 6 cấu hình Sergeant) vẫn giữ nguyên trong
`sinh_the_khoi_dau_cu.py` để dùng lại khi cần.

Thế khởi đầu của MỖI bên có 30 quân. Hai bên dùng CÙNG một cấu hình Tốt và Sergeant,
đối xứng qua trục ngang giữa hàng 5 và hàng 6 (hàng 3 -> 8, hàng 2 -> 9, hàng 1 -> 10):
  * hàng 3: 8 Tốt `p` + 2 ô "1" cho quân khác, chọn đều một trong 4 cấu hình
    `1PPPPPPPP1`, `P1PPPPPP1P`, `PP1PPPP1PP`, `PPP1PP1PPP`;
  * hàng 2: 4 Sergeant `s` + 6 ô "1" cho quân khác, cấu hình duy nhất `1S1S2S1S1`
    (S ở cột b, d, g, i);
  * 18 quân còn lại xếp vào 10 ô hàng 1 + 6 ô "1" hàng 2 + 2 ô "1" hàng 3:
    Hoàng gia, 2 Mã, 3 Xe, Hậu, 3 Tượng, 3 Centaur (13 quân cố định)
    + 4 quân bốc từ 8 quân nhảy (2 wildebeest, 2 Alibaba, 2 Pháo, 2 Grasshopper;
      bốc 4 trong 8, không xét loại)
    + 1 quân thêm, bốc đều một trong Hậu, Tượng, Xe, Centaur.
    Bộ quân bốc MỘT lần cho cả thế: Trắng và Đen cùng bộ quân, chỉ khác cách xếp.

Tiêu chí an toàn (của chủ dự án): nếu một bên đi hai nước liên tiếp bất kỳ mà bên kia
đứng yên thì không có cách nào ăn được quân nào (kể cả nước đầu). Ta kiểm cho cả
Trắng và Đen. Hoàng gia chỉ đứng ở hàng 1 (Đen: hàng 10).

Luật xếp của một bên (suy ra từ bộ kiểm hai nước, `tinh_bang`/`--kiem-lai-bang`):
  * hàng 1: mọi loại quân đều được;
  * hàng 2 (ô "1"): Mã, Xe, Centaur, Alibaba luôn được; Hậu, Tượng thêm ở một số cột
    tuỳ cấu hình Tốt; Pháo, Grasshopper, wildebeest và Hoàng gia không được;
  * hàng 3 (ô "1"): chỉ Mã, Centaur, Alibaba.
  * các cặp bị cấm: Pháo hàng 1 cùng cột với Mã/Alibaba hàng 2; Pháo hàng 1 cùng cột
    với Mã/Centaur/Alibaba hàng 3; Xe hàng 2 cùng cột với Mã/Centaur/Alibaba hàng 3;
    Hậu/Tượng hàng 2 chéo với Mã/Centaur/Alibaba hàng 3 ở một số cấu hình Tốt.

Cách lấy mẫu: đếm chính xác mọi dãy quân ở 6 ô "1" hàng 2 + 2 ô "1" hàng 3, nhân với
số cách xếp hàng 1 còn lại (công thức tổ hợp, Pháo chỉ đứng ở cột không bị cấm), rồi
bốc đều trên toàn bộ các cách xếp hợp lệ. Không thử đi thử lại.

Cách dùng:
    python sinh_the_khoi_dau.py --n 20000 --seed 1 --out book.txt
    python sinh_the_khoi_dau.py --n 6000 --cap-doi-mau --out book.txt      (3000 cặp)
    custom_engine --selfplay ... --start-fen book.txt
Engine lấy dòng thứ g % (số dòng) cho ván g.

--cap-doi-mau: mỗi thế dùng cho HAI ván, ván sau đổi màu (dòng 2k là (A,B), dòng
2k+1 là (B,A)); hai dòng phải nằm liền nhau nên --n phải chẵn.
"""
import argparse
import itertools
import math
import random
import sys
from collections import Counter, namedtuple
from functools import lru_cache

import luat_py as orc

# ----------------------------------------------------------------------------------------------------------
# Quân, cấu hình, hình học
# ----------------------------------------------------------------------------------------------------------
K_, N_, R_, Q_, B_, M_, V_, Y_, C_, G_ = orc.K_, orc.N_, orc.R_, orc.Q_, orc.B_, orc.M_, orc.V_, orc.Y_, orc.C_, orc.G_
P_, S_ = orc.P_, orc.S_
TYPES = (K_, N_, R_, Q_, B_, M_, V_, Y_, C_, G_)
TYPE_INDEX = {t: i for i, t in enumerate(TYPES)}
LETTER = {K_: "K", N_: "N", R_: "R", Q_: "Q", B_: "B", M_: "M", V_: "V", Y_: "Y", C_: "C", G_: "G", S_: "S", P_: "P"}

# 4 cấu hình hàng Tốt: P = Tốt, 1 = ô dành cho quân khác (cột a..j).
PAWN_CAU_HINH = ("1PPPPPPPP1", "P1PPPPPP1P", "PP1PPPP1PP", "PPP1PP1PPP")
# Hàng Sergeant: 1 = một ô quân, 2 = hai ô quân liền nhau; S = Sergeant.
SERG = "1S1S11S1S1"
SERG_COT = tuple(i for i, ch in enumerate(SERG) if ch == "S")
PAWN_GAP = tuple(tuple(i for i, ch in enumerate(s) if ch == "1") for s in PAWN_CAU_HINH)

CUNG_BO_QUAN = True
BO_CO_DINH = (K_, N_, N_, R_, R_, R_, Q_, B_, B_, B_, M_, M_, M_)   # 13 quân luôn có
NHAY = (V_, V_, Y_, Y_, C_, C_, G_, G_)                              # bốc 4 trong 8
THEM = (Q_, B_, R_, M_)                                              # quân thêm

H2_BASE = (N_, R_, M_, Y_)                 # hàng 2, cột không đặc biệt
H2_QBM = (N_, R_, Q_, B_, M_, Y_)          # hàng 2, cột e/f hoặc cạnh ô "1" hàng 3
H3_OK = (N_, M_, Y_)                       # hàng 3, ô "1"
H1_ALL = TYPES                             # hàng 1

# Hàng 2: loại quân được đứng ở ô "1" (theo cấu hình Tốt). Hàng 3: chỉ N/M/Y.
ALLOW_H2 = []
for _pm in range(4):
    r = [H2_BASE] * 10
    if _pm == 0:                            # 1PPPPPPPP1: ô "1" ở a3, j3
        # a2/j2 chỉ N,R,M,Y: Tốt b8/b7 mở đường chéo cho Hậu/Tượng a9 ăn Tốt g3
        # (bộ kiểm hai nước bắt được; xem phan_tich_tot_mo_duong).
        for f in (4, 5):
            r[f] = H2_QBM
    elif _pm == 1:                          # P1PPPPPP1P: b3, i3
        for f in (0, 4, 5, 9):
            r[f] = H2_QBM
        for f in (2, 7):
            r[f] = H2_BASE
    elif _pm == 2:                          # PP1PPPP1PP: c3, h3
        for f in (4, 5):
            r[f] = H2_QBM
    else:                                   # PPP1PP1PPP: d3, g3
        for f in (2, 4, 5, 7):
            r[f] = H2_QBM
        for f in (0, 9):
            r[f] = H2_BASE
    ALLOW_H2.append(r)
ALLOW_H3 = [[H3_OK if PAWN_CAU_HINH[pm][f] == "1" else () for f in range(10)] for pm in range(4)]

# Các cặp (ô1, loại1)-(ô2, loại2) bị cấm. Ô = (hàng, cột); hàng 0/1/2.
_PAIRS = []
for _pm in range(4):
    s = set()

    def _p(a, b):
        s.add((a, b))
        s.add((b, a))

    # Pháo hàng 1 cùng cột với Mã/Alibaba hàng 2 (mọi ô "1" hàng 2).
    for f in range(10):
        if SERG[f] != "S":
            for t in (N_, Y_):
                _p((0, f, C_), (1, f, t))
    # Pháo hàng 1 cùng cột với Mã/Centaur/Alibaba hàng 3.
    for f in PAWN_GAP[_pm]:
        for t in H3_OK:
            _p((0, f, C_), (2, f, t))
    # Xe hàng 2 cùng cột với Mã/Centaur/Alibaba hàng 3 (nếu ô hàng 2 là ô "1").
    for f in PAWN_GAP[_pm]:
        if SERG[f] != "S":
            for t in H3_OK:
                _p((1, f, R_), (2, f, t))
    # Hậu/Tượng hàng 2 chéo với Mã/Centaur/Alibaba hàng 3.
    if _pm == 1:                            # b3, i3; hàng 2 a2, j2
        for f2, f3 in ((0, 1), (9, 8)):
            for t2 in (Q_, B_):
                for t3 in H3_OK:
                    _p((1, f2, t2), (2, f3, t3))
    elif _pm == 3:                          # d3, g3; hàng 2 c2, h2
        for f2, f3 in ((2, 3), (7, 6)):
            for t2 in (Q_, B_):
                for t3 in H3_OK:
                    _p((1, f2, t2), (2, f3, t3))
    _PAIRS.append(s)

INERT = 13   # quân không đi được, không ăn được: chỉ để chiếm ô khi tính bảng

# Ben: cấu hình Tốt, hàng 1 (10 quân), hàng 2 (10 phần tử: quân hoặc S), hàng 3 (10 phần tử: quân hoặc P)
Ben = namedtuple("Ben", "pawn_mau hang1 hang2 hang3")


def mirror_sq(s):
    return (9 - s // 10) * 10 + s % 10


def make_board(w, b):
    """Bàn cờ (100 ô, ô = hàng*10 + cột) của thế khởi đầu: Trắng w, Đen b (Đen nhìn từ phía Đen rồi lật hàng)."""
    bd = [0] * 100
    for f in range(10):
        bd[f], bd[10 + f], bd[20 + f] = w.hang1[f], w.hang2[f], w.hang3[f]
        bd[90 + f], bd[80 + f], bd[70 + f] = -b.hang1[f], -b.hang2[f], -b.hang3[f]
    return bd


def to_fen(w, b):
    return orc.to_fen(make_board(w, b), "w")


def mo_ta(side):
    """Chuỗi dễ đọc của một bên: 'hàng 3 / hàng 2 / hàng 1'."""
    return ("".join(LETTER[t] for t in side.hang3) + " / " +
            "".join(LETTER[t] for t in side.hang2) + " / " +
            "".join(LETTER[t] for t in side.hang1))


# ----------------------------------------------------------------------------------------------------------
# Bộ kiểm hai nước (đúng tiêu chí) và bảng suy ra
# ----------------------------------------------------------------------------------------------------------
def vi_pham(bd, ben, hop_le=False):
    """True nếu `ben` đi hai nước liên tiếp (bên kia đứng yên) có thể ăn một quân, kể cả ở nước đầu."""
    gen = orc.gen_legal if hop_le else orc.gen_pseudo
    m1 = gen(bd, ben)
    for m in m1:
        if bd[m[1]]:
            return True
    for m in m1:
        nb = orc.apply(bd, m)
        for m2 in gen(nb, ben):
            if nb[m2[1]]:
                return True
    return False


def kiem_the(w, b, hop_le=False):
    """Kiểm trực tiếp bằng bộ kiểm hai nước, cho cả hai bên. True nếu thế đạt tiêu chí an toàn."""
    bd = make_board(w, b)
    return not vi_pham(bd, orc.W, hop_le) and not vi_pham(bd, orc.BL, hop_le)


def hop_le_ben(side):
    """Kiểm nhanh theo bảng đã suy ra (không gọi bộ kiểm hai nước)."""
    for f in range(10):
        if side.hang2[f] != S_ and side.hang2[f] not in ALLOW_H2[side.pawn_mau][f]:
            return False
        if side.hang3[f] != P_ and side.hang3[f] not in ALLOW_H3[side.pawn_mau][f]:
            return False
    for (r1, f1, t1), (r2, f2, t2) in _PAIRS[side.pawn_mau]:
        if r1 == r2:
            continue
        a = {0: side.hang1, 1: side.hang2, 2: side.hang3}[r1][f1]
        b = {0: side.hang1, 1: side.hang2, 2: side.hang3}[r2][f2]
        if a == t1 and b == t2:
            return False
    return True


def _ban_trong(pm, white_map):
    """Thế mà các ô quân của Trắng không có trong white_map thì là quân INERT; Đen toàn quân INERT."""
    h1 = [white_map.get((0, f), INERT) for f in range(10)]
    h2 = [S_ if SERG[f] == "S" else white_map.get((1, f), INERT) for f in range(10)]
    h3 = [P_ if PAWN_CAU_HINH[pm][f] == "P" else white_map.get((2, f), INERT) for f in range(10)]
    w = Ben(pm, tuple(h1), tuple(h2), tuple(h3))
    ink = Ben(pm, tuple([INERT] * 10),
               tuple(S_ if SERG[f] == "S" else INERT for f in range(10)),
               tuple(P_ if PAWN_CAU_HINH[pm][f] == "P" else INERT for f in range(10)))
    return make_board(w, ink)


def tinh_bang(pm):
    """Tính lại (allowed, pairs) bằng bộ kiểm hai nước cho cấu hình Tốt `pm`.
    allowed: {(hàng, cột): tuple loại được đứng}; pairs: set các cặp bị cấm."""
    o_quan = [(0, f) for f in range(10)]
    o_quan += [(1, f) for f in range(10) if SERG[f] != "S"]
    o_quan += [(2, f) for f in PAWN_GAP[pm]]
    allowed = {}
    for s in o_quan:
        ok = []
        for t in TYPES:
            if s[0] != 0 and t == K_:
                continue                     # ràng buộc vị trí: Hoàng gia chỉ ở hàng 1
            if not vi_pham(_ban_trong(pm, {s: t}), orc.W):
                ok.append(t)
        allowed[s] = tuple(ok)
    pairs = set()
    for s1, s2 in itertools.combinations(o_quan, 2):
        for t1 in allowed[s1]:
            for t2 in allowed[s2]:
                if vi_pham(_ban_trong(pm, {s1: t1, s2: t2}), orc.W):
                    pairs.add(((s1[0], s1[1], t1), (s2[0], s2[1], t2)))
                    pairs.add(((s2[0], s2[1], t2), (s1[0], s1[1], t1)))
    return allowed, pairs


def bang_theo_luat(pm):
    """Bảng mà luật ở đầu tệp ngụ ý."""
    allowed = {(0, f): H1_ALL for f in range(10)}
    for f in range(10):
        if SERG[f] != "S":
            allowed[(1, f)] = ALLOW_H2[pm][f]
    for f in PAWN_GAP[pm]:
        allowed[(2, f)] = ALLOW_H3[pm][f]
    return allowed, set(_PAIRS[pm])


# ----------------------------------------------------------------------------------------------------------
# Đếm và lấy mẫu chính xác một bên
# ----------------------------------------------------------------------------------------------------------
class _Dem:
    """Đếm và lấy mẫu đều các cách xếp 6 ô "1" hàng 2 + 2 ô "1" hàng 3, rồi 10 quân hàng 1.

    Quy hoạch động theo cột. Trạng thái: (cột, số quân còn lại, loại ở ô "1" hàng 2 cột trước,
    loại ở ô "1" hàng 3 cột trước, số cột đã bị cấm Pháo). Chỉ cần nhớ cột trước vì mọi cặp bị
    cấm đều cùng cột hoặc cách một cột. Trọng số hàng 1 tính ở cuối bằng công thức tổ hợp."""

    __slots__ = ("bo", "pm", "cols", "pairs", "f", "tong")

    def __init__(self, bo, pm):
        self.bo, self.pm = bo, pm
        self.cols = []
        for f in range(10):
            sq = []
            if SERG[f] != "S":
                sq.append((1, f))
            if PAWN_CAU_HINH[pm][f] == "1":
                sq.append((2, f))
            self.cols.append(sq)
        # Chỉ giữ các cặp giữa hai ô "1" hàng 2/hàng 3; cặp với Pháo hàng 1 đã thành "cột bị cấm".
        self.pairs = [(a, b) for a, b in _PAIRS[pm] if a[0] != 0 and b[0] != 0]

        @lru_cache(maxsize=None)
        def f(col, counts, p2, p3, b):
            if col == 10:
                n_c = counts[TYPE_INDEX[C_]]
                if n_c > 10 - b:
                    return 0
                den = 1
                for j, t in enumerate(TYPES):
                    if t != C_:
                        den *= math.factorial(counts[j])
                return math.comb(10 - b, n_c) * (math.factorial(10 - n_c) // den)
            total = 0
            for _combo, cc, c2, c3, forb in self._cands(col, counts, p2, p3):
                total += f(col + 1, cc, c2, c3, b + (1 if forb else 0))
            return total

        self.f = f
        self.tong = f(0, tuple(bo), -1, -1, 0)

    def _cands(self, col, counts, p2, p3):
        sq = self.cols[col]
        lists = [ALLOW_H2[self.pm][f] if r == 1 else ALLOW_H3[self.pm][f] for r, f in sq]
        prev = []
        if p2 >= 0:
            prev.append((1, col - 1, p2))
        if p3 >= 0:
            prev.append((2, col - 1, p3))
        for combo in itertools.product(*lists):
            cc = list(counts)
            bad = False
            for t in combo:
                j = TYPE_INDEX[t]
                if cc[j] <= 0:
                    bad = True
                    break
                cc[j] -= 1
            if bad:
                continue
            cur = [(r, f, t) for (r, f), t in zip(sq, combo)]
            for i in range(len(cur)):
                for j in range(i):
                    if (cur[i], cur[j]) in self.pairs or (cur[j], cur[i]) in self.pairs:
                        bad = True
                        break
                if bad:
                    break
            if bad:
                continue
            for a in cur:
                for pv in prev:
                    if (a, pv) in self.pairs or (pv, a) in self.pairs:
                        bad = True
                        break
                if bad:
                    break
            if bad:
                continue
            c2 = c3 = -1
            forb = False
            for (r, _f), t in zip(sq, combo):
                if r == 1:
                    c2 = t
                    if t in (N_, Y_):
                        forb = True
                else:
                    c3 = t
                    forb = True
            yield combo, tuple(cc), c2, c3, forb

    def lay(self, rng):
        counts = tuple(self.bo)
        p2 = p3 = -1
        b = 0
        hang1 = [0] * 10
        hang2 = [S_ if SERG[f] == "S" else 0 for f in range(10)]
        hang3 = [P_ if PAWN_CAU_HINH[self.pm][f] == "P" else 0 for f in range(10)]
        forb_cols = set()
        for col in range(10):
            cands = list(self._cands(col, counts, p2, p3))
            ws = [self.f(col + 1, cc, c2, c3, b + (1 if fb else 0)) for _c, cc, c2, c3, fb in cands]
            i = rng.choices(range(len(cands)), weights=ws)[0]
            combo, counts, p2, p3, fb = cands[i]
            for (r, f), t in zip(self.cols[col], combo):
                if r == 1:
                    hang2[f] = t
                else:
                    hang3[f] = t
            if fb:
                forb_cols.add(col)
                b += 1
        n_c = counts[TYPE_INDEX[C_]]
        cho = [f for f in range(10) if f not in forb_cols]
        for f in rng.sample(cho, n_c):
            hang1[f] = C_
        con = [t for j, t in enumerate(TYPES) if t != C_ for _ in range(counts[j])]
        rng.shuffle(con)
        it = iter(con)
        for f in range(10):
            if not hang1[f]:
                hang1[f] = next(it)
        return Ben(self.pm, tuple(hang1), tuple(hang2), tuple(hang3))


_BANG = {}


def _bang(bo, pm):
    key = (bo, pm)
    d = _BANG.get(key)
    if d is None:
        if len(_BANG) >= 8:
            _BANG.pop(next(iter(_BANG)))
        d = _BANG[key] = _Dem(bo, pm)
    return d


def lay_ben(bo, rng=random, pm=None):
    """Một cách xếp hợp lệ của một bên cho bộ quân `bo`; `pm` = cấu hình Tốt (None = bốc đều)."""
    if pm is None:
        pm = rng.randrange(len(PAWN_CAU_HINH))
    return _bang(bo, pm).lay(rng)


# ----------------------------------------------------------------------------------------------------------
# Bộ quân
# ----------------------------------------------------------------------------------------------------------
def dem_bo(*loai):
    c = Counter(loai)
    return tuple(c.get(t, 0) for t in TYPES)


def lay_bo_quan(rng=random):
    """Bộ quân của một bên: 13 quân cố định + 4 quân bốc từ 8 quân nhảy + 1 quân thêm."""
    giu = [NHAY[i] for i in rng.sample(range(8), 4)]
    return dem_bo(*BO_CO_DINH, *giu, rng.choice(THEM))


def phan_bo_bo_quan():
    """{bộ quân: xác suất} chính xác của `lay_bo_quan`."""
    kq = Counter()
    for giu in itertools.combinations(range(8), 4):
        for them in THEM:
            kq[dem_bo(*BO_CO_DINH, *(NHAY[i] for i in giu), them)] += 1
    tong = sum(kq.values())
    return {bo: n / tong for bo, n in kq.items()}


def lay_the(rng=random, lay_bo=lay_bo_quan):
    """(FEN, Trắng, Đen): hai bên xếp độc lập, cùng bộ quân và cùng cấu hình Tốt/Sergeant."""
    pm = rng.randrange(len(PAWN_CAU_HINH))
    bo = lay_bo(rng)
    w = lay_ben(bo, rng, pm)
    b = lay_ben(bo if CUNG_BO_QUAN else lay_bo(rng), rng, pm)
    return to_fen(w, b), w, b


def sinh_dong(n, rng=random, cap_doi_mau=False, lay_bo=lay_bo_quan):
    """n dòng FEN. cap_doi_mau: n/2 cặp liền nhau, thế (A,B) rồi thế đổi màu (B,A).
    lay_bo: hàm bốc bộ quân (mặc định `lay_bo_quan`); bộ sinh khác truyền hàm riêng."""
    if cap_doi_mau and n % 2:
        raise ValueError(f"--cap-doi-mau cần số dòng chẵn (mỗi cặp hai dòng liền nhau), nhận {n}")
    # Gom theo (bộ quân, cấu hình Tốt) để mỗi bảng chỉ dựng một lần, rồi xáo thứ tự.
    so = n // 2 if cap_doi_mau else n
    items = [(lay_bo(rng), rng.randrange(len(PAWN_CAU_HINH))) for _ in range(so)]
    nhom = {}
    for i, k in enumerate(items):
        nhom.setdefault(k, []).append(i)
    ra = [None] * so
    for (bo, pm), ids in nhom.items():
        d = _Dem(bo, pm)
        for i in ids:
            w = d.lay(rng)
            b = d.lay(rng)
            ra[i] = (to_fen(w, b), to_fen(b, w)) if cap_doi_mau else to_fen(w, b)
    if cap_doi_mau:
        rng.shuffle(ra)
        return [x for cap in ra for x in cap]
    rng.shuffle(ra)
    return ra


# ----------------------------------------------------------------------------------------------------------
def thong_ke():
    pb = phan_bo_bo_quan()
    print(f"{len(pb)} bộ quân khác nhau; mỗi bên 18 quân khác Tốt/Sergeant")
    bo = next(iter(pb))
    for pm in range(len(PAWN_CAU_HINH)):
        print(f"  {PAWN_CAU_HINH[pm]}: {_Dem(bo, pm).tong:,} cách xếp (một bộ quân mẫu, một bên)")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--n", type=int, default=10, help="số thế cần sinh")
    ap.add_argument("--seed", type=int, default=None, help="hạt giống (bỏ trống = ngẫu nhiên mỗi lần chạy)")
    ap.add_argument("--out", default="", help="tệp ra (mỗi dòng một FEN); bỏ trống = in ra màn hình")
    ap.add_argument("--cap-doi-mau", action="store_true",
                    help="mỗi thế dùng cho hai ván: dòng 2k là thế (A, B), dòng 2k + 1 là thế đổi màu (B, A); --n phải chẵn")
    ap.add_argument("--kiem-lai-bang", action="store_true", help="tính lại các bảng bằng bộ kiểm hai nước và so với luật")
    ap.add_argument("--thong-ke", action="store_true", help="in số bộ quân và số cách xếp")
    args = ap.parse_args()
    if args.kiem_lai_bang:
        for pm in range(len(PAWN_CAU_HINH)):
            a, p = tinh_bang(pm)
            al, pl = bang_theo_luat(pm)
            ok = a == al and p == pl
            print(f"{PAWN_CAU_HINH[pm]}: luật {'KHỚP' if ok else 'LỆCH'} với bộ kiểm hai nước ({len(p)} cặp vi phạm)")
            if not ok:
                for s in sorted(set(al) | set(a)):
                    if al.get(s) != a.get(s):
                        print(f"  ô {s}: luật {''.join(LETTER[t] for t in al.get(s, ()))} / kiểm {''.join(LETTER[t] for t in a.get(s, ()))}")
                print("  cặp lệch:", sorted(p ^ pl)[:20])
                return 1
        return 0
    if args.thong_ke:
        thong_ke()
        return 0
    rng = random.Random(args.seed) if args.seed is not None else random.SystemRandom()
    try:
        dong = sinh_dong(args.n, rng, args.cap_doi_mau)
    except ValueError as e:
        print(f"[!] {e}", file=sys.stderr)
        return 2
    out = open(args.out, "w", encoding="utf-8", newline="\n") if args.out else sys.stdout
    out.write("".join(f + "\n" for f in dong))
    if args.out:
        out.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
