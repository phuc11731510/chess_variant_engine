# -*- coding: utf-8 -*-
"""fz_thien_tai.py -- phan chay tren DIEN THOAI / MAY BANG (Termux) cua cua so "the thien tai" (fz_thien_tai.sh, menu fz -> b).

May Colab (python/thien_tai.py lay ...) gui MOI VAN co the !! (thien tai) / ! (nuoc hay): mot dong JSON (cac dau hieu: the nao, nuoc nao, G ...) kem tep van .xz
(ma hoa base64). Tep nay luu chung thanh GOI ZIP trong <thu muc>/goi/ (<thu muc> mac dinh Download/FairyZero/thien_tai), dung dinh dang goi ma app FairyZero xem van doc:
  goi/tt_<run>_<offset 10 chu so>.zip   MOT goi moi lan tai (khong bao gio ghi de): <ma van>.xz moi van + `dau_hieu.jsonl` (mot dong JSON moi van: cac the !! / !)
  thong_ke_<run>.json                  tien do cua lan chay (da quet bao nhieu van / the, tim duoc bao nhieu), ghi de moi lan tai
  da_xoa.txt                           MOI DONG MOT MA VAN da bi xoa trong app: van do khong duoc luu lai nua (neu goi con dang tren duong ve)
  .off_<run>                           so byte cua ket_qua.jsonl tren may Colab da nhan (de tai tiep dung cho)
App (xem van) doc cac goi tt_*.zip, mo ca van, danh dau nuoc hay (!!, !) o the tuong ung; co the gom cac goi lai (tt_gop_*.zip) va xoa goi / van.

  python fz_thien_tai.py off <thu muc> <run>           in offset da nhan (0 neu chua co)
  python fz_thien_tai.py nhan <thu muc> <run>          doc dau ra cua `thien_tai.py lay` o stdin, luu goi, in `FZ_TT_NHAN <van> <!!> <!> <offset> <chay|xong>`
                                                       (+ `FZ_TT_DONG <mot dong tien do>` neu co)
  python fz_thien_tai.py tom_tat <thu muc>             mot dong tom tat: so van, !!, !, so goi
  python fz_thien_tai.py kiem_sinh <bo sinh van>       kiem tra + chuan hoa "G3,G5,100:3000:40" (in ra, hoac in loi va thoat 1)
  python fz_thien_tai.py kiem_tieu_chi <dq:ti_prior:ti_nong:dq_nong:ti_nong_hay>   kiem tra + chuan hoa nam tieu chi "0.2:0.25:25%:0.1:75%" -> "0.2:0.25:0.25:0.1:0.75"
"""
import base64
import glob
import json
import os
import sys
import time
import zipfile

DAU_HIEU = "dau_hieu.jsonl"


def chuan_sinh(spec):
    """Kiem tra + chuan hoa bo sinh van (cung luat voi thien_tai.doc_sinh): 'G3,G5,100:3000:40' -> 'G3,G5,100:3000:40'; sai -> ValueError."""
    ra = []
    for t in str(spec).split(","):
        t = t.strip()
        if not t:
            continue
        if t in ("G3", "G5"):
            ra.append(t)
            continue
        p = t.split(":")                     # (dau phay ngan cac bo, nen % thap phan viet bang dau cham: 12.5)
        if len(p) != 3:
            raise ValueError(f"{t!r}: can G3, G5 hoac nong:sau:%")
        try:
            nong, sau, pct = int(p[0]), int(p[1]), float(p[2])
        except ValueError:
            raise ValueError(f"{t!r}: can G3, G5 hoac nong:sau:% (so)")
        if nong < 1 or not 0 <= pct <= 100 or (pct > 0 and sau < nong):
            raise ValueError(f"{t!r}: can nong >= 1, 0 <= % <= 100, sau >= nong khi % > 0")
        ra.append(f"{nong}:{sau if pct > 0 else nong}:{pct:g}")
    if not ra:
        raise ValueError("chua co bo sinh van nao")
    return ",".join(ra)


