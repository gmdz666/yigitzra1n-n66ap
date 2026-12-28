#!/bin/bash
# diag_round2.sh — one-shot diagnostics for touch + activation (milestone 16+)
#
# Run on the Mac with the iPhone plugged in via USB:
#     ./diag_round2.sh
#
# It will:
#   1. Dump ideviceinfo values (IMEI, BasebandVersion, ...)
#   2. Capture idevicesyslog in the background while YOU reboot the phone
#   3. SSH into the phone (iproxy 2222 22, root/alpine) and dump ioreg/display-pmu/
#      multitouch state + DSC05 capinit bytes + logs
#   4. Grep the boot log for multitouch/chestnut/qmi/commcenter lines
# Everything lands in diag_round2_out.txt — paste that file's content back.

cd "$(dirname "$0")" || exit 1
OUT="$PWD/diag_round2_out.txt"
BOOTLOG="$PWD/diag_bootlog.txt"
DEV_SCRIPT="$(mktemp /tmp/device_diag.XXXXXX)"
IPROXY_PID=""
SYSLOG_PID=""

cleanup() {
  [ -n "$SYSLOG_PID" ] && kill "$SYSLOG_PID" 2>/dev/null
  [ -n "$IPROXY_PID" ] && kill "$IPROXY_PID" 2>/dev/null
  rm -f "$DEV_SCRIPT"
}
trap cleanup EXIT

: > "$OUT"
{
  echo "=== diag_round2 $(date) ==="
  echo "===== MAC: ideviceinfo ====="
  if command -v ideviceinfo >/dev/null 2>&1; then
    for k in IMEI BasebandVersion MEID HardwareModel ProductType SerialNumber ActivationState DeviceName ProductVersion BuildVersion; do
      printf "%s: " "$k"
      ideviceinfo -k "$k" 2>&1
    done
  else
    echo "[ideviceinfo not found on this Mac]"
  fi
} >> "$OUT" 2>&1

# --- Mac preflight: locate the repo even if this diag script was copied
# --- elsewhere; report script sync state + verdicts for staged DT copies.
{
  echo ""
  echo "===== MAC PREFLIGHT: script sync + staged DT verdict ====="
  REPO_DIR="$PWD"
  if [ ! -f "$REPO_DIR/yigitzra1n.sh" ]; then
    CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | while read -r c; do grep -q "n66_j71_v6_mtcompat" "$c" 2>/dev/null && echo "$c" && break; done | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -path "*n66ap*" -name yigitzra1n.sh 2>/dev/null | head -1)"
    [ -z "$CAND" ] && CAND="$(find "$HOME" -maxdepth 4 -name yigitzra1n.sh 2>/dev/null | head -1)"
    [ -n "$CAND" ] && REPO_DIR="$(dirname "$CAND")"
  fi
  echo "repo dir used: $REPO_DIR"
  echo -n "rev v6 count in yigitzra1n.sh: "; n=$(grep -c "n66_j71_v6_mtcompat" "$REPO_DIR/yigitzra1n.sh" 2>/dev/null || true); echo "${n:-MISSING_FILE}"
  echo -n "dt_mt_ok count in yigitzra1n.sh: "; n=$(grep -c "dt_mt_ok" "$REPO_DIR/yigitzra1n.sh" 2>/dev/null || true); echo "${n:-MISSING_FILE}"
  echo -n "builder assert count (04_build_dtree.py): "; n=$(grep -c "mt compatible mismatch" "$REPO_DIR/scripts/04_build_dtree.py" 2>/dev/null || true); echo "${n:-MISSING_FILE}"
  echo -n "build/.n66ap_dt_rev: "; cat "$REPO_DIR/build/.n66ap_dt_rev" 2>/dev/null || echo "(none)"
  PRE_PY="python3"
  [ -x "$REPO_DIR/.venv/bin/python3" ] && PRE_PY="$REPO_DIR/.venv/bin/python3"
  echo "preflight python: $PRE_PY"
  ( cd "$REPO_DIR" && "$PRE_PY" - <<'PYEOF'
import os, sys
paths = [
  "build/DeviceTree.n66ap.im4p",
  "build/hybrid_ipsw/Firmware/all_flash/DeviceTree.n66ap.im4p",
  "build/ssh_ramdisk_ipsw/Firmware/all_flash/DeviceTree.n66ap.im4p",
]
try:
    import pyimg4
except Exception as e:
    print("pyimg4 unavailable in preflight python:", e)
    for p in paths:
        print(p, "EXISTS" if os.path.exists(p) else "MISSING", "(UNVERIFIABLE)")
    sys.exit(0)
for p in paths:
    if not os.path.exists(p):
        print(p, "MISSING (UNVERIFIABLE)")
        continue
    try:
        im = pyimg4.IM4P(open(p, 'rb').read()); im.payload.decompress()
        data = bytes(im.payload.data)
        single = b"multi-touch,n66,2\x00" in data
        split = b"multi-touch,n66\x00" in data.replace(b"multi-touch,n66,2\x00", b"")
        verdict = "SINGLE-OK" if (single and not split) else ("SPLIT-BAD" if split else "NO-MATCH-AT-ALL")
        print(p, verdict, "size", os.path.getsize(p))
    except Exception as e:
        print(p, "ERROR", e)
PYEOF
  )
} >> "$OUT" 2>&1

