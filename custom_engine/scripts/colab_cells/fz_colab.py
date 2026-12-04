"""fz_colab.py -- Colab CLI "an toan" cho menu fz (chay tren DIEN THOAI).

Chay nhu `colab` (cung doi so), nhung sua ba loi cua Colab CLI 0.7.x ma menu va vong lap v gap:

1. LAM MOI TOKEN BAO LOI "invalid_scope" (2026-10-26, do tren hai tai khoan bi doi dang nhap lai):
   token.json ghi 6 scope CLI da xin, nhung mot so tai khoan chi duoc Google cap 3 scope (openid, email,
   profile -- khong co cloud-platform / colaboratory / drive.file). Khi access token het han (moi gio),
   CLI xin lam moi KEM danh sach 6 scope -> Google tra 400 invalid_scope -> CLI coi la token hong va doi
   dang nhap lai, du refresh_token van con hieu luc. Lam moi KHONG gui scope thi Google tra access token
   dung voi nhung gi da cap, va API Colab (tun/m/...) chap nhan token do (do 2026-10-26: HTTP 200).
   Tep nay doi cach CLI nap token: bo danh sach scope khi lam moi.
2. CLI HOI MA DANG NHAP (input()) NGAY TRONG LENH CHAY NEN -> cua so "dung hinh": dau ra cua lenh bi menu
   bat (out=$(colab new ...)) nen khong thay loi nhac, ma lenh cho ban go ma. Voi FZ_KHONG_HOI=1 (vong
   lap v, cac lenh chay nen) CLI KHONG hoi: in "FZ_CAN_DANG_NHAP" ra stderr va thoat ma 75.
3. SSH BI TU CHOI HTTP 403 tren moi may Colab moi xin (tu 2026-12-02 tren the gioi, 2026-12-04 00:41 o day;
   vong lap dung o o 02, cu 10 lan thi tra may roi xin may khac): runtime moi tu choi WebSocket /colab/ssh
   co header Origin, ma thu vien websocket-client tu gui. Khong gui Origin thi noi duoc (do tren 3 may that).
   Loi thuong nguon: github.com/googlecolab/google-colab-cli/issues/320. Chi dung den duong /colab/ssh.
   `fz_giu_may.py proxy` / `chay` goi va() nen moi lan ssh moi tu nhan ban va, khong can mo lai cua so.

  python ~/fz_colab.py <lenh colab ...>   # nhu `colab <lenh ...>`
  python ~/fz_colab.py --ai               # DOC EMAIL cua tai khoan Google dang dung token nay (userinfo), ghi
                                          # <HOME>/.config/colab-cli/fz_email.txt, in FZ_EMAIL=<email>
  python ~/fz_colab.py --token            # kiem tra / lam moi token.json (luu nguyen tu), in FZ_TOKEN=...
      0 = ok (con han hoac da lam moi), 2 = phai dang nhap lai (khong co tep / refresh_token bi tu choi),
      3 = loi mang (thu lai sau, KHONG can dang nhap lai)
Tep: <HOME>/.config/colab-cli/token.json, token.json.bak (ban tot gan nhat, dung khi token.json bi hong).
HOME la cua tai khoan (menu dat HOME rieng cho moi tai khoan).
"""
import datetime
import json
import os
import shutil
import sys
import time

MA_CAN_DANG_NHAP = 75
CON_LAI_TOI_THIEU = 600    # token con it hon nhieu giay -> lam moi truoc (de lenh sau khoi tu lam moi)


def va_ssh_origin():
    """WebSocket toi /colab/ssh: khong gui header Origin (xem muc 3 o dau tep). Goi lai nhieu lan chi va mot lan."""
    import websocket
    goc = websocket.WebSocket.connect
    if getattr(goc, "fz_va", False):
        return

    def noi(self, url, **kw):
        if "/colab/ssh" in url:
            kw.setdefault("suppress_origin", True)
        return goc(self, url, **kw)

    noi.fz_va = True
    websocket.WebSocket.connect = noi


def va(khong_hoi):
    """Vao Colab CLI (trong tien trinh nay): bo scope khi lam moi token; khong gui Origin tren duong ssh;
    khong_hoi -> khong bao gio hoi ma."""
    va_ssh_origin()
    from colab_cli import auth
    goc = auth.Credentials.from_authorized_user_file

    def tu_tep(path, scopes=None):
        c = goc(path, None)
        c._scopes = None          # lam moi khong gui scope (xem dau tep)
        return c

    auth.Credentials.from_authorized_user_file = staticmethod(tu_tep)
    if khong_hoi:
        def khong_hoi_(*_a, **_k):
            sys.stderr.write("FZ_CAN_DANG_NHAP\n")
            raise SystemExit(MA_CAN_DANG_NHAP)
        auth._run_remote_flow = khong_hoi_


