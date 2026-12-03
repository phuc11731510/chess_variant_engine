# -*- coding: utf-8 -*-
"""do_cau_tuyet_co_vua.py -- đo "lăn cầu tuyết" trên cờ vua người chơi online, CÙNG phép đo quân với do_cau_tuyet.py, để so.

Dữ liệu: khúc CUỐI của tệp tháng Lichess (database.lichess.org, CC0; nén kiểu pzstd nên giải nén được từ giữa tệp).
Lọc: cả hai Elo >= 2000, không BOT, Termination "Normal" (chiếu hết / xin thua / hoà; bỏ hết giờ, bỏ ván). Lấy 4000 ván MỚI NHẤT của
nhóm rapid + classical (chính) và 4000 ván blitz (để xem trình độ / giờ suy nghĩ làm số đổi bao nhiêu).
Giá trị quân: Tốt 1, Mã 3, Tượng 3, Xe 5, Hậu 9.

Dùng:  python do_cau_tuyet_co_vua.py doc <khúc tệp .zst> <thư mục ra>
       python do_cau_tuyet_co_vua.py do  <thư mục ra> <van.npz của cờ biến thể>
"""
import io
import os
import re
import sys
from multiprocessing import Pool

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import do_cau_tuyet as m   # noqa: E402

SO_VAN = 4000
V_CO_VUA = np.zeros(12)
for _c, _v in (("p", 1.0), ("n", 3.0), ("b", 3.0), ("r", 5.0), ("q", 9.0)):
    V_CO_VUA[m.LETTERS.index(_c)] = _v


def khung(buf):
    """Vị trí các khung nén (pzstd: khung bỏ qua 8 + 4 byte ghi cỡ khung zstd đi sau) tìm được trong khúc tệp."""
    dau = b"\x50\x2a\x4d\x18\x04\x00\x00\x00"
    i = buf.find(dau)
    while i >= 0 and buf[i + 12:i + 16] != b"\x28\xb5\x2f\xfd":
        i = buf.find(dau, i + 1)
    ra = []
    while i >= 0 and i + 12 <= len(buf):
        assert buf[i:i + 8] == dau and buf[i + 12:i + 16] == b"\x28\xb5\x2f\xfd", "đứt chuỗi khung"
        co = int.from_bytes(buf[i + 8:i + 12], "little")
        ra.append((i + 12, co))
        i += 12 + co
    assert i == len(buf), f"chuỗi khung không khớp cuối tệp: {i} / {len(buf)}"
    return ra


def _the(g, ten):
    k = g.find(b"[" + ten + b' "')
    if k < 0:
        return b""
    k += len(ten) + 3
    return g[k:g.find(b'"', k)]


def loc(g):
    """None hoặc (loại, thời điểm) của một ván (bytes PGN, bắt đầu từ ngay sau '[Event ')."""
    su_kien = g[:g.find(b"\n")]
    if b"Rapid" in su_kien or b"Classical" in su_kien:
        loai = "rapid"
    elif b"Blitz" in su_kien and b"UltraBullet" not in su_kien:
        loai = "blitz"
    else:
        return None
    we, be = _the(g, b"WhiteElo"), _the(g, b"BlackElo")
    if not (we.isdigit() and be.isdigit() and int(we) >= 2000 and int(be) >= 2000):
        return None
    if _the(g, b"Termination") != b"Normal" or _the(g, b"WhiteTitle") == b"BOT" or _the(g, b"BlackTitle") == b"BOT":
        return None
    if _the(g, b"Result") not in (b"1-0", b"0-1", b"1/2-1/2"):
        return None
    return loai, _the(g, b"UTCDate") + b" " + _the(g, b"UTCTime")


