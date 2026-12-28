#!/bin/bash
# diag_dtpart.sh — READ-ONLY raw-partition hunt from the SSH ramdisk session.
#
# Prerequisite: in ANOTHER terminal run:  ./yigitzra1n.sh ssh-ramdisk
# and let it finish booting (iproxy forwarder running). Then here:
#     ./diag_dtpart.sh
#
# Pulls GPT headers + first 4MB of disk2s1..7 / rdisk2s1..7 (the NAND
# GPT slices) plus whole-disk heads to the Mac, parses the GPT table
# (partition names/sizes), and scans each slice chunk for the split vs
# single multitouch DT patterns. NOTHING is written to the device.
cd "$(dirname "$0")" || exit 1
OUT="$PWD/diag_dtpart_out.txt"
: > "$OUT"

DEV_SCRIPT="$(mktemp /tmp/device_dtpart.XXXXXX)"
cat > "$DEV_SCRIPT" <<'DEVICE_EOS'
echo "===== DEVICE ramdisk enum v3 ====="
echo "--- disk partition probes (dd 1 block; stderr shows result) ---"
for i in 1 2 3 4 5 6 7; do
  echo "== rdisk2s$i =="
  dd if=/dev/rdisk2s$i bs=4096 count=1 of=/dev/null 2>&1
done
for d in /dev/rdisk2 /dev/rdisk1 /dev/rdisk0; do
  echo "== $d =="
  dd if=$d bs=4096 count=1 of=/dev/null 2>&1
done
echo "--- ls -l disk2 slices ---"
ls -l /dev/disk2s1 /dev/disk2s2 /dev/disk2s3 /dev/disk2s4 /dev/disk2s5 /dev/disk2s6 /dev/disk2s7 2>&1
echo "===== END DEVICE ====="
DEVICE_EOS

IPROXY_PID=""
PULLDIR="$(mktemp -d /tmp/dtpart_pull.XXXXXX)"
cleanup() { [ -n "$IPROXY_PID" ] && kill "$IPROXY_PID" 2>/dev/null; rm -f "$DEV_SCRIPT"; rm -rf "$PULLDIR"; }
trap cleanup EXIT

SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -p 2222 root@127.0.0.1"
try_ssh() { SSHPASS=alpine sshpass -e ssh $SSH_OPTS true 2>/dev/null; }
SSH_OK=0
if command -v sshpass >/dev/null 2>&1; then
  for attempt in $(seq 1 6); do
    if try_ssh; then SSH_OK=1; break; fi
    sleep 2
  done
  if [ "$SSH_OK" != 1 ] && command -v iproxy >/dev/null 2>&1; then
    echo ">> no forwarder yet — starting own iproxy 2222 -> 22"
    iproxy 2222 22 >/dev/null 2>&1 &
    IPROXY_PID=$!; sleep 2
    for attempt in $(seq 1 12); do
      if try_ssh; then SSH_OK=1; break; fi
      echo ">> SSH chua len (lan $attempt/12), cho 5s..."; sleep 5
    done
  fi
else
  echo ">> CAI sshpass truoc: brew install sshpass"
fi

{
  echo "=== diag_dtpart v3 $(date) ==="
  if [ "$SSH_OK" != 1 ]; then
    echo "[SSH FAILED — hay chac terminal kia dang chay ./yigitzra1n.sh ssh-ramdisk va da boot xong]"
    echo "===== END diag_dtpart ====="
    cat "$OUT" 2>/dev/null
    exit 0
  fi
  SSHPASS=alpine sshpass -e ssh $SSH_OPTS sh -s < "$DEV_SCRIPT" 2>&1
  echo "===== pulling GPT heads + disk2 slices (4MB each) to Mac ====="
  pull() { SSHPASS=alpine sshpass -e ssh $SSH_OPTS "dd if=$1 bs=$2 count=$3 2>/dev/null" > "$PULLDIR/$4" 2>/dev/null || true; }
  pull /dev/disk2 1024 1024 disk2.bin
  pull /dev/rdisk2 4096 256 rdisk2.bin
  pull /dev/disk0 1024 1024 disk0.bin
  pull /dev/disk1 1024 1024 disk1.bin
  for n in 1 2 3 4 5 6 7; do
    pull /dev/disk2s$n 1024 4096 disk2s$n.bin
    pull /dev/rdisk2s$n 4096 1024 rdisk2s$n.bin
  done
  python3 - "$PULLDIR" <<'PYEOF'
import os, sys, glob, struct
base = sys.argv[1]
def parse_gpt(data):
    if len(data) < 1024 or data[512:520] != b'EFI PART':
        # try 4096-byte sectors: header at LBA1 = offset 4096
        if len(data) >= 4096+92 and data[4096:4104] == b'EFI PART':
            off = 4096
        else:
            return None
    else:
        off = 512
    _rev, _hsize = struct.unpack_from('<II', data, off+8)
    entry_lba, num_entries, entry_size = struct.unpack_from('<QII', data, off+72)
    # sector size guess from header offset
    sec = off
    out = []
    start = entry_lba * sec
    for i in range(num_entries):
        e = data[start + i*entry_size: start + (i+1)*entry_size]
        if len(e) < 128 or e[0:16] == b'\x00'*16:
            continue
        first, last = struct.unpack_from('<QQ', e, 32)
        name = e[56:128].decode('utf-16-le', errors='replace').split('\x00')[0]
        out.append((i+1, name, first, last, (last-first+1)*sec))
    return out

gpt = {}
for cand in ("disk2.bin", "rdisk2.bin", "disk0.bin"):
    p = os.path.join(base, cand)
    if os.path.exists(p) and os.path.getsize(p) > 0:
        g = parse_gpt(open(p, 'rb').read())
        if g:
            gpt[cand] = g
            print(f"GPT from {cand}:")
            for idx, name, first, last, sz in g:
                print(f"  entry{idx}: {name!r} firstLBA={first} lastLBA={last} size={sz}")
            break
if not gpt:
    print("no GPT found in disk2/rdisk2/disk0 heads")
name_by_index = {}
if gpt:
    for idx, name, first, last, sz in next(iter(gpt.values())):
        name_by_index[idx] = (name, sz)

single_pat = b"multi-touch,n66,2\x00"
for path in sorted(glob.glob(os.path.join(base, "disk2s*.bin")) + glob.glob(os.path.join(base, "rdisk2s*.bin"))):
    data = open(path, 'rb').read()
    if len(data) == 0:
        continue
    bn = os.path.basename(path)
    idx = int(bn.replace("disk2s", "").replace("rdisk2s", "").replace(".bin", ""))
    gname, gsize = name_by_index.get(idx, ("?", -1))
    single = data.count(single_pat)
    split = b"multi-touch,n66\x00" in data.replace(single_pat, b"")
    print(bn, f"gpt-name={gname!r} gpt-size={gsize}", "pulled", len(data),
          "single", single, "split-present", split,
          "mt-str", data.count(b"multi-touch"),
          "IMG4", data.count(b"IMG4"), "im4p", data.count(b"im4p"),
          "first-mt-off", data.find(b"multi-touch,n66"),
          "head32", repr(data[:32]))
print("partition+GPT analysis done (empty pulls omitted)")
PYEOF
  echo "===== END diag_dtpart ====="
} >> "$OUT" 2>&1

cat "$OUT"
echo ""
echo ">>> Gui dung file nay: $OUT"
