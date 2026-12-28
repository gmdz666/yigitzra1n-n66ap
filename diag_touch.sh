#!/bin/bash
# diag_touch.sh — tiny touch-chain bisect (no reboot needed).
# Run on the Mac, iPhone plugged in via USB (any booted state with sshd up):
#     ./diag_touch.sh
# Answers in one small file (diag_touch_out.txt):
#   1. Is the Mac repo running the m21 script (dt_mt_ok present)?
#   2. What do the staged DT copies on the Mac contain (SINGLE/SPLIT)?
#   3. What does the DEVICE actually have: compatible form, multitouch
#      driver instance, chestnut children, digitizer HID?
cd "$(dirname "$0")" || exit 1
OUT="$PWD/diag_touch_out.txt"
: > "$OUT"

{
  echo "=== diag_touch VERSION m63-rawdt $(date) ==="
  REPO_DIR="$PWD"
  if [ ! -f "$REPO_DIR/yigitzra1n.sh" ]; then
    CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | while read -r c; do grep -q "dt_mt_ok" "$c" 2>/dev/null && echo "$c" && break; done | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | while read -r c; do grep -q "n66_j71_v6_mtcompat" "$c" 2>/dev/null && echo "$c" && break; done | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -path "*n66ap*" -name yigitzra1n.sh 2>/dev/null | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | head -1)"
    [ -n "$CAND" ] && REPO_DIR="$(dirname "$CAND")"
  fi
  echo "repo dir used: $REPO_DIR"
  echo -n "v6 count: "; n=$(grep -c "n66_j71_v6_mtcompat" "$REPO_DIR/yigitzra1n.sh" 2>/dev/null || true); echo "${n:-MISSING_FILE}"
  echo -n "dt_mt_ok count: "; n=$(grep -c "dt_mt_ok" "$REPO_DIR/yigitzra1n.sh" 2>/dev/null || true); echo "${n:-MISSING_FILE}"
  echo -n "dt_rev stamp: "; cat "$REPO_DIR/build/.n66ap_dt_rev" 2>/dev/null || echo "(none)"
  echo "--- ALL yigitzra1n.sh copies under HOME (install must run from the copy whose hybrid DT verdicts SINGLE-OK below) ---"
  find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | while read -r c; do
    echo "$(dirname "$c")  v6=$(grep -c "n66_j71_v6_mtcompat" "$c" 2>/dev/null || true) dt_mt_ok=$(grep -c "dt_mt_ok" "$c" 2>/dev/null || true)"
  done
  PRE_PY="python3"
  [ -x "$REPO_DIR/.venv/bin/python3" ] && PRE_PY="$REPO_DIR/.venv/bin/python3"
  ( cd "$REPO_DIR" && "$PRE_PY" - <<'PYEOF'
import os, sys, glob
paths = [
  "build/DeviceTree.n66ap.im4p",
  "build/hybrid_ipsw/Firmware/all_flash/DeviceTree.n66ap.im4p",
  "build/ssh_ramdisk_ipsw/Firmware/all_flash/DeviceTree.n66ap.im4p",
]
try:
    import pyimg4
except Exception as e:
    print("pyimg4 unavailable:", e)
    for p in paths:
        print(p, "EXISTS" if os.path.exists(p) else "MISSING", "(UNVERIFIABLE)")
    sys.exit(0)
for p in paths:
    if not os.path.exists(p):
        print(p, "MISSING")
        continue
    try:
        im = pyimg4.IM4P(open(p, 'rb').read()); _desc = im.description; im.payload.decompress()
        data = bytes(im.payload.data)
        single = b"multi-touch,n66,2\x00" in data
        split = b"multi-touch,n66\x00" in data.replace(b"multi-touch,n66,2\x00", b"")
        verdict = "SINGLE-OK" if (single and not split) else ("SPLIT-BAD" if split else "NO-MATCH-AT-ALL")
        print(p, verdict, "size", os.path.getsize(p), "desc", repr(_desc))
    except Exception as e:
        print(p, "ERROR", e)
for p in sorted(glob.glob("build/**/DeviceTree*.im4p", recursive=True)):
    if p in paths:
        continue
    try:
        im = pyimg4.IM4P(open(p, 'rb').read()); _desc = im.description; im.payload.decompress()
        data = bytes(im.payload.data)
        single = b"multi-touch,n66,2\x00" in data
        split = b"multi-touch,n66\x00" in data.replace(b"multi-touch,n66,2\x00", b"")
        verdict = "SINGLE-OK" if (single and not split) else ("SPLIT-BAD" if split else "NO-MATCH-AT-ALL")
        print(p, verdict, "size", os.path.getsize(p), "desc", repr(_desc))
    except Exception as e:
        print(p, "ERROR", e)
try:
    import plistlib
    bm = plistlib.load(open("build/hybrid_ipsw/BuildManifest.plist", "rb"))
    for ident in bm.get("BuildIdentities", []):
        man = ident.get("Manifest", {})
        if "DeviceTree" in man:
            print("manifest DeviceTree:", ident.get("Info", {}).get("BoardConfig"), man["DeviceTree"].get("Info", {}).get("Path"))
except Exception as e:
    print("manifest DeviceTree: ERROR", e)
_engine_files = glob.glob("build/engine/block/*.bin") + glob.glob("build/engine/block/archive/*.prerestore") + glob.glob("build/engine/image4/*")
for p in sorted(_engine_files):
    try:
        _sz = os.path.getsize(p)
        if _sz > 300*1024*1024:
            print(p, "size", _sz, "SKIPPED>300MB")
            continue
        data = open(p, 'rb').read()
    except Exception:
        continue
    _s = data.count(b"multi-touch,n66,2\x00")
    _x = b"multi-touch,n66\x00" in data.replace(b"multi-touch,n66,2\x00", b"")
    print(p, "size", _sz, "IMG4", data.count(b"IMG4"), "im4p", data.count(b"im4p"), "mt-str", data.count(b"multi-touch"), "single", _s, "split", _x)
print("engine bin scan done")
PYEOF
  )
  echo "--- key file mtimes (DT single phai co mtime TRUOC lan STEP2 flash gan nhat) ---"
  for f in build/DeviceTree.n66ap.im4p build/DeviceTree.n66ap_ramdisk.im4p build/hybrid_ipsw/Firmware/all_flash/DeviceTree.n66ap.im4p build/hybrid_ipsw/BuildManifest.plist build/.n66ap_dt_rev; do
    stat -f '%Sm  %z  %N' -t '%Y-%m-%d %H:%M:%S' "$REPO_DIR/$f" 2>/dev/null || echo "MISSING $f"
  done
  echo "--- engine boot blocks (sizes+mtimes) ---"
  ls -l "$REPO_DIR/build/engine/block" "$REPO_DIR/build/engine/block/archive" 2>/dev/null | head -30
  echo "--- install checkpoint (.install_state sold: STEP*_DONE thi lan install truoc bi resume va SKIP STEP2 restore) ---"
  echo -n ".install_state: "; cat "$REPO_DIR/build/.install_state" 2>/dev/null || echo ABSENT
  echo -n ".build_id: "; [ -f "$REPO_DIR/build/.build_id" ] && echo present || echo absent
  echo -n "block .dt_capture_hash: "; cat "$REPO_DIR/build/engine/block/.dt_capture_hash" 2>/dev/null || echo ABSENT
  echo "--- ideviceinfo ---"
  for k in ProductType ActivationState BasebandVersion; do
    printf "%s: " "$k"; ideviceinfo -k "$k" 2>&1; echo
  done
  echo -n "sshpass: "; command -v sshpass || echo MISSING
} >> "$OUT" 2>&1

