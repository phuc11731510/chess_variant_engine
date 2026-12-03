# -*- coding: utf-8 -*-
"""do_s_co_tuong_t4.py -- công thức S (như thu_gia_tri_quan_t4.py) cho CỜ TƯỚNG, chấm bằng mạng px0 (bản lc0 cho cờ tướng của nhóm
Pikafish, https://github.com/official-pikafish/px0; mạng từ pxzero-networks, CC0). Chạy trên máy Colab T4.

Ván: 4000 ván bốc ngẫu nhiên (seed 0) trong bộ ván kỳ thủ chuyên nghiệp của wukong-xiangqi (xqdb, nguồn wxf.ca; 40.711 ván), mọi thế
trước mỗi nước đi.
Cách làm: dựng px0 từ mã nguồn (CPU) để (1) đổi mạng sang ONNX bằng `leela2onnx`, (2) KIỂM TỪNG BIT bộ mã hoá đầu vào viết lại ở đây (theo
src/neural/encoder.cc) so với chính hàm mã hoá của px0; rồi chấm bằng ONNX (GPU, hoặc CPU).
Mô hình: atanh(q) = S = tổng beta_i d_i (d_i = số quân loại i của bên đi trừ của địch; Tốt, Sĩ, Tượng, Mã, Pháo, Xe), bình phương nhỏ
nhất, không hệ số tự do, |q| kẹp 0,999. Sai số: bootstrap theo ván.
Chạy: python3 ~/chay_t4_thu.py do_s_co_tuong_t4.py --can-phut 30 --timeout 2700
Không có T4: trong container Linux có g++ 13 / meson / ninja và pip numpy onnx onnxruntime:  XQ_CPU=1 XQ_GOC=/work python3 ...
(trên CPU chỉ chấm mỗi thế thứ XQ_BUOC_NHO = 4 với mạng nhỏ, XQ_BUOC_MOI = 32 với mạng lớn; sai số tính theo ván).
Thử cục bộ phần đọc ván + mã hoá (không cần GPU): python do_s_co_tuong_t4.py thu <xqdb.zip>"""
import io
import math
import os
import random
import re
import subprocess
import sys
import time
import zipfile

import numpy as np

C = os.environ.get("XQ_GOC", "/content")
CPU = os.environ.get("XQ_CPU") == "1"                          # chạy trên máy không GPU (trong container): ONNX bằng CPU
PX0 ="https://github.com/official-pikafish/px0"
NETS = (("nho (2023-05-30, 23 MB)", "d9472fa45f5b6ebf95bb61769ebbe2c309899c53f12ea6df4b1e15a231352978"),
        ("moi (2025-07-28, 153 MB)", "5dd1a88c05f7d19f92a53c3c74c5b4cbee6e50d16841596382b22a980fe8c87d"))
NET_URL = "https://github.com/official-pikafish/pxzero-networks/releases/download/px0_client/"
VAN_URL = "https://raw.githubusercontent.com/maksimKorzh/wukong-xiangqi/main/xqdb/xqdb/xqdb_masters_40711_UCI_games.pgn.zip"
SO_VAN = 4000
KEP = 0.999
# thứ tự mặt phẳng của px0: Xe, Sĩ, Pháo, Tốt, Mã, Tượng, Tướng
CHU = "racpnbk"
TEN = {"p": "Tốt", "a": "Sĩ", "b": "Tượng", "n": "Mã", "c": "Pháo", "r": "Xe"}
LOAI = ("p", "a", "b", "n", "c", "r")
FEN0 = "rnbakabnr/9/1c5c1/p1p1p1p1p/9/9/P1P1P1P1P/1C5C1/9/RNBAKABNR"          # = ChessBoard::kStartposFen của px0


def ban_dau():
    """90 ô, ô = hàng * 9 + cột, hàng 0 = hàng của Đỏ; dương = Đỏ, âm = Đen; trị tuyệt đối = 1 + chỉ số trong CHU."""
    b = [0] * 90
    for i, dong in enumerate(FEN0.split("/")):
        r, f = 9 - i, 0
        for ch in dong:
            if ch.isdigit():
                f += int(ch)
            else:
                b[r * 9 + f] = (CHU.index(ch.lower()) + 1) * (1 if ch.isupper() else -1)
                f += 1
    return b


