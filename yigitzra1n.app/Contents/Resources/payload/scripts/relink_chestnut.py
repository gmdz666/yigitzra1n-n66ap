#!/usr/bin/env python3
"""Graft AppleChestnutDisplayPMU (touch-controller analog PMU driver,
IONameMatch display-pmu,chestnut) from the 15.8.8 N66 kernelcache into
the 16.7.16 ipad6f kernelcache.

Why: the ipad6f kernelcache has no Chestnut driver, so the N66 touch
controller's function-power_ana rail (display-pmu) is never driven and
the digitizer stays dead even though the multitouch driver binds.

Victim: AppleDiskImages2 is evicted to make room. It is a pure
IOResources service kext for kernel disk-image mounting (no hardware
personality; Cryptex/APFS boot paths do not use it), so eviction is a
runtime no-op on N66AP. (AppleALSColorSensor would also never bind on
N66, but its __DATA segment is too small for the 16.7.16 donor's
__DATA page-offset layout.)

Mechanism follows relink_baseband_mav13.py (segment copy, ADRP fix,
KASLR pointer translation via donor kaslr list + symtab name mapping +
dep-kext segment ranges, prelink XML transplant with ID preservation),
trimmed to a single donor kext. Runs BEFORE the mav13 graft in
03_build_kernel.py; the victim ranges are disjoint from mav13's
evictions/placements and the __PRELINK_TEXT header chain is pad-filled
across the victim slot so mav13's whole-segment chain walk stays valid.
"""
from __future__ import annotations

import argparse
import base64
import re
import struct
import sys
import zlib
from collections import deque
from pathlib import Path

import pyimg4

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import relink_cs42l71 as rl
import relink_baseband_mav13 as mav

ROOT_DIR = SCRIPT_DIR.parent

IPHONE10_IPSW_URL = (
    "https://updates.cdn-apple.com/2025FallFCS/fullrestores/122-76738/"
    "B6C604B4-548E-401F-BBFF-916E3FFDF235/iPhone_5.5_P3_16.7.16_20H392_Restore.ipsw"
)
DONOR_MEMBER = "kernelcache.release.iphone10"

DONOR_BID = "com.apple.driver.AppleChestnutDisplayPMU"
VICTIM_BID = "com.apple.driver.AppleDiskImages2"
DEP_KEXTS = ["com.apple.driver.AppleARMPlatform"]
SEG_NAMES = ("__TEXT", "__TEXT_EXEC", "__DATA", "__DATA_CONST")


def align64(v: int) -> int:
    return (v + 63) & ~63


def align_up(v: int, a: int) -> int:
    return (v + a - 1) & ~(a - 1)


def unwrap_fat(data: bytes) -> bytes:
    """kernelcache.release.iphone10 decompresses to a FAT Mach-O on some
    pyimg4 versions; slice out the arm64 arch if so."""
    if len(data) >= 8 and data[:4] == b"\xca\xfe\xba\xbe":
        n = struct.unpack_from(">I", data, 4)[0]
        for i in range(n):
            cpu, _sub, off, size, _al = struct.unpack_from(">IIIII", data, 8 + i * 20)
            if cpu == 0x0100000C:
                return data[off : off + size]
        raise ValueError("no arm64 slice in FAT kernelcache")
    return data


