"""Bộ sinh thế khởi đầu "quân thêm luôn là Mã" (8 Tốt + 4 Sergeant, mỗi bên đúng 3 Mã):
số quân đúng, P/S đối xứng, mẫu ngẫu nhiên, --cap-doi-mau.
Chạy: py -3 test_sinh_the_khoi_dau_ma.py
"""
import random
from collections import Counter

import luat_py as orc
import sinh_the_khoi_dau_ma as g


def test_phan_bo_bo_quan():
    pb = g.phan_bo_bo_quan()
    assert len(pb) == 19 and abs(sum(pb.values()) - 1) < 1e-12
    for bo, p in pb.items():
        assert sum(bo) == 18
        assert bo[g.g.TYPE_INDEX[g.g.K_]] == 1
        assert bo[g.g.TYPE_INDEX[g.g.N_]] == 3
        assert bo[g.g.TYPE_INDEX[g.g.R_]] == 3
        assert bo[g.g.TYPE_INDEX[g.g.Q_]] == 1
        assert bo[g.g.TYPE_INDEX[g.g.B_]] == 3
        assert bo[g.g.TYPE_INDEX[g.g.M_]] == 3
        assert sum(bo[g.g.TYPE_INDEX[t]] for t in (g.g.V_, g.g.Y_, g.g.C_, g.g.G_)) == 4


def test_the_dung_bo_quan_va_dat_tieu_chi():
    rng = random.Random(5)
    dem_pm = Counter()
    n = 600
    for _ in range(n):
        fen, w, b = g.lay_the(rng)
        bd = g.g.make_board(w, b)
        dem_pm[w.pawn_mau] += 1
        assert w.pawn_mau == b.pawn_mau
        # Hoàng gia ở hàng 1 (Đen hàng 10)
        assert g.g.K_ in w.hang1 and g.g.K_ not in w.hang2 and g.g.K_ not in w.hang3
        assert g.g.K_ in b.hang1 and g.g.K_ not in b.hang2 and g.g.K_ not in b.hang3
        # 30 quân mỗi bên, 8 Tốt, 4 Sergeant, đúng cấu hình
        for dau, sd in ((1, w), (-1, b)):
            assert sum(1 for x in bd if x * dau > 0) == 30
            assert sum(1 for x in bd if x == dau * g.g.P_) == 8
            assert sum(1 for x in bd if x == dau * g.g.S_) == 4
            hang3 = 20 if dau > 0 else 70
            assert {f for f in range(10) if bd[hang3 + f] == dau * g.g.P_} == \
                   {f for f, ch in enumerate(g.g.PAWN_CAU_HINH[sd.pawn_mau]) if ch == "P"}
            assert {f for f in range(10) if bd[(10 if dau > 0 else 80) + f] == dau * g.g.S_} == set(g.g.SERG_COT)
        # hai bên cùng bộ quân, mỗi bên đúng 3 Mã và không còn quân thêm ngẫu nhiên
        cw = Counter(abs(x) for x in bd[:30] if x)
        cb = Counter(abs(x) for x in bd[70:] if x)
        assert cw == cb
        for c in (cw, cb):
            assert c[g.g.N_] == 3
            assert c[g.g.R_] == 3
            assert c[g.g.B_] == 3
            assert c[g.g.M_] == 3
            assert c[g.g.Q_] == 1
            assert c[g.g.K_] == 1
            assert sum(c[t] for t in (g.g.V_, g.g.Y_, g.g.C_, g.g.G_)) == 4
        # FEN đọc lại đúng
        assert orc.from_fen(fen) == bd
        assert fen.split()[-3:] == [f"{orc.N_CHECKS}+{orc.N_CHECKS}", "0", "1"]
        # kiểm an toàn hai nước trên một mẫu
        if _ % 10 == 0:
            assert g.g.kiem_the(w, b), g.g.mo_ta(w)
    # 4 cấu hình Tốt đều xuất hiện, không lệch quá xa 1/4
    for pm in range(4):
        assert 0.18 < dem_pm[pm] / n < 0.32, (pm, dem_pm)


def test_cap_doi_mau():
    rng = random.Random(21)
    dong = g.sinh_dong(40, rng, cap_doi_mau=True)
    assert len(dong) == 40
    for a, b in zip(dong[0::2], dong[1::2]):
        ba, bb = orc.from_fen(a), orc.from_fen(b)
        # (B, A) = (A, B) lật hàng và đổi màu quân
        assert all(bb[s] == -ba[g.g.mirror_sq(s)] for s in range(100))
        wa = g.g.Ben(0, tuple(ba[f] for f in range(10)), tuple(ba[10 + f] for f in range(10)),
                     tuple(ba[20 + f] for f in range(10)))
        ka = g.g.Ben(0, tuple(-ba[90 + f] for f in range(10)), tuple(-ba[80 + f] for f in range(10)),
                     tuple(-ba[70 + f] for f in range(10)))
        assert g.g.kiem_the(wa, ka), ("cap doi mau khong an toan", a)
        assert sum(1 for x in ba[:30] if abs(x) == g.g.N_) == 3
    assert len(set(dong[0::2])) == 20
    assert len(g.sinh_dong(5, random.Random(1))) == 5
    try:
        g.sinh_dong(5, rng, cap_doi_mau=True)
        assert False, "số dòng lẻ phải bị từ chối"
    except ValueError:
        pass


def test_hai_ben_doc_lap():
    rng = random.Random(9)
    khac = 0
    for _ in range(300):
        _, w, b = g.lay_the(rng)
        assert w.pawn_mau == b.pawn_mau
        if w.hang1 != b.hang1:
            khac += 1
    assert khac > 295


def test_mau_dong_deu():
    """Tần số cấu hình Tốt xấp xỉ đều; mọi thế sinh ra đều qua bộ kiểm nhanh."""
    rng = random.Random(7)
    bo = g.g.dem_bo(*g.BO_CO_DINH, g.g.V_, g.g.Y_, g.g.C_, g.g.G_)
    n = 3000
    dem = Counter()
    for _ in range(n):
        s = g.g.lay_ben(bo, rng)
        dem[s.pawn_mau] += 1
        assert g.g.hop_le_ben(s)
    for pm in range(4):
        assert 0.2 < dem[pm] / n < 0.3, (pm, dem[pm])


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
            print("ok", name)
