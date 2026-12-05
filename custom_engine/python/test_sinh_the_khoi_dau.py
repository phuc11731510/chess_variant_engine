"""Bộ sinh thế cờ khởi đầu MỚI (8 Tốt + 4 Sergeant): luật xếp khớp bộ kiểm hai nước,
số quân đúng, P/S đối xứng, mẫu ngẫu nhiên, --cap-doi-mau.
Chạy: py -3 test_sinh_the_khoi_dau.py
"""
import math
import random
from collections import Counter

import luat_py as orc
import sinh_the_khoi_dau as g


def test_bang_khop_bo_kiem_hai_nuoc():
    for pm in range(len(g.PAWN_CAU_HINH)):
        a, p = g.tinh_bang(pm)
        al, pl = g.bang_theo_luat(pm)
        assert a == al, (pm, {s: (al.get(s), a.get(s)) for s in set(a) | set(al) if a.get(s) != al.get(s)})
        assert p == pl, (pm, sorted(p ^ pl)[:10])


def test_phan_bo_bo_quan():
    pb = g.phan_bo_bo_quan()
    assert len(pb) == 76 and abs(sum(pb.values()) - 1) < 1e-12
    for bo, p in pb.items():
        assert sum(bo) == 18
        assert bo[g.TYPE_INDEX[g.K_]] == 1
        assert sum(bo[g.TYPE_INDEX[t]] for t in (g.V_, g.Y_, g.C_, g.G_)) == 4
        assert sum(bo[g.TYPE_INDEX[t]] for t in (g.N_, g.R_, g.B_, g.M_, g.Q_)) == 13


def test_the_dung_bo_quan_va_dat_tieu_chi():
    rng = random.Random(5)
    dem_pm = Counter()
    n = 800
    for _ in range(n):
        fen, w, b = g.lay_the(rng)
        bd = g.make_board(w, b)
        dem_pm[w.pawn_mau] += 1
        assert w.pawn_mau == b.pawn_mau
        # Hoàng gia ở hàng 1 (Đen hàng 10)
        assert g.K_ in w.hang1 and g.K_ not in w.hang2 and g.K_ not in w.hang3
        assert g.K_ in b.hang1 and g.K_ not in b.hang2 and g.K_ not in b.hang3
        # 30 quân mỗi bên, 8 Tốt, 4 Sergeant, đúng cấu hình
        for dau, sd in ((1, w), (-1, b)):
            assert sum(1 for x in bd if x * dau > 0) == 30
            assert sum(1 for x in bd if x == dau * g.P_) == 8
            assert sum(1 for x in bd if x == dau * g.S_) == 4
            hang3 = 20 if dau > 0 else 70
            assert {f for f in range(10) if bd[hang3 + f] == dau * g.P_} == \
                   {f for f, ch in enumerate(g.PAWN_CAU_HINH[sd.pawn_mau]) if ch == "P"}
            assert {f for f in range(10) if bd[(10 if dau > 0 else 80) + f] == dau * g.S_} == set(g.SERG_COT)
        # hai bên cùng bộ quân
        cw = Counter(abs(x) for x in bd[:30] if x)
        cb = Counter(abs(x) for x in bd[70:] if x)
        assert cw == cb
        # FEN đọc lại đúng
        assert orc.from_fen(fen) == bd
        assert fen.split()[-3:] == [f"{orc.N_CHECKS}+{orc.N_CHECKS}", "0", "1"]
        # kiểm an toàn hai nước trên một mẫu
        if _ % 10 == 0:
            assert g.kiem_the(w, b), g.mo_ta(w)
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
        assert all(bb[s] == -ba[g.mirror_sq(s)] for s in range(100))
        # P/S của hai bên vẫn đối xứng (cùng cấu hình)
        wa = g.Ben(0, tuple(ba[f] for f in range(10)), tuple(ba[10 + f] for f in range(10)),
                   tuple(ba[20 + f] for f in range(10)))
        ka = g.Ben(0, tuple(-ba[90 + f] for f in range(10)), tuple(-ba[80 + f] for f in range(10)),
                   tuple(-ba[70 + f] for f in range(10)))
        # hai cách xếp trong một cặp là ảnh của nhau nên chỉ cần kiểm một bên của mỗi dòng
        assert g.kiem_the(wa, ka), ("cap doi mau khong an toan", a)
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
    bo = g.dem_bo(*g.BO_CO_DINH, g.V_, g.Y_, g.C_, g.G_, g.Q_)
    n = 3000
    dem = Counter()
    for _ in range(n):
        s = g.lay_ben(bo, rng)
        dem[s.pawn_mau] += 1
        assert g.hop_le_ben(s)
    for pm in range(4):
        assert 0.2 < dem[pm] / n < 0.3, (pm, dem[pm])


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
            print("ok", name)