def doc_van(duong_dan):
    z = zipfile.ZipFile(duong_dan)
    t = z.read(z.infolist()[0]).decode("utf-8", "replace")
    van = []
    for khoi in t.split("[Event ")[1:]:
        than = khoi.split("]\n\n", 1)[-1] if "]\n\n" in khoi else khoi.rsplit("]", 1)[-1]
        mv = re.findall(r"(?<![A-Za-z0-9])([a-i][0-9][a-i][0-9])(?![A-Za-z0-9])", than)
        if len(mv) >= 10:
            van.append(mv)
    return van


def o(s):
    return int(s[1]) * 9 + ord(s[0]) - 97


def phat_lai(moves):
    """-> danh sách thế [T+1]: (bàn, số nửa nước từ lần ăn quân cuối, số lần lặp trước đó) hoặc None nếu nước không đi được."""
    b = ban_dau()
    r60, lich = 0, [(tuple(b), 0, 0)]
    for k, m in enumerate(moves):
        a, z = o(m[:2]), o(m[2:])
        ben = 1 if k % 2 == 0 else -1
        if b[a] * ben <= 0 or b[z] * ben > 0:
            return None
        an = b[z] != 0
        b[z], b[a] = b[a], 0
        r60 = 0 if an else r60 + 1
        khoa = tuple(b)
        lap = 0
        if r60 >= 4:
            for i in range(len(lich) - 4, -1, -2):             # lich[i]: cùng bên đi với thế mới (thế mới sẽ ở chỉ số len(lich))
                if (len(lich) - i) % 2:
                    continue
                if lich[i][0] == khoa:
                    lap = 1 + lich[i][2]
                    break
                if lich[i][1] < 2:
                    break
        lich.append((khoa, r60, lap))
    return lich


def _mat_na(ban, den):
    """[15, 10, 9]: 7 quân ta, 7 quân địch, (mặt lặp thế để trống) -- nhìn từ bên `den` (True: Đen, lật hàng)."""
    x = np.zeros((15, 10, 9), np.float32)
    a = np.array(ban, np.int8).reshape(10, 9)
    if den:
        a = -a[::-1, :]
    for k in range(7):
        x[k] = a == k + 1
        x[7 + k] = a == -(k + 1)
    return x


def _lat_ngang(x):
    """Phép lật của px0 (ChooseTransform): True nếu thế (nhìn từ bên đi, mặt nạ [15,10,9]) phải lật trái-phải."""
    trai, phai, e = slice(0, 4), slice(5, 9), 4
    vua_ta, vua_dich = x[6], x[13]
    if vua_ta[:, phai].any():
        return True
    if not vua_ta[:, e].any():
        return False
    if vua_dich[:, phai].any():
        return True
    if not vua_dich[:, e].any():
        return False

    def thu(m):
        c = int(m[:, trai].sum()) - int(m[:, phai].sum())
        if c:
            return 1 if c > 0 else -1
        c = 0
        for r, f in zip(*np.nonzero(m)):
            if f > e:
                c -= r * 9 + (8 - f)
            elif f < e:
                c += r * 9 + f
        return int(c > 0) - int(c < 0)

    for loai in (1, 5, 3, 4, 2, 0):                            # Sĩ, Tượng, Tốt, Mã, Pháo, Xe
        for goc in (0, 7):
            cur = thu(x[goc + loai])
            if cur > 0:
                return False
            if cur < 0:
                return True
    return False