def phat_lai(args):
    """PGN -> (cnt [T+1, 2, 12], z, lý do, elo trung bình) hoặc None."""
    import chess
    import chess.pgn
    g = chess.pgn.read_game(io.StringIO(args))
    if g is None or g.errors:
        return None
    loai_quan = (chess.PAWN, chess.KNIGHT, chess.ROOK, chess.QUEEN, chess.KING, chess.BISHOP)   # thứ tự p n r q k b
    b = g.board()
    cnt = []

    def dem():
        c = np.zeros((2, 12), np.int8)
        for i, pt in enumerate(loai_quan):
            c[0, i] = chess.popcount(b.pieces_mask(pt, chess.WHITE))
            c[1, i] = chess.popcount(b.pieces_mask(pt, chess.BLACK))
        return c

    cnt.append(dem())
    for mv in g.mainline_moves():
        b.push(mv)
        cnt.append(dem())
    if len(cnt) < 3:
        return None
    z = {"1-0": 1, "0-1": -1, "1/2-1/2": 0}[g.headers["Result"]]
    ly_do = "draw" if z == 0 else ("mate" if b.is_checkmate() else "resign")
    return np.stack(cnt), z, ly_do, (int(g.headers["WhiteElo"]) + int(g.headers["BlackElo"])) / 2


def doc(tep, ra):
    import zstandard
    buf = open(tep, "rb").read()
    ks = khung(buf)
    print(f"{len(ks)} khung nén trong khúc {len(buf) / 1e6:.0f} MB")
    chon = {"rapid": [], "blitz": []}
    tong, du = 0, b""
    d = zstandard.ZstdDecompressor()
    dau_tien = True
    for k, (i, co) in enumerate(ks):
        du += d.stream_reader(io.BytesIO(buf[i:i + co])).read()
        manh = du.split(b"\n[Event ")
        du = manh.pop()
        if dau_tien:
            manh, dau_tien = manh[1:], False            # ván đầu khúc bị cắt giữa chừng
        if k == len(ks) - 1:
            manh.append(du)
        tong += len(manh)
        for g in manh:
            x = loc(g)
            if x:
                chon[x[0]].append((x[1], g))
    print(f"{tong} ván trong khúc; đạt lọc: " + ", ".join(f"{a} {len(b)}" for a, b in chon.items()))
    os.makedirs(ra, exist_ok=True)
    for loai, ds in chon.items():
        ds.sort(key=lambda t: t[0])
        ds = ds[-(SO_VAN + 100):]                       # dư một ít cho ván hỏng / quá ngắn
        with Pool(8) as p:
            kq = p.map(phat_lai, [("[Event " + g.decode("utf-8", "replace")) for _, g in ds], chunksize=20)
        tot = [(t, r) for (t, _), r in zip(ds, kq) if r is not None][-SO_VAN:]
        van = [r for _, r in tot]
        T = np.array([len(v[0]) - 1 for v in van])
        np.savez_compressed(os.path.join(ra, loai + ".npz"), T=T, cnt=np.concatenate([v[0] for v in van]),
                            ck=np.zeros((int((T + 1).sum()), 2), np.int8), q=np.zeros(int(T.sum()), np.float32),
                            z=np.array([v[1] for v in van]), ly_do=np.array([v[2] for v in van]))
        ld, n = np.unique([v[2] for v in van], return_counts=True)
        elo = np.array([v[3] for v in van])
        print(f"{loai}: {len(van)} ván, từ {tot[0][0].decode()} tới {tot[-1][0].decode()} UTC; Elo trung bình hai bên: trung vị "
              f"{np.median(elo):.0f} (tứ phân vị {np.percentile(elo, 25):.0f} - {np.percentile(elo, 75):.0f}); kết thúc "
              f"{dict(zip(ld.tolist(), n.tolist()))}; hỏng/ngắn bỏ {sum(r is None for r in kq)}")


# --------------------------------------------------------------------------------------------------
def tom_tat(du, H, con_du):
    """Mỗi mức dẫn: dẫn trung bình, điểm bên dẫn (thắng + nửa hoà), đổi / dẫn, % nới, % co, % đảo."""
    S = m.do_quan(du, H, con_du)
    ra = []
    for i, (_, _, ten) in enumerate(m.NHOM_QUAN):
        n = S["n"][:, i]
        if n.sum() < 500:
            continue
        diem, sd_diem = m.boot(S["thang"][:, i] + 0.5 * S["hoa"][:, i], n)
        pc, spc = m.boot(S["d"][:, i], S["x"][:, i])
        ra.append(dict(ten=ten, n=int(n.sum()), x=S["x"][:, i].sum() / n.sum(), diem=diem * 100, doi=S["d"][:, i].sum() / n.sum(),
                       pc=pc * 100, spc=spc * 100, noi=S["tang"][:, i].sum() / n.sum() * 100, co=S["co"][:, i].sum() / n.sum() * 100,
                       dao=S["dao"][:, i].sum() / n.sum() * 100))
    return ra