DEV_SCRIPT="$(mktemp /tmp/device_touch.XXXXXX)"
cat > "$DEV_SCRIPT" <<'DEVICE_EOS'
echo "===== DEVICE touch state ====="
uptime 2>&1
echo "--- multi-touch@0 key props (compatible form decides matching) ---"
ioreg -p IODeviceTree -r -n "multi-touch@0" -l -w 0 2>/dev/null | grep -E '"compatible"|"function-power_ana"|"function-power_ldo"|"device_type"' | head -6
echo "--- AppleMultitouchN1SPI instances (empty = driver never matched) ---"
ioreg -r -c AppleMultitouchN1SPI -l -w 0 2>&1 | grep -E '^\+-o|IONameMatched|CFBundleIdentifier' | head -10
echo "(end multitouch instances)"
echo "--- chestnut match + children ---"
ioreg -r -c AppleChestnutDisplayPMU -l -w 0 2>&1 | grep -E '^\+-o|IONameMatched|IOFunctionParent' | head -10
ioreg -r -c AppleDisplayPMUFunctionLDOEnable -l -w 0 2>&1 | grep -E '^\+-o' | head -5
echo "(end chestnut)"
echo "--- IOHIDDevice classes present ---"
ioreg -r -c IOHIDDevice -l -w 0 2>/dev/null | grep -oE '<class [A-Za-z]+' | sort | uniq -c | head -10
echo "--- mtprops merge key on device ---"
grep -a -o "C1F5C,[12]" /usr/share/firmware/multitouch/J71s.mtprops 2>&1 | sort | uniq -c
echo "--- DT provenance props (absent mesa_pwr + nvram-bank-size 2000 = our builder vintage; present = stock-derived) ---"
ioreg -p IODeviceTree -l -w 0 2>/dev/null | grep -E '"function-mesa_pwr"|"nvram-bank-size"|"nvram-bank-count"' | head -6
ioreg -p IODeviceTree -r -n "multi-touch@0" -l -w 0 2>/dev/null | grep -E '"Placement"' | head -2
echo "--- Preboot DT sha + patches.json pmu version (sha must equal the DeviceTree sha printed by patch install) ---"
ls -l /private/preboot/*/usr/standalone/firmware/devicetree.img4 2>/dev/null
for f in /private/preboot/*/usr/standalone/firmware/devicetree.img4; do if [ -f "$f" ]; then sha256sum "$f" 2>/dev/null || /var/jb/usr/bin/sha256sum "$f" 2>/dev/null; fi; done
grep -A2 pmu_kernel_dt /usr/local/share/yigitzra1n/patches.json 2>/dev/null
echo "--- raw DT window pull (m63: 512KiB around rdisk2 plaintext mt hits 2021075/2021091) ---"
dd if=/dev/rdisk2 bs=4096 skip=429 count=128 of=/tmp/rawdt.bin 2>&1 | head -3
ls -l /tmp/rawdt.bin 2>/dev/null
echo "(window = rdisk2 bytes 1757184..2281472)"
echo "(end raw DT pull)"
echo "--- restore/ASR/FUD logs on device (/var/log) - may explain DT flash decisions ---"
ls -l /var/log 2>/dev/null | grep -iE 'restore|asr|fud' | head -10
for f in /var/log/restore.log /var/log/asr.log; do if [ -f "$f" ]; then echo "--- $f filtered tail ---"; tail -60 "$f" 2>/dev/null | grep -iE 'devicetree|fud|nor|fail|error' | head -30; fi; done
DEVICE_EOS