def ma_hoa(lich, ts, dinh_dang):
    """Đầu vào px0 [len(ts), 124, 10, 9] cho các thế t trong ts. dinh_dang: số InputFormat của mạng (proto)."""
    chinh_tac = dinh_dang >= 3
    hectoply = dinh_dang >= 4
    v2 = dinh_dang in (5, 133)
    kho = {}

    def mn(i, den):
        if (i, den) not in kho:
            kho[i, den] = _mat_na(lich[i][0], den)
        return kho[i, den]

    X = np.zeros((len(ts), 124, 10, 9), np.float32)
    for n, t in enumerate(ts):
        den = t % 2 == 1
        i, h = 0, t
        while i < 8:
            if h < 0:                                          # trước thế đầu (thế xuất phát chuẩn, fill "fen_only"): dừng
                break
            lap = lich[h][2]
            if v2 and lap == 0 and i > 0:
                if lich[h][1] == 0:
                    break
                h -= 1
                continue
            X[n, i * 15:i * 15 + 14] = mn(h, den)[:14]
            if lap >= 1:
                X[n, i * 15 + 14] = 1.0
            if chinh_tac and lich[h][1] == 0:
                break
            i += 1
            h -= 1
        r60 = lich[t][1]
        if not chinh_tac and den:
            X[n, 120] = 1.0
        X[n, 121] = r60 / 120.0 if hectoply else r60
        if dinh_dang in (132, 133) and den:
            X[n, 122] = 1.0
        X[n, 123] = 1.0
        if chinh_tac and _lat_ngang(mn(t, den)):
            X[n, :121] = X[n, :121, :, ::-1]
    return X


def dem(lich, T):
    """[T, 6]: số quân (bên đi - địch) theo LOAI ở các thế trước mỗi nước."""
    D = np.zeros((T, 6), np.int8)
    for t in range(T):
        a = np.array(lich[t][0])
        ben = 1 if t % 2 == 0 else -1
        for j, c in enumerate(LOAI):
            k = CHU.index(c) + 1
            D[t, j] = (a == k * ben).sum() - (a == -k * ben).sum()
    return D


def chon_van(duong_dan):
    van = doc_van(duong_dan)
    rng = random.Random(0)
    thu_tu = list(range(len(van)))
    rng.shuffle(thu_tu)
    ra, hong = [], 0
    for i in thu_tu:
        lich = phat_lai(van[i])
        if lich is None:
            hong += 1
            continue
        ra.append((van[i], lich))
        if len(ra) == SO_VAN:
            break
    print(f"{len(van)} ván trong bộ; lấy ngẫu nhiên {len(ra)} (bỏ {hong} ván có nước không đi được); "
          f"{sum(len(m) for m, _ in ra)} thế", flush=True)
    return ra


# --------------------------------------------------------------------------------------------------
def khop(ten, wdl, D, T):
    q = wdl[:, 0] - wdl[:, 2]
    n_van = len(T)
    dau = np.concatenate([[0], np.cumsum(T)])
    rng = np.random.RandomState(0)
    W = rng.multinomial(n_van, np.full(n_van, 1.0 / n_van), size=1000).astype(np.float64)
    print(f"\n############ mạng {ten}: {len(q)} thế; q tb {q.mean():+.3f}, |q| tb {np.abs(q).mean():.3f}; hoà theo mạng tb "
          f"{wdl[:, 1].mean() * 100:.1f}%")
    for kep in (KEP, 0.99):
        y = np.arctanh(np.clip(q, -kep, kep))
        G = np.stack([D[a:b].T @ D[a:b] for a, b in zip(dau[:-1], dau[1:])])
        h = np.stack([D[a:b].T @ y[a:b] for a, b in zip(dau[:-1], dau[1:])])
        beta = np.linalg.solve(G.sum(0), h.sum(0))
        r = y - D @ beta
        r2 = 1 - r @ r / ((y - y.mean()) @ (y - y.mean()))
        bs = np.linalg.solve(np.tensordot(W, G, 1), (W @ h)[..., None])[..., 0]
        so_quan = np.array([5, 2, 2, 2, 2, 2])
        tong = float(so_quan @ beta)
        tbs = bs @ so_quan
        print(f"\n=== kẹp |q| <= {kep} (bị kẹp {np.mean(np.abs(q) > kep) * 100:.2f}%); R^2 = {r2:.4f}")
        for j, c in enumerate(LOAI):
            print(f"  {TEN[c]:<6} beta {beta[j]:7.4f} ± {bs[:, j].std():.4f}   quy ra Tốt {beta[j] / beta[0]:6.2f} ± {(bs[:, j] / bs[:, 0]).std():.2f}"
                  f"   % tổng quân {beta[j] / tong * 100:5.2f}%")
        print(f"  tổng quân một bên ở thế đầu: {tong:.4f} trên thang atanh = {tong / beta[0]:.2f} Tốt;  S = 2 Tốt = {2 * beta[0]:.4f} = "
              f"{2 * beta[0] / tong * 100:.2f}% tổng -> {(1 + math.tanh(2 * beta[0])) * 50:.1f}%")
        print("  S/tổng | S (Tốt) | công thức (1 + tanh S)/2")
        for tl in (0.01, 2 / 92.0, 0.03, 0.05, 2 / 27.33, 0.10, 0.15, 0.20):
            v = (1 + np.tanh(tl * tbs)) * 50
            print(f"  {tl * 100:5.1f}% | {tl * tong / beta[0]:7.2f} | {(1 + math.tanh(tl * tong)) * 50:5.1f}% ± {v.std():.1f}")