def in_bang(ten, du, H, con_du):
    them = "chỉ thế ván còn đủ H nửa nước" if con_du else "ván hết sớm: lấy thế cuối"
    r = tom_tat(du, H, con_du)
    print(f"\n=== {ten}; H = {H} ({them}) ===")
    print(f"{'mức dẫn':<12}{'số thế':>8}{'dẫn tb':>8}{'điểm dẫn':>10}{'đổi':>8}{'đổi/dẫn':>10}{'±':>6}{'nới':>6}{'co':>6}{'đảo':>6}")
    for a in r:
        print(f"{a['ten']:<12}{a['n']:>8}{a['x']:>8.2f}{a['diem']:>9.1f}%{a['doi']:>+8.2f}{a['pc']:>+9.1f}%{a['spc']:>6.1f}"
              f"{a['noi']:>5.0f}%{a['co']:>5.0f}%{a['dao']:>5.0f}%")
    return r


def cung_diem(r, muc, khoa):
    """Nội suy `khoa` tại mức điểm của bên dẫn (bỏ mức bão hoà 'trên 15')."""
    r = [a for a in r if a["ten"] != "trên 15"]
    xs = [a["diem"] for a in r]
    if not (min(xs) <= muc <= max(xs)):
        return None
    return float(np.interp(muc, xs, [a[khoa] for a in r]))


def phu(ten, du):
    dm, sau = [], []
    for g in range(du.n):
        t = du.yen_quan(g)
        L = du.L[g][t]
        s = np.sign(L[np.abs(L) > 0.75])
        dm.append(int(np.sum(s[1:] != s[:-1])))
    dm = np.array(dm)
    quyet = du.z != 0
    print(f"{ten}: {du.n} ván; Trắng thắng {np.mean(du.z > 0) * 100:.1f}%, Đen {np.mean(du.z < 0) * 100:.1f}%, hoà {np.mean(du.z == 0) * 100:.1f}%; "
          f"dài trung vị {np.median(du.T):.0f} nửa nước (hoà tính cả)")
    print(f"   đổi bên dẫn quân (dẫn trên 0,75, thế yên): trung bình {dm.mean():.2f}; không đổi lần nào {np.mean(dm == 0) * 100:.0f}%, "
          f"từ 3 lần trở lên {np.mean(dm >= 3) * 100:.0f}%; số lần đổi trên 100 nửa nước: {dm.sum() / du.T.sum() * 100:.2f}")


def lan_dau(ten, du, nguong, muc):
    """Từ lần ĐẦU một bên dẫn quân tới ngưỡng (thế yên): sau đó có bị san bằng (khoảng dẫn <= 0 ở một thế yên) không, kết quả ván."""
    san, thang, hoa, con = [], [], [], []
    for g in range(du.n):
        t = du.yen_quan(g)
        L = du.L[g][t]
        k = np.nonzero(np.abs(L) >= nguong - 1e-6)[0]
        if not len(k):
            continue
        s = np.sign(L[k[0]])
        san.append(bool(np.any(s * L[k[0] + 1:] <= 1e-6)))
        thang.append(s * du.z[g] > 0)
        hoa.append(du.z[g] == 0)
        con.append(du.T[g] - t[k[0]])
    p = float(np.mean(san))
    print(f"  {muc}% {ten:<40} ngưỡng {nguong:4.1f}: {len(san):>5} ván | bị san bằng {p * 100:5.1f} ± {(p * (1 - p) / len(san)) ** 0.5 * 100:.1f}% | "
          f"thắng {np.mean(thang) * 100:5.1f}%  hoà {np.mean(hoa) * 100:4.1f}% | còn lại trung vị {np.median(con):.0f} nửa nước")