IPROXY_PID=""
cleanup() { [ -n "$IPROXY_PID" ] && kill "$IPROXY_PID" 2>/dev/null; rm -f "$DEV_SCRIPT"; }
trap cleanup EXIT
if command -v iproxy >/dev/null 2>&1; then
  pkill -f iproxy 2>/dev/null || true; sleep 1
  iproxy 2222 22 >/dev/null 2>&1 &
  IPROXY_PID=$!; sleep 2
fi
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -p 2222 root@127.0.0.1"
SSH_OK=0
if command -v sshpass >/dev/null 2>&1; then
  for attempt in $(seq 1 36); do
    if SSHPASS=alpine sshpass -e ssh $SSH_OPTS true 2>/dev/null; then SSH_OK=1; break; fi
    echo ">> SSH chua len (lan $attempt/24), cho 5s..." ; sleep 5
  done
fi
{
  if [ "$SSH_OK" = 1 ]; then
    SSHPASS=alpine sshpass -e ssh $SSH_OPTS sh -s < "$DEV_SCRIPT" 2>&1
  else
    echo "[SSH FAILED sau 36 lan thu — loi thu cuoi o duoi; neu may dang o DFU/restore thi SSH khong bao gio len, phai qua STEP2/3 truoc]"
    if command -v sshpass >/dev/null 2>&1; then
      echo "--- last SSH error verbatim ---"
      SSHPASS=alpine sshpass -e ssh $SSH_OPTS true 2>&1 | head -3
    else
      echo "[Mac nay khong co sshpass — cai bang: brew install sshpass]"
    fi
  fi
  echo "===== END diag_touch ====="
} >> "$OUT" 2>&1