TC_MAC_DINH = {"dq": 0.2, "ti_prior": 0.25, "ti_nong": 0.25, "dq_nong": 0.1, "ti_nong_hay": 0.75}


def chuan_tieu_chi(spec):
    """Kiem tra + chuan hoa nam tieu chi (cung luat voi thien_tai.doc_tieu_chi / chuan_tieu_chi): '0,15:20%::' -> '0.15:0.2:0.25:0.1:0.75'; sai -> ValueError."""
    ten = ("dq", "ti_prior", "ti_nong", "dq_nong", "ti_nong_hay")
    gioi_han = {"dq": (0.0, 2.0), "ti_prior": (0.0, 1.0), "ti_nong": (0.0, 1.0), "dq_nong": (-2.0, 2.0), "ti_nong_hay": (0.0, 1.0)}
    p = str(spec).replace(" ", "").replace(",", ".").split(":")
    if len(p) > len(ten):
        raise ValueError(f"{spec!r}: can toi da {len(ten)} so {':'.join(ten)}")
    kq = dict(TC_MAC_DINH)
    for k, t in zip(ten, p):
        if t == "":
            continue
        pct = t.endswith("%")
        try:
            v = float(t[:-1] if pct else t)
        except ValueError:
            raise ValueError(f"{k}: {t!r} khong phai so")
        if pct:
            if k not in ("ti_prior", "ti_nong", "ti_nong_hay"):
                raise ValueError(f"{k}: khong dung % (chi ti_prior, ti_nong, ti_nong_hay)")
            v /= 100.0
        lo, hi = gioi_han[k]
        if not lo <= v <= hi or v != v:
            raise ValueError(f"{k} = {t} ngoai khoang [{lo:g}, {hi:g}]")
        kq[k] = round(v, 6)
    if len(p) < 5 or p[4] == "":
        kq["ti_nong_hay"] = max(kq["ti_nong_hay"], kq["ti_nong"])
    elif kq["ti_nong_hay"] < kq["ti_nong"]:
        raise ValueError(f"ti_nong_hay = {kq['ti_nong_hay']:g} phai >= ti_nong = {kq['ti_nong']:g} (dieu kien cua ! phai noi hon cua !!)")
    return ":".join(f"{kq[k]:g}" for k in ten)


def ghi_nguyen_tu(duong, noi_dung, nhi_phan=False):
    os.makedirs(os.path.dirname(duong) or ".", exist_ok=True)
    tam = f"{duong}.tmp{os.getpid()}"
    if nhi_phan:
        with open(tam, "wb") as f:
            f.write(noi_dung)
    else:
        with open(tam, "w", encoding="utf-8", newline="\n") as f:
            f.write(noi_dung)
    os.replace(tam, duong)


def doc_off(thu_muc, run):
    try:
        return int(open(os.path.join(thu_muc, f".off_{run}"), encoding="utf-8").read().strip())
    except (OSError, ValueError):
        return 0


def van_da_xoa(thu_muc):
    """Cac ma van da xoa trong app (da_xoa.txt, moi dong mot ma)."""
    try:
        return {l.strip() for l in open(os.path.join(thu_muc, "da_xoa.txt"), encoding="utf-8") if l.strip()}
    except OSError:
        return set()


