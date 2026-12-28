
#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#include <CommonCrypto/CommonDigest.h>
#else
#include <openssl/sha.h>
#define CC_SHA256(data, len, md) SHA256((const unsigned char *)(data), (size_t)(len), (unsigned char *)(md))
typedef unsigned int CC_LONG;
#endif
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define N(a) (sizeof(a) / sizeof((a)[0]))

typedef struct {
    uint32_t v, m;
} Word;

typedef struct {
    uint64_t va, size, off;
    uint32_t prot;
} Mapping;

typedef struct {
    size_t header, header_end;
    uint64_t va, text_end;
    size_t code, code_size;
} Image;

typedef struct {
    size_t at;
    uint32_t word;
} Edit;

typedef struct {
    size_t cd, hash;
    uint32_t slots, limit, page;
} Directory;

static unsigned char *b;
static size_t length;
static Mapping maps[64];
static size_t nm;
static Edit edits[64];
static size_t ne;
static Directory dirs[8];
static size_t nd;

static void die(const char *s) {
    fprintf(stderr, "dscpatch_n71: %s\n", s);
    exit(1);
}

static int fits(uint64_t o, uint64_t n) {
    return o <= length && n <= length - o;
}

static uint32_t u32(size_t p) {
    if (!fits(p, 4)) die("truncated field");
    return (uint32_t)b[p] | ((uint32_t)b[p + 1] << 8) | ((uint32_t)b[p + 2] << 16) | ((uint32_t)b[p + 3] << 24);
}

static uint64_t u64(size_t p) {
    return u32(p) | ((uint64_t)u32(p + 4) << 32);
}

static uint32_t be32(size_t p) {
    uint32_t w = u32(p);
    return (w >> 24) | ((w >> 8) & 0xff00u) | ((w << 8) & 0xff0000u) | (w << 24);
}

static void put32(size_t p, uint32_t w) {
    if (!fits(p, 4)) die("patch outside input");
    for (unsigned i = 0; i < 4; i++) b[p + i] = (unsigned char)(w >> (i * 8));
}

static uint64_t va_of(size_t o) {
    for (size_t i = 0; i < nm; i++) {
        if (o >= maps[i].off && o - maps[i].off < maps[i].size) return maps[i].va + o - maps[i].off;
    }
    die("unmapped file offset");
    return 0;
}

static size_t offset_of(uint64_t a, size_t n) {
    for (size_t i = 0; i < nm; i++) {
        if (a >= maps[i].va && a - maps[i].va <= maps[i].size && n <= maps[i].size - (a - maps[i].va)) {
            return (size_t)(maps[i].off + a - maps[i].va);
        }
    }
    die("VM target not in input subcache");
    return 0;
}

static int mapped_exec(size_t o, size_t n) {
    for (size_t i = 0; i < nm; i++) {
        if ((maps[i].prot & 4) && o >= maps[i].off && o - maps[i].off <= maps[i].size && n <= maps[i].size - (o - maps[i].off)) {
            return 1;
        }
    }
    return 0;
}

static int image_at(size_t h, const char *want, Image *out) {
    if (!fits(h, 32) || u32(h) != 0xfeedfacf || u32(h + 4) != 0x0100000c || u32(h + 12) != 6) return 0;
    uint32_t count = u32(h + 16), bytes = u32(h + 20);
    if (count > 256 || !fits(h + 32, bytes) || !mapped_exec(h, 32 + bytes)) return 0;
    size_t p = h + 32, end = p + bytes;
    int id = 0;
    Image im = {h, end, va_of(h), 0, 0, 0};
    for (uint32_t i = 0; i < count; i++) {
        if (p > end || end - p < 8) return 0;
        uint32_t cmd = u32(p), sz = u32(p + 4);
        if (sz < 8 || (sz & 7) || sz > end - p) return 0;
        if (cmd == 0xd) {
            if (sz < 24) return 0;
            uint32_t s = u32(p + 8);
            if (s < 24 || s >= sz || !memchr(b + p + s, 0, sz - s)) return 0;
            if (!strcmp((char *)b + p + s, want)) id++;
        }
        if (cmd == 25) {
            if (sz < 72 || u32(p + 64) > (sz - 72) / 80) return 0;
            if (!strncmp((char *)b + p + 8, "__TEXT", 16)) {
                uint64_t v = u64(p + 24), sz_seg = u64(p + 48);
                if (v != im.va || sz_seg > UINT64_MAX - v) return 0;
                im.text_end = v + sz_seg;
                for (uint32_t j = 0; j < u32(p + 64); j++) {
                    size_t q = p + 72 + (size_t)j * 80;
                    uint64_t a = u64(q + 32), n = u64(q + 40);
                    if (a < v || a - v > sz_seg || n > sz_seg - (a - v)) return 0;
                    if (!strncmp((char *)b + q, "__text", 16)) {
                        if (im.code_size) return 0;
                        im.code = offset_of(a, (size_t)n);
                        im.code_size = (size_t)n;
                    }
                }
            }
        }
        p += sz;
    }
    if (p != end || id != 1 || !im.code_size || !mapped_exec(im.code, im.code_size)) return 0;
    *out = im;
    return 1;
}