def main():
    T0 = time.time()

    def log(*a):
        print(f"[{time.time() - T0:6.0f}s]", *a, flush=True)

    def sh(cmd, timeout):
        p = subprocess.run(["bash", "-c", cmd], capture_output=True, text=True, errors="replace", timeout=timeout)
        return p.returncode, p.stdout + p.stderr

    log("may:", sh("nvidia-smi --query-gpu=name --format=csv,noheader; nproc", 60)[1].replace("\n", " "))
    rc, ra = sh(f"cd {C} && ([ -s xqdb.zip ] || curl -sfL --retry 5 -o xqdb.zip '{VAN_URL}') && ls -l xqdb.zip", 300)
    assert rc == 0, ra[-500:]
    van = chon_van(f"{C}/xqdb.zip")
    log("đã đọc ván")

    if not CPU:
        rc, ra = sh("pip install -q meson ninja onnx onnxruntime-gpu 2>&1 | tail -3", 600)
        log("pip:", rc, ra[-300:])
    rc, ra = sh(f"cd {C} && ([ -x px0/build/release/lc0 ] || [ -x px0/build/release/px0 ] || (rm -rf px0 && git clone -q --depth 1 {PX0}.git px0)) "
                "&& cd px0 && git log -1 --format=%h && "
                "timeout 1200 ./build.sh release -Dblas=true -Donnx=false -Donnx_libdir=/usr/lib -Donnx_include=/usr/include -Dgtest=false "
                "> build.log 2>&1; echo rc=$?; "
                "tail -5 build.log; ls -l build/release/ | head -20", 1300)
    log("build px0:", ra[-1500:])
    bins = [f"{C}/px0/build/release/{n}" for n in ("px0", "lc0") if os.path.exists(f"{C}/px0/build/release/{n}")]
    assert bins, "không dựng được px0"
    exe = bins[0]

    if not CPU:
        import torch                                          # noqa: F401 -- nạp thư viện CUDA đi kèm trước onnxruntime
    import onnxruntime as ort
    if not CPU and hasattr(ort, "preload_dlls"):
        ort.preload_dlls()
    log("onnxruntime", ort.__version__, ort.get_available_providers())

    T = np.array([len(m) for m, _ in van])
    D = np.concatenate([dem(lich, len(m)) for m, lich in van]).astype(np.float64)
    log("đã đếm quân")
    kiem_ma_hoa(van, sh, log)
    chon = os.environ.get("XQ_MANG", "")                       # "nho" / "moi": chỉ chạy mạng đó
    for ten, ma in NETS:
        if chon and not ten.startswith(chon):
            continue
        try:
            mot_mang(ten, ma, van, D, T, exe, ort, sh, log)
        except Exception as e:                                # noqa: BLE001 -- một mạng lỗi thì vẫn chạy mạng kia
            import traceback
            log("mạng", ten, "LỖI:", repr(e)[:800])
            print(traceback.format_exc()[-1500:], flush=True)
    log("xong")