def phan_tich(noi_dung):
    """Tach dau ra cua `thien_tai.py lay`: (offset moi, [dong JSON (dict)], {ma van: bytes}, [ma van thieu], tien do, 'chay'|'xong'), hoac None neu chua day du.
    Chi lay doan tu dong FZ_TT_OFF dau tien toi dong FZ_TT_XONG cuoi cung (ssh co the in them banner / canh bao truoc, sau)."""
    dong = noi_dung.splitlines()
    dau = next((i for i, l in enumerate(dong) if l.startswith("FZ_TT_OFF ")), None)
    cuoi = next((i for i in range(len(dong) - 1, -1, -1) if dong[i].startswith("FZ_TT_XONG")), None)
    if dau is None or cuoi is None or cuoi < dau:
        return None
    dong = dong[dau:cuoi + 1]
    try:
        off_moi = int(dong[0].split()[1])
    except (IndexError, ValueError):
        return None
    trang_thai = dong[-1].split()[1] if len(dong[-1].split()) > 1 else "chay"
    cac, vans, thieu, tien_do = [], {}, [], None
    i = 1
    while i < len(dong) - 1:
        l = dong[i]
        if l.startswith("FZ_TT_VAN_THIEU "):
            thieu.append(l.split()[1])
        elif l.startswith("FZ_TT_VAN "):
            t = l.split()
            ma = t[1]
            kich_thuoc = int(t[2]) if len(t) > 2 and t[2].isdigit() else -1
            b64 = []
            i += 1
            while i < len(dong) - 1 and not dong[i].startswith("FZ_TT_VAN_HET"):
                b64.append(dong[i].strip())
                i += 1
            if i >= len(dong) - 1:
                return None                              # khoi van bi cat giua chung: chua day du
            try:
                b = base64.b64decode("".join(b64), validate=True)
            except ValueError:
                return None
            if kich_thuoc >= 0 and len(b) != kich_thuoc:
                return None
            vans[ma] = b
        elif l.startswith("FZ_TT_TIEN_DO "):
            try:
                tien_do = json.loads(l[len("FZ_TT_TIEN_DO "):])
            except ValueError:
                pass
        elif l.startswith("{"):
            try:
                b = json.loads(l)
            except ValueError:
                b = None
            if isinstance(b, dict):
                cac.append(b)
        i += 1
    return off_moi, cac, vans, thieu, tien_do, trang_thai


def nhan(thu_muc, run, noi_dung):
    """Luu ket qua cua mot lan tai thanh MOT goi zip. Tra (so van luu, so !!, so !, offset moi, trang thai, mo ta tien do, so van thieu / da xoa) hoac None
    neu dau ra khong day du (khong doi gi: lan sau tai lai tu offset cu)."""
    r = phan_tich(noi_dung)
    if r is None:
        return None
    off_moi, cac, vans, thieu, tien_do, trang_thai = r
    os.makedirs(thu_muc, exist_ok=True)
    off_cu = doc_off(thu_muc, run)
    xoa = van_da_xoa(thu_muc)
    giu, hai, mot, bo = [], 0, 0, 0
    for b in cac:
        ma = b.get("van")
        dh = [d for d in (b.get("dau_hieu") or []) if isinstance(d, dict) and d.get("nhan") in ("!!", "!")]
        if not ma or not dh or ma in xoa or ma not in vans:
            bo += 1
            continue
        b["dau_hieu"] = dh
        giu.append(b)
        hai += sum(1 for d in dh if d["nhan"] == "!!")
        mot += sum(1 for d in dh if d["nhan"] == "!")
    if giu:
        duong = os.path.join(thu_muc, "goi", f"tt_{run}_{off_cu:010d}.zip")
        os.makedirs(os.path.dirname(duong), exist_ok=True)
        tam = f"{duong}.tmp{os.getpid()}"
        with zipfile.ZipFile(tam, "w", zipfile.ZIP_STORED) as zf:
            for b in giu:
                zf.writestr(f"{b['van']}.xz", vans[b["van"]])
            zf.writestr(DAU_HIEU, "\n".join(json.dumps(b, ensure_ascii=True, separators=(",", ":")) for b in giu) + "\n")
        os.replace(tam, duong)
    if tien_do:
        tien_do["t_nhan"] = int(time.time())
        ghi_nguyen_tu(os.path.join(thu_muc, f"thong_ke_{run}.json"), json.dumps(tien_do, ensure_ascii=True))
    if off_moi != off_cu:
        ghi_nguyen_tu(os.path.join(thu_muc, f".off_{run}"), str(off_moi))
    return len(giu), hai, mot, off_moi, trang_thai, mo_ta(tien_do), bo + len(thieu)


