# -*- coding: utf-8 -*-
"""Engine UCI GIA cho test_thien_tai.py: noi dung giao thuc cua uci_nn_engine.cc (uci / isready / setoption / ucinewgame / position / fen /
nneval policy / go nodes N voi `info depth ... nodes` + `info string stat ...` + bestmove). Ket qua phu thuoc so nuoc da di (kich ban):
  so nuoc % 3 == 0 : !!   (a1 = m0; o 200 nut nhieu luot nhat m0; o 8000 nut nhieu luot nhat m2, Q cao hon xa)
  so nuoc % 3 == 1 : !    (a1 = m0; a200 = a8k = m2)
  so nuoc % 3 == 2 : khong gi (a8k = a1 = m0)
Ghi lai tung lenh `go nodes` va `setoption` vao tep $FAKE_LOG (neu co) de test kiem tra."""
import os
import sys

log = open(os.environ["FAKE_LOG"], "a") if os.environ.get("FAKE_LOG") else None


def ghi(s):
    if log:
        log.write(s + "\n")
        log.flush()


def gui(s):
    sys.stdout.write(s + "\n")
    sys.stdout.flush()


pos, tong, dem = "", 0, 0
for dong in sys.stdin:
    dong = dong.strip()
    t = dong.split()
    if not t:
        continue
    c = t[0]
    if c == "uci":
        gui("uciok")
    elif c == "isready":
        gui("readyok")
    elif c == "setoption":
        ghi(dong)
    elif c == "ucinewgame":
        pos, tong = "", 0
        ghi("ucinewgame")
    elif c == "position":
        if dong != pos:
            tong = 0                # the khac: cay moi (giong engine that khi khong phai mo rong)
        else:
            ghi("position-giu-cay")
        pos = dong
    elif c == "fen":
        n = len(pos.split(" moves ")[1].split()) if " moves " in pos else 0
        gui(f"fen {pos.split()[2]}/{n} w - - 0+0 0 {n}")
    elif c == "nneval":
        if os.environ.get("FAKE_KHONG_NNEVAL"):          # engine cu / khong nap duoc mang: khong co backend
            gui("info string failed to load backend: gia lap")
            gui("nneval none")
        else:
            gui("nneval q 0.100 d 0.200 m 30 policy m0 0.55000 m1 0.30000 m2 0.10000 m3 0.05000")
    elif c == "go":
        nut = int(t[2])
        ghi(dong)
        tong += nut + (31 if nut == 200 else 0)         # nhu minibatch 32: vuot vai luot
        n = len(pos.split(" moves ")[1].split()) if " moves " in pos else 0
        kb = n % 3
        sau = tong > 1000
        if kb == 0:
            tb = [("m2", .55, .60), ("m0", .30, .10), ("m1", .10, .20), ("m3", .05, -.30)] if sau else [("m0", .6, .1), ("m1", .25, .2), ("m2", .1, .3), ("m3", .05, -.3)]
        elif kb == 1:
            tb = [("m2", .6, .50), ("m1", .2, .20), ("m0", .15, .10), ("m3", .05, -.30)] if sau else [("m2", .5, .4), ("m0", .3, .1), ("m1", .15, .2), ("m3", .05, -.3)]
        else:
            tb = [("m0", .6, .30), ("m1", .25, .28), ("m2", .1, .1), ("m3", .05, -.3)]
        for i, (m, f, q) in enumerate(tb):
            gui(f"info depth 5 multipv {i + 1} score cp {int(q * 100)} wdl 400 300 300 nodes {tong} nps 5000 time 100 pv {m}")
        for m, f, q in tb:
            gui(f"info string stat {m} N {int(tong * f)} P {f:.4f} Q {q:.3f} Pnet {f:.4f}")
        gui(f"bestmove {tb[0][0]}")
    elif c == "quit":
        break