static int find_image(const char *name, Image *out) {
    size_t hits = 0;
    for (size_t i = 0; i < nm; i++) {
        if (maps[i].prot & 4) {
            size_t begin = (size_t)maps[i].off, end = begin + (size_t)maps[i].size;
            for (size_t p = (begin + 3) & ~(size_t)3; p + 32 <= end; p += 4) {
                if (u32(p) == 0xfeedfacf) {
                    Image im;
                    if (image_at(p, name, &im)) {
                        *out = im;
                        hits++;
                    }
                }
            }
        }
    }
    if (hits > 1) die("ambiguous target image");
    return hits == 1;
}

static size_t match_sig(Image im, const Word *sig, size_t count, const char *name) {
    size_t hits = 0, found = 0;
    if (count > im.code_size / 4) die("code section too small");
    for (size_t p = im.code; p <= im.code + im.code_size - count * 4; p += 4) {
        size_t i = 0;
        for (; i < count; i++) {
            if ((u32(p + i * 4) & sig[i].m) != sig[i].v) break;
        }
        if (i == count) {
            hits++;
            found = p;
        }
    }
    if (hits != 1) {
        fprintf(stderr, "dscpatch_n71: %s: expected 1 signature, found %zu\n", name, hits);
        exit(1);
    }
    return found;
}

static uint64_t page_of(uint32_t w, uint64_t pc) {
    int64_t v = (((w >> 5) & 0x7ffff) << 2) | ((w >> 29) & 3);
    if (v & (1 << 20)) v -= 1 << 21;
    return (pc & ~UINT64_C(4095)) + (uint64_t)(v * 4096);
}

static uint64_t target_of(uint32_t w, uint64_t pc) {
    int64_t v = w & 0x3ffffff;
    if (v & (1 << 25)) v -= 1 << 26;
    return pc + (uint64_t)(v * 4);
}

static uint32_t branch_ins(uint64_t from, uint64_t to, int cond) {
    int64_t d = (int64_t)to - (int64_t)from;
    unsigned bits = cond < 0 ? 26 : 19;
    if (d % 4 || d / 4 < -(INT64_C(1) << (bits - 1)) || d / 4 >= (INT64_C(1) << (bits - 1))) die("branch out of range");
    uint32_t v = (uint32_t)(d / 4) & ((1u << bits) - 1);
    return cond < 0 ? (0x14000000u | v) : (0x54000000u | (v << 5) | (unsigned)cond);
}

static void add_edit(size_t at, uint32_t word) {
    if (ne == N(edits) || !mapped_exec(at, 4)) die("invalid code edit");
    for (size_t i = 0; i < ne; i++) {
        if (edits[i].at == at) die("overlapping edit");
    }
    edits[ne++] = (Edit){at, word};
}

static const Word radio_sig[] = {
    {0xf94001cbu, 0xffffffffu}, {0xf85983acu, 0xffffffffu}, {0xeb0c017fu, 0xffffffffu}, {0x54000001u, 0xff00001fu},
    {0x7100153fu, 0xffffffffu}, {0x54000000u, 0xff00001fu}, {0x7100155fu, 0xffffffffu}, {0x54000000u, 0xff00001fu},
    {0x6b09015fu, 0xffffffffu}, {0x54000000u, 0xff00001fu}, {0x3400000au, 0xff00001fu}, {0x34000009u, 0xff00001fu},
    {0x90000009u, 0x9f00001fu}, {0xb900013fu, 0xffc003ffu},
    {0x90000009u, 0x9f00001fu}, {0xb900013fu, 0xffc003ffu},
    {0x90000009u, 0x9f00001fu}, {0xb900013fu, 0xffc003ffu},
    {0xb900011fu, 0xffc003ffu}, {0x14000000u, 0xfc000000u},
};

static const Word j128_sig[] = {
    {0x90000008u, 0x9f00001fu}, {0x528004c9u, 0xffffffffu}, {0xb9000109u, 0xffc003ffu},
    {0x90000008u, 0x9f00001fu}, {0x52800049u, 0xffffffffu}, {0x14000000u, 0xfc000000u},
};

