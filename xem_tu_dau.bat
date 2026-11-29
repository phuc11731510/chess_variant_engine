@echo off
rem Xem mang NN tu dau tren may tinh: mo THANG che do "Xem tu dau" cua GUI voi cai dat da luu o man hinh chinh
rem (mang trong Kho mang, GPU DirectML / CPU, so luot tham hoac thoi gian moi nuoc, nhiet do, bo nuoc kem qua ... Elo,
rem nhieu Dirichlet, the khoi dau ngau nhien). Doi cai dat: bam "Ve man hinh chinh" (mui ten tren cung ben trai), hoac
rem mo fz_gui.bat. Lan dau: vao Kho mang tai mang moi nhat (gen<N>.pt tu Release, doi ngay tren may).
rem Mac dinh (chu du an 2026-11-29): 8000 luot / nuoc, nhiet do 0,5 ca van, bo nuoc kem hon nuoc nhieu luot tham nhat
rem qua 70,44 Elo (nhu sinh du lieu), KHONG nhieu Dirichlet, the khoi dau ngau nhien (custom_engine\python\sinh_the_khoi_dau.py).
rem Phim: Space = tam dung / tiep tuc, mui ten / lan chuot / bam nuoc o thanh duoi = xem lai nuoc da di, L = bang tim kiem.
rem Van ghi vao tu_dau_log\tu_dau_*.txt (xem lai o man hinh chinh, hoac xem_lai.bat).
rem Can: engine custom_engine\build-dml (build lai sau moi lan doi luat: ninja -C custom_engine\build-dml custom_engine.exe),
rem GUI gui\build\windows\x64\runner\Release (build: trong thu muc gui chay flutter build windows), py -3 de sinh the ngau nhien.
start "" "%~dp0gui\build\windows\x64\runner\Release\fairyzero_gui.exe" --tu-dau