def mo_ta(ti):
    """Mot dong ngan ve tien do cua lan chay (cho cua so Termux)."""
    if not ti:
        return ""
    tk = ti.get("thong_ke") or {}
    tim = tk.get("tim_duoc") or {}
    hai = sum(v for k, v in tim.items() if k.endswith(":!!"))
    mot = sum(v for k, v in tim.items() if k.endswith(":!"))
    quet = sum((tk.get("the_quet") or {}).values())
    van = sum((ti.get("van_quet") or {}).values())
    co = sum((ti.get("van_co_dau_hieu") or {}).values())
    tc = ti.get("tieu_chi")
    if isinstance(tc, dict) and all(isinstance(tc.get(k), (int, float)) for k in ("dq", "ti_prior", "ti_nong", "dq_nong")):
        hay = tc.get("ti_nong_hay")
        hay = f"!: nông < {hay * 100:g}% · " if isinstance(hay, (int, float)) and hay < 1 else ""
        ng = f"ΔQ ≥ {tc['dq']:g} · P ≤ {tc['ti_prior']:g}·P1 · !!: nông < {tc['ti_nong'] * 100:g}% & ΔQ nông ≥ {tc['dq_nong']:g} · {hay}"
    elif isinstance(ti.get("nguong"), (int, float)):      # lan chay cu (truoc 2026-12-09): nguong G (Elo)
        ng = f"G ≥ {ti['nguong']:g} · "
    else:
        ng = ""
    cho = f" · chờ quét {ti['cho_quet']} ván" if ti.get("cho_quet") else ""
    return (f"{ng}đã quét {quet} thế / {van} ván ({co} ván có dấu hiệu) · lần chạy này tìm {hai} !! {mot} !{cho}"
            f" · sinh {'đang chạy' if ti.get('dang_sinh') else 'nghỉ'} ({ti.get('che_do', '')})")


def tom_tat(thu_muc):
    """(so van, so !!, so !, so goi) cua cac goi dang con trong <thu muc>/goi (bo van da xoa, van trung ma chi dem mot lan)."""
    xoa = van_da_xoa(thu_muc)
    thay, hai, mot = set(), 0, 0
    goi = sorted(glob.glob(os.path.join(thu_muc, "goi", "*.zip")))
    for f in goi:
        try:
            with zipfile.ZipFile(f) as zf:
                if DAU_HIEU not in zf.namelist():
                    continue
                for l in zf.read(DAU_HIEU).decode("utf-8", "replace").splitlines():
                    try:
                        b = json.loads(l)
                    except ValueError:
                        continue
                    ma = b.get("van")
                    if not ma or ma in thay or ma in xoa:
                        continue
                    thay.add(ma)
                    for d in b.get("dau_hieu") or []:
                        if d.get("nhan") == "!!":
                            hai += 1
                        elif d.get("nhan") == "!":
                            mot += 1
        except (OSError, zipfile.BadZipFile):
            continue
    return len(thay), hai, mot, len(goi)


def main(a):
    if len(a) == 3 and a[0] == "off":
        print(doc_off(a[1], a[2]))
        return 0
    if len(a) == 3 and a[0] == "nhan":
        r = nhan(a[1], a[2], sys.stdin.read())
        if r is None:
            print("FZ_TT_LOI dau ra khong day du")
            return 1
        print("FZ_TT_NHAN {} {} {} {} {}".format(*r[:5]))
        if r[5]:
            print("FZ_TT_DONG " + r[5])
        if r[6]:
            print(f"FZ_TT_BO {r[6]}")
        return 0
    if len(a) == 2 and a[0] == "kiem_sinh":
        try:
            print(chuan_sinh(a[1].replace(" ", "")))
        except ValueError as e:
            print(e)
            return 1
        return 0
    if len(a) == 2 and a[0] == "kiem_tieu_chi":
        try:
            print(chuan_tieu_chi(a[1]))
        except ValueError as e:
            print(e)
            return 1
        return 0
    if len(a) == 2 and a[0] == "tom_tat":
        van, hai, mot, goi = tom_tat(a[1])
        print(f"{van} ván · {hai} !!  {mot} !  ({goi} gói)")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