def _nap(path):
    from google.oauth2.credentials import Credentials
    c = Credentials.from_authorized_user_file(path, None)
    c._scopes = None
    return c


def _ghi_nguyen_tu(path, noi_dung):
    tam = f"{path}.{os.getpid()}.tmp"
    with open(tam, "w") as f:
        f.write(noi_dung)
    os.chmod(tam, 0o600)
    os.replace(tam, path)


def kiem_token():
    from colab_cli import auth
    from google.auth import exceptions as ge
    from google.auth.transport.requests import Request
    va(True)
    p = auth.TOKEN_CONFIG_PATH
    bak = p + ".bak"
    try:
        import fcntl
        khoa = open(p + ".lock", "w")
        fcntl.flock(khoa, fcntl.LOCK_EX)      # hai tien trinh khong cung lam moi / ghi token.json
    except (ImportError, OSError):
        khoa = None
    creds = None
    for nguon in (p, bak):
        try:
            creds = _nap(nguon)
        except Exception:
            continue
        if nguon == bak:
            print("[fz] token.json hong -> khoi phuc tu token.json.bak")
            _ghi_nguyen_tu(p, creds.to_json())
        break
    if creds is None or not creds.refresh_token:
        print("FZ_TOKEN=thieu")
        return 2
    # creds.expiry la gio UTC khong mui gio; so voi UTC hien tai cung kieu.
    bay_gio = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    con_lai = (creds.expiry - bay_gio).total_seconds() if creds.expiry else 0
    if creds.valid and con_lai > CON_LAI_TOI_THIEU:
        if not os.path.exists(bak):
            shutil.copyfile(p, bak)
        kiem_token.creds = creds
        print("FZ_TOKEN=ok")
        return 0

    class Yeu(Request):
        def __call__(self, *a, **k):
            k.setdefault("timeout", 20)
            return super().__call__(*a, **k)

    for lan in range(1, 4):
        try:
            creds.refresh(Yeu())
            break
        except ge.TransportError:
            if lan == 3:
                print("FZ_TOKEN=mang")
                return 3
            time.sleep(2 * lan)
        except ge.RefreshError as e:
            print(f"FZ_TOKEN=hong ({str(e)[:80]})")
            return 2
    # to_json() cua credentials khong co scope (da bo) -- CLI doc duoc.
    _ghi_nguyen_tu(p, creds.to_json())
    shutil.copyfile(p, bak)
    kiem_token.creds = creds
    print("FZ_TOKEN=ok (da lam moi)")
    return 0


def doc_email():
    """Token.json KHONG ghi tai khoan nao (truong "account" rong, khong co id_token). Hoi Google (userinfo, quyen email
    da cap) ai la chu token -> luu de menu hien ten + canh bao hai ten Termux tro ve MOT tai khoan Google."""
    from colab_cli import auth
    ma = kiem_token()
    if ma != 0:
        return ma
    from google.auth.transport.requests import AuthorizedSession
    try:
        r = AuthorizedSession(kiem_token.creds).get("https://openidconnect.googleapis.com/v1/userinfo", timeout=20)
    except Exception as e:
        print(f"FZ_EMAIL=loi mang ({type(e).__name__})")
        return 3
    if r.status_code != 200:
        print(f"FZ_EMAIL=loi {r.status_code}")
        return 2
    email = (r.json().get("email") or "").strip().lower()
    if not email:
        print("FZ_EMAIL=khong co email")
        return 2
    _ghi_nguyen_tu(os.path.join(os.path.dirname(auth.TOKEN_CONFIG_PATH), "fz_email.txt"), email + "\n")
    print("FZ_EMAIL=" + email)
    return 0


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--token":
        return kiem_token()
    if len(sys.argv) > 1 and sys.argv[1] == "--ai":
        return doc_email()
    va(bool(os.environ.get("FZ_KHONG_HOI")))
    from colab_cli.cli import main as cli
    sys.argv[0] = "colab"
    return cli()


if __name__ == "__main__":
    sys.exit(main())
