"""Bộ sinh thế cờ khởi đầu ngẫu nhiên, bản "quân thêm luôn là Mã" (luật 2026-12-05).

Cùng luật với `sinh_the_khoi_dau.py` (8 Tốt + 4 Sergeant, 4 cấu hình Tốt, 1 cấu hình
Sergeant, 4 quân nhảy bốc từ 8, hai bên cùng bộ quân), chỉ khác ĐÚNG một chỗ: quân
thêm +1 của bản kia (bốc đều Hậu/Tượng/Xe/Centaur) ở đây luôn là **Mã**. Vì vậy mỗi
bên luôn có đúng 3 Mã:

    18 quân khác Tốt/Sergeant = Hoàng gia, 3 Mã, 3 Xe, Hậu, 3 Tượng, 3 Centaur
                                (14 quân cố định) + 4 quân nhảy.
    Tổng: 8 Tốt + 4 Sergeant + 18 = 30 quân.

Bản gốc `sinh_the_khoi_dau.py` (quân thêm bốc ngẫu nhiên) vẫn giữ nguyên; bản cũ
10 Tốt + 5 Sergeant ở `sinh_the_khoi_dau_cu.py`.

Cách lấy mẫu dùng lại đúng bộ đếm quy hoạch động theo cột của bản gốc: bảng an toàn
chỉ phụ thuộc loại quân và vị trí, không phụ thuộc số lượng, nên 3 Mã không sinh thêm
ràng buộc. Bộ quân ở đây chỉ có 19 tổ hợp quân nhảy khác nhau (thay vì 76), nên cùng
một số dòng thì dựng ít bảng hơn và nhanh hơn bản gốc.

Cách dùng:
    python sinh_the_khoi_dau_ma.py --n 20000 --seed 1 --out book.txt
    python sinh_the_khoi_dau_ma.py --n 6000 --cap-doi-mau --out book.txt
    python sinh_the_khoi_dau_ma.py --thong-ke
    python sinh_the_khoi_dau_ma.py --kiem-lai-bang
"""
import argparse
import itertools
import random
import sys
from collections import Counter

import sinh_the_khoi_dau as g

# 14 quân cố định: bản gốc 13 quân + thêm 1 Mã (chỗ của quân thêm ngẫu nhiên).
BO_CO_DINH = (g.K_, g.N_, g.N_, g.N_, g.R_, g.R_, g.R_, g.Q_, g.B_, g.B_, g.B_, g.M_, g.M_, g.M_)
NHAY = g.NHAY


def lay_bo_quan(rng=random):
    """Bộ quân của một bên: 14 quân cố định (3 Mã) + 4 quân bốc từ 8 quân nhảy."""
    giu = [NHAY[i] for i in rng.sample(range(8), 4)]
    return g.dem_bo(*BO_CO_DINH, *giu)


def phan_bo_bo_quan():
    """{bộ quân: xác suất} chính xác của `lay_bo_quan` (70 tổ hợp quân nhảy, 19 bộ khác nhau)."""
    kq = Counter()
    for giu in itertools.combinations(range(8), 4):
        kq[g.dem_bo(*BO_CO_DINH, *(NHAY[i] for i in giu))] += 1
    tong = sum(kq.values())
    return {bo: n / tong for bo, n in kq.items()}


def lay_the(rng=random):
    """(FEN, Trắng, Đen): hai bên xếp độc lập, cùng bộ quân và cùng cấu hình Tốt/Sergeant."""
    return g.lay_the(rng, lay_bo_quan)


def sinh_dong(n, rng=random, cap_doi_mau=False):
    """n dòng FEN. cap_doi_mau: n/2 cặp liền nhau, thế (A,B) rồi thế đổi màu (B,A)."""
    return g.sinh_dong(n, rng, cap_doi_mau, lay_bo_quan)


def thong_ke():
    pb = phan_bo_bo_quan()
    print(f"{len(pb)} bộ quân khác nhau; mỗi bên 18 quân khác Tốt/Sergeant, luôn có 3 Mã")
    bo = next(iter(pb))
    for pm in range(len(g.PAWN_CAU_HINH)):
        print(f"  {g.PAWN_CAU_HINH[pm]}: {g._Dem(bo, pm).tong:,} cách xếp (một bộ quân mẫu, một bên)")


def kiem_lai_bang():
    """Tính lại bảng an toàn bằng bộ kiểm hai nước và so với luật (dùng chung bảng của bản gốc)."""
    for pm in range(len(g.PAWN_CAU_HINH)):
        a, p = g.tinh_bang(pm)
        al, pl = g.bang_theo_luat(pm)
        ok = a == al and p == pl
        print(f"{g.PAWN_CAU_HINH[pm]}: luật {'KHỚP' if ok else 'LỆCH'} với bộ kiểm hai nước ({len(p)} cặp vi phạm)")
        if not ok:
            for s in sorted(set(al) | set(a)):
                if al.get(s) != a.get(s):
                    print(f"  ô {s}: luật {''.join(g.LETTER[t] for t in al.get(s, ()))} / kiểm {''.join(g.LETTER[t] for t in a.get(s, ()))}")
            print("  cặp lệch:", sorted(p ^ pl)[:20])
            return 1
    return 0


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
        return kiem_lai_bang()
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