/* __TelephonyRadiosDetermineRadio prologue (DSC copy, same code bytes). */
static const Word determine_entry_sig[] = {
    {0xa9ba6ffcu, 0xffffffffu}, {0xa90167fau, 0xffffffffu},
    {0xa9025ff8u, 0xffffffffu}, {0xa90357f6u, 0xffffffffu},
    {0xa9044ff4u, 0xffffffffu}, {0xa9057bfdu, 0xffffffffu},
    {0x910143fdu, 0xffffffffu}, {0xd11383ffu, 0xffffffffu}
};

/* Capability board-init prologue (DSC05): huge-frame fn taking the
 * board-id string in x0; maps it to the capability globals on the
 * telephony data page (board id @+0xd30, ipc enum @+0xd34, maverick
 * flag @+0xd38). On the iPad5 DSC the board string matches no phone
 * case, so all three stay 0: getNumQMIInstances()==0 and the QMI
 * pool is never built, even with DetermineRadio stamped and
 * isMaverick() forced in DSC13. Force the product-38 Maverick PCIe
 * triple (the J128AP profile case) at this fn's entry instead. */
static const Word capinit_sig[] = {
    {0xd11383ffu, 0xffffffffu}, /* sub sp, sp, #0x4e0 */
    {0xf90013e0u, 0xffffffffu}, /* str x0, [sp, #0x20] (board string) */
    {0x528000bcu, 0xffffffffu}, /* mov w28, #5 */
};

/* Capability getters (DSC05 libTelephonyUtilDynamic): dispatch_once-
 * guarded raw reads of the globals above (ipc enum @+0xd34, maverick
 * flag @+0xd38). m14 forces the board-init entry, but that only helps
 * if the init block actually runs on the hybrid; device evidence
 * (CommCenter "Unknown device type", IMEI ready=0 despite mav13)
 * shows the enum still reads 0. Force the return loads instead and
 * keep the once-init path (and its side effects) intact. */
static const Word capget_enum_sig[] = { /* ipc-enum getter, image +0x1ad4 */
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0x90272a28u, 0xffffffffu}, /* adrp x8, globals */
    {0xf946ad08u, 0xffffffffu}, /* ldr x8, [x8, #0xd58] (once token) */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x540000a1u, 0xffffffffu}, /* b.ne slow path */
    {0x90272a28u, 0xffffffffu}, /* adrp x8, globals */
    {0xb94d3500u, 0xffffffffu}, /* ldr w0, [x8, #0xd34] (ipc enum) */
};

static const Word capget_flag_sig[] = { /* maverick-flag getter, image +0xbe2c */
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0xd02729c8u, 0xffffffffu}, /* adrp x8, globals */
    {0xf946ad08u, 0xffffffffu}, /* ldr x8, [x8, #0xd58] (once token) */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x540000a1u, 0xffffffffu}, /* b.ne slow path */
    {0xd02729c8u, 0xffffffffu}, /* adrp x8, globals */
    {0xb94d3900u, 0xffffffffu}, /* ldr w0, [x8, #0xd38] (maverick flag) */
};

/* libATCommandStudioDynamic qmi::Client connect path: after the
 * xpc-connection type check, an imported no-arg predicate gates client
 * creation; tbz w0,#0 jumps to the "device does not support QMI" log
 * path which returns WITHOUT resuming/cancelling the freshly created
 * mach-service connection. createWithQueue then releases that sole
 * reference on a still-suspended connection -> libxpc traps with
 * "Release of last reference on a suspended connection"
 * (CommCenter EXC_BREAKPOINT in QMICDMASettingsHandler, first boot).
 * On N66AP the predicate is false (hybrid iPad5 DSC + forced J128AP
 * telephony profile), so force the supported path at this sole gate. */
static const Word atc_sig[] = {
    {0xeb18001fu, 0xffffffffu}, /* cmp x0, x24 */
    {0x54000001u, 0xff00001fu}, /* b.ne epilogue */
    {0x94000000u, 0xfc000000u}, /* bl supports-QMI predicate */
    {0x36000000u, 0x7f00001fu}, /* tbz w0, #0, unsupported */
    {0xf9400268u, 0xffffffffu}, /* ldr x8, [x19] */
};

static void patch_atc_n71(Image im) {
    size_t ctx = match_sig(im, atc_sig, N(atc_sig), "QMI client unsupported-device gate");
    add_edit(ctx + 12, 0xd503201fu); /* nop tbz -> supported path */
    printf("[+] DSC ATCommandStudio: QMI support gate forced [n66-atc-qmi; gate fileoff=+0x%zx]\n",
           ctx + 12);
}

