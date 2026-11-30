#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Haertungstests fuer den Start und Abstuerze (Xemu mit UART-Monitor, echter Startweg `-8 disk -autoload` wie DLOAD + RUN):
  1. fehlende Datei VC65T bzw. VC65A: Meldung "?VC65 STARTUP ERROR: FILE ... ON UNIT n" statt stillem Ruecksprung nach BASIC
  2. BRK in der IDE (zerstoerter Code): Absturzbild "VC65 CRASH PC=xxxx ST=nn" statt stillem Weiterlaufen (src/ide/diagcode.asm)
  3. Diagnosebau (VC_DIAG=1): Schrittmarke in DG_STAGE ($12EF) nach dem Start (src/ide/diag.asm)
Aufruf: tools/hwtest.py   (braucht Xemu und ROM wie die anderen Tests; baut mit tools/build_ide.py in build/hwtest)"""
import os, re, shutil, socket, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asmtest, mksysdisk, xmon as X

ROOT = asmtest.ROOT
OUT = os.path.join(ROOT, "build", "hwtest")


def build(name, diag=False, skip=()):
    d = os.path.join(OUT, name); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    env = dict(os.environ); env.pop("VC_DIAG", None)
    if diag: env["VC_DIAG"] = "1"
    r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "build_ide.py"), d], capture_output=True, text=True, env=env)
    if r.returncode != 0: raise SystemExit(r.stdout + r.stderr)
    lab = {}
    for l in open(os.path.join(d, "vc65.vs")):
        m = re.match(r"al C:([0-9a-f]+) \.(\S+)", l)
        if m: lab[m.group(2)] = int(m.group(1), 16)
    d81 = os.path.join(d, "vc65.d81")
    if skip:                                           # Disk ohne die genannten Dateien neu packen
        cmd = [asmtest.VCC, "disk", "d81", "-o", os.path.join(d, "teil.d81"), "--data-dir", asmtest.DATA, "--name", "VC65", "--id", "65"]
        for n in ("VC65", "VC65D", "VC65T", "VC65X", "VC65A"):
            if n not in skip: cmd += ["--add", f"{os.path.join(d, n)}:{n}"]
        for n, p in mksysdisk.sys_list().items(): cmd += ["--add", f"{p}:{n}"]
        asmtest.run(cmd); d81 = os.path.join(d, "teil.d81")
    return d81, lab


class Xe:
    def __init__(self, d81, port, wait=32):
        self.p = subprocess.Popen([X.xemu_path(), "-headless", "-sleepless", "-fastboot", "-besure", "-rom", X.rom_path(), "-8", d81, "-autoload",
                                   "-uartmon", ":%d" % port], env=dict(os.environ, SDL_RENDER_DRIVER="software"), stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        time.sleep(wait)
        self.s = socket.create_connection(("127.0.0.1", port), timeout=10); X.mon(self.s, "")
    def text(self, base, rows=25):
        m = X.read_mem(self.s, base, 80 * rows)
        return ["".join(chr(c + 64) if 1 <= c <= 26 else chr(c) if 32 <= c < 64 else "." if c else " " for c in m[r * 80:(r + 1) * 80]).rstrip() for r in range(rows)]
    def close(self): self.p.kill()


def main():
    bad = 0
    for nm, skip, want in (("startfehler_vc65t", ("VC65T",), "FILE VC65T ON UNIT 8"), ("startfehler_vc65a", ("VC65A",), "FILE VC65A ON UNIT 8")):
        d81, lab = build(nm, skip=skip)
        x = Xe(d81, 4871)
        t = "\n".join(x.text(0x0800)); x.close()
        ok = "?VC65 STARTUP ERROR: " + want in t
        steps = ["VC65 STARTING, PLEASE WAIT", "COPYING PROGRAM", "LOADING TABLES (VC65T)"] + (["LOADING FUNCTIONS (VC65A)"] if "VC65A" in want else [])
        ok = ok and all(z in t for z in steps)         # der Anwender sieht jeden Schritt des Starts
        print("ok   " if ok else "DIFF ", nm); bad += 0 if ok else 1
    d81, lab = build("crash")
    x = Xe(d81, 4872)
    X.mon(x.s, "s%08X 00" % (0x40000 + lab["ik_l"]), 0.3)        # BRK statt JSR in der Warteschleife
    time.sleep(4)
    t = x.text(0x4D000, 1)[0]; x.close()
    ok = t.startswith("VC65 CRASH PC=")
    print("ok   " if ok else "DIFF ", "absturzbild", t[:30]); bad += 0 if ok else 1
    d81, lab = build("diag", diag=True)
    x = Xe(d81, 4873)
    st = X.read_mem(x.s, 0x12ef, 1)[0]; x.close()
    ok = st == 12
    print("ok   " if ok else "DIFF ", "diagnosebau schrittmarke", st); bad += 0 if ok else 1
    # STOP beendet VC65: der BASIC-Bildschirm muss sauber zurueck sein (Palette wie nach einem frischen BASIC-Start, Bildschirm geloescht, READY.)
    d81, lab = build("beenden")
    x = Xe(d81, 4874, wait=20)
    X.mon(x.s, "s%08X A9 03 EA" % (0x40000 + lab["ik_l"]), 0.5)      # Warteschleife der Tastenabfrage liefert dauernd STOP: Logo weg, dann Ende
    time.sleep(8)
    t = x.text(0x0800); pal = X.read_mem(x.s, 0xFFD3100, 0x300); x.close()
    d81r, _ = build("beenden_ref", skip=("VC65", "VC65T", "VC65A", "VC65D", "VC65X"))
    y = Xe(d81r, 4875, wait=20); pr = X.read_mem(y.s, 0xFFD3100, 0x300); y.close()
    rows = [r.strip() for r in t]
    ok = "READY." in rows[:3] or "READY." in rows        # BASIC-Bildschirm sauber, Palette wie nach frischem Start
    ok = ok and bytes(pal) == bytes(pr) and "VC65 ENDED." in rows   # kurzer Text zum Ende
    print("ok   " if ok else "DIFF ", "beenden_basic_sauber", [r.strip() for r in t[:3]], bytes(pal) == bytes(pr))
    bad += 0 if ok else 1
    # Beenden nach einem Programmlauf: Strg+R schreibt das Testprogramm ab $2001 ueber das Ur-Abbild der IDE in Bank 0; der Ende-Teil darf nach dem Umschalten
    # auf die Standardabbildung nicht mehr dort laufen (Absturz mit BRK am echten MEGA65 R6, Geraetetest 2026-11-30). Der Test fuellt Bank 0 ab bad_tab mit 0.
    d81, lab = build("beenden_programm")
    x = Xe(d81, 4876, wait=20)
    for a in range(lab["bad_tab"], lab["bad_tab"] + 0x200, 0x40):
        X.mon(x.s, "s%08X " % a + " ".join(["00"] * 0x40), 0.2)
    X.mon(x.s, "s%08X A9 03 EA" % (0x40000 + lab["ik_l"]), 0.5)
    time.sleep(8)
    rows = [r.strip() for r in x.text(0x0800)]; x.close()
    ok = "VC65 ENDED." in rows and "READY." in rows
    print("ok   " if ok else "DIFF ", "beenden_nach_programmlauf", [r for r in rows if r][:4])
    bad += 0 if ok else 1
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
