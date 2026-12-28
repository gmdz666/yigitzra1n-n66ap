#!/usr/bin/env python3
"""Diagnose baseband DeviceTree + kernel personalities (host-side, no device).
Run from project root:  ./.venv/bin/python3 diag_bb.py
Paste the FULL output back.
"""
import importlib.util
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "scripts"))

spec = importlib.util.spec_from_file_location("dt04", ROOT / "scripts/04_build_dtree.py")
dt04 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dt04)

spec2 = importlib.util.spec_from_file_location("rl", ROOT / "scripts/relink_cs42l71.py")
rl = importlib.util.module_from_spec(spec2)
spec2.loader.exec_module(rl)

import pyimg4


def im4p_payload(path: Path) -> bytes:
    im = pyimg4.IM4P(path.read_bytes())
    if im.payload.compression != pyimg4.Compression.NONE:
        im.payload.decompress()
    return bytes(im.payload.data)


def show_bb(label, raw):
    print(f"\n=== {label} ===")
    root, _end = dt04.parse_dt(raw)
    m = dt04.build_path_map(root)
    for p in sorted(m):
        if "baseband" in p.lower():
            print(f"node: {p}")
    node = m.get("/device-tree/baseband")
    if node is None:
        print("  /device-tree/baseband: NOT FOUND")
        return
    for k, (v, _f) in sorted(node.props.items()):
        if b"\x00" in v or all(32 <= c < 127 or c == 0 for c in v[:64]):
            extra = [s.decode("utf-8", "ignore") for s in v.split(b"\x00") if s]
            print(f"  {k} = {extra if len(extra) > 1 else extra[0] if extra else ''!r}")
        else:
            print(f"  {k} = <{len(v)}B> {v[:32].hex()}")


# 1) Stock 15.8.8 DT (from the 5.5 IPSW)
ipsws = sorted((ROOT / "ipsw").glob("iPhone_5.5_15.8.8_19H422_Restore.ipsw"))
if not ipsws:
    ipsws = sorted((ROOT / "ipsw").glob("*15.8.8*.ipsw"))
if ipsws:
    with zipfile.ZipFile(ipsws[0]) as zf:
        member = "Firmware/all_flash/DeviceTree.n66ap.im4p"
        try:
            im = pyimg4.IM4P(zf.read(member))
            if im.payload.compression != pyimg4.Compression.NONE:
                im.payload.decompress()
            show_bb(f"STOCK 15.8.8 {member} ({ipsws[0].name})", bytes(im.payload.data))
        except KeyError:
            print(f"\n=== STOCK: {member} not in {ipsws[0].name}; members with DeviceTree:")
            for n in zf.namelist():
                if "DeviceTree" in n:
                    print("  ", n)
else:
    print("STOCK IPSW not found under ipsw/")

# 2) Built DTs
for rel in ("build/DeviceTree.n66ap.im4p", "build/DeviceTree.n66ap_ramdisk.im4p"):
    p = ROOT / rel
    if p.is_file():
        show_bb(f"BUILT {rel}", im4p_payload(p))
    else:
        print(f"\n=== BUILT {rel}: missing ===")

# 3) Kernel payload strings mentioning baseband/Mav13
kc = ROOT / "build/kernelcache.release.n66.im4p"
if kc.is_file():
    print("\n=== kernelcache.release.n66.im4p payload strings (Mav13 / Baseband) ===")
    data = im4p_payload(kc)
    seen = set()
    for mm in re.finditer(rb"[ -~]{4,}", data):
        s = mm.group(0)
        if (b"Mav13" in s or b"mav13" in s or b"AppleBaseband" in s) and s not in seen:
            seen.add(s)
            print("  ", s.decode("utf-8", "ignore"))
    print(f"  ({len(seen)} unique strings, payload {len(data)} B)")

    # 4) Prelink personalities for AppleBaseband* in the built kernel
    print("\n=== built kernel __PRELINK_INFO: AppleBaseband* personalities ===")
    try:
        m = rl.parse_macho(data)
        pl, _raw, _s, _sec = rl.load_prelink_info(data, m["segs"])
        for it in pl.get("_PrelinkInfoDictionary", []):
            bid = it.get("CFBundleIdentifier", "")
            if "Baseband" in str(bid):
                print(f"bundle: {bid}")
                for pname, pers in (it.get("IOKitPersonalities") or {}).items():
                    if isinstance(pers, dict):
                        keys = {k: pers.get(k) for k in ("IONameMatch", "IOClass", "IOProviderClass") if k in pers}
                        print(f"  personality {pname!r}: {keys}")
    except Exception as e:
        print(f"  prelink parse failed: {type(e).__name__}: {e}")
else:
    print("\nbuilt kernelcache not found; run prepare first")
print("\nDONE")