/* libBasebandCapabilities capabilities::bb::radio::isMaverick() (DSC13):
 * cached-bool getter; the one-shot init compares a board-capability
 * query result against 1. On the iPad5-DSC hybrid that query fails, so
 * the predicate is false system-wide: the ATCommandStudio QMI gate
 * (DSC09) and the DSC31 profile/singleton selectors that branch on
 * isMaverick() all take the non-Maverick path, QMIClientPool is never
 * constructed, and activation cannot read baseband identity. The N66AP
 * hardware IS Maverick (MDM9635M), so force the predicate true at its
 * entry instead of chasing every consumer. The DSC09 ATC NOP and the
 * DSC31 pool guard stay as belt-and-suspenders. */
static const Word mav_sig[] = {
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0x90000008u, 0x9f00001fu}, /* adrp x8, once-token page */
    {0xf942a108u, 0xffffffffu}, /* ldr x8, [x8, #0x540] */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x54000001u, 0xff00001fu}, /* b.ne slow path */
    {0x90000008u, 0x9f00001fu}, /* adrp x8, once-token page */
    {0x3952b500u, 0xffffffffu}, /* ldrb w0, [x8, #0x4ad] (cached bool) */
    {0xa8c17bfdu, 0xffffffffu}, /* ldp x29, x30, [sp], #0x10 */
    {0xd65f03c0u, 0xffffffffu}, /* ret */
};

/* Sibling capability predicates (DSC13 libBasebandCapabilities):
 * same dispatch_once+cache shape as isMaverick, but the cached return
 * loads are forced instead of the cache contents, so the predicates
 * answer Maverick-PCIe values even though their init blocks compute
 * from the (zero) hybrid globals. Enum 2 maps to 3 QMI instances and
 * device type 3 via the mapper table at image +0x...fbf8. */
static const Word mav_numqmi_sig[] = { /* getNumQMIInstances entry */
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0x9019e028u, 0xffffffffu}, /* adrp x8, once-token page */
    {0xf943a108u, 0xffffffffu}, /* ldr x8, [x8, #0x740] (once token) */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x540000a1u, 0xffffffffu}, /* b.ne slow path */
    {0x9019e028u, 0xffffffffu}, /* adrp x8, once-token page */
    {0xb9472d00u, 0xffffffffu}, /* ldr w0, [x8, #0x72c] (cached count) */
};

static const Word mav_type_sig[] = { /* getTypeInternal entry */
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0x9019e028u, 0xffffffffu}, /* adrp x8, once-token page */
    {0xf943ad08u, 0xffffffffu}, /* ldr x8, [x8, #0x758] (once token) */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x540000a1u, 0xffffffffu}, /* b.ne slow path */
    {0x9019e028u, 0xffffffffu}, /* adrp x8, once-token page */
    {0xb9473100u, 0xffffffffu}, /* ldr w0, [x8, #0x730] (cached type) */
};