# --- device-side script (runs over SSH via sh -s) ---
cat > "$DEV_SCRIPT" <<'DEVICE_EOS'
echo "===== DEVICE ====="
uname -a
sw_vers 2>&1
uptime 2>&1
ps aux 2>/dev/null | grep -i "[s]shd" | head -3
command -v log ioreg dd od 2>&1
ls -la /usr/bin/log 2>&1
echo "--- hunting for a log binary anywhere plausible ---"
ls /usr/bin/*log* /bin/*log* 2>&1
find /usr/bin /bin -maxdepth 1 -name '*log*' 2>/dev/null
ls /var/db/diagnostics/ 2>&1 | head -5

echo "===== DSC05 capinit bytes (m14) ====="
ls /System/Library/dyld/ 2>&1 | grep arm64
ls /System/Cryptexes/OS/System/Library/Caches/com.apple.dyld/ 2>&1 | grep arm64
DSC05=""
for c in /System/Cryptexes/OS/System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64.05 /System/Library/dyld/dyld_shared_cache_arm64.05 /System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64.05; do
  [ -e "$c" ] && DSC05="$c"
done
if [ -z "$DSC05" ]; then
  DSC05=$(find /System/Cryptexes/OS/System/Library/Caches/com.apple.dyld /System/Library/dyld /System/Library/Caches/com.apple.dyld -name 'dyld_shared_cache_arm64.05' 2>/dev/null | head -1)
fi
echo "DSC05=$DSC05"
ls -la "$DSC05" 2>&1
dd if="$DSC05" bs=1 skip=96326532 count=32 2>&1 | od -An -tx1 -v
echo "expected(m14 patched): e8 29 27 f0 c9 04 80 52 09 31 0d b9 49 00 80 52 09 35 0d b9 29 00 80 52 09 39 0d b9 c0 03 5f d6"
echo "expected(stock orig) : ff 83 13 d1 e0 13 00 f9 bc 00 80 52 a8 a3 01 d1 14 01 1c aa 19 09 80 d2 59 09 c0 f2 28 6f 00 91"
echo "--- DSC05 GetterA return load (m17: expect 40 00 80 52 = mov w0,#2) ---"
dd if="$DSC05" bs=1 skip=$((0x5bd8af0)) count=4 2>&1 | od -An -tx1 -v
echo "--- DSC05 GetterB return load (m17: expect 20 00 80 52 = mov w0,#1) ---"
dd if="$DSC05" bs=1 skip=$((0x5be2e48)) count=4 2>&1 | od -An -tx1 -v
DSC13=""
for c in /System/Cryptexes/OS/System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64.13 /System/Library/dyld/dyld_shared_cache_arm64.13 /System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64.13; do
  [ -e "$c" ] && DSC13="$c"
done
echo "DSC13=$DSC13"
echo "--- DSC13 isMaverick entry (mav13: expect 20 00 80 52 c0 03 5f d6) ---"
dd if="$DSC13" bs=1 skip=$((0x4d58078)) count=8 2>&1 | od -An -tx1 -v
echo "--- DSC13 sibling loads (m17: numQMI expect 60 00 80 52 | type expect 60 00 80 52 | qmisup expect 20 00 80 52) ---"
dd if="$DSC13" bs=1 skip=$((0x4d5a4f0)) count=4 2>&1 | od -An -tx1 -v
dd if="$DSC13" bs=1 skip=$((0x4d5a664)) count=4 2>&1 | od -An -tx1 -v
dd if="$DSC13" bs=1 skip=$((0x4d5776c)) count=4 2>&1 | od -An -tx1 -v

echo "===== IODeviceTree: multi-touch@0 exact node ====="
ioreg -p IODeviceTree -r -n "multi-touch@0" -l -w 0 2>&1 | head -40
ioreg -p IODeviceTree -r -n "display-pmu" -l -w 0 2>&1 | head -20

echo "===== IODeviceTree: multi-touch / display-pmu nodes ====="
ioreg -p IODeviceTree -l -w 0 2>/dev/null | grep -iE "multi-touch|display-pmu" -A8 -B2 | head -80

echo "===== AppleMultitouchN1SPI instances ====="
ioreg -r -c AppleMultitouchN1SPI -l -w 0 2>&1 | head -60

echo "===== AppleChestnutDisplayPMU subtree ====="
ioreg -r -c AppleChestnutDisplayPMU -l -w 0 2>&1 | head -80

echo "===== DisplayPMUFunction services ====="
ioreg -l -w 0 2>/dev/null | grep -i "DisplayPMUFunction" | head

echo "===== multitouch grep (both spellings) ====="
ioreg -l -w 0 2>/dev/null | grep -iE "multi-touch|multitouch" | head -30

echo "===== IOHIDDevice list ====="
ioreg -r -c IOHIDDevice -l -w 0 2>/dev/null | grep -E '\+-o|Product|PrimaryUsage|IONameMatched' | head -40

echo "===== firmware dir + merge keys in J71s.mtprops ====="
ls -la /usr/share/firmware/multitouch/
grep -a -o "C1F5C,[12]" /usr/share/firmware/multitouch/J71s.mtprops 2>&1 | sort | uniq -c

echo "===== /tmp ====="
ls -la /tmp/ 2>&1 | head -30

echo "===== CrashReporter (newest) ====="
ls -lt /var/mobile/Library/Logs/CrashReporter/ 2>&1 | head -15

LOG_BIN=""
for c in /usr/bin/log /bin/log /usr/local/bin/log; do
  [ -x "$c" ] && LOG_BIN="$c"
done
echo "===== log binary discovery: LOG_BIN=${LOG_BIN:-none} ====="

echo "===== log show: multitouch/chestnut (last 15m) ====="
if [ -n "$LOG_BIN" ]; then
  "$LOG_BIN" show --last 15m --style compact --predicate 'eventMessage CONTAINS[c] "multitouch" OR eventMessage CONTAINS[c] "multi-touch" OR eventMessage CONTAINS[c] "chestnut" OR eventMessage CONTAINS[c] "mtprops" OR eventMessage CONTAINS[c] "digitizer" OR eventMessage CONTAINS[c] "DisplayPMU"' 2>&1 | head -80
fi

echo "===== log show: commcenter/qmi/baseband (last 15m) ====="
if [ -n "$LOG_BIN" ]; then
  "$LOG_BIN" show --last 15m --style compact --predicate 'process == "CommCenter" OR eventMessage CONTAINS[c] "qmi" OR eventMessage CONTAINS[c] "baseband"' 2>&1 | head -60
fi

echo "===== END DEVICE ====="
DEVICE_EOS

# --- boot syslog capture (user reboots the phone during this) ---
if command -v idevicesyslog >/dev/null 2>&1; then
  idevicesyslog > "$BOOTLOG" 2>&1 &
  SYSLOG_PID=$!
  sleep 2
  echo ""
  echo ">>> syslog capture RUNNING. NOW reboot the iPhone."
  echo ">>> Wait until the Hello screen is fully up, count to 30, THEN press ENTER <<<"
  read -r _
  sleep 2
  kill "$SYSLOG_PID" 2>/dev/null
  SYSLOG_PID=""
else
  echo "[idevicesyslog not found — skipping boot capture]"
  : > "$BOOTLOG"
fi

# --- USB SSH tunnel + device dump ---
sleep 5
if command -v iproxy >/dev/null 2>&1; then
  pkill -f iproxy 2>/dev/null || true
  sleep 1
  iproxy 2222 22 >/dev/null 2>&1 &
  IPROXY_PID=$!
  sleep 2
fi

echo "" >> "$OUT"
echo "===== DEVICE DUMP (via SSH) =====" >> "$OUT"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -p 2222 root@127.0.0.1"
if command -v sshpass >/dev/null 2>&1; then
  SSH_OK=0
  for attempt in $(seq 1 24); do
    if SSHPASS=alpine sshpass -e ssh $SSH_OPTS true 2>/dev/null; then SSH_OK=1; break; fi
    echo ">> SSH not ready yet (attempt $attempt/24), waiting 5s..."
    sleep 5
  done
  if [ "$SSH_OK" = 1 ]; then
    SSHPASS=alpine sshpass -e ssh $SSH_OPTS sh -s < "$DEV_SCRIPT" >> "$OUT" 2>&1 \
      || echo "[SSH dump failed]" >> "$OUT"
  else
    echo "[SSH FAILED after 2 min of retries — is sshd up on the phone?]" >> "$OUT"
  fi
else
  echo ">>> When asked, SSH password is: alpine"
  ssh $SSH_OPTS sh -s < "$DEV_SCRIPT" >> "$OUT" 2>&1 \
    || echo "[SSH FAILED — is the phone on Hello screen with sshd up?]" >> "$OUT"
fi

# --- boot log grep ---
{
  echo ""
  echo "===== BOOTLOG grep (multitouch/chestnut/qmi/commcenter/baseband) ====="
  echo "--- driver/kernel lines (multitouch/chestnut/power) ---"
  grep -iE "multitouch|multi-touch|mtprops|power_ana|chestnut|C1F5C|DisplayPMU" "$BOOTLOG" 2>/dev/null | grep -vE "libPCITransport" | head -60
  echo "--- commcenter/qmi/baseband (spam-filtered) ---"
  grep -iE "commcenter|qmi|baseband" "$BOOTLOG" 2>/dev/null | grep -vE "libPCITransport|readAsync|readInternal|generateCallback|task::|bind::|th::|bh::" | head -40
  echo "----- end bootlog grep -----"
} >> "$OUT" 2>&1

echo ""
echo "DONE. Paste the content of this file back:"
echo "  $OUT"
echo "(full boot syslog saved separately in: $BOOTLOG)"
