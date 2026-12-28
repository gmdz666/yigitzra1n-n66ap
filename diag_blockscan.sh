#!/bin/bash
# diag_blockscan.sh — Mac-side only (no device/USB needed).
# Dissects the turdus engine boot blocks + binaries in build/engine/:
#   1. Finds every embedded IMG4 image inside block bins (SHC/PTE),
#      parses each with pyimg4, reports fourcc; for DeviceTree ('dtre')
#      payloads, decompresses and reports single vs split compatible.
#   2. Strings-scans engine binaries (deduped by content hash).
#   3. *Tree* inventory with IM4P metadata (description/compression),
#      recursive dtre scan under build/.
#   4. Hybrid manifest DeviceTree/RestoreDeviceTree paths + Digest vs
#      actual file sha1.
#   5. engine_session.log context around Installing DeviceTree / NORData.
# Output: diag_blockscan_out.txt. Run from anywhere; it locates the repo.
cd "$(dirname "$0")" || exit 1
OUT="$PWD/diag_blockscan_out.txt"
: > "$OUT"

{
  echo "=== diag_blockscan $(date) ==="
  REPO_DIR="$PWD"
  if [ ! -d "$REPO_DIR/build/engine/block" ]; then
    # Prefer a copy that actually has engine boot blocks (skips strays
    # like a lone yigitzra1n.sh in ~/.Trash), then dt_mt_ok currency.
    CAND="$(find "$HOME" -maxdepth 6 -path "*/build/engine/block" -type d 2>/dev/null | head -20 | while read -r bd; do
      d="$(dirname "$(dirname "$(dirname "$bd")")")"
      if [ -f "$d/yigitzra1n.sh" ] && grep -q "dt_mt_ok" "$d/yigitzra1n.sh" 2>/dev/null; then echo "$d"; break; fi
    done | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 7 -path "*/build/engine/block/*.bin" 2>/dev/null | head -1 | sed 's|/build/engine/block/.*||')"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | while read -r c; do grep -q "dt_mt_ok" "$c" 2>/dev/null && echo "$(dirname "$c")" && break; done | head -1)"
    [ -n "$CAND" ] && REPO_DIR="$CAND"
  fi
  echo "repo dir used: $REPO_DIR"
  ls -lR "$REPO_DIR/build/engine/block" "$REPO_DIR/build/engine/bin" 2>/dev/null | head -40
  PRE_PY=""
  for cand in "$REPO_DIR/.venv/bin/python3" "$PWD/.venv/bin/python3" $(find "$HOME" -maxdepth 5 -path "*/.venv/bin/python3" 2>/dev/null | head -5) "python3"; do
    if [ -n "$cand" ] && command -v "$cand" >/dev/null 2>&1 && "$cand" -c "import pyimg4" >/dev/null 2>&1; then PRE_PY="$cand"; break; fi
  done
  [ -z "$PRE_PY" ] && PRE_PY="python3"
  echo "python used: $PRE_PY"
  ( cd "$REPO_DIR" && "$PRE_PY" - <<'PYEOF'
import os, re, glob, hashlib
try:
    import pyimg4
except Exception as e:
    print("pyimg4 unavailable in", os.sys.executable, e)
    raise SystemExit(0)

SINGLE = b"multi-touch,n66,2\x00"
def classify_dt(data):
    s = data.count(SINGLE)
    x = b"multi-touch,n66\x00" in data.replace(SINGLE, b"")
    return s, x

def im4p_meta(im):
    desc = getattr(im, 'description', None)
    try:
        comp = im.payload.compression
    except Exception:
        comp = '?'
    return f"desc={desc!r} comp={comp}"

def sha1_of(path):
    try:
        return hashlib.sha1(open(path, 'rb').read()).hexdigest()
    except Exception as e:
        return f"ERR{e}"

files = (glob.glob("build/engine/block/*.bin") +
         glob.glob("build/engine/block/archive/*.prerestore") +
         glob.glob("build/engine/image4/*"))
for path in sorted(files):
    try:
        size = os.path.getsize(path)
        if size > 512*1024*1024:
            print(path, "size", size, "SKIPPED>512MB")
            continue
        data = open(path, 'rb').read()
    except Exception as e:
        print(path, "ERR", e)
        continue
    # candidate starts: literal IMG4 sig, plus DER SEQUENCE starts found
    # by walking back from 'im4p'/'dtre' IA5 strings (IM4P has no IMG4 magic)
    starts = set()
    for m in re.finditer(b'IMG4', data):
        starts.add(m.start())
    for pat in (b'im4p', b'dtre'):
        for m in re.finditer(pat, data):
            for back in range(2, 24):
                st = m.start() - back
                if st >= 0 and data[st] == 0x30:
                    starts.add(st)
                    break
    print(f"{path} size={size} IMG4-der-candidates={len(starts)}")
    found = {}
    for off in sorted(starts)[:60]:
        try:
            im = pyimg4.IM4P(data[off:])
            fc = str(im.fourcc)
        except Exception:
            continue
        found[fc] = found.get(fc, 0) + 1
        if fc == 'dtre':
            _meta = im4p_meta(im)
            try:
                im.payload.decompress()
                d = bytes(im.payload.data)
                s, x = classify_dt(d)
                print(f"  DT @ {off}: payload={len(d)} single={s} split-present={x} { _meta}")
            except Exception as e:
                print(f"  DT @ {off}: decompress ERR {e}")
    if found:
        print("  fourccs:", found)

print("--- engine binary strings (keywords, deduped) ---")
import hashlib as _hl
KEYS = [b'devicetree', b'DeviceTree', b'RestoreDeviceTree', b'dtre', b'shcblock', b'SHCBlock', b'pteblock', b'get-shc', b'get-pte', b'load-shc', b'load-pte', b'usage', b'Usage', b'nstalling', b'Unable to send', b'NORData', b'FUD', b'personal', b'ticket']
_seen_hash = {}
for bpath in sorted(glob.glob("build/engine/bin/*")):
    if not os.path.isfile(bpath):
        continue
    try:
        data = open(bpath, 'rb').read()
    except Exception:
        continue
    _h = _hl.md5(data).hexdigest()
    if _h in _seen_hash:
        print(f"== {bpath} identical to {_seen_hash[_h]} (md5 {_h[:8]}) - strings skipped (dup)")
        continue
    _seen_hash[_h] = bpath
    strs = re.findall(rb'[\x20-\x7e]{6,}', data)
    hits = []
    for st in strs:
        low = st.lower()
        if any(k.lower() in low for k in KEYS):
            if len(st) <= 160:
                hits.append(st.decode('latin1', 'replace'))
    hits = list(dict.fromkeys(hits))
    print(f"== {bpath} ({len(data)} bytes, md5 {_h[:8]}, {len(hits)} unique keyword strings) ==")
    for h in hits[:50]:
        print("   ", h)

print("--- hybrid *Tree* inventory + IM4P metadata ---")
_tree_files = (glob.glob("build/hybrid_ipsw/Firmware/all_flash/*Tree*.im4p") +
               glob.glob("build/hybrid_ipsw/Firmware/all_flash/*tree*.im4p") +
               glob.glob("build/ssh_ramdisk_ipsw/Firmware/all_flash/*Tree*.im4p"))
for bp in sorted(set(_tree_files)):
    try:
        _im = pyimg4.IM4P(open(bp, 'rb').read())
        _meta = im4p_meta(_im)
        _im.payload.decompress(); _d = bytes(_im.payload.data)
        _s, _x = classify_dt(_d)
        print(bp, "fourcc", _im.fourcc, "size", os.path.getsize(bp), "payload", len(_d), "single", _s, "split-present", _x, _meta, "sha1file", sha1_of(bp)[:16])
    except Exception as e:
        print(bp, "ERR", e)

print("--- recursive dtre scan under build/ (*.im4p <2MB) ---")
_ndtre = 0
for _root, _dirs, _fns in os.walk("build"):
    for _fn in sorted(_fns):
        if not _fn.endswith(".im4p"):
            continue
        _p = os.path.join(_root, _fn)
        try:
            if os.path.getsize(_p) >= 2*1024*1024:
                continue
            _im = pyimg4.IM4P(open(_p, 'rb').read())
        except Exception:
            continue
        if str(_im.fourcc) != 'dtre':
            continue
        _ndtre += 1
        _meta = im4p_meta(_im)
        try:
            _im.payload.decompress(); _d = bytes(_im.payload.data)
            _s, _x = classify_dt(_d)
            print(_p, "size", os.path.getsize(_p), "payload", len(_d), "single", _s, "split-present", _x, _meta, "sha1file", sha1_of(_p)[:16])
        except Exception as e:
            print(_p, "decompress ERR", e, _meta)
print("   total dtre files under build/:", _ndtre)

print("--- hybrid manifest: paths + Digest vs file sha1 ---")
import plistlib
try:
    _bm = plistlib.load(open("build/hybrid_ipsw/BuildManifest.plist", 'rb'))
    for _ident in _bm.get("BuildIdentities", []):
        _info = _ident.get("Info", {})
        _man = _ident.get("Manifest", {})
        print("identity:", {k: _info.get(k) for k in ("DeviceClass", "BoardConfig", "ChipID", "BoardID", "ProductType", "RestoreBehavior") if k in _info})
        for _key in ("DeviceTree", "RestoreDeviceTree"):
            if _key not in _man:
                continue
            _einfo = _man[_key].get("Info", {}) if isinstance(_man[_key], dict) else {}
            _path = _einfo.get("Path")
            _dig = _man[_key].get("Digest", _einfo.get("Digest"))
            _dighex = _dig.hex() if isinstance(_dig, (bytes, bytearray)) else repr(_dig)
            _fpath = os.path.join("build/hybrid_ipsw", _path) if _path else None
            _match = ""
            if _fpath and isinstance(_dig, (bytes, bytearray)):
                _match = "MATCH" if sha1_of(_fpath) == _dighex else "MISMATCH(manifest-digest!=file)"
            print("   ", _key, "->", _path, "digest=", _dighex[:48] if _dighex else _dighex, _match)
except Exception as e:
    print("manifest ERR", e)

print("--- engine_session.log: hits + context around Installing DeviceTree/NORData ---")
_lp = "build/engine_session.log"
if os.path.exists(_lp):
    import time as _time
    print("log size", os.path.getsize(_lp), "mtime", _time.strftime('%Y-%m-%d %H:%M:%S', _time.localtime(os.path.getmtime(_lp))))
    _raw = open(_lp, 'rb').read()
    _raw = re.sub(rb'\x1b\[[0-9;]*m', b'', _raw)
    _lines = _raw.decode('latin1', 'replace').splitlines()
    _hits = [ln for ln in _lines if 'evicetree' in ln or 'nstalling' in ln or 'Unable to send' in ln or 'NORData' in ln]
    for _h in _hits[:30]:
        print("   ", _h[:220])
    print("   total hits:", len(_hits))
    _anchors = [i for i, ln in enumerate(_lines) if 'Installing DeviceTree' in ln or 'NORData' in ln or 'Unable to send DeviceTree' in ln]
    print("   context anchors (line#):", [a + 1 for a in _anchors][:8])
    _shown = set()
    for _a in _anchors[:4]:
        _lo, _hi = max(0, _a - 8), min(len(_lines), _a + 9)
        if _lo in _shown:
            continue
        _shown.add(_lo)
        print(f"   --- context lines {_lo+1}..{_hi} ---")
        for _i in range(_lo, _hi):
            print(f"   {(_i+1):7d}: {_lines[_i][:220]}")
    _errs = [ln for ln in _lines if 'rror' in ln or 'ailed' in ln]
    print("   error-ish lines (first 15):")
    for _h in _errs[:15]:
        print("   ", _h[:220])
    print("   total error-ish:", len(_errs))
    from collections import Counter as _Counter
    _pf = [ln for ln in _lines if 'Personalization failed' in ln]
    print("   personalization failures (deduped):")
    for _ln2, _c2 in _Counter(_pf).most_common(10):
        print(f"    x{_c2} {_ln2[:200]}")
    print("   last 10 error-ish lines:")
    for _h in _errs[-10:]:
        print("   ", _h[:220])
else:
    print("no engine_session.log at", _lp)
print("--- engine_session.log: ALL devicetree lines (case-insensitive) ---")
_lp2 = "build/engine_session.log"
if os.path.exists(_lp2):
    _raw2 = re.sub(rb'\x1b\[[0-9;]*m', b'', open(_lp2, 'rb').read())
    _L = _raw2.decode('latin1', 'replace').splitlines()
    _dt = [(i + 1, ln) for i, ln in enumerate(_L) if 'devicetree' in ln.lower()]
    for _no, _ln in _dt[:80]:
        print(f"   {_no:7d}: {_ln[:220]}")
    print("   total devicetree lines:", len(_dt))
    print("--- engine_session.log: unique 'Extracting ...' component paths ---")
    _seen_ex = []
    for _ln in _L:
        if 'xtracting ' in _ln:
            _m = re.search(r'\((Firmware/[^)]+)\)', _ln)
            _key = _m.group(1) if _m else _ln.strip()
            if _key not in _seen_ex:
                _seen_ex.append(_key)
    for _k in _seen_ex[:60]:
        print("   ", _k)
    print("   unique extracting paths:", len(_seen_ex))
    print("--- engine_session.log: NORData sections (last full, others extracting-only) ---")
    _starts = [i for i, ln in enumerate(_L) if 'About to send NORData' in ln]
    _ends = [i for i, ln in enumerate(_L) if 'Done sending NORData' in ln]
    _secs = []
    for _si, _st in enumerate(_starts):
        _en = next((e for e in _ends if e > _st), min(len(_L) - 1, _st + 200))
        _secs.append((_st, _en))
    for _idx, (_st, _en) in enumerate(_secs):
        _last = (_idx == len(_secs) - 1)
        print(f"   NOR section #{_idx+1} lines {_st+1}..{_en+1} ({'FULL' if _last else 'extracting/personalizing only'}):")
        for _i in range(_st, _en + 1):
            _ln = _L[_i]
            if _last or 'xtracting' in _ln or 'ersonalizing' in _ln or 'cached' in _ln or 'NORData' in _ln:
                print(f"   {_i+1:7d}: {_ln[:220]}")
    print("   total NORData sections:", len(_secs))
else:
    print("no engine_session.log at", _lp2)
print("--- IMG4 cache hunt: personalized .img4 under build/ + ~/.cache (embedded IM4P parse) ---")
def _embedded_im4ps(path):
    try:
        data = open(path, 'rb').read()
    except Exception as e:
        print(path, "ERR", e); return
    starts = set()
    for m in re.finditer(b'IMG4', data):
        starts.add(m.start())
    for pat in (b'im4p', b'dtre', b'IM4P', b'DTRE'):
        for m in re.finditer(pat, data):
            for back in range(2, 24):
                st = m.start() - back
                if st >= 0 and data[st] == 0x30:
                    starts.add(st); break
    _found = {}
    for off in sorted(starts)[:80]:
        try:
            im = pyimg4.IM4P(data[off:])
            fc = str(im.fourcc)
        except Exception:
            continue
        _key = (fc, getattr(im, 'description', None))
        if _key in _found:
            continue
        _found[_key] = off
        _meta = im4p_meta(im)
        if fc == 'dtre':
            try:
                im.payload.decompress(); d = bytes(im.payload.data)
                _s, _x = classify_dt(d)
                print(f"  {path} @{off}: DT payload={len(d)} single={_s} split-present={_x} {_meta}")
            except Exception as e:
                print(f"  {path} @{off}: DT decompress ERR {e} {_meta}")
        else:
            print(f"  {path} @{off}: fourcc={fc} {_meta}")
    if not _found:
        print(f"  {path}: no embedded IM4P parsed (size={len(data)})")

_img4_files = []
for _root, _dirs, _fns in os.walk("build"):
    for _fn in _fns:
        if _fn.endswith(".img4"):
            _img4_files.append(os.path.join(_root, _fn))
_cache_home = os.path.join(os.path.expanduser("~"), ".cache")
if os.path.isdir(_cache_home):
    for _root, _dirs, _fns in os.walk(_cache_home):
        _dirs[:] = [d for d in _dirs if d not in ("node_modules",)]
        for _fn in _fns:
            _p = os.path.join(_root, _fn)
            if _fn.endswith(".img4") and os.path.getsize(_p) < 50*1024*1024:
                _img4_files.append(_p)
print("img4 files found:", len(_img4_files))
for _p in sorted(set(_img4_files)):
    import time as _t2
    try:
        _mt = _t2.strftime('%Y-%m-%d %H:%M:%S', _t2.localtime(os.path.getmtime(_p)))
    except Exception:
        _mt = "?"
    print(_p, "size", os.path.getsize(_p), "mtime", _mt)
    _embedded_im4ps(_p)
print("--- SEP desc preservation check (stock SEP im4p desc vs signed SEP img4 embedded desc above) ---")
for _sp in glob.glob("build/hybrid_ipsw/Firmware/all_flash/sep-firmware*.im4p"):
    try:
        _sim = pyimg4.IM4P(open(_sp, 'rb').read())
        print(_sp, "fourcc", _sim.fourcc, im4p_meta(_sim))
    except Exception as e:
        print(_sp, "ERR", e)
print("--- engine_session.log: last RestoreDeviceTree send sizes + cache/tree lines ---")
_lp3 = "build/engine_session.log"
if os.path.exists(_lp3):
    _raw3 = re.sub(rb'\x1b\[[0-9;]*m', b'', open(_lp3, 'rb').read())
    _L3 = _raw3.decode('latin1', 'replace').splitlines()
    _sends = [(i + 1, ln.strip()) for i, ln in enumerate(_L3) if 'Sending RestoreDeviceTree' in ln]
    for _no, _ln in _sends[-5:]:
        print(f"   {_no:7d}: {_ln[:220]}")
    print("   total RestoreDeviceTree sends:", len(_sends))
    _ct = [(i + 1, ln.strip()) for i, ln in enumerate(_L3) if 'cach' in ln.lower() and ('tree' in ln.lower() or 'dtre' in ln.lower() or 'personal' in ln.lower())]
    for _no, _ln in _ct[:20]:
        print(f"   cache-tree {_no:7d}: {_ln[:220]}")
    print("   total cache+tree/personal lines:", len(_ct))
else:
    print("no engine_session.log at", _lp3)
print("blockscan done")
PYEOF
  )
  echo "===== END diag_blockscan ====="
} >> "$OUT" 2>&1

cat "$OUT"
echo ""
echo ">>> Send this file: $OUT"