{
echo "--- PULL Preboot devicetree.img4 ve Mac + verdict (m55; file sha phai khop d8c5f032dec0a9ec, dec_sha phai khop 1ad5345cf260b473 neu Preboot da la DT single moi nhat) ---"
if [ "$SSH_OK" = 1 ]; then
  UUIDS=$(SSHPASS=alpine sshpass -e ssh $SSH_OPTS 'ls /private/preboot' 2>/dev/null)
  echo "Preboot entries tren may: $UUIDS"
  mkdir -p "$REPO_DIR/build/pull"
  rm -f "$REPO_DIR/build/pull"/preboot-*.img4 "$REPO_DIR/build/pull"/nor_dt_*.bin "$REPO_DIR/build/pull"/d1_dt_*.bin "$REPO_DIR/build/pull"/nor_head.bin "$REPO_DIR/build/pull"/d1mt_*.bin "$REPO_DIR/build/pull"/d2mt_*.bin "$REPO_DIR/build/pull"/rawdt.bin 2>/dev/null || true
  for uuid in $UUIDS; do
    SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/private/preboot/$uuid/usr/standalone/firmware/devicetree.img4" "$REPO_DIR/build/pull/preboot-$uuid-devicetree.img4" 2>&1 && echo "pulled uuid=$uuid" || echo "scp FAIL uuid=$uuid"
  done
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/usr/standalone/firmware/devicetree.img4" "$REPO_DIR/build/pull/preboot-sysvol-devicetree.img4" 2>&1 | head -3
  "$PRE_PY" - "$REPO_DIR/build/pull" <<'PYEOF'
import sys, glob, hashlib
try:
    import pyimg4
except Exception as e:
    print("pyimg4 unavailable:", e); sys.exit(0)
SINGLE = b"multi-touch,n66,2\x00"
for p in sorted(glob.glob(sys.argv[1] + "/preboot-*.img4")):
    raw = open(p, "rb").read()
    try:
        im = pyimg4.IMG4(raw).im4p
    except Exception:
        im = pyimg4.IM4P(raw)
    im.payload.decompress()
    data = bytes(im.payload.data)
    single = data.count(SINGLE)
    split = data.replace(SINGLE, b"").count(b"multi-touch,n66")
    verdict = "SINGLE-OK" if single >= 1 and split == 0 else "SPLIT!"
    print("%s size=%d sha256=%s fourcc=%s desc=%r payload=%d dec_sha256=%s single=%d splitrem=%d verdict=%s" % (
        p.split("/")[-1], len(raw), hashlib.sha256(raw).hexdigest()[:16], im.fourcc,
        getattr(im, "description", None), len(data), hashlib.sha256(data).hexdigest()[:16],
        single, split, verdict))
PYEOF
  echo "--- NOR DT windows: pull /tmp/nor_dt_*.bin + Mac decompress verdict (m59) ---"
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/nor_dt_*.bin" "$REPO_DIR/build/pull/" 2>&1 | head -5
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/rawdt.bin" "$REPO_DIR/build/pull/" 2>&1 | head -3
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/d1mt_*.bin" "$REPO_DIR/build/pull/" 2>&1 | head -3
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/d2mt_*.bin" "$REPO_DIR/build/pull/" 2>&1 | head -3
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/d1_head.bin" "$REPO_DIR/build/pull/nor_head.bin" 2>&1 | head -3
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/cx_dt.img4" "$REPO_DIR/build/pull/preboot-cx-devicetree.img4" 2>&1 | head -3
  SSHPASS=alpine sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -P 2222 "root@127.0.0.1:/tmp/d1_dt_*.bin" "$REPO_DIR/build/pull/" 2>&1 | head -3
  "$PRE_PY" - "$REPO_DIR/build/pull" <<'PYEOF2'
import sys, glob, hashlib
try:
    import pyimg4
except Exception as e:
    print("pyimg4 unavailable:", e); sys.exit(0)
SINGLE = b"multi-touch,n66,2\x00"
for p in sorted(glob.glob(sys.argv[1] + "/nor_dt_*.bin") + glob.glob(sys.argv[1] + "/d1_dt_*.bin")):
    w = open(p, "rb").read()
    im4p_positions = []
    i0 = 0
    while True:
        i0 = w.find(b"IM4P", i0)
        if i0 < 0: break
        im4p_positions.append(i0); i0 += 4
    found = []
    seen = set()
    idx = 0
    while len(found) < 6:
        idx = w.find(b"dtre", idx)
        if idx < 0: break
        starts = set(range(max(0, idx-24), idx+1))
        for pos in im4p_positions:
            if idx-8192 <= pos <= idx:
                starts.update(range(max(0, pos-8), pos+1))
        for start in sorted(starts):
            if start in seen: continue
            seen.add(start)
            try:
                im = pyimg4.IM4P(w[start:])
            except Exception:
                continue
            if getattr(im, "fourcc", None) != "dtre":
                continue
            try:
                im.payload.decompress(); data = bytes(im.payload.data)
            except Exception:
                continue
            found.append((start, im, data)); break
        idx += 4
    if not found:
        print(p.split("/")[-1], "no parseable dtre IM4P in window (%d B)" % len(w)); continue
    for start, im, data in found:
        single = data.count(SINGLE); split = data.replace(SINGLE, b"").count(b"multi-touch,n66")
        verdict = "SINGLE-OK" if single >= 1 and split == 0 else "SPLIT!"
        print("%s @win+%d desc=%r payload=%d dec_sha256=%s single=%d splitrem=%d verdict=%s" % (
            p.split("/")[-1], start, getattr(im, "description", None), len(data),
            hashlib.sha256(data).hexdigest()[:16], single, split, verdict))
PYEOF2
  echo "--- disk2 GPT map + dtre offset -> partition (m61) ---"
  "$PRE_PY" - "$REPO_DIR/build/pull/nor_head.bin" <<'PYEOF3'
import sys, struct
data = open(sys.argv[1], 'rb').read()
print("head size:", len(data))
hi = data.find(b'EFI PART')
print("GPT header at byte:", hi)
if hi >= 0:
    pe_lba = struct.unpack_from('<Q', data, hi+72)[0]
    nent = struct.unpack_from('<I', data, hi+80)[0]
    esz = struct.unpack_from('<I', data, hi+84)[0]
    print("entries:", nent, "entry size:", esz, "entry LBA:", pe_lba)
    parts = []
    base = pe_lba*512
    for i in range(nent):
        e = data[base+i*esz: base+(i+1)*esz]
        if len(e) < 128: break
        first, last = struct.unpack_from('<QQ', e, 32)
        if first == 0: continue
        name = e[56:128].decode('utf-16-le', 'ignore').rstrip('\x00')
        parts.append((i, name, first*512, (last+1)*512))
        print("part[%d] %-24s off=%d..%d size=%d" % (i, name, first*512, (last+1)*512, (last+1-first)*512))
    offs = [634934525,638358768,638865231,638928974,662458181,669864937,730038679,752711971,752711986,752725951,927538249,933986212,1515509068,5962489851,5994418848,6073684235,6073909832,6073967452,6074217688,6110711925]  # diag-14 rdisk1 dtre offsets
    i0 = 0
    while True:
        i0 = data.find(b'dtre', i0)
        if i0 < 0: break
        offs.append(i0); i0 += 4
    for off in offs:
        owner = [p[1] for p in parts if p[2] <= off < p[3]]
        print("dtre @%d -> %s" % (off, owner[0] if owner else "UNMAPPED"))
PYEOF3
  echo "--- plaintext multi-touch windows classification (m62) ---"
  "$PRE_PY" - "$REPO_DIR/build/pull" <<'PYEOF4'
import sys, glob
for p in sorted(glob.glob(sys.argv[1] + "/*mt_*.bin")):
    w = open(p, "rb").read()
    idx = w.find(b"multi-touch,n66")
    if idx < 0:
        print(p.split("/")[-1], "no plaintext hit in window"); continue
    ctx = w[idx:idx+32]
    if ctx.startswith(b"multi-touch,n66,2\x00"):
        verdict = "SINGLE-entry-plaintext"
    elif ctx.startswith(b"multi-touch,n66\x00"):
        verdict = "SPLIT-entry-plaintext"
    else:
        verdict = "OTHER-context"
    print("%s ctx=%r verdict=%s" % (p.split("/")[-1], ctx, verdict))
PYEOF4
  echo "--- raw DT window strings/context (m63) ---"
  "$PRE_PY" - "$REPO_DIR/build/pull/rawdt.bin" <<'PYEOF5'
import sys, re
p = sys.argv[1]
w = open(p, 'rb').read()
print(p.split("/")[-1], "size", len(w))
for m in re.finditer(b"multi-touch,n66", w):
    i = m.start()
    print("mt hit @win+%d ctx=%r" % (i, w[i:i+48]))
for m in re.finditer(b"multi-touch@", w):
    i = m.start()
    print("node hit @win+%d ctx=%r" % (i, w[i:i+48]))
hits = [m.start() for m in re.finditer(b"multi-touch,n66", w)]
if hits:
    lo = max(0, hits[0]-4096); hi = min(len(w), hits[0]+4096)
    print("strings around first mt hit (win offset, text):")
    for m in re.finditer(rb"[ -~]{4,}", w[lo:hi]):
        print("  +%d %s" % (lo + m.start(), m.group().decode()))
PYEOF5
PYEOF4
else
  echo "[bo qua pull vi SSH_OK=0]"
fi
} >> "$OUT" 2>&1

cat "$OUT"
echo ""
echo ">>> Gui dung file nay: $OUT"