# Kiểm bộ mã hoá TỪNG BIT: biên dịch một chương trình nhỏ gọi chính EncodePositionForNN của px0 rồi so mọi mặt phẳng. (Không so
# bằng điểm của px0 vì bộ chạy CPU của px0 bản này bị sập khi tính mạng cờ tướng.)
DUMP_CC = r"""
#include <cinttypes>
#include <cstdio>
#include <iostream>
#include <sstream>
#include <string>
#include "chess/position.h"
#include "neural/encoder.h"
int main() {
  using namespace lczero;
  InitializeMagicBitboards();
  std::string line;
  while (std::getline(std::cin, line)) {
    std::istringstream in(line);
    PositionHistory h;
    h.Reset(ChessBoard::kStartposBoard, 0, 0);
    std::string m;
    if (line.rfind("R", 0) == 0) {  // ca van: dem nuoc khong an quan va so lan lap cua TUNG the, dung cach cua px0
      in >> m;
      printf("%d %d\n", h.Last().GetRule50Ply(), h.Last().GetRepetitions());
      while (in >> m) {
        h.Append(h.Last().GetBoard().ParseMove(m));
        printf("%d %d\n", h.Last().GetRule50Ply(), h.Last().GetRepetitions());
      }
      printf("het\n");
      continue;
    }
    while (in >> m) h.Append(h.Last().GetBoard().ParseMove(m));
    int transform = 0;
    auto planes = EncodePositionForNN(pblczero::NetworkFormat::INPUT_CLASSICAL_112_PLANE, h, 8, FillEmptyHistory::FEN_ONLY, &transform);
    for (const auto& p : planes)
      printf("%" PRIx64 " %" PRIx64 " %.9g\n", static_cast<uint64_t>(p.mask >> 64), static_cast<uint64_t>(p.mask), p.value);
    printf("het\n");
  }
}
"""
DICH = ("cd {C}/px0/build/release && A=$(find subprojects/abseil-cpp* -name '*.a' | tr '\n' ' '); g++ -std=c++20 -O2 -flto=auto "
        "-march=native -DNDEBUG -DHAS_FLOAT16 -Ilc0.p -I. -I../.. -I../../src $(for d in ../../subprojects/abseil-cpp* "
        "../../subprojects/eigen*; do [ -d $d ] && printf ' -isystem%s' $d; done) {C}/dump.cc lc0.p/src_chess_board.cc.o "
        "lc0.p/src_chess_position.cc.o lc0.p/src_neural_encoder.cc.o lc0.p/src_utils_*.o -Wl,--start-group $A -Wl,--end-group "
        "-lz -lpthread -ldl -o {C}/dump 2>&1 | tail -8")


def dem_theo_px0(van, log):
    """Thay bộ đếm nước không ăn quân và số lần lặp (tính trong phat_lai) bằng số của chính px0: px0 không đếm một số nước chiếu
    liên tiếp, nên hai số này lệch ở một ít thế."""
    vao = "".join("R " + " ".join(mv) + chr(10) for mv, _ in van)
    p = subprocess.run([f"{C}/dump"], input=vao, capture_output=True, text=True, timeout=900)
    assert p.returncode == 0, ("chương trình đối chiếu lỗi", p.returncode, p.stderr[-500:])
    khoi = p.stdout.split("het" + chr(10))[:-1]
    assert len(khoi) == len(van), (len(khoi), len(van))
    doi = 0
    for (mv, lich), k in zip(van, khoi):
        so = [tuple(map(int, d.split())) for d in k.split(chr(10)) if d]
        assert len(so) == len(lich) == len(mv) + 1, (len(so), len(lich))
        for t, (r60, lap) in enumerate(so):
            doi += (lich[t][1], lich[t][2]) != (r60, lap)
            lich[t] = (lich[t][0], r60, lap)
    log(f"bộ đếm / lặp thế lấy theo px0: {doi} thế khác cách đếm đơn giản")