static const Word mav_qmisup_sig[] = { /* uart::QMISupported entry */
    {0xa9bf7bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #-0x10]! */
    {0x910003fdu, 0xffffffffu}, /* mov x29, sp */
    {0xf019e028u, 0xffffffffu}, /* adrp x8, once-token page */
    {0xf941d108u, 0xffffffffu}, /* ldr x8, [x8, #0x3a0] (once token) */
    {0xb100051fu, 0xffffffffu}, /* cmn x8, #1 */
    {0x540000a1u, 0xffffffffu}, /* b.ne slow path */
    {0xf017c308u, 0xffffffffu}, /* adrp x8, cached-bool page */
    {0x3946a100u, 0xffffffffu}, /* ldrb w0, [x8, #0x1a8] (cached bool) */
};

static void patch_maverick13_n66(Image im) {
    size_t ctx = match_sig(im, mav_sig, N(mav_sig), "capabilities::bb::radio::isMaverick entry");
    add_edit(ctx + 0, 0x52800020u); /* mov w0, #1 */
    add_edit(ctx + 4, 0xd65f03c0u); /* ret */
    size_t nq = match_sig(im, mav_numqmi_sig, N(mav_numqmi_sig), "getNumQMIInstances return load");
    add_edit(nq + 28, 0x52800060u); /* mov w0, #3 (enum 2 -> 3 QMI instances) */
    size_t ti = match_sig(im, mav_type_sig, N(mav_type_sig), "getTypeInternal return load");
    add_edit(ti + 28, 0x52800060u); /* mov w0, #3 (mapper table[enum 2]) */
    size_t qs = match_sig(im, mav_qmisup_sig, N(mav_qmisup_sig), "uart::QMISupported return load");
    add_edit(qs + 28, 0x52800020u); /* mov w0, #1 */
    printf("[+] DSC BasebandCapabilities: isMaverick() forced true [n66-mav13; entry fileoff=+0x%zx]\n",
           ctx);
    printf("[+] DSC BasebandCapabilities: sibling predicates forced [n66-m17; numQMI=+0x%zx, type=+0x%zx, qmisup=+0x%zx]\n",
           nq, ti, qs);
}

/* libCommCenterMCommandDrivers QMIClientPool::requestClient: entry does
 * add x0, x0, #0x50 (pool's os_unfair_lock) then bl lock. On N66AP the
 * pool singleton is never constructed (same supports-QMI gating family
 * as the ATC predicate), so this == NULL reaches the lock with
 * x0 = NULL+0x50 -> CommCenter SIGSEGV at 0x50 in os_unfair_lock_lock
 * (crash-loop on first boot). Guard at the add: branch to a cave in the
 * ret-sled padding after a neighbouring tiny function; cave replays
 * add/stp/str/bl on the valid path, and on NULL zeroes the sret
 * shared_ptr and jumps to the function epilogue so callers take their
 * existing null-client path (e.g. CommCenter cbz on the returned pair). */
static const Word pool_site_sig[] = {
    {0x3901ffe1u, 0xffffffffu}, /* strb w1, [sp, #0x7f] */
    {0x52800028u, 0xffffffffu}, /* mov w8, #1 */
    {0x91014000u, 0xffffffffu}, /* add x0, x0, #0x50 */
    {0xa9068fe8u, 0xffffffffu}, /* stp x8, x3, [sp, #0x68] */
    {0xf90033e0u, 0xffffffffu}, /* str x0, [sp, #0x60] */
    {0x94000000u, 0xfc000000u}, /* bl os_unfair_lock_lock */
};

static const Word pool_sled_sig[] = {
    {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu},
    {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu},
    {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu},
    {0xd65f03c0u, 0xffffffffu}, {0xd65f03c0u, 0xffffffffu},
    {0xa9be4ff4u, 0xffffffffu}, /* stp x20, x19, [sp, #-0x20]! (next function) */
    {0xa9017bfdu, 0xffffffffu}, /* stp x29, x30, [sp, #0x10] */
    {0x910043fdu, 0xffffffffu}, /* add x29, sp, #0x10 */
};

static const Word pool_epi_sig[] = {
    {0xa9557bfdu, 0xffffffffu}, /* ldp x29, x30, [sp, #0x150] */
    {0xa9544ff4u, 0xffffffffu}, /* ldp x20, x19, [sp, #0x140] */
    {0xa95357f6u, 0xffffffffu}, /* ldp x22, x21, [sp, #0x130] */
    {0xa9525ff8u, 0xffffffffu}, /* ldp x24, x23, [sp, #0x120] */
    {0xa95167fau, 0xffffffffu}, /* ldp x26, x25, [sp, #0x110] */
    {0xa9506ffcu, 0xffffffffu}, /* ldp x28, x27, [sp, #0x100] */
    {0x910583ffu, 0xffffffffu}, /* add sp, sp, #0x160 */
    {0xd65f03c0u, 0xffffffffu}, /* ret */
};

static uint32_t bl_ins(uint64_t from, uint64_t to) {
    int64_t d = (int64_t)to - (int64_t)from;
    if (d % 4 || d / 4 < -(INT64_C(1) << 25) || d / 4 >= (INT64_C(1) << 25)) die("bl out of range");
    return 0x94000000u | ((uint32_t)(d / 4) & 0x3ffffffu);
}

static void patch_pool31_n66(Image im) {
    size_t ctx = match_sig(im, pool_site_sig, N(pool_site_sig), "QMIClientPool::requestClient lock site");
    size_t site = ctx + 8;
    if (u32(site) != 0x91014000u) die("requestClient lock-site word mismatch");
    uint64_t lock_tgt = target_of(u32(site + 12), va_of(site + 12));
    size_t cave = match_sig(im, pool_sled_sig, N(pool_sled_sig), "requestClient cave ret-sled");
    /* Epilogue restore sequence repeats across the image; take the first
     * exact match after the lock site (function-local). */
    size_t epi = 0;
    for (size_t p = site + 16; p + N(pool_epi_sig) * 4 <= site + 0xa000 &&
         p + N(pool_epi_sig) * 4 <= im.code + im.code_size; p += 4) {
        size_t i = 0;
        for (; i < N(pool_epi_sig); i++) {
            if (u32(p + i * 4) != pool_epi_sig[i].v) break;
        }
        if (i == N(pool_epi_sig)) { epi = p; break; }
    }
    if (!epi) die("requestClient epilogue not found after lock site");

    uint64_t sv = va_of(site), cv = va_of(cave), ev = va_of(epi);
    int64_t cd = (int64_t)(cv + 0x18) - (int64_t)cv;
    if (cd % 4 || cd / 4 < -(1 << 18) || cd / 4 >= (1 << 18)) die("cave cbz range");

    add_edit(site, branch_ins(sv, cv, -1));
    add_edit(cave + 0x00, 0xb4000000u | ((uint32_t)(cd / 4) << 5)); /* cbz x0, fail */
    add_edit(cave + 0x04, u32(site));                               /* add x0, x0, #0x50 (replay) */
    add_edit(cave + 0x08, u32(site + 4));                           /* stp x8, x3, [sp, #0x68] (replay) */
    add_edit(cave + 0x0c, u32(site + 8));                           /* str x0, [sp, #0x60] (replay) */
    add_edit(cave + 0x10, bl_ins(cv + 0x10, lock_tgt));             /* bl lock */
    add_edit(cave + 0x14, branch_ins(cv + 0x14, sv + 16, -1));      /* b after lock call */
    add_edit(cave + 0x18, 0xf900027fu);                             /* str xzr, [x19] (null sret) */
    add_edit(cave + 0x1c, 0xf900067fu);                             /* str xzr, [x19, #8] */
    add_edit(cave + 0x20, 0xaa1303e0u);                             /* mov x0, x19 */
    add_edit(cave + 0x24, branch_ins(cv + 0x24, ev, -1));           /* b epilogue */
    printf("[+] DSC MCommandDrivers: QMIClientPool::requestClient NULL-pool guard [n66-pool31; site=+0x%zx, cave=+0x%zx, epi=+0x%zx]\n",
           site, cave, epi);
}

static void patch_radio_n71(Image im) {
    size_t ctx = match_sig(im, radio_sig, N(radio_sig), "telephony unsupported model");
    size_t prof = match_sig(im, j128_sig, N(j128_sig), "J128AP Mav13 PCIe profile");
    size_t site = ctx + 48;

    uint64_t shared_rv = target_of(u32(prof + 20), va_of(prof + 20));
    size_t shared_fo = offset_of(shared_rv, 12);
    if ((u32(shared_fo) & 0xffc003ffu) != 0xb9000109u || u32(shared_fo + 8) != 0x52800029u) {
        die("J128AP shared radio/vendor tail mismatch");
    }

    uint64_t globals = page_of(u32(site), va_of(site));
    size_t refs[] = {site + 8, site + 16, prof, prof + 12, shared_fo + 4};
    for (size_t i = 0; i < N(refs); i++) {
        if (page_of(u32(refs[i]), va_of(refs[i])) != globals) die("radio profile globals mismatch");
    }

    size_t entry = match_sig(im, determine_entry_sig, N(determine_entry_sig), "DetermineRadio entry");
    if (entry >= ctx || ctx - entry > 0x4000) die("DetermineRadio entry not before fallback block");

    size_t cave = 0, first = im.code;
    size_t p = im.header + 32;
    for (uint32_t i = 0; i < u32(im.header + 16); i++) {
        uint32_t cmd = u32(p), sz = u32(p + 4);
        if (cmd == 25 && !strncmp((char *)b + p + 8, "__TEXT", 16)) {
            for (uint32_t j = 0; j < u32(p + 64); j++) {
                size_t q = p + 72 + (size_t)j * 80;
                uint64_t a = u64(q + 32), n = u64(q + 40);
                if (n) {
                    size_t f = offset_of(a, (size_t)n);
                    if (f < first) first = f;
                }
            }
        }
        p += sz;
    }
    for (size_t q = (im.header_end + 3) & ~(size_t)3; q + 48 <= first; q += 4) {
        size_t j = 0;
        for (; j < 48; j++) {
            if (b[q + j]) break;
        }
        if (j == 48) {
            cave = q;
            break;
        }
    }
    if (!cave) die("no zero telephony executable header padding");

    uint64_t cv = va_of(cave), pv = va_of(prof);
    int64_t d = ((int64_t)globals - (int64_t)((cv + 4) & ~UINT64_C(4095))) / 4096;
    if (d < -(1 << 20) || d >= (1 << 20)) die("radio ADRP range");
    uint32_t v = (uint32_t)d & 0x1fffff;

    uint32_t stub[12] = {0};
    /* N66AP v3: same DetermineRadio entry forcing as bbupdaterpatch_n71:
       stamp product=38, radio=2 (Mav13), vendor=1 at function entry
       (word1..10), preserving hwconfig from [x0+8]; word0 keeps the
       fallback entries (site/ctx) going to the J128AP profile. */
    stub[0] = branch_ins(cv, pv, -1);
    stub[1] = 0x90000008u | ((v & 3) << 29) | ((v >> 2) << 5); /* adrp x8, globals */
    stub[2] = 0xb9400809u;                          /* ldr w9, [x0, #8] */
    stub[3] = 0xb902e109u;                          /* str w9, [x8, #0x2e0] hwconfig */
    stub[4] = 0x528004c9u;                          /* mov w9, #38 */
    stub[5] = 0xb9029109u;                          /* str w9, [x8, #0x290] product */
    stub[6] = 0x52800049u;                          /* mov w9, #2 */
    stub[7] = 0xb9029509u;                          /* str w9, [x8, #0x294] radio */
    stub[8] = 0x52800029u;                          /* mov w9, #1 */
    stub[9] = 0xb9029909u;                          /* str w9, [x8, #0x298] vendor */
    stub[10] = 0xd65f03c0u;                         /* ret */
    for (size_t i = 0; i < N(stub); i++) add_edit(cave + i * 4, stub[i]);
    add_edit(site, branch_ins(va_of(site), cv, -1));
    add_edit(ctx, branch_ins(va_of(ctx), cv, -1));
    add_edit(entry, branch_ins(va_of(entry), cv + 4, -1));

    /* Capability board-init: overwrite entry with the product-38
     * Maverick PCIe triple (board id 0x26, ipc enum 2, maverick
     * flag 1) and ret; the original body is dead after this. */
    size_t cinit = match_sig(im, capinit_sig, N(capinit_sig), "capability board-init entry");
    uint64_t iv = va_of(cinit);
    int64_t id2 = ((int64_t)globals - (int64_t)(iv & ~UINT64_C(4095))) / 4096;
    if (id2 < -(1 << 20) || id2 >= (1 << 20)) die("capability-init ADRP range");
    uint32_t iv2 = (uint32_t)id2 & 0x1fffff;
    uint32_t cstub[8];
    cstub[0] = 0x90000008u | ((iv2 & 3) << 29) | ((iv2 >> 2) << 5); /* adrp x8, globals */
    cstub[1] = 0x528004c9u;                          /* mov w9, #0x26 (board id 38) */
    cstub[2] = 0xb90d3109u;                          /* str w9, [x8, #0xd30] */
    cstub[3] = 0x52800049u;                          /* mov w9, #2 */
    cstub[4] = 0xb90d3509u;                          /* str w9, [x8, #0xd34] (ipc enum) */
    cstub[5] = 0x52800029u;                          /* mov w9, #1 */
    cstub[6] = 0xb90d3909u;                          /* str w9, [x8, #0xd38] (maverick flag) */
    cstub[7] = 0xd65f03c0u;                          /* ret */
    for (size_t i = 0; i < N(cstub); i++) add_edit(cinit + i * 4, cstub[i]);

    /* Capability getters: force the return loads (word 7 of each sig)
     * so enum/flag read Maverick-PCIe values even if the board-init
     * above is never invoked on the hybrid. */
    size_t cga = match_sig(im, capget_enum_sig, N(capget_enum_sig), "capability ipc-enum getter");
    add_edit(cga + 28, 0x52800040u); /* mov w0, #2 (ipc enum) */
    size_t cgf = match_sig(im, capget_flag_sig, N(capget_flag_sig), "capability maverick-flag getter");
    add_edit(cgf + 28, 0x52800020u); /* mov w0, #1 (maverick flag) */
    printf("[+] DSC Telephony: -> J128AP (product=38, radio=2/Mav13, vendor=1) [n66-v3 entryhook; entry=+0x%zx, site=+0x%zx, stub=+0x%zx, j128=+0x%zx; capinit=+0x%zx; capgetEnum=+0x%zx, capgetFlag=+0x%zx (n66-m17)]\n",
           entry, site, cave, prof, cinit, cga, cgf);
}

static void signature(int update) {
    uint64_t start = u64(40), cap = u64(48);
    if (!fits(start, cap) || cap < 12 || be32((size_t)start) != 0xfade0cc0u) die("missing embedded signature");
    uint32_t bytes = be32((size_t)start + 4), count = be32((size_t)start + 8);
    if (bytes > cap || bytes < 12 || count > (bytes - 12) / 8) die("invalid signature superblob");
    if (!update) {
        for (uint32_t i = 0; i < count; i++) {
            size_t idx = (size_t)start + 12 + i * 8;
            uint32_t kind = be32(idx), rel = be32(idx + 4);
            if (rel > bytes || bytes - rel < 8) die("bad signature blob offset");
            size_t cd = (size_t)start + rel;
            uint32_t magic = be32(cd), sz = be32(cd + 4);
            if (sz < 8 || sz > bytes - rel) die("bad signature blob length");
            if (kind == 0x10000u) {
                if (magic != 0xfade0b01u || sz != 8) die("CMS-signed cache unsupported");
                continue;
            }
            if (magic != 0xfade0c02u) continue;
            if (nd == N(dirs) || sz < 88 || be32(cd + 8) != 0x20400u || !(be32(cd + 12) & 2u) ||
                b[cd + 36] != 32 || b[cd + 37] != 2 || b[cd + 39] > 20) {
                die("unsupported CodeDirectory (requires ad-hoc SHA256 v20400)");
            }
            uint32_t hash = be32(cd + 16), slots = be32(cd + 28), limit = be32(cd + 32), pg = 1u << b[cd + 39];
            if (be32(cd + 44) || u64(cd + 56) || hash > sz || (uint64_t)slots * 32 > sz - hash ||
                limit > start || slots != ((uint64_t)limit + pg - 1) / pg) {
                die("unsupported code-signing geometry");
            }
            dirs[nd++] = (Directory){cd, cd + hash, slots, limit, pg};
        }
        if (!nd) die("no SHA256 CodeDirectory");
    }
    for (size_t j = 0; j < nd; j++) {
        Directory *d = &dirs[j];
        for (uint32_t i = 0; i < d->slots; i++) {
            size_t p = (size_t)i * d->page, n = d->limit - p;
            if (n > d->page) n = d->page;
            unsigned char digest[32];
            CC_SHA256(b + p, (CC_LONG)n, digest);
            if (update) {
                memcpy(b + d->hash + (size_t)i * 32, digest, 32);
            } else if (memcmp(b + d->hash + (size_t)i * 32, digest, 32) != 0) {
                die("input code-page hash mismatch");
            }
        }
    }
}

int main(int argc, char **argv) {
    int atc_mode = (argc == 4 && strcmp(argv[3], "atc") == 0);
    int pool_mode = (argc == 4 && strcmp(argv[3], "pool31") == 0);
    int mav_mode = (argc == 4 && strcmp(argv[3], "mav13") == 0);
    if (argc != 3 && !atc_mode && !pool_mode && !mav_mode) {
        fprintf(stderr, "usage: %s <input DSC subcache> <output patched subcache> [atc|pool31|mav13]\n", argv[0]);
        return 2;
    }
    FILE *f = fopen(argv[1], "rb");
    if (!f) {
        perror("dscpatch_n71: open input");
        return 1;
    }
    struct stat st;
    if (fstat(fileno(f), &st) || !S_ISREG(st.st_mode) || st.st_size < 512) die("invalid input");
    length = (size_t)st.st_size;
    b = malloc(length);
    if (!b) die("out of memory");
    if (fread(b, 1, length, f) != length) die("read failed");
    fclose(f);

    if (memcmp(b, "dyld_v1   arm64\0", 16) != 0) die("expected plain ARM64 dyld shared subcache");
    uint32_t mo = u32(16), count = u32(20);
    if (!count || count > N(maps) || !fits(mo, (uint64_t)count * 32)) die("invalid mapping table");
    nm = count;
    for (size_t i = 0; i < nm; i++) {
        size_t p = mo + i * 32;
        maps[i] = (Mapping){u64(p), u64(p + 8), u64(p + 16), u32(p + 28)};
        if (!fits(maps[i].off, maps[i].size) || maps[i].va > UINT64_MAX - maps[i].size) die("invalid mapping extent");
    }

    Image im = {0};
    const char *img_name = pool_mode
        ? "/System/Library/Frameworks/CoreTelephony.framework/Support/libCommCenterMCommandDrivers.dylib"
        : mav_mode ? "/usr/lib/libBasebandCapabilities.dylib"
        : atc_mode ? "/usr/lib/libATCommandStudioDynamic.dylib"
                   : "/usr/lib/libTelephonyUtilDynamic.dylib";
    if (!find_image(img_name, &im)) {
        free(b);
        return 10;
    }

    signature(0);
    if (mav_mode) patch_maverick13_n66(im);
    else if (pool_mode) patch_pool31_n66(im);
    else if (atc_mode) patch_atc_n71(im);
    else patch_radio_n71(im);
    for (size_t i = 0; i < ne; i++) {
        for (size_t j = 0; j < nd; j++) {
            if (edits[i].at > dirs[j].limit || 4 > dirs[j].limit - edits[i].at) die("patch outside signed code range");
        }
        put32(edits[i].at, edits[i].word);
    }
    signature(1);

    FILE *out = fopen(argv[2], "wb");
    if (!out) {
        perror("dscpatch_n71: open output");
        return 1;
    }
    if (fwrite(b, 1, length, out) != length || fclose(out) != 0) die("write failed");
    free(b);
    printf("[+] Wrote %s (%zu bytes, %zu instruction edits; SHA-256 CodeDirectory refreshed)\n",
           argv[2], length, ne);
    return 0;
}