def ensure_donor_macho(cache_dir: Path) -> bytes:
    """Fetch kernelcache.release.iphone10 (16.7.16) via HTTP Range from
    the iPhone8 IPSW, mirroring relink_baseband_mav13.py's donor fetch.
    The 16.7.16 donor is required (not 15.8.8 kc15): AppleARMPlatform
    segment layouts must match the ipad6f dst for pointer translation.
    """
    cache_dir.mkdir(parents=True, exist_ok=True)
    macho_p = cache_dir / "kernelcache.iphone10.macho"
    if macho_p.exists() and macho_p.stat().st_size > 40_000_000:
        return macho_p.read_bytes()

    im4p_p = cache_dir / DONOR_MEMBER
    if not im4p_p.exists():
        print("[*] Fetching kernelcache.release.iphone10 via HTTP Range from Apple CDN...")
        total_sz = mav.fetch_head_size(IPHONE10_IPSW_URL)
        tail_len = min(262144, total_sz)
        tail = mav.fetch_range(IPHONE10_IPSW_URL, total_sz - tail_len, tail_len)
        eocd = tail.rfind(b"PK\x05\x06")
        if eocd < 0:
            raise RuntimeError("ZIP EOCD not found in iPhone8 IPSW")
        cd_size, cd_off = struct.unpack_from("<II", tail, eocd + 12)
        if cd_off == 0xFFFFFFFF or cd_size == 0xFFFFFFFF:
            z64 = tail.rfind(b"PK\x06\x06", 0, eocd)
            if z64 < 0:
                raise RuntimeError("ZIP64 EOCD not found in iPhone8 IPSW")
            cd_size64, cd_off64 = struct.unpack_from("<QQ", tail, z64 + 40)
            if cd_size == 0xFFFFFFFF:
                cd_size = cd_size64
            if cd_off == 0xFFFFFFFF:
                cd_off = cd_off64
        cd = mav.fetch_range(IPHONE10_IPSW_URL, cd_off, cd_size)
        pos = 0
        found = None
        while pos + 46 <= len(cd):
            if cd[pos : pos + 4] != b"PK\x01\x02":
                break
            comp_method, _, _, _, comp_sz, uncomp_sz, fn_len, ex_len, cm_len = struct.unpack_from(
                "<HHHIIIHHH", cd, pos + 10
            )
            lh_off = struct.unpack_from("<I", cd, pos + 42)[0]
            name = cd[pos + 46 : pos + 46 + fn_len]
            ex = cd[pos + 46 + fn_len : pos + 46 + fn_len + ex_len]
            if lh_off == 0xFFFFFFFF or comp_sz == 0xFFFFFFFF or uncomp_sz == 0xFFFFFFFF:
                ep = 0
                while ep + 4 <= len(ex):
                    eid, elen = struct.unpack_from("<HH", ex, ep)
                    if eid == 1:
                        vals = list(struct.unpack_from(f"<{elen//8}Q", ex, ep + 4))
                        if uncomp_sz == 0xFFFFFFFF and vals:
                            uncomp_sz = vals.pop(0)
                        if comp_sz == 0xFFFFFFFF and vals:
                            comp_sz = vals.pop(0)
                        if lh_off == 0xFFFFFFFF and vals:
                            lh_off = vals.pop(0)
                        break
                    ep += 4 + elen
            if name == DONOR_MEMBER.encode():
                found = (comp_method, comp_sz, lh_off)
                break
            pos += 46 + fn_len + ex_len + cm_len
        if not found:
            raise RuntimeError(f"{DONOR_MEMBER} not found in iPhone8 IPSW CD")
        comp_method, comp_sz, lh_off = found
        lhdr = mav.fetch_range(IPHONE10_IPSW_URL, lh_off, 64)
        l_fn, l_ex = struct.unpack_from("<HH", lhdr, 26)
        raw_comp = mav.fetch_range(IPHONE10_IPSW_URL, lh_off + 30 + l_fn + l_ex, comp_sz)
        raw_im4p = zlib.decompress(raw_comp, -15) if comp_method == 8 else raw_comp
        im4p_p.write_bytes(raw_im4p)

    im = pyimg4.IM4P(im4p_p.read_bytes())
    im.payload.decompress()
    data = unwrap_fat(bytes(im.payload.data))
    macho_p.write_bytes(data)
    return data


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--kc-dst", required=True, help="Input 16.7.16 ipad6f Mach-O (after CS35/CS42 relink)")
    ap.add_argument("--kc-src", default="", help="Optional donor Mach-O override (default: auto-fetch iphone10 16.7.16)")
    ap.add_argument("--out", required=True, help="Output Mach-O path")
    args = ap.parse_args()

    dst_raw = Path(args.kc_dst).read_bytes()
    out = bytearray(dst_raw)
    src = Path(args.kc_src).read_bytes() if args.kc_src else ensure_donor_macho(ROOT_DIR / ".cache" / "iphone10_donor")
    src = unwrap_fat(src)

    m_dst = rl.parse_macho(dst_raw)
    m_src = rl.parse_macho(src)
    pl_dst, raw_pl_dst, _, prelink_sec_dst = rl.load_prelink_info(dst_raw, m_dst["segs"])
    pl_src, raw_pl_src, _, _ = rl.load_prelink_info(src, m_src["segs"])
    syms_dst, _ = rl.load_symtab(dst_raw, m_dst["symtab"])
    syms_src, v2s_src = rl.load_symtab(src, m_src["symtab"])

    by_bid_dst = {it.get("CFBundleIdentifier"): it for it in pl_dst["_PrelinkInfoDictionary"]}
    assert DONOR_BID not in by_bid_dst, "Destination already contains chestnut"
    assert VICTIM_BID in by_bid_dst, "Victim missing in destination"
    for it in pl_dst["_PrelinkInfoDictionary"]:
        bid = it.get("CFBundleIdentifier", "")
        if bid == VICTIM_BID:
            continue
        assert VICTIM_BID not in (it.get("OSBundleLibraries") or {}), f"{bid} depends on victim"

    donor = mav.get_kext_info(src, m_src, pl_src, DONOR_BID)
    victim = mav.get_kext_info(dst_raw, m_dst, pl_dst, VICTIM_BID)

    dep_seg_ranges = []
    for dep_bid in DEP_KEXTS:
        ks_s = mav.get_kext_info(src, m_src, pl_src, dep_bid)
        ks_d = mav.get_kext_info(dst_raw, m_dst, pl_dst, dep_bid)
        for sn in SEG_NAMES:
            if sn in ks_s["segs"] and ks_s["segs"][sn]["vmsize"] > 0:
                s_seg = ks_s["segs"][sn]
                d_seg = ks_d["segs"][sn]
                if s_seg["vmsize"] == d_seg["vmsize"] and s_seg["filesize"] == d_seg["filesize"]:
                    dep_seg_ranges.append((s_seg["va"], s_seg["vmsize"], d_seg["va"], dep_bid, sn))
                else:
                    # Donor/dst built from different OS versions: segment
                    # layouts may differ, so delta mapping is unsafe.
                    # External refs fall back to symtab name mapping in
                    # translate_va (which still asserts resolvability).
                    print(f"  [!] dep seg size mismatch {dep_bid}:{sn} "
                          f"(donor vmsize=0x{s_seg['vmsize']:x} vs dst 0x{d_seg['vmsize']:x}); symtab-only")

    pt_base_dst = [s["vmaddr"] for s in m_dst["segs"] if s["segname"] == "__PRELINK_TEXT"][0]
    pt_base_src = [s["vmaddr"] for s in m_src["segs"] if s["segname"] == "__PRELINK_TEXT"][0]

    # Placements: __TEXT takes the victim's header-chain slot head;
    # exec/data segments go page-aligned inside the victim's ranges
    # with the donor segment's low-12 page offset preserved (keeps the
    # simple ADRP fix path wherever possible).
    placements = {"__TEXT": victim["load_addr"]}
    for sn in ("__TEXT_EXEC", "__DATA_CONST", "__DATA"):
        vs = victim["segs"][sn]
        ds = donor["segs"][sn]
        assert ds["vmsize"] > 0, f"donor missing {sn}"
        p = vs["va"] + (((ds["va"] & 0xFFF) - (vs["va"] & 0xFFF)) & 0xFFF)
        assert p + ds["vmsize"] <= vs["va"] + vs["vmsize"], f"victim {sn} too small"
        placements[sn] = p

    victim_text_fsz = victim["segs"]["__TEXT"]["filesize"]
    donor_text_fsz = donor["segs"]["__TEXT"]["filesize"]
    chain_remainder = align64(victim_text_fsz) - align64(donor_text_fsz)
    assert chain_remainder >= 0 and (chain_remainder == 0 or chain_remainder >= 0x80), (
        f"bad header-chain remainder {chain_remainder:#x}"
    )

    # Zero victim exec/data regions; collect kaslr ranges to drop.
    evict_kaslr_ranges = []
    for sn in ("__TEXT_EXEC", "__DATA", "__DATA_CONST"):
        seg = victim["segs"].get(sn)
        if seg and seg["filesize"] > 0:
            fo = rl.va_to_off(m_dst["segs"], seg["va"])
            out[fo : fo + seg["filesize"]] = b"\x00" * seg["filesize"]
            if sn in ("__DATA", "__DATA_CONST"):
                evict_kaslr_ranges.append((seg["va"] - pt_base_dst, seg["va"] + seg["vmsize"] - pt_base_dst))

    def translate_va(val: int) -> int:
        for sn in SEG_NAMES:
            s = donor["segs"][sn]
            if s["va"] <= val < s["va"] + s["vmsize"]:
                return placements[sn] + (val - s["va"])
        if val in v2s_src:
            for sym_name in v2s_src[val]:
                if sym_name in syms_dst and syms_dst[sym_name] != 0:
                    return syms_dst[sym_name]
        for s_va, s_vms, d_va, dep_bid, dep_sn in dep_seg_ranges:
            if s_va <= val < s_va + s_vms:
                return d_va + (val - s_va)
        raise RuntimeError(f"Unresolved donor VA 0x{val:016x}")

    raw_ks = base64.b64decode(pl_src["_PrelinkLinkKASLROffsets"])
    cnt_ks = struct.unpack_from("<I", raw_ks, 0)[0]
    src_kaslr_vas = sorted(pt_base_src + o for o in struct.unpack_from(f"<{cnt_ks}I", raw_ks, 4))

    new_kaslr_offs = []

    dk = donor
    t_va = placements["__TEXT"]
    te_va = placements["__TEXT_EXEC"]
    dc_va = placements["__DATA_CONST"]
    d_va = placements["__DATA"]

    t_fo = rl.va_to_off(m_dst["segs"], t_va)
    te_fo = rl.va_to_off(m_dst["segs"], te_va)
    dc_fo = rl.va_to_off(m_dst["segs"], dc_va)
    d_fo = rl.va_to_off(m_dst["segs"], d_va)
    assert all(x is not None for x in (t_fo, te_fo, dc_fo, d_fo)), "Unmapped placement"

    s_t = dk["segs"]["__TEXT"]
    s_te = dk["segs"]["__TEXT_EXEC"]
    s_dc = dk["segs"]["__DATA_CONST"]
    s_d = dk["segs"]["__DATA"]

    buf_t = bytearray(src[rl.va_to_off(m_src["segs"], s_t["va"]) : rl.va_to_off(m_src["segs"], s_t["va"]) + s_t["filesize"]])
    buf_te = bytearray(src[rl.va_to_off(m_src["segs"], s_te["va"]) : rl.va_to_off(m_src["segs"], s_te["va"]) + s_te["filesize"]])
    buf_dc = bytearray(src[rl.va_to_off(m_src["segs"], s_dc["va"]) : rl.va_to_off(m_src["segs"], s_dc["va"]) + s_dc["filesize"]])
    buf_d = bytearray(s_d["vmsize"])
    src_d_fo = rl.va_to_off(m_src["segs"], s_d["va"])
    buf_d[: s_d["filesize"]] = src[src_d_fo : src_d_fo + s_d["filesize"]]

    # ADRP fix in exec code (adapted from relink_baseband_mav13.py).
    orig_te_raw = bytes(buf_te)
    orig_te_len = len(orig_te_raw)
    patched_consumers = {}
    adrp_fixed = 0
    for off in range(0, orig_te_len, 4):
        w = struct.unpack_from("<I", orig_te_raw, off)[0]
        if (w & 0x9F000000) != 0x90000000:
            continue
        old_pc = s_te["va"] + off
        new_pc = te_va + off
        rd = w & 31
        imm = (((w >> 5) & 0x7FFFF) << 2) | ((w >> 29) & 3)
        if imm & (1 << 20):
            imm -= 1 << 21
        old_tpage = (old_pc & ~0xFFF) + (imm << 12)

        hit_sn = None
        for sn in SEG_NAMES:
            seg = dk["segs"][sn]
            if seg["va"] < old_tpage + 0x1000 and (seg["va"] + seg["vmsize"]) > old_tpage:
                hit_sn = sn
                break
        assert hit_sn is not None, f"External ADRP at 0x{old_pc:x}"

        old_seg_va = dk["segs"][hit_sn]["va"]
        new_seg_va = placements[hit_sn]
        if (old_seg_va & 0xFFF) == (new_seg_va & 0xFFF):
            new_tpage = old_tpage + (new_seg_va - old_seg_va)
            struct.pack_into("<I", buf_te, off, mav.encode_adrp(new_pc, new_tpage, rd))
            adrp_fixed += 1
        else:
            q = deque([off + 4])
            seen = {off + 4}
            found_cons = []
            while q:
                cur = q.popleft()
                cw = struct.unpack_from("<I", orig_te_raw, cur)[0]
                assert not ((cw & 0x3A000000) == 0x28000000 and ((cw >> 5) & 31) == rd), (
                    f"Unsupported LDP/STP consumer at 0x{s_te['va']+cur:x} for ADRP 0x{old_pc:x}"
                )
                dec = mav.decode_ls_add(cw)
                if dec and dec[1] == rd:
                    found_cons.append((cur, cw, dec))
                if mav.insn_writes_reg(cw, rd):
                    continue
                succs, clob = mav.cfg_succs_and_clobber(cur, cw, rd, orig_te_len)
                if clob:
                    continue
                for s_off in succs:
                    if s_off not in seen:
                        seen.add(s_off)
                        q.append(s_off)
            assert found_cons, f"Zero consumers found for non-4K ADRP at 0x{old_pc:x}"
            target_new_pages = set()
            for c_off, c_w, dec in found_cons:
                exact_old_va = old_tpage + dec[3]
                exact_new_va = new_seg_va + (exact_old_va - old_seg_va)
                target_new_pages.add(exact_new_va & ~0xFFF)
                patched_w = mav.patch_consumer_imm(c_w, exact_new_va & 0xFFF)
                if c_off in patched_consumers:
                    assert patched_consumers[c_off] == patched_w, (
                        f"Conflicting shared consumer at 0x{s_te['va']+c_off:x}"
                    )
                else:
                    patched_consumers[c_off] = patched_w
                    struct.pack_into("<I", buf_te, c_off, patched_w)
            assert len(target_new_pages) == 1, (
                f"Cross-page multi-consumer ADRP at 0x{old_pc:x}: {[hex(p) for p in target_new_pages]}"
            )
            new_page_va = next(iter(target_new_pages))
            struct.pack_into("<I", buf_te, off, mav.encode_adrp(new_pc, new_page_va, rd))
            adrp_fixed += 1

    # Data pointer translation via donor kaslr slots.
    ptr_fixed = 0
    for sn, s_buf in (("__DATA_CONST", buf_dc), ("__DATA", buf_d)):
        seg = dk["segs"][sn]
        lo, hi = seg["va"], seg["va"] + seg["filesize"]
        new_base = placements[sn]
        for loc in src_kaslr_vas:
            if lo <= loc <= hi - 8:
                inner = loc - lo
                old_ptr = struct.unpack_from("<Q", s_buf, inner)[0]
                new_ptr = translate_va(old_ptr)
                struct.pack_into("<Q", s_buf, inner, new_ptr)
                new_kaslr_offs.append((new_base + inner) - pt_base_dst)
                ptr_fixed += 1

    kmod_inner = dk["kmod_addr"] - s_d["va"]
    struct.pack_into("<Q", buf_d, kmod_inner + 0x9C, t_va)

    # Donor Mach-O header: rewrite segment load commands for placements.
    seg_new_info = {
        "__TEXT": (t_va, len(buf_t), 0, len(buf_t)),
        "__TEXT_EXEC": (te_va, len(buf_te), te_va - t_va, len(buf_te)),
        "__DATA_CONST": (dc_va, len(buf_dc), dc_va - t_va, len(buf_dc)),
        "__DATA": (d_va, len(buf_d), d_va - t_va, s_d["filesize"]),
    }
    nc = struct.unpack_from("<I", buf_t, 16)[0]
    co = 32
    for _ in range(nc):
        c, cs = struct.unpack_from("<2I", buf_t, co)
        if c == 0x19:
            sn = buf_t[co + 8 : co + 24].split(b"\x00", 1)[0].decode("latin1")
            if sn == "__LINKEDIT":
                struct.pack_into("<4Q", buf_t, co + 24, 0, 0, 0, 0)
            elif sn in seg_new_info:
                n_vm, n_vms, n_rel, n_fsz = seg_new_info[sn]
                old_vm, _, old_fo, _ = struct.unpack_from("<4Q", buf_t, co + 24)
                nsects = struct.unpack_from("<I", buf_t, co + 64)[0]
                struct.pack_into("<4Q", buf_t, co + 24, n_vm, n_vms, n_rel, n_fsz)
                so = co + 72
                for _s in range(nsects):
                    sa, ssz, soff = struct.unpack_from("<2QI", buf_t, so + 32)
                    nsa = n_vm + (sa - old_vm)
                    nsoff = 0 if soff == 0 else (n_rel + (sa - old_vm))
                    struct.pack_into("<2QI", buf_t, so + 32, nsa, ssz, nsoff)
                    so += 80
        co += cs

    out[t_fo : t_fo + len(buf_t)] = buf_t
    # Zero the sub-page gap between donor __TEXT end and pad header.
    gap_start = t_fo + donor_text_fsz
    gap_end = t_fo + align64(donor_text_fsz)
    out[gap_start:gap_end] = b"\x00" * (gap_end - gap_start)
    if chain_remainder:
        pad_va = t_va + align64(donor_text_fsz)
        pad_fo = rl.va_to_off(m_dst["segs"], pad_va)
        out[pad_fo : pad_fo + chain_remainder] = mav.make_pad_kext_header(pad_va, chain_remainder)
    out[te_fo : te_fo + len(buf_te)] = buf_te
    out[dc_fo : dc_fo + len(buf_dc)] = buf_dc
    out[d_fo : d_fo + len(buf_d)] = b"\x00" * len(buf_d)
    out[d_fo : d_fo + s_d["filesize"]] = buf_d[: s_d["filesize"]]

    print(
        f"  [+] Grafted {DONOR_BID}: TEXT=0x{t_va:x} EXEC=0x{te_va:x} DC=0x{dc_va:x} DATA=0x{d_va:x} "
        f"(adrp={adrp_fixed}, consumers={len(patched_consumers)}, ptrs={ptr_fixed}, chain_pad={chain_remainder:#x})"
    )

    # Prelink XML: drop victim (preserving referenced IDs), append donor dict.
    upd_xml = mav.remove_kext_xml_preserving_ids(raw_pl_dst, VICTIM_BID)

    ds, de = mav.extract_kext_xml_dict(raw_pl_src, DONOR_BID)
    expanded = mav.expand_xml_ids(raw_pl_src[ds:de], raw_pl_src)
    expanded = mav.set_xml_int_key(expanded, "_PrelinkExecutableLoadAddr", placements["__TEXT"])
    expanded = mav.set_xml_int_key(expanded, "_PrelinkExecutableSourceAddr", placements["__TEXT"])
    kmod_new = placements["__DATA"] + (dk["kmod_addr"] - dk["segs"]["__DATA"]["va"])
    expanded = mav.set_xml_int_key(expanded, "_PrelinkKmodInfo", kmod_new)

    arr_k = upd_xml.find(b"<key>_PrelinkInfoDictionary</key>")
    arr_s = upd_xml.find(b"<array", arr_k)
    arr_end = mav.xml_elem_end(upd_xml, arr_s) - len(b"</array>")
    upd_xml = upd_xml[:arr_end] + expanded + upd_xml[arr_end:]

    kaslr_k = upd_xml.find(b"<key>_PrelinkLinkKASLROffsets</key>")
    d_tag = upd_xml.find(b"<data", kaslr_k)
    d_gt = upd_xml.find(b">", d_tag) + 1
    d_close = upd_xml.find(b"</data>", d_gt)

    old_kblob = base64.b64decode(upd_xml[d_gt:d_close])
    old_kcnt = struct.unpack_from("<I", old_kblob, 0)[0]
    old_koffs = struct.unpack_from(f"<{old_kcnt}I", old_kblob, 4)
    kept_koffs = [o for o in old_koffs if not any(lo <= o < hi for lo, hi in evict_kaslr_ranges)]
    merged_koffs = sorted(set(kept_koffs) | set(new_kaslr_offs))
    new_kblob = struct.pack("<I", len(merged_koffs)) + struct.pack(f"<{len(merged_koffs)}I", *merged_koffs)
    new_kb64 = base64.b64encode(new_kblob)
    upd_xml = upd_xml[:d_gt] + new_kb64 + upd_xml[d_close:]

    sec_off = prelink_sec_dst["offset"]
    sec_sz = prelink_sec_dst["size"]
    if len(upd_xml) + 1 > sec_sz:
        parsed_before = rl.parse_iocf_xml(upd_xml)
        upd_xml = re.sub(
            rb"(</(?:key|string|integer|data|dict|array|real)>|/>|<dict[^>]*>|<array[^>]*>)\s+(?=<)",
            rb"\1",
            upd_xml,
        )
        assert rl.parse_iocf_xml(upd_xml) == parsed_before, "XML compaction altered parsed plist semantics!"
    assert len(upd_xml) + 1 <= sec_sz, f"__PRELINK_INFO overflow: {len(upd_xml)+1} > {sec_sz}"
    out[sec_off : sec_off + sec_sz] = upd_xml + b"\x00" * (sec_sz - len(upd_xml))

    verify_output(bytes(out), len(dst_raw))
    Path(args.out).write_bytes(out)
    print(
        f"  [+] Chestnut graft verified & written: {args.out} ({len(out)} B, "
        f"KASLR {old_kcnt} -> {len(merged_koffs)})"
    )