def kiem_ma_hoa(van, sh, log, so_the=4000):
    open(f"{C}/dump.cc", "w").write(DUMP_CC)
    rc, ra = sh(DICH.replace("{C}", C), 600)
    assert os.path.exists(f"{C}/dump"), "không biên dịch được chương trình đối chiếu: " + ra[-1200:]
    dem_theo_px0(van, log)
    rng = random.Random(1)
    lap = [(g, t) for g, (mv, lich) in enumerate(van) for t in range(len(mv)) if lich[t][2]]
    mau = [(0, 0), (1, 1)] + rng.sample(lap, min(so_the // 4, len(lap)))
    mau += [(g, rng.randrange(len(van[g][0]))) for g in (rng.randrange(len(van)) for _ in range(so_the - len(mau)))]
    vao = "".join(" ".join(van[g][0][:t]) + "\n" for g, t in mau)
    p = subprocess.run([f"{C}/dump"], input=vao, capture_output=True, text=True, timeout=900)
    assert p.returncode == 0, ("chương trình đối chiếu lỗi", p.returncode, p.stderr[-500:])
    khoi = p.stdout.split("het\n")[:-1]
    assert len(khoi) == len(mau), (len(khoi), len(mau))
    sai = []
    for (g, t), k in zip(mau, khoi):
        px = np.zeros((124, 90), np.float32)
        for i, dong in enumerate(k.split("\n")[:124]):
            cao, thap, v = dong.split()
            mat = (int(cao, 16) << 64) | int(thap, 16)
            px[i] = [float(v) if (mat >> j) & 1 else 0.0 for j in range(90)]
        ta = ma_hoa(van[g][1], [t], 1)[0].reshape(124, 90)
        khac = np.nonzero(np.abs(ta - px).max(1) > 1e-6)[0]
        if len(khac):
            sai.append((g, t, khac[:6].tolist(), van[g][1][t][1], van[g][1][t][2]))
    log(f"KIỂM mã hoá TỪNG BIT với px0: {len(mau)} thế ({sum(1 for g, t in mau if van[g][1][t][2])} thế có lặp, "
        f"{sum(t % 2 for _, t in mau)} thế Đen đi): {len(sai)} thế khác")
    for s_ in sai[:6]:
        log("   khác ở ván %d nửa nước %d, mặt phẳng %s, đếm không ăn quân %d, lặp %d" % s_)
    tep = {(g, t) for g, t, *_ in sai}
    assert len(tep) <= 0.002 * len(mau), "mã hoá đầu vào KHÔNG khớp px0"


def mot_mang(ten, ma, van, D, T, exe, ort, sh, log):
    pb = f"{C}/{ma[:8]}.pb.gz"
    rc, ra = sh(f"([ -s {pb} ] || curl -sfL --retry 5 -o {pb} '{NET_URL}{ma}') && ls -l {pb} && sha256sum {pb}", 900)
    log("tải mạng:", ra.strip()[-200:])
    rc, ra = sh(f"{exe} describenet -w {pb} 2>&1", 300)
    print(ra[-2200:], flush=True)
    rc, ra2 = sh(f"{exe} leela2onnx --input={pb} --output={pb}.onnx 2>&1 | tail -12", 900)
    print(ra2[-900:], flush=True)
    m = re.search(r"Input:\s*(INPUT_\w+)", ra)
    BANG = {"INPUT_CLASSICAL_112_PLANE": 1, "INPUT_112_WITH_CASTLING_PLANE": 2, "INPUT_112_WITH_CANONICALIZATION": 3,
            "INPUT_112_WITH_CANONICALIZATION_HECTOPLIES": 4, "INPUT_112_WITH_CANONICALIZATION_HECTOPLIES_ARMAGEDDON": 132,
            "INPUT_112_WITH_CANONICALIZATION_V2": 5, "INPUT_112_WITH_CANONICALIZATION_V2_ARMAGEDDON": 133}
    assert m and m[1] in BANG, "không rõ định dạng đầu vào"
    dd = BANG[m[1]]
    import onnx
    om = onnx.load(f"{pb}.onnx")
    log("tham số (initializer):", sum(int(np.prod(i.dims)) for i in om.graph.initializer), "| định dạng", m[1])
    del om
    s = ort.InferenceSession(f"{pb}.onnx", providers=["CPUExecutionProvider"] if CPU else ["CUDAExecutionProvider", "CPUExecutionProvider"])
    log("providers:", s.get_providers(), "vào:", [(i.name, i.shape) for i in s.get_inputs()], "ra:", [o_.name for o_ in s.get_outputs()])
    assert CPU or s.get_providers()[0] == "CUDAExecutionProvider", "không chạy được trên GPU"
    ten_vao = s.get_inputs()[0].name
    ten_wdl = next(o_.name for o_ in s.get_outputs() if "wdl" in o_.name or "value" in o_.name)

    def cham(X):
        w = s.run([ten_wdl], {ten_vao: X})[0]
        assert w.shape[1] == 3 and np.allclose(w.sum(1), 1, atol=2e-2), ("đầu giá trị không phải wdl", w[:2])
        return w

    assert dd == 1, "mạng dùng định dạng đầu vào khác bộ đã kiểm từng bit (INPUT_CLASSICAL_112_PLANE)"
    # thử hợp lý cả đường ONNX: thế đầu, rồi thế đầu bỏ một Xe của bên đi (Đỏ) / của bên kia
    thu_ = []
    for bo in (None, 0, 81):
        b = ban_dau()
        if bo is not None:
            b[bo] = 0
        w = cham(ma_hoa([(tuple(b), 0, 0)], [0], dd))[0]
        thu_.append(f"{('thế đầu', 'Đỏ mất một Xe', 'Đen mất một Xe')[0 if bo is None else 1 if bo == 0 else 2]}: "
                    f"thắng {w[0] * 100:.1f}% hoà {w[1] * 100:.1f}% thua {w[2] * 100:.1f}%")
    log("thử ONNX | " + " | ".join(thu_))
    buoc = int(os.environ.get("XQ_BUOC_MOI", "32") if ten.startswith("moi") else os.environ.get("XQ_BUOC_NHO", "4")) if CPU else 1
    t1 = time.time()
    Q, du, so, chi, so_the, dau = [], [], 0, [], [], 0
    for k, (mv, lich) in enumerate(van):
        ts = range(k % buoc, len(mv), buoc)
        du.append(ma_hoa(lich, ts, dd)); so += len(du[-1])
        chi.extend(dau + t for t in ts); so_the.append(len(du[-1])); dau += len(mv)
        if so >= 1024 or k == len(van) - 1:
            x = np.concatenate(du)
            for a in range(0, len(x), 256):
                Q.append(cham(x[a:a + 256]))
            du, so = [], 0
        if (k + 1) % 400 == 0:
            log(f"{k + 1} ván ({time.time() - t1:.0f} s)")
    wdl = np.concatenate(Q).astype(np.float64)
    np.savez_compressed(f"{C}/wdl_{ma[:8]}.npz", wdl=wdl, D=D[chi], T=np.array(so_the))
    khop(ten + (f", mỗi thế thứ {buoc}" if buoc > 1 else ""), wdl, D[chi], np.array(so_the))


def thu(duong_dan):
    van = chon_van(duong_dan)
    mv, lich = van[0]
    X = ma_hoa(lich, range(len(mv)), 1)
    print("X", X.shape, "quân mặt phẳng thế 0:", X[0, :14].sum((1, 2)).astype(int).tolist(), "| aux", X[1, 120:124, 0, 0].tolist())
    X4 = ma_hoa(lich, range(len(mv)), 4)
    print("chính tắc: số thế bị lật", int(sum(_lat_ngang(_mat_na(lich[t][0], t % 2 == 1)) for t in range(len(mv)))), "/", len(mv), X4.shape)
    D = dem(lich, len(mv))
    print("đếm quân thế 0:", D[0].tolist(), "| thế cuối:", D[-1].tolist())
    L = [len(m) for m, _ in van]
    print("độ dài ván: trung vị", int(np.median(L)), "tổng", sum(L), "| thế có lặp:", sum(1 for _, l in van for t in l if t[2]),
          "| r60 lớn nhất:", max(t[1] for _, l in van for t in l))


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "thu":
        sys.stdout.reconfigure(encoding="utf-8")
        thu(sys.argv[2])
    else:
        main()