def do(thu_muc, bien_the):
    nhom = []
    for ten, tep, gia in (("cờ biến thể (mạng 432-436 tự đấu)", bien_the, m.V.copy()),
                          ("cờ vua rapid+classical, Elo >= 2000", os.path.join(thu_muc, "rapid.npz"), V_CO_VUA),
                          ("cờ vua blitz, Elo >= 2000", os.path.join(thu_muc, "blitz.npz"), V_CO_VUA)):
        m.V = gia
        nhom.append((ten, m.Du(tep)))
        nhom[-1][1].gia = gia
    kq = {}
    for ten, du in nhom:
        for H in (20, 40):
            for con_du in (False, True):
                kq[ten, H, con_du] = in_bang(ten, du, H, con_du)
    print("\n=== SO Ở CÙNG MỨC LỢI THẾ (cùng điểm của bên dẫn; nội suy giữa các mức dẫn) ===")
    for H in (20, 40):
        for con_du in (False, True):
            print(f"\n-- H = {H}, " + ("chỉ thế ván còn đủ H" if con_du else "ván hết sớm lấy thế cuối"))
            print(f"{'':<40}{'điểm':>6}{'dẫn tb':>8}{'đổi/dẫn':>10}{'nới':>6}{'co':>6}{'đảo':>6}")
            for muc in (60, 70, 80, 90):
                for ten, _ in nhom:
                    r = kq[ten, H, con_du]
                    v = {k: cung_diem(r, muc, k) for k in ("x", "pc", "noi", "co", "dao")}
                    if v["x"] is None:
                        print(f"{ten:<40}{muc:>5}%   (ngoài khoảng đo được)")
                        continue
                    print(f"{ten:<40}{muc:>5}%{v['x']:>8.2f}{v['pc']:>+9.1f}%{v['noi']:>5.0f}%{v['co']:>5.0f}%{v['dao']:>5.0f}%")
    print("\n=== SO Ở CÙNG PHẦN VÁN (ván cờ vua ngắn bằng khoảng một nửa): cờ biến thể H = 20 / 40 với cờ vua H = 10 / 20; ván hết sớm lấy thế cuối")
    for (ten, du), gia in zip(nhom[1:], (V_CO_VUA, V_CO_VUA)):
        m.V = gia
        kq[ten, 10, False] = tom_tat(du, 10, False)
    for hv, hc in ((20, 10), (40, 20)):
        for muc in (70, 80, 90):
            for i, (ten, _) in enumerate(nhom):
                H = hv if i == 0 else hc
                v = {k: cung_diem(kq[ten, H, False], muc, k) for k in ("x", "pc", "noi", "co", "dao")}
                if v["x"] is not None:
                    print(f"  {muc}% H={H:<3}{ten:<40} dẫn {v['x']:5.2f}  đổi/dẫn {v['pc']:+5.1f}%  nới {v['noi']:.0f}%  co {v['co']:.0f}%  đảo {v['dao']:.0f}%")
    print("\n=== TỪ LẦN ĐẦU một bên đạt mức lợi thế (cùng điểm) tới hết ván")
    nguong = ((3.1, 1.5, 1.7), (4.8, 2.8, 3.2), (8.9, 5.8, 5.8))          # theo bảng nội suy H = 20 ở trên
    for muc, ng in zip((70, 80, 90), nguong):
        for (ten, du), n in zip(nhom, ng):
            lan_dau(ten, du, n, muc)
    print()
    for ten, du in nhom:
        phu(ten, du)
    for ten, du in nhom:
        tg = np.mean([du.cnt[g][0] @ du.gia for g in range(du.n)], axis=0)
        print(f"{ten}: tổng giá trị quân mỗi bên ở thế đầu: Trắng {tg[0]:.1f}, Đen {tg[1]:.1f}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if sys.argv[1] == "doc":
        doc(sys.argv[2], sys.argv[3])
    else:
        do(sys.argv[2], sys.argv[3])