def verify_output(buf: bytes, expected_len: int) -> None:
    assert len(buf) == expected_len, f"File size changed: {len(buf)} != {expected_len}"
    m = rl.parse_macho(buf)
    pl, raw_pl, _, _ = rl.load_prelink_info(buf, m["segs"])

    defined_ids = set(re.findall(rb'\bID="([^"]+)"', raw_pl))
    used_idrefs = set(re.findall(rb'\bIDREF="([^"]+)"', raw_pl))
    dangling = used_idrefs - defined_ids
    assert not dangling, f"Dangling XML IDREFs: {dangling}"

    by_bid = {it.get("CFBundleIdentifier"): it for it in pl["_PrelinkInfoDictionary"]}
    assert DONOR_BID in by_bid, "Missing chestnut in output __PRELINK_INFO"
    assert VICTIM_BID not in by_bid, "Victim still in output __PRELINK_INFO"

    # Whole-segment header chain walk (same discipline as mav13 verify).
    s_pt = [s for s in m["segs"] if s["segname"] == "__PRELINK_TEXT"][0]
    sec_pt = s_pt["sects"][0]
    cur = sec_pt["addr"]
    end = cur + sec_pt["size"]
    while cur < end:
        fo = rl.va_to_off(m["segs"], cur)
        magic, _, _, ftype, ncmds, sizeofcmds = struct.unpack_from("<6I", buf, fo)
        if magic == 0:
            assert all(b == 0 for b in buf[fo : fo + (end - cur)]), "Nonzero tail after header chain"
            break
        assert magic == 0xFEEDFACF and ftype == 11, f"Bad header in walk at 0x{cur:x}"
        co = fo + 32
        t_sz = 0
        split = False
        for cmd_idx in range(ncmds):
            c, cs = struct.unpack_from("<2I", buf, co)
            if c == 0x1E:
                split = True
            elif c == 0x19:
                sn = buf[co + 8 : co + 24].split(b"\x00", 1)[0].decode("latin1")
                va, _, _, fsz = struct.unpack_from("<4Q", buf, co + 24)
                if cmd_idx == 0 and sn == "__LINKEDIT" and va == 0 and fsz == 0:
                    break
                if sn == "__TEXT":
                    t_sz = fsz
            co += cs
        assert not t_sz or split, f"Missing split info at 0x{cur:x}"
        step = ((t_sz if t_sz else sizeofcmds) + 63) & ~63
        cur += step

    raw_k = base64.b64decode(pl["_PrelinkLinkKASLROffsets"])
    kcnt = struct.unpack_from("<I", raw_k, 0)[0]
    koffs = struct.unpack_from(f"<{kcnt}I", raw_k, 4)
    for o in koffs:
        va = s_pt["vmaddr"] + o
        fo = rl.va_to_off(m["segs"], va)
        assert fo is not None, f"Unmapped KASLR slot 0x{va:x}"
        ptr = struct.unpack_from("<Q", buf, fo)[0]
        assert any(s["vmaddr"] <= ptr < s["vmaddr"] + s["vmsize"] for s in m["segs"]) or ptr == 0, (
            f"Invalid target 0x{ptr:x} at KASLR slot 0x{va:x}"
        )


if __name__ == "__main__":
    main()
