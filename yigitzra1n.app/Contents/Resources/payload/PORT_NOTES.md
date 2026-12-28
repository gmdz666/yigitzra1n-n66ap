# N66AP port notes

Bản này là fork của yigitzra1n 4.0.1 (MIT © Yigit Ocak), adapt từ N71/N71m (iPhone 6s, `iPhone8,1`)
sang **N66AP Samsung** (iPhone 6s Plus, `iPhone8,2`, CPID `0x8000`, BDID `0x06`). TSMC bị loại
khỏi mọi đường nhận diện máy. Cài đặt vẫn kiểu yigit: hybrid IPSW flash thẳng vào `disk0s1s1`,
tethered Pongo boot, SEP thật qua `sep_racer`.

## Đã sửa theo file

| File | Thay đổi |
|---|---|
| `config/firmware_urls.env` | Stock `iPhone_4.7_15.8.8` → `iPhone_5.5_15.8.8` (URL Apple `122-77536/...`); donor iPhone 8 `iPhone_4.7_P3_16.7.16` → `iPhone_5.5_P3_16.7.16` (8 Plus, `122-76738/...`). Biến env giữ nguyên tên nên mọi script dùng chung không phải sửa. |
| `scripts/00_check_env.sh` | Viết lại `check_device_cpid` + `check_connected_device_early`: chỉ chấp nhận CPID `0x8000` + BDID `0x06` (hoặc `--force`); chặn TSMC 0x8003, BDID 0x04/0x02, iPad donor. |
| `scripts/01_fetch_assets.sh` | Nhãn hiển thị 6s/8 → 6s Plus / 8 Plus. |
| `scripts/02_patch_engine.py` | Local API payload: `iPhone8,2` / `N66AP` / `s8000` / CPID 32768 / BDID 6; sha1sum = SHA-1 thật của stock 5.5" 15.8.8; patch rev `v6_sep_xfb_n66ap`. Bootargs NAND giữ nguyên `rd=disk0s1s1` của yigit. |
| `scripts/03_build_kernel.py` | Thêm board `n66` (mặc định): kernel 15.8.8 nguồn là `kernelcache.release.n66` từ IPSW 5.5"; kernel 16.7.16 vẫn là `kernelcache.release.ipad6f` từ IPSW iPad như bản gốc. Các bước relink kext (CS35L19, CS42L71, D2255, Mav13...) dùng kernel stock của chính máy nên tự theo N66. |
| `scripts/04_build_dtree.py` | Thêm board `n66ap` (mặc định): DT 15 từ `DeviceTree.n66ap.im4p`, DT 16 donor Samsung `DeviceTree.j71sap.im4p`; `target-sub-type=N66AP`, `target-type=J71s`; display-timing 1080×1920 cho N66AP (750×1334 giữ cho board cũ); multi-touch compatible `multi-touch,n66,2` + `multi-touch,j72`. |
| `scripts/06_build_rootfs.sh` | Chỉ build/stage 1 bộ N66: `kernelcache.release.n66.im4p` (+ alias `.ipad6f`), `DeviceTree.n66ap.im4p`; SEP donor duy nhất `j72s→sep-firmware.n66`; iBoot: patch `iBoot.n66.RELEASE.im4p` bằng kbag IV+key 19H422 công khai (The Apple Wiki, "Keys:SkyUpdate 19H422 (iPhone8,2)": IV `f0b707909d366d044c07a350803a6b6b`, Key `7a625eb7...e281e8`); thermal plist `N66AP-Info.plist`; MediaToolbox `N66`. Manifest vẫn strip 2 key SSV như yigit gốc (đường cryptex iPad khác đường stock-to-stock đã gây lỗi SystemImageRootHash ở dự án cũ). |
| `scripts/pongo_boot.py` | Board check: chỉ BDID `0x06`; CPID `0x8003` (TSMC) bị từ chối tường minh; SEP fallback `sep-firmware.n66(.n66m).RELEASE.im4p`. Bootargs `rd=disk0s1s1` giữ nguyên. |
| `scripts/doctor.py` | kpf_ok trỏ `kernelcache.release.n66.im4p`; mọi nhánh nhận diện máy đổi sang iPhone8,2/N66AP/BDID 0x06; TSMC báo fail. |
| `scripts/patch_pmu.py` | `detect_board_from_text` nhận diện `n66ap` trước (DT N66 cũng là J71s/s8000); thêm `--dt-n66ap` mặc định `DeviceTree.n66ap.im4p`, kc mặc định `kernelcache.release.n66.im4p`; `check_local` verify đúng bộ file N66; board lạ → RuntimeError rõ ràng. |
| `scripts/usb_ssh.py`, `scripts/gui_bridge.py` | Nhận diện USB device theo `iPhone8,2`; gui_bridge trỏ kernelcache n66. |
| `yigitzra1n.sh` | 3 điểm build kernel/DT gộp thành 1 đường N66 (bỏ bản TSMC); `ensure_n71ap_devicetree` → `ensure_n66ap_devicetree` (gồm patch iBoot.n66 cho build cũ); rev strings `n66_*`; sep fallback về `sep-firmware.n66`; self-update bị tắt (giữ thông tin version) để upstream không ghi đè fork; text usage/banner đổi sang 6s Plus. |
| `VERSION` | `4.0-n66ap1` |

Giữ nguyên không sửa (chỉ là tên file/hàm nội bộ, không phụ thuộc board):
các dylib `libn71m_*` (hook capability/app dùng chung cho A9 iOS 16),
`bbupdaterpatch_n71` / `dscpatch_n71` (binary host patch theo signature code — xem mục chưa kiểm chứng),
`src/hw_init_probe.c`, giao diện GUI trong `gui/` + `yigitzra1n.app` (chưa adapt, chỉ dùng CLI).

## Chưa kiểm chứng trên máy thật (đọc kỹ trước khi chạy)

Môi trường viết port này không có Mac/iPhone. Đã test host-side: `bash -n` mọi `.sh`,
`py_compile` mọi `.py`, payload local API, board-detect của patch_pmu, audit tĩnh.
Các điểm sau **phải xác thực ở lần chạy đầu** với 6s Plus thật:

1. **Cellular / baseband — rủi ro cao nhất.** `dscpatch_n71` và `bbupdaterpatch_n71` sửa
   profile telephony bằng cách hook hàm kiểm tra product-ID và chuyển sang profile J128AP
   (Mav13). Các hằng số product-ID trong stub được build cho N71AP/N71mAP. Trên N66AP,
   nếu product-ID khác thì hook không kích hoạt: máy có thể không có sóng hoặc restore
   dừng ở bước baseband. Kiểm tra sau khi lên iOS 16: gọi `*#06#`, thử gọi/SMS/data.
   Nếu mất sóng, bước sửa tiếp là dump `dyld_shared_cache_arm64.05` (từ cryptex iPad đã build)
   và thay hằng số product-ID trong stub bằng giá trị của N66AP.
2. **Cảm ứng.** `03_build_kernel.py` thay personality `AppleMultitouchSPIC1F15` bằng XML của N71,
   và DT đặt compatible `multi-touch,n66,2`. Touch IC của 6s Plus có thể khác bản 4.7".
   Kiểm tra: chạm/cảm ứng đa điểm ngay ở màn hình đầu. Nếu liệt, cần lấy personality từ
   kernelcache stock N66 thay vì XML N71 hardcode.
3. **Hiển thị.** `display-timing-info` trong DT graft được đặt 1080×1920 tại đúng 2 vị trí
   width/height của pack 8 số (giả định thứ tự trường y hệt N71). Kiểm tra: lên hình đúng
   độ phân giải, không méo/viền đen. Sai thì sửa pack trong `04_build_dtree.py`.
4. **hw_init_probe.** Module của yigit khởi tạo phần cứng A9 theo tuning N71, được nạp lúc boot.
   SoC dùng chung nên khả năng cao ổn, nhưng cảm ứng/loa/Pointer... cần kiểm tra thực tế.
   Tắt thử bằng cách đổi tên `build/bin/hw_init_probe.bin` để so sánh nếu có hiện tượng lạ.
5. **iBoot kbag key** lấy từ The Apple Wiki (nguồn cộng đồng). Nếu key sai, bước patch iBoot
   trong `06_build_rootfs.sh` sẽ lỗi decrypt — lúc đó bỏ qua bước patch (stage iBoot stock)
   và gửi log về để đối chiếu key khác.
6. **SEP/Touch ID.** SEP iOS 16 (donor j72s) cá nhân hoá cho N66AP là cơ chế yigit đã dùng
   cho N71 Samsung — khả năng cao chạy. Touch ID trên bản gốc N71 được ghi là không hoạt động;
   với N66 cần kiểm tra enroll cảm ứng sau khi lên máy.
7. **GUI (`yigitzra1n.app` / `gui/`)** chưa adapt cho 6s Plus — chỉ dùng CLI `./yigitzra1n.sh`.

## Fix sau lần chạy Mac đầu tiên

- `scripts/build_watchfaces_support.py`: bản gốc hardcode toàn bộ địa chỉ segment của dylib
  WatchFacesWallpaperSupport trong dyld cache iPhone 8 4.7" (`__TEXT` 0x20C933000, __DATA_CONST
  0x21497E670, ...). Trên cache 8 Plus các base lệch (+0x58000 ở __TEXT) nên `prepare` chết ở
  assert "`Unexpected WatchFacesWallpaperSupport base: 0x20c98b000`". Đã sửa: segment
  vmaddr/filesize đọc trực tiếp từ Mach-O header của dylib trong cache (`seg_vm`), mọi offset
  nội bộ (GOT/selref/rel32/stub islands) tính theo page-offset suy ra từ vmaddr thật thay vì số
  cứng. Còn 1 hằng số điểm đặc biệt `t == 0x1E1AC9CE8` (VA trong cache 4.7") chưa suy ra được
  tương đương trên 8 Plus — nếu sai, bước này fail nhưng không-fatal (xem dưới).
- WatchFaces và Health support là tính năng cosmetic, đã bọc non-fatal ở cả
  `scripts/06_build_rootfs.sh` và `scripts/linux_build_rootfs.py`: fail thì giữ bản framework
  copy nguyên gốc và in cảnh báo, `prepare` chạy tiếp. `build_health_support.py` vốn generic
  (đọc DSC từ header, không hardcode VA) nên khả năng cao vẫn chạy được trên cache 8 Plus.

- Sau đó `prepare` chạy xong trên Mac thật, nhưng `install` STEP 1 chết ở khâu kiểm tra
  component: BuildManifest stock 6s Plus 15.8.8 đòi OS dmg `098-68819-067.dmg`, trong khi
  hybrid rootfs được stage dưới tên cứng của N71 là `098-68805-067.dmg`. Đã thêm alias
  symlink `68819 -> 68805` trong `build/hybrid_ipsw` (tạo ở cuối `06_build_rootfs.sh`,
  `linux_build_rootfs.py`, và tự đảm bảo lúc `install` chạy trong `yigitzra1n.sh` để không
  phải prepare lại; `ssh_ramdisk_ipsw` thêm placeholder 68819 tương ứng). Fix kèm guard
  `chmod` cho WatchFaces: framework gốc cryptex không có file binary nên chmod phải bỏ qua
  khi file không tồn tại, nếu không `set -e` giết prepare ngay sau bước non-fatal đó.

- Audit toàn bộ source (sau khi `prepare` thành công lần đầu trên Mac thật): sửa các chỗ
  port còn sót — stage 4 của `06_build_rootfs.sh`/`linux_build_rootfs.py` giờ copy đủ profile
  N66/N66m từ rootfs 6s Plus 15.8.8 (ACTFramework, CMCcapture + patch AVCaptureSession, jetsam
  N66/N66m kể cả bước upgrade PosterKit, Audio Tunings N66 + gen_vpv4 "n66" + symlink N66m,
  RegulatoryImages *N66*, MediaToolbox N66m); asset include thêm `*736h*` (Plus) cạnh `*667h*`;
  thermal-relief trong `patch_pmu.py`/`install_yigitzra1n_app.py` và backup N66AP trong
  `linux_build_rootfs.py` thêm board N66AP; glob IPSW 4.7" sót trong `doctor.py`,
  `patch_pmu.py` (tìm donor iPhone 8 Plus), `pongo_boot.py` (link local API) đổi sang 5.5";
  `src/sleepd_stub.c` chấp nhận iPhone8,2/N66AP/N66mAP; `03_build_kernel.py` đổi string
  personality multitouch N71->N66 (cùng độ dài) cho board n66; fix rev string engine
  (`v6_sep_xfb_n66ap`) và bump kernel rev `n66_v7_mtn66_cs42_vcall24`; sync payload trong
  `yigitzra1n.app` theo bản đã patch. Các fix rootfs/kernel cần chạy lại `prepare` mới vào
  hybrid IPSW. Vẫn chưa kiểm chứng trên máy thật: hằng số product-ID baseband
  (dscpatch/bbupdater), register multitouch, display-timing.

- Lần `install` trên Mac thật tiến tới STEP 2 (NAND restore) nhưng RestoreOS chết ở
  checkpoint `store_baseband_migration` với error 1005 ("could not determine if baseband
  requires baseband data filesystem") — trước đó mount/FDR đều qua. Khả năng cao: stub của
  `bbupdaterpatch_n71`/`dscpatch_n71` gate theo 2 giá trị runtime đặc thù N71
  (qword (71,78) / (71,'Nm'...)) nên trên N66AP không bao giờ vào nhánh J128AP Mav13.
  Đã sửa cả hai patcher cho ép profile J128AP vô điều kiện tại fallback site (library đã
  patch chỉ chạy trên máy đích). Nếu sau khi re-prepare vẫn chết đúng checkpoint này thì
  nguyên nhân gốc là personality của AppleBasebandN71 graft không khớp DT baseband của N66 —
  chạy `diag_bb.py` (đã kèm trong project) và gửi output để sửa tiếp trong
  `04_build_dtree.py`. STATUS: chưa xác nhận qua được STEP 2.
- Log STEP 2 lần sau: SEP load OK ("SEP OS is booted", erase OK), NAND FW update OK,
  display nhận 1080x1920, ticket hash khớp — chỉ còn baseband: ngay đầu RestoreOS đã báo
  `BBUpdaterExtremeCreateCommon(): Unable to determine radio vendor`, rồi chết lại đúng
  `store_baseband_migration` 1005. Nếu patcher mới đã vào ramdisk mà vẫn vậy thì lỗi nằm ở
  tầng driver: personality AppleBaseband* trong kernel graft vs node baseband của DT N66.
  `diag_bb.py` (v2) dump cả hai phía để đối chiếu.
  Sau đó đã nâng patcher lên hook ngay tại instruction đầu tiên của khối fallback (bỏ qua
  mọi rẽ nhánh cmp phía trước `site`) trong cả `bbupdaterpatch_n71` và `dscpatch_n71` —
  nếu vẫn 1005 sau khi build lại thật + re-prepare thì nút thắt nằm ở tầng driver/DT chứ
  không phải profile.

## Nhật ký test máy thật

*(Điền sau lần chạy đầu: ngày, macOS version, ECID che một phần, kết quả từng STEP,
ảnh `--verbose` boot đầu, checklist cảm ứng/màn hình/sóng/WiFi/camera/passcode.)*

- [ ] Chưa chạy — môi trường phát triển không có thiết bị.

## STEP 2 root cause (sandbox disasm, 2026-12-22)
- Stock grafted DT baseband node N66==N71 (compatible baseband,n41) -> ruled out.
- Vendor error string lives in libBBUpdaterDynamic.dylib, NOT libTelephonyUtilDynamic.
  restored_external dynamically loads libBBUpdaterDynamic; BBUpdaterExtremeCreateWithError
  logs "Unable to determine radio vendor" when BBUpdaterDetermineVendorandPlatform
  (file off ~0x89808) fails to construct a vendor after scanning the firmware dir.
- On N66AP the product code defaults to 0x5D (93) (sTelephonyProduct default), and the
  fallback branch sets the last-profile globals 0x92290=0, 0x92294=0, 0x92298=0,
  0x922e0=w10. vendor() reads 0x92298 -> 0 -> "Unknown telephony radio vendor 0" -> fail.
- The existing telephony patchers (bbupdaterpatch_n71 / dscpatch_n71) only force the
  *fallback* site (0x8170) and the fallback-entry hook (0x8140). On N66AP, DetermineRadio
  takes the *first* probe path (0x722c) which jumps to a real profile (0x8190), never the
  fallback, so the hook never fires. diag_bb.py v2 kernel personalities irrelevant.
- FIX (to apply): new patcher bbupdaterpatch_vendor_n66 in 05_build_ramdisk.py replacing
  the 0xd5c68 stub's target bool fn: mov w0,#1; ret so vendor init always succeeds and
  the J128 path (product 38/radio 2/vendor 1) is used. Keep existing patchers.

## CORRECTION + v3 telephony forcing (2026-12-22, sandbox-verified end-to-end)
- WITHDRAWN: the "0xd5c68 stub -> mov w0,#1; ret" FIX above was unverified speculation.
  0xd5c68 is an import stub; its only caller (libBBUpdaterDynamic DetermineVendor tail
  ~0x89d50) passes a parsed-object pointer and tests bit0. Forcing it true would only
  skip a log line and could proceed with an invalid object. Do NOT implement it.
- Also withdrawn: "on N66AP DetermineRadio takes the first probe path (0x722c)" — that
  was a guess. Which probe (if any) matches the N66AP struct is unknown; the fix below
  is path-independent, so it no longer matters.
- Verified by disassembly of stock iPad 16.7.16 ramdisk libs:
  * __TelephonyRadiosDetermineRadio @0x6368 runs ~60 board-key probes, then writes
    product/radio/vendor globals (0x92290/0x92294/0x92298). Fallback zero block @0x8170
    zeroes all three; file defaults are product=0x5D, radio=8, vendor=2.
  * vendor==0 is the only route to ExtremeCreateCommon's range-check failure
    ("BBUpdaterExtremeCreateCommon(): Unable to determine radio vendor", string in
    libBBUpdaterDynamic; vendor enum valid 1..3, dispatch 1 vs 2 via import stub
    0xd6664). J128AP profile sets (product=38, radio=2, vendor=1).
  * iOS 16 has no N66AP profile -> chain falls to the zero block (or a donor profile),
    hence error 1005 at store_baseband_migration. Stock DT graft confirmed innocent:
    grafted N66 baseband node == grafted N71 node (compatible=baseband,n41).
- FIX v3 (applied host-side, both patchers): ALSO hook __TelephonyRadiosDetermineRadio
  entry (prologue sig, 0x6368 in ramdisk copy): stamp product=38, radio=2/Mav13,
  vendor=1, preserve hwconfig from arg struct ([x0+8] -> 0x922e0), ret with stack
  untouched. Fallback hooks (site 0x8170 / f 0x8140) kept as belt-and-braces.
  Verified: patcher run on stock dylib changes exactly 14 words; cave decodes as
  intended; entry/site/f hooks land correctly. Print now carries tag
  "[n66-v3 entryhook; entry=+0x...]" so rebuild is visible in prepare logs.
- Mac steps: copy src/bbupdaterpatch_n71.c + src/dscpatch_n71.c over, then
  `touch src/*.c && rm -f build/bin/bbupdaterpatch_n71 build/bin/dscpatch_n71`,
  re-run prepare, confirm "[n66-v3 entryhook" appears twice, then install.

## Device milestone (2026-12-22)
- v3 entry-hook telephony forcing WORKED: STEP 2/3 restore completed, tethered boot
  reaches iOS first-boot Apple-logo + progress-bar screen (bar ~90%, stationary >5 min,
  no watchdog reboot). Photo: uploads/20261222_151755.jpg.
- Open question: slow first-boot dyld-cache/cryptex build on A9 (warm CPU) vs true
  deadlock in a non-critical daemon (cold). User checking device temperature; if bar
  frozen + cold beyond ~30 min from this boot -> pull logs / verbose boot next.

## First-boot hang root cause (stackshot bug_type 288, 2026-12-22)
- datamigrator (pid 118) stuck 42 min on plugin com.apple.locationd.migrator during
  post-erase first-boot migration; precautionary stackshot requested by datamigrator.
- Wait chain: datamigrator migration queue (thr 1307) -> migrationpluginwrapper (pid 123,
  thr 1406) -> locationd (pid 70) CLInternalServiceSilo (thr 2022) -> CLCompassDatabaseSilo
  (thr 2014) blocked on mach_msg receive port 0x1f03 (no reply) = XPC deadlock, NOT crash-loop.
  System ~98% idle (idle threads 2191s/2257s); SpringBoard (230) frontmost, sshd (77),
  lockdownd, afcd all alive -> device SSH-reachable over USB in normal boot.
- Workaround: ssh root/alpine via iproxy, `kill 123` (plugin wrapper) to fail the plugin
  and let datamigrator proceed; fallback `killall locationd`. Permanent fix TBD from
  locationd/datamigrator unified log (why CLCompassDatabaseSilo never gets its reply).

## CommCenter crash (bug_type 309, first boot 2026-12-21 23:14:17)
- Incident D9C80018-E1F2-4AAC-BF9C-E75BA3020967. CommCenter pid 94 launched
  23:14:14, crashed 3.4s later (~44s uptime) — same first boot as the
  locationd-migration stackshot (23:56), NOT caused by the kill-123 workaround.
- Thread 20 `QMICDMASettingsHandler` crashed: EXC_BREAKPOINT in
  libxpc `_xpc_api_misuse` <- `_xpc_connection_last_xref_cancel` <-
  `-[OS_xpc_connection _xref_dispose]` <- libATCommandStudioDynamic
  `qmi::Client::createWithQueue` +240 <- CommCenter +0x5c3e44. Classic
  message: "Release of last reference on a suspended connection."
- Sandbox disasm (iPad5 16.7.16 DSC09, libATCommandStudioDynamic @TEXT
  0x19ec41000): createWithQueue does NOT get a valid caller connection
  (x20 == &_xpc_null at crash), so it creates its own mach-service
  connection `com.apple.commcenter.atcs.xpc` (suspended, sole ref at
  [sp,#0x18]), then calls the inner Client maker. The maker's connect
  step checks the connection type (ok), then calls an imported no-arg
  predicate; if false it logs "Attemping to create a QMI client on a
  device that does not support it!" and returns WITHOUT retaining/
  resuming/cancelling the connection. Back in createWithQueue the sole
  ref is released -> suspended-connection trap. On this hybrid the
  predicate is false (iPad5 DSC + forced J128AP profile on N66AP).
- FIX (applied host-side): dscpatch_n71 gained mode `atc` — in DSC09's
  libATCommandStudioDynamic it NOPs the predicate tbz at image offset
  0x18094 (sig: cmp x0,x24 / b.ne / bl / tbz w0,#0 / ldr x8,[x19];
  verified unique, exactly 1 word changes + 1 CD page rehash on stock
  iPad5 DSC09). Builders (06_build_rootfs.sh, linux_build_rootfs.py)
  now patch dyld_shared_cache_arm64.09 right after DSC05. Expected in
  prepare log: "[+] DSC ATCommandStudio: QMI support gate forced
  [n66-atc-qmi; gate fileoff=+0x3589094]". If ATCS still rejects the
  bind, the client now fails async via its event handler instead of
  trapping CommCenter at startup.
- Confirm on device (pre-fix units): unified log should contain the
  "Attemping to create a QMI client..." line at 23:14:1x; count
  CommCenter crash reports + check current CommCenter uptime via SSH.

## First-boot hang PERMANENT FIX (2026-12-22, sandbox-verified plugin disasm)
- User declined the SSH kill workaround; fix moved into prepare instead.
- Plugin disasm (iPad5 20H392 CoreLocationMigrator, 68,912 B): CLDataMigrator
  is a 4-method shell over imported _CLInternalPerformMigration (CoreLocation
  framework). performMigration @fileoff 0x3dfc calls it, logs succeeded/failed,
  then ALWAYS returns YES (mov w0,#1 at 0x3e44). The hang is inside that call:
  sync XPC to locationd -> CLCompassDatabaseSilo never replies.
- datamigrator has a hardcoded orderedPluginIdentifiers list containing
  com.apple.locationd.migrator, and no other plugin depends on it — but
  keeping the bundle and short-circuiting performMigration is safer than
  deleting the bundle (missing-plugin semantics in the ordered list are
  unverified).
- FIX (applied host-side): new scripts/patch_clmigrator_n66.py overwrites
  performMigration prologue with mov w0,#1; ret (verified on stock plugin:
  exactly 8 bytes @0x3dfc, idempotent). Both builders patch it after
  VirtualAudio (backup .orig, entitlements preserved, adhoc re-sign:
  codesign com.apple.locationd.migrator on Mac / ldid on Linux). Expected
  prepare log: "[+] Patched CoreLocationMigrator performMigration -> mov w0,#1; ret".
  Consequence: locationd's data migration is skipped on fresh installs;
  locationd creates fresh DBs on use. Heading/compass calibration features
  may be degraded — acceptable vs never finishing first boot.
- Caveat: plugins AFTER locationd in datamigrator order never ran in the
  hung boot; if first boot hangs again at a later plugin, pull a fresh
  stackshot (Preferences > Analytics, or `log show` for datamigrator) and
  apply the same short-circuit to that plugin.
- Rebuild path: copy src/dscpatch_n71.c (atc mode) + scripts/06_build_rootfs.sh
  + scripts/linux_build_rootfs.py + scripts/patch_clmigrator_n66.py to the Mac
  (or re-copy whole payload), rm -f build/bin/dscpatch_n71, re-run prepare,
  confirm BOTH "[n66-atc-qmi" and "Patched CoreLocationMigrator" lines, then install.

## Device milestone 2 (2026-12-22): migration passes, post-migration reboot needs tether
- After re-prepare with DSC09 atc patch + CoreLocationMigrator short-circuit,
  first boot PASSES the progress bar (datamigrator completes — both fixes work
  as designed). Device then auto-reboots (normal post-migration reboot) and
  sits at the Apple logo with no progress bar; host sees the iPhone over USB
  but no device info loads and 3uTools hangs at "connecting device" (iBoot
  USB present, lockdownd not running).
- Expected for this port: README requires tethered boot after every power-off
  (`./yigitzra1n.sh --no-update boot`, DFU + PongoOS SEP blocks). A warm
  iOS-initiated reboot drops the Pongo patches -> logo hang until re-booted
  from the Mac. NOT a restore failure; do not erase.
- If a proper tethered boot still logo->reboot loops: capture
  `boot --verbose` tail (kernel panic?) or boot `ssh-ramdisk` and pull
  /var/logs/CrashReporter + panic logs via root/alpine :2222.
- User clarified 2026-12-22: after the progress bar it should go straight to
  the Hello/setup screen but instead sits at the Apple logo. Same expected
  post-migration-reboot symptom above (iOS reboots once between migration
  completion and SetupAssistant); next action is a second tethered `boot`,
  NOT another install/erase. Pending: whether user had already run that
  second boot before reporting the logo hang.

## Device milestone 3 (2026-12-22): second tethered boot still logo-hangs
- User ran tethered `boot` again after migration completed; device STILL
  stuck at Apple logo, host still enumerates the iPhone over USB. So it is
  NOT a plain missing-tether after the post-migration reboot and NOT a
  completed userspace reboot (a true userspace reboot keeps kernel+SEP in
  RAM and returns to Hello unaided).
- Next diagnostics ordered: (1) while logo-hung, `idevice_id -l` vs
  `ideviceinfo` in a new terminal — UDID-only/no info = lockdownd/userspace
  never came up; info replies = userspace up, display/UI layer stuck.
  (2) `boot --verbose` and photo the last on-screen kernel lines (freeze
  point / panic / reboot loop?). (3) `ssh-ramdisk` (read-only on installed
  volumes) to pull panic-full/CrashReporter logs from /mnt2 (Data) and
  check datamigrator/preboot state. Do NOT reinstall/erase.

## Full-source audit vs upstream (2026-12-22/23, sandbox)
- Base identified: upstream v4.0.1 = commit 364b4fa (2026-12-13). Verified by
  hash: files the port never touched match 364b4fa exactly. Port differs from
  upstream in 22 source files (+ payload mirrors). Upstream HEAD is now
  v5.0.0 (0357bd8) + 57c5a89; v5 does NOT touch the cellular patchers, kernel,
  DT, ramdisk or rootfs builders, pongo_boot (diff 364b4fa..57c5a89 checked) —
  nothing cellular to backport from v5. Only backport taken: ios16_sshd_launcher.
- CELLULAR CLUSTER VERDICT (src/dscpatch_n71.c, src/bbupdaterpatch_n71.c,
  src/libn71m_bbvoice.c, scripts/relink_baseband_mav13.py, 05_build_ramdisk.py):
  patchers are strict (unique signature match or die, globals cross-checks,
  full CodeDirectory hash verify before/after) and both compile clean.
  bbvoice is byte-identical to upstream and hooks the same iPad5 CommCenter
  binary upstream uses on N71 (slot 0x15170f8, orig-instr guards), so N66
  adds no new offset risk. DetermineRadio v3 entry hook copies [x0+8] to the
  hwconfig global like stock does; device evidence (STEP2 pass, first boot to
  SpringBoard) supports it. No cellular code change was warranted; the
  milestone-3 logo hang precedes CommCenter/userspace, so cellular is an
  unlikely cause there — verbose-boot capture still needed.
- FIXES APPLIED in this audit (all payload-synced):
  1. scripts/patch_pmu.py on-device paths were N71-only: vpfix now refreshes
     D20 tunings for N71 AND N66 dirs (is-installed accepts either; N66 is
     what CoreAudio selects on 6s Plus); jetsam stability now also patches
     jetsamproperties.N66/N66m.plists; bbvoice carrier cleanup also deletes
     overrides_N66*/n66*; detect_board_from_text checks n71map/j71t before
     the generic s8003 bucket. PATCH_VERSIONS bumped: sshd_launcher 7.4,
     bbvoice_fix/vp_audio_fix/jetsam_stability 1.1 (forces re-apply via `patch`).
  2. src/ios16_sshd_launcher.c backported verbatim from upstream 57c5a89
     (GMR socket bind/rename race fix, ElleKit activation retries, launchctl
     kickstart instead of SIGKILL for SpringBoard bounce). Marker v7_4
     matches the patch_pmu version bump.
  3. src/libyigitzra1n_sb.m: Dynamic Island centering/target-width hardcoded
     375pt (4.7" models) -> live UIScreen width query, fallback 414 (N66AP).
  4. src/yigitzra1n_app/yigitzra1n_helper.m: thermal relief now includes
     N66AP-Info.plist (read + apply pairs, N66 first); board/product
     fallbacks N71mAP/iPhone8,1 -> N66AP/iPhone8,2.
  5. src/yigitzra1n_app/AppModels.swift + FeaturesView.swift: leftover
     "iPhone 6s" defaults/labels -> "iPhone 6s Plus" (deviceDisplayName
     already returned Plus for iPhone8,2/n66).
  6. Byte-corruption cleanup: scripts/00_check_env.sh had 6x printf '%s<LF>'
     split strings and 6x literal-CR in tr -d (functionally harmless but
     fragile); yigitzra1n.sh had 1x split printf in ensure_n66ap_devicetree.
     All restored to '%s\n' / '\r' textual form. bash -n clean.
  7. scripts/04_build_dtree.py: wrong-device example text was reversed
     ("6s Plus instead of 4.7-inch") -> fixed.
  8. src/dscpatch_n71.c: `Image im = {0}` (silences gcc maybe-uninitialized
     false positives; find_image only returns with *out filled).
- Checked and left alone: sleepd_stub.c gate is a superset (also allows
  iPhone8,1/N71*/N66mAP) — harmless safety stub, broader is safer;
  diag_bb.py kept at project root (PORT_NOTES references it);
  telemetry.sh tsmc_0x8003 tag unreachable on this port.
- STILL OPEN (non-fatal): build_watchfaces_support.py L505/L515 slot-scan
  assert fails on the iPhone 8 Plus cache; builders now skip it with a
  warning and the framework relies on the dyld-cache image. Proper fix
  needs the IP8 + iPad5 SystemOS caches re-downloaded for debugging;
  cosmetic (poster faces), not a boot blocker.
- Rebuild path: copy the 10 changed files (or whole payload) to the Mac,
  `rm -f build/bin/dscpatch_n71 build/bin/bbupdaterpatch_n71`, re-run
  prepare, then install. On-device `patch` picks up patch_pmu bumps
  (launcher 7.4 is installed by prepare-time manifest for fresh installs;
  existing installs get it via `./yigitzra1n.sh patch`).

## Device milestone 4 (2026-12-22): still logo-hung after audit rebuild
- User reports device STILL hangs at Apple logo (after re-boot attempts /
  audit rebuild cycle). Audit found no cellular cause for a logo-stage hang
  (logo precedes kernel userspace/CommCenter). Still missing the two pieces
  of evidence requested repeatedly: (1) `idevice_id -l` + `ideviceinfo`
  result while logo-hung, (2) `boot --verbose` on-screen freeze point /
  panic text + Mac terminal tail. Next: collect those before any further
  reinstall. Interpretation guide: no verbose text at all = death in
  Pongo/SEP/KPF stage (check engine_helper/PTE/preboot hash on Mac);
  verbose text freezing = kernel driver/mount point; ideviceinfo replies
  = userspace actually up, UI-layer hang.

## Device milestone 5 (2026-12-22): userspace IS up while logo-hung
- Step-1 check while logo-hung: `idevice_id -l` returns the UDID and
  `ideviceinfo -k DeviceName` replies "iPhone" -> lockdownd is alive.
- Step-2: `boot --verbose` reaches the OS console; hang is only the static
  Apple logo after the migration progress bar, no kernel panic.
- Conclusion: kernel + launchd + core userspace boot fine; the hang is in
  the UI layer after datamigration (SpringBoard / SetupAssistant-Buddy /
  backboardd display path vs. a crash-loop respawning silently). Next:
  pull CrashReporter via idevicecrashreport (device is paired/trusted since
  ideviceinfo answered) and/or live `ps` over USB SSH.

## Device milestone 6 (2026-12-22): crashreport inventory — Setup + CommCenter + Poster
- idevicecrashreport listing (device clock UTC during/after boot; boot
  21:53:19, user force-reset ~22:44 UTC) shows three distinct problems:
  1. `Setup-2026-12-22-215649.ips` (776 KB) — SetupAssistant crashed;
     consistent with logo hang instead of Hello (userspace/lockdownd up).
  2. CommCenter crash-LOOP: ~15 reports 21:53:29..21:57:20 (every ~10-25 s
     from boot+10 s), 31-65 KB each. Needs content check: same ATC/QMI
     libxpc trap as before (= DSC09 atc patch missing/ineffective in this
     build) or a new fault (bbvoice hook path)?
  3. ExtragalacticPoster x3 (21:56:15/16, 21:58:27) — WatchFaces extension
     crashing, matches the known non-fatal standalone-build failure.
- Also present: stacks+com.apple.datamigrator-2026-12-22-215528.ips
  (644 KB, boot+2m09s) — read its reason to see whether migration again
  stalled on a plugin (which one?) before eventually passing the bar;
  ResetCounter 21:53:19; forceReset-full 2026-12-23-054453 (user force
  restart after long logo hang; clock NTP-corrected by then).
- Next: user to upload zip of crashlogs (or paste exception/faultingThread
  extracts for Setup latest, CommCenter latest 215720, ExtragalacticPoster
  latest, + datamigrator stackshot reason line).

## Device milestone 7 (2026-12-22): Setup = purplebuddy launch watchdog 0x8BADF00D
- Setup-2026-12-22-215649.ips parsed: no exception; termination code
  2343432205 = 0x8BADF00D (watchdog kill), namespace 0xA. Detail:
  "process-launch watchdog transgression: application<com.apple.purplebuddy>:369
  exhausted real (wall clock) time allowance of 20.00 seconds";
  Foreground/Running; elapsed CPU 6.430s user / 0 system, app CPU 0.053s —
  i.e. Buddy BLOCKED on something (IPC wait), not CPU-spinning. launchd
  respawns it -> relaunch exceeds 20s again -> logo forever, lockdownd fine.
- Watchdog .ips has no 'threads' key (script KeyError after printing
  termination; CommCenter/Poster extracts still pending). Rerun with
  .get() guards + key dump to find any stack field.
- Buddy launch blockers to hunt in unified log / live stackshot: synchronous
  early XPC (locationd, mobileactivationd, keybagd/SEP, accountsd,
  MobileGestalt), or poster/framework dyld load stalls. ExtragalacticPoster
  crashes are probably incidental (poster extension respawn), verify.

## Device milestone 8 (2026-12-22): CommCenter crash CHANGED shape; Poster dyld missing
- CommCenter latest (215720): EXC_BAD_ACCESS SIGSEGV KERN_INVALID_ADDRESS
  at 0x50, faulting thread os_unfair_lock_lock <- QMIClientPool::requestClient
  <- CommCenter+0x5c406c <- dispatch lane. NOT the old ATC libxpc trap:
  forcing the supported path (DSC09 tbz NOP) moves the failure downstream —
  requestClient locks through a NULL pool (pool object never constructed
  because CommCenter's own supports-QMI gate is still false). Fix v2 for
  dscpatch atc mode: do NOT force the supported path; instead make the
  unsupported path safe — resume/cancel the freshly created connection
  before returning (or NOP the sole-ref release in createWithQueue cleanup)
  so client creation fails gracefully like on a WiFi iPad. Needs DSC09
  re-disasm of createWithQueue cleanup + connect-fn false path / stub IDs.
- ExtragalacticPoster (215827): EXC_CRASH SIGABRT namespace DYLD "Library
  not loaded: .../WatchFacesWallpaperSupport.framework/WatchFacesWallpaperSupport
  (no such file)" — confirms the non-fatal WatchFaces standalone-build
  failure leaves the framework without its binary on this donor combo;
  poster extension dies at launch. Cosmetic for now; real fix is the
  build_watchfaces_support L515 assert on the 8 Plus cache.
- purplebuddy stackshot is embedded in Setup.ips (stackshot.processByPid);
  pid 369 threads to be extracted to find its launch blocker (candidates:
  locationd CL silo, mobileactivationd, keybagd/SEP, or waiting on the
  crash-looping CommCenter). Hypothesis: fixing CommCenter's loop may by
  itself let Buddy complete launch.

## Device milestone 9 (2026-12-23): CommCenter NULL-pool crash root-caused; DSC31 requestClient guard implemented

- **Correct owner found (supersedes milestone-8 guess):** `QMIClientPool::requestClient` is exported by **libCommCenterMCommandDrivers.dylib** (CommCenter import idx 2664, lib ordinal 45 — verified via chained-fixup import table decode: name_offset at bits 32+, lib in low byte; slot ordinal is idx>>1 which misled the first decode to libCommCenterBase/lib#75). The image lives in **DSC subcache .31** (`dyld_shared_cache_arm64.31`, mach_header sc.31 fileoff 0x4309000, __TEXT VA 0x1f0a89000), not in any loose file in os.dmg/sysos.dmg. Export trie (in .42.dyldlinkedit, APFS-decimpfs LZBitmap — decompressed with a locally built reference decoder) gives requestClient at image+0x16d6b0 = VA 0x1f0bf66b0.
- **Crash mechanism confirmed by disassembly:** entry saves this->x20, sret->x19, then `add x0,x0,#0x50; bl os_unfair_lock_lock` (0x1f34871ec). CommCenter passes pool=NULL (member never constructed — pool creation inside lib45 is gated by the same supports-QMI family as the ATC predicate; CommCenter imports nothing else from the pool, it only receives the pointer). NULL+0x50 = fault addr 0x50, frames match exactly.
- **Fix v2 (this milestone):** new `dscpatch_n71 pool31` mode for DSC31, integrated in both builders after the DSC09 step. Replaces the `add` at fileoff 0x4476700 with `b cave`; cave sits in an 11×`ret` compiler padding sled at fileoff 0x43eb1f8 (0 xrefs into it; the preceding tiny function's own ret is preserved). Cave: `cbz x0,fail` → replay `add/stp/str/bl lock` verbatim and `b` back to after the lock call on the valid path; fail path zeroes the sret shared_ptr pair, `mov x0,x19`, `b epilogue` (fileoff 0x4476e8c). Tag: `[n66-pool31; site=+0x4476700, cave=+0x43eb1f8, epi=+0x4476e8c]`.
- **Host-verified:** patcher run on stock sc.31 copy — 11 instruction words changed, cave disassembly exact, CodeDirectory SHA-256 independently re-verified (6954/6954 pages). Builders guarded like DSC09 (skip-with-message if .31 absent). Expected device behavior: CommCenter stops crash-looping here; requestClient returns null pair → handler's existing null path (cbz) → no-service cellular state, boot proceeds. Rebuild: delete `build/bin/dscpatch_n71`, re-`prepare`, `install`; log must show the `[n66-pool31...]` line.
- **Still open:** (a) purplebuddy launch-watchdog loop — may be downstream of the CommCenter crash storm; if logo persists after this fix, extract pid-369 thread states from Setup.ips `stackshot` as requested. (b) Root pool-creation gate inside lib45 not flipped (deliberate: graceful-null mirrors WiFi-iPad behavior; forcing construction previously just moved the crash). (c) Other lib45 pool methods called internally with the same null pool would need the same treatment if new crash shapes appear.

## Device milestone 10 (2026-12-23): HELLO REACHED — first boot into SetupAssistant; touch dead

- User photo 2026-12-23 18:39: device boots into the Hello/language-selection screen (Emergency sheet open via power button). **purplebuddy launch-watchdog loop RESOLVED** — milestone-9 hypothesis confirmed: the CommCenter crash storm was Buddy's launch blocker (or at least the DSC31 guard removed the condition). No more need for the pid-369 stackshot extraction unless regressions appear.
- **New blocker: touch digitizer dead.** Display/backlight/render OK; no touch input (Emergency sheet opened with the physical button, not a tap). Prime suspects, in order:
  1. Multitouch calibration/config XML profile: the port applies a same-length string substitution (`C1,N71,2`->`C1,N66,2`, `multi-touch,n71,2`->`multi-touch,n66,2`) that was never verified against stock N66 files — if the driver looks up a differently-named N66 profile (or validates content), it finds no config and never binds/enables the digitizer.
  2. Kernel driver binding: kernelcache is iPad5-derived; the N66 touch controller's DT node/compatible may not match any driver in the donor kernel.
  3. PMU/regulator rail for the touch controller (patch_pmu interaction) — less likely, display rail works.
- Diagnostics requested from user (SSH over USB via iproxy while at Hello): `ioreg -l -w 0 | grep -i touch` (driver/DT binding), `find /System /private /usr -iname "*multitouch*"` (config XML presence/naming), Home-button responsiveness test (capacitive — if dead too, whole touch subsystem unbound rather than calibration-only), fresh `idevicecrashreport` listing.

## Device milestone 11 (2026-12-23): touch diagnosis — driver binds as j72, not n66,2

- On-device `ioreg` (via SSH at Hello): `multi-touch@0` AppleARMSPIDevice registered/matched/active; `"compatible" = <"multi-touch,n66","2","multi-touch,j72">` (note split entries); calibration blob present in DT. Driver `AppleMultitouchN1SPI` **bound and active** but `"IONameMatched" = "multi-touch,j72"` (iPad donor personality), NOT `multi-touch,n66,2` — its IONameMatch list is `("multi-touch,n66,2","multi-touch,j72")`, so the split compatible (`"multi-touch,n66"` + `"2"` as separate strings) never matches the single-string `n66,2` personality. IOHIDDevice instance count is only 2 (no confident digitizer HID device). Kext/plugin/firmware dir all present on device.
- Working hypotheses: (a) DT compatible format wrong in our build (needs stock n66ap DT comparison — fetching stock 15.8.8 DeviceTree.n66ap.im4p host-side); (b) touch firmware in /usr/share/firmware/multitouch is the iPad5 donor's, mismatched with the N66 calibration/firmware version string in DT blob; (c) HID plugin/backboardd not instantiating the digitizer device.
- Requested from user: `ls -la /usr/share/firmware/multitouch/`, IOHIDDevice list, recent multitouch log lines.

## Device milestone 12 (2026-12-23): touch root cause — Chestnut rail purged, wrong merge key, wrong .mtprops

- Host-side stock comparisons (15.8.8 N66 DT / kernelcache / N66.mtprops vs iPad6f donor vs our build):
  - Stock N66 DT mt compatible = single entry `multi-touch,n66,2` (value padded to 64B). Our built 2-entry blob was byte-correct; the milestone-11 "split entries" ioreg reading was a misread — matching compares full strings, and `IONameMatched=j72` is explained by last-match-wins over the 2-entry blob (cosmetic; driver uses personality props, not the matched string).
  - Stock N66 kernelcache touch: kext `AppleMultitouchSPIN66`, personalities `C1,N66` (merge `C1F5C,1`) + `C1,N66,2` (merge `C1F5C,2`, IONameMatch `[multi-touch,n66,2]`, fll-mval `0x17d3`). Template parity verified: every functional IDREF in our transplanted template resolves to the stock value in the iPad6f pi (parser-type/clk-val 1, touch-size-id/ref-clk-div 2, pressures 0/400/600, reset-deassert 0xf). Donor ipad6f has ONE touch personality: `C1,J72`, merge `C1F15,1`, fll-mval 0x17c9.
  - Merge mechanism: driver looks up `mt-merge-personality` name in `/usr/share/firmware/multitouch/<target-type>.mtprops`; the dict supplies the chip firmware blob ("Constructed Firmware") + Calibration Config. iPad J71s.mtprops (80,301B, all four board files byte-identical) contains ONLY `C1F15,1` (iPad firmware '0x0210.bin'). Stock N66.mtprops (244,424B) contains `C1F5C,1`+`C1F5C,2` (N66 firmware '0x0670.mihu').
  - **Root cause 1 (DT)**: the dead-phandle purge removed multi-touch `function-power_ana` because it targets `/device-tree/arm-io/i2c0/display-pmu` (Chestnut PMIC) — analog rail for the touch controller never invoked.
  - **Root cause 2 (kernel)**: template merge key `C1F5B,2` (harvested from N71) exists in no .mtprops we ship; IONameMatch also carried a stale `multi-touch,j72` fallback entry.
  - **Root cause 3 (firmware)**: hybrid DT sets target-type=J71s, so the driver opens J71s.mtprops (iPad content) instead of N66.mtprops (which the firmware rsync already stages).
- Fixes applied + host-verified on real stock bytes:
  - `04_build_dtree.py`: display-pmu removed from dead list (function-power_ana restored, target verified); n66ap mt compatible = single-entry stock format; asserts (compatible first entry + power_ana present). DT rev `n66_j71_v4_mtpow`.
  - `03_build_kernel.py` (board n66 only): merge `C1F5B,2`->`C1F5C,2`; IONameMatch drops j72 entry (pad 45->77B on ipad6f). Kernel rev `n66_v8_mtpow` (superseded by `n66_v9_chestnut` in milestone 15).
  - Both rootfs builders: after the 15.8.8 firmware rsync/merge, stage stock `N66.mtprops` content as `J71s.mtprops` (+ `N66AP.mtprops` alias).
- OPEN RISK (next cycle if touch still dead): `AppleChestnutDisplayPMU` driver is absent from iPad6f kernelcache (present in stock N66 and in iPhone10 16.7.16/20H392 kc; binary only 0x7fb B, deps = standard KPI + AppleARMPlatform). If iBoot does not default-enable the Chestnut rail, cycle 2 = graft the kext (pattern: `relink_baseband_mav13.py`; donor: iPhone10 20H392 kernelcache from the iPhone 8 IPSW already in our asset list). Confirm via device logs.
- Diagnostics requested from user after rebuild: tap + Home-button test; `ls -la /usr/share/firmware/multitouch/` (verify J71s.mtprops is 244424B); IOHIDDevice count; `idevicesyslog | grep -iE "multitouch|chestnut|mtprops|power_ana"` during boot.

## Device milestone 13 (2026-12-23): official activation fails — isMaverick() false on iPad DSC hybrid

- User report (3uTools screenshot): device shows `iPhone 6s Plus 64GB/Rose Gold, SN C39RH5XGRX4, iOS 16.7.16 | Activated`, but official activation fails with `Failed to read information of activation`. Suspected a wrong patch vs upstream (N71 activates officially).
- Audit vs upstream 364b4fa (v4.0.1): `06_build_rootfs.sh` fairplayd.A2->H2 donor swap and stock mobileactivationd handling are IDENTICAL to upstream — not the cause. The only activation-relevant differences are the port-added DSC patches (DetermineRadio entry-hook v3, DSC09 ATC NOP, DSC31 pool31 guard).
- Predicate chain resolved host-side: the DSC09 ATC gate `bl` target is a trampoline in sc.10 (VA 0x1a2525408) -> real fn VA 0x1ae144078 in sc.13 = export `capabilities::bb::radio::isMaverick()` in `/usr/lib/libBasebandCapabilities.dylib` (image +0x2078, TEXT va 0x1ae142000, fileoff 0x4d58078). Body: cached-bool getter; one-shot init stores (board-capability query result == 1). On the iPad5-DSC hybrid the query fails -> predicate false system-wide.
- Consumer scan: 7 adrp/add/br predicate stubs across slices .10/.14/.18/.32; DSC31 has 9 direct `bl` callsites to two of them (fileoffs 0xaabb7c, 0xaabc6c, 0xaabd60, 0xf7ba40, 0xf94128, 0xf96330, 0xf96438, 0xff9138, 0x1018364) selecting profile/singleton objects on the predicate. `MCommandDriversFactory::create` itself does not call it (vtable-dispatched, shared_ptr ctor) — the pool singleton selection happens upstream of it. CommCenter binary imports isMaverick 0 times (path is DSC31-resident libs).
- Root cause: isMaverick()==false -> non-Maverick profile selected -> QMIClientPool never constructed -> CommCenter has no baseband/IMEI -> activation cannot read device info. The milestone-9 pool31 guard had converted the resulting NULL-pool crash into graceful-null, masking the missing service (no-crash != working baseband). The DSC09 ATC NOP only un-gated that one ATC callsite.
- Fix: `dscpatch_n71.c` new `mav13` mode — signature-matched (10-insn entry sequence, unique in image) patch of isMaverick entry to `mov w0,#1; ret`. Wired into both builders as a guarded DSC13 block after the DSC31 block. Hardware IS Maverick (MDM9635M), so forced-true is semantically correct; ATC NOP + pool31 guard retained as safety net.
- Host-verified: compiled via the Linux OpenSSL path; ran on stock sc.13 (107,102,208 B): exactly the 8 entry bytes + one CD hash slot changed; rerun on patched output refused (signature count 0). Payload copies cmp MATCH x3.
- Device test pending (requires full DFU cycle — rootfs change): activation retry + `ideviceinfo -k IMEI` / `-k BasebandVersion` / `-k HardwareModel`; `idevicesyslog | grep -iE "qmi|commcenter|activation|mobileactivation|fairplay|baseband"`. If the pool is still null, next suspects in the same lib: `ipc::getNumQMIInstances()` (+0x44d4), `ipc::getTypeInternal()` (+0x4648), `uart::QMISupported()` (+0x1750) — same board-keyed capability family, force analogously. Touch milestone-12 retest rides along in the same reinstall.

## Device milestone 14 (2026-12-23): mav13 landed but activation still fails — capability board-init is the deeper gate

- User verified on-device DSC13 bytes at isMaverick entry: `20 00 80 52 c0 03 5f d6` — milestone-13 patch DID land. Activation still fails; `ideviceinfo` IMEI/MEID/BasebandVersion empty; Setup crash header `"basebandVersion": ""`. HardwareModel=N66AP / ProductType=iPhone8,2 correct.
- Crash inventory read: `Panics/` EMPTY (no kernel panics); ResetCounter is stale (07:27, `wdog btn_rst`, boot-failure-count 2 — STEP2-era hangs + button resets); Setup crashes = FrontBoard scene-create watchdog SIGKILL spinning in `+[W5Client sharedClient]` (pre-existing since milestone 4-8, not from m12/m13); JetsamEvent per-process-limit (morning Poster storm). NO CommCenter crashes — pool31 guard holding. Suspected "auto reboot" = low-battery shutdowns (`LowBatteryLog` 23:00) rather than panics; keep charger plugged during tests.
- Deeper root cause (host RE): the real capability derivation is a board-string init fn in libTelephonyUtilDynamic (DSC05, VA 0x193741384, huge 0x4e0 frame, zero direct callers — invoked via dispatch-once block). It matches the board-id string against ~40 five-char board names and sets globals on data page 0x1e1c80000: board id @+0xd30, ipc enum @+0xd34, maverick flag @+0xd38. Getters in libBasebandCapabilities (DSC13) read these via libTelephonyUtilDynamic cached getters (getNumQMIInstances callee @+0x1ad4 reads +0xd34; table[enum-1] = [6,3,3,0,3,0,0,0,3,3,3,3]; isMaverick callee @+0xbe2c reads +0xd38). On the iPad5 DSC the board string matches no phone case -> default branch zeroes all three -> enum 0 -> getNumQMIInstances()==0 -> QMIClientPool never built. Forcing isMaverick() at the DSC13 getter bypassed only its own cache, not the enum the pool path consumes.
- Fix: `patch_radio_n71` (DSC05) now also overwrites the capinit entry (sig-matched 3-insn prologue, unique in image) with the product-38 Maverick PCIe triple — `str 0x26->[+0xd30]; str 2->[+0xd34]; str 1->[+0xd38]; ret` (exactly the stock case block for id 0x26). Host-verified on stock sc.05: 23 instruction edits total, capstone decode clean (caught and fixed a hex-digit slip in the hand-encoded STR offsets before shipping: `0xb90d3109/0xb90d3509/0xb90d3909`). Rerun refused. Payload cmp MATCH x3; builder DSC05 echo updated.
- Device test pending (full DFU cycle): activation attempt + `ideviceinfo -k IMEI` / `-k BasebandVersion`; user advised to keep charger connected (battery-shutdown suspicion). Touch diagnostics still outstanding (mtprops size + ioreg multitouch/chestnut) — Chestnut graft remains the likely touch cycle after this.

## Device milestone 15 (2026-12-24): Chestnut display-PMU driver grafted for touch rail

- Touch still dead after the milestone-12 cycle (DT `function-power_ana` restored, `C1F5C,2` merge key, N66.mtprops staged as J71s) — user asked to fix touch + activation together. m14 (DSC05 capinit triple-force) already implemented/verified; this milestone adds the touch fix.
- Root cause: the iPad6f (16.7.16) kernelcache has NO `com.apple.driver.AppleChestnutDisplayPMU`, so the N66 touch controller's analog power rail (`function-power_ana` -> `/arm-io/i2c0/display-pmu`, compatible `display-pmu,chestnut`) has no driver to enable it. AppleMultitouchN1SPI can bind and open calibration, but the rail stays off.
- Donor selection (host-verified): the 15.8.8 N66 donor seg layout mismatches the 16.7.16 dst `AppleARMPlatform` sizes, breaking pointer translation (unresolved VA `0xfffffff0079a6c10`). The 16.7.16 iPhone10 kernelcache (`kernelcache.release.iphone10`, iPhone8 IPSW 122-76738) matches layout exactly and carries an identical 0x7fb-B TEXT chestnut. New `scripts/relink_chestnut.py` auto-fetches it via HTTP Range (mirroring mav13's donor fetch, cache `.cache/iphone10_donor/`), unwraps FAT->arm64, and grafts AppleChestnutDisplayPMU (TEXT 0x7fb / TEXT_EXEC 0xcd4 / DATA_CONST 0xed8 / DATA 0x150; personality IONameMatch `display-pmu,chestnut`, provider AppleARMIICDevice).
- Victim: `com.apple.driver.AppleDiskImages2` — pure IOResources service kext for kernel disk-image mounting, no hardware personality, zero dependents in the dst prelink graph (asserted in-script); Cryptex/APFS boot does not use it. (AppleALSColorSensor would also never bind on N66, but its `__DATA` segment is too small for the 16.7.16 donor's low-12 layout; gpu,s8000/adbe0/ave,nfc-primary candidates all bind on N66 and were rejected.)
- Placement: donor `__TEXT` takes the victim header-chain slot (pad header fills the 0x2a80 remainder so mav13's whole-segment chain walk stays valid); exec/data segments placed inside victim ranges with minimal low-12 page delta. Mechanism adapted from `relink_baseband_mav13.py` (ADRP fix + CFG consumer walk, KASLR pointer translation via donor kaslr list + symtab names + dep-segment ranges, prelink XML transplant preserving IDs).
- Host-verified end-to-end (sandbox): graft from cached donor and from fresh CDN auto-fetch both succeed and are byte-identical; internal verify passes (header-chain walk, no dangling IDREFs, KASLR targets in-range, kmod+0x9C == TEXT placement, victim absent, chestnut present). mav13 compatibility checked: mav13 evict victims disjoint and unchanged, chestnut ranges don't collide with mav13 placements.
- Wiring: `03_build_kernel.py` step [4b/9] runs `relink_chestnut.py` on the cs42 output, feeding mav13 (chain: cs35 -> cs42 -> chestnut -> mav13 -> d2255 -> late patches -> Kernel64Patcher). Chestnut graft is independent of mav13's clang bridge compile.
- Device test pending (same DFU cycle as m14): touch tap + Home-button; SSH checks `ioreg -l -w 0 | grep -i chestnut` (driver should be active), `ls -la /usr/share/firmware/multitouch/` (J71s.mtprops = 244424 B), `idevicesyslog | grep -iE "chestnut|multitouch|mtprops|power_ana"`. Activation retest (m14) rides along: `ideviceinfo -k IMEI` / `-k BasebandVersion`, charger plugged in.

## Device milestone 16 (2026-12-24): m15 chestnut ACTIVE on device, touch still dead; m14 landing unverified (dd path empty)

- User retest (full DFU cycle with m14+m15): activation still fails, touch still dead. Device evidence returned:
  - **Chestnut graft LANDED**: `ioreg` shows `AppleChestnutDisplayPMU` registered/matched/**active**, `IONameMatched=display-pmu,chestnut`, node `compatible=<"display-pmu,chestnut">`. IOKitDiagnostics `"AppleChestnutDisplayPMU"=1`.
  - **Firmware staging LANDED**: `/usr/share/firmware/multitouch/J71s.mtprops` = 244424 B (N66 content), plus J71t/J72s/J72t/N66/N66AP all 244424 B.
  - **Multitouch driver ABSENT from registry**: `grep -i multitouch` on full ioreg returned nothing; `DigitizerTransducer=0`, `IOHIDDevice=2` (unchanged since m11). Service either never matched or matched-and-terminated.
  - **Suspicious**: IOKitDiagnostics `"AppleDisplayPMUFunctionLDOEnable"=0` — grafted chestnut appears active but may have created NO power-function children, which would make multitouch's `function-power_ana` call fail -> start abort -> service termination. Needs subtree dump + boot syslog to confirm.
  - **dd of DSC05 returned empty** (stderr was suppressed in my command): path `/System/Library/dyld/dyld_shared_cache_arm64.05` unverified on device; m14 landing still unknown. `/tmp/act.log` grep also empty (file may not exist at that path).
- Host-side re-verification this round:
  - Full builder chain replicated host-side (base patches -> cs35 -> cs42 -> chestnut): graft succeeds on the real chain input, same placements, internal verify passes. (cs35/cs42 scripts exit non-zero in sandbox only at their `otool` verify step, absent here; relink output itself completes.)
  - `AppleMultitouchSPIC1F15` personality in chain output: IONameMatch `['multi-touch,n66,2']`, merge `C1F5C,2`, provider AppleARMSPIDevice. Correct.
  - Built DT (`dt_cycle1.fdt`) vs stock N66: spi2, spi2/multi-touch (compatible single-entry `multi-touch,n66,2` len 18 vs stock len 64 padded — matching-safe), function-power_ana bytes identical, i2c0, i2c0/display-pmu (reg/interrupts) — all byte-identical. DT exonerated.
  - m14 patcher re-run on stock sc.05: capinit bytes @0x5bdd384 = `e8 29 27 f0 c9 04 80 52 09 31 0d b9 49 00 80 52 09 35 0d b9 29 00 80 52 09 39 0d b9 c0 03 5f d6`, 23 edits, CD refreshed. Device decimal offset = 96326532.
- Next diagnostics requested (round 2): correct DSC05 path via `ls /System/Library/dyld/` + unsuppressed dd; IODeviceTree plane dump for multi-touch/display-pmu; `ioreg -r -c AppleMultitouchN1SPI` and `-c AppleChestnutDisplayPMU` subtree dumps; DisplayPMUFunction grep; `/tmp` listing; CrashReporter listing; `ideviceinfo -k IMEI/-k BasebandVersion` from Mac; boot-time `idevicesyslog` capture grepped for multitouch/chestnut/power_ana/qmi/commcenter.
- Open theories ranked: (touch) chestnut children/functions missing or I2C probe failure inside grafted driver -> multitouch start abort; (activation) m14 not landed (path/build) OR capinit never invoked on hybrid OR pool built but CommCenter↔baseband channel dead. Syslog will separate these.

## Device milestone 17 (2026-12-25): bootlog proves enum still 0 — m17 forces capability getters/predicates directly

- Round-2 diag run (new `diag_round2.sh` at repo root: ideviceinfo + boot syslog capture + SSH dump in one go): IMEI/BasebandVersion/MEID still empty. **SSH dump failed** (`kex_exchange_identification: Connection reset`) — root cause: a stale manual `iproxy 2222 22` from earlier sessions still held the port, so the script's iproxy could not bind and SSH hit the dead tunnel. Script fixed: `pkill -f iproxy` before starting, settle sleep, SSH retry loop (24x5s probes).
- Bootlog (105k lines; capture DID span a reboot — pid churn + second [connected]): CommCenter `<Error>: Unable to supply dictionary; MEID(ready=0) and IMEI(ready=0)` both boots, `Unknown device type.`, `Service is not available`; mobileactivationd Code=-8/Unactivated is downstream noise. ZERO multitouch/chestnut/qmi lines. kernel[ relay lines are only memorystatus/corpse notices — **early-boot IOKit kernel messages are not delivered by this relay**, so touch still needs on-device evidence (ioreg subtree + on-device `log show`, both now in the fixed script).
- Correct on-device DSC path (round-1 dd was wrong, hence empty): `/System/Cryptexes/OS/System/Library/Caches/com.apple.dyld/dyld_shared_cache_arm64.05` (builders patch exactly there).
- Getter architecture (fresh disasm): DSC05 GetterA (image +0x1ad4) / GetterB (+0xbe2c) are dispatch_once (token globals+0xd58) raw reads returning `[+0xd34]` enum / `[+0xd38]` flag; DSC13 predicates (isMaverick cache byte +0x4ad tok +0x540; getNumQMIInstances cache +0x72c tok +0x740; getTypeInternal cache +0x730 tok +0x758; QMISupported byte 0x1dd9a61a8 tok +0x3a0) each run their own once-init computing from the DSC05 globals. m14 (capinit entry force) therefore only helps if the DSC05 init block actually runs on the hybrid; "Unknown device type" says the enum still reads 0 — either m14 never landed (mtime-preserving sync can defeat build_all.sh's `-nt` check -> stale dscpatch binary) or the init block is never invoked. dd at the correct path distinguishes the two.
- Fix m17 (`src/dscpatch_n71.c`): load-site forces that preserve once-init semantics — DSC05 GetterA `ldr w0,[x8,#0xd34]` -> `mov w0,#2`, GetterB `ldr w0,[x8,#0xd38]` -> `mov w0,#1` (radio mode, after capinit); DSC13 mav13 mode additionally forces sibling return loads: getNumQMIInstances -> `mov w0,#3`, getTypeInternal -> `mov w0,#3`, QMISupported -> `mov w0,#1`. All 5 sigs verified unique file-wide on stock slices.
- Host-verified: DSC05 25 instruction edits (was 23), DSC13 5 edits (was 2); capstone decode of all 5 sites exact (`mov w0,#2/#1/#3/#3/#1`), neighbours intact, CodeDirectories refreshed, reruns refused (exit 1). Builder echoes updated in both rootfs builders. Payload synced.
- User cycle: `rm -f build/bin/dscpatch_n71` (force recompile regardless of mtimes) -> prepare -> full DFU STEP1/2/3 plugged in -> rerun fixed `diag_round2.sh` (now also checks m17 bytes + DSC13 isMaverick on device, chestnut subtree, multitouch class, on-device multitouch `log show`). Touch fix remains pending that evidence; chestnut subtree absence of DisplayPMUFunction children is still the lead hypothesis.

## Device milestone 18 (2026-12-25): touch smoking gun — stale DT with split compatible entries; DT rev bumped to v5

- Round-3 diag (user ran the previous script copy; SSH dump succeeded this time):
  - **Touch root cause found**: IODeviceTree shows `multi-touch@0` AppleARMSPIDevice nub registered/matched/active, but `"compatible" = <"multi-touch,n66","2">` — two split entries. The m12 kernel personality IONameMatch is the single string `multi-touch,n66,2`, which can never match split entries -> AppleMultitouchN1SPI has **0 instances**, DigitizerTransducer=0, IOHIDDevices are SPU-only. The node otherwise is m12-shaped (`function-power_ana` = <4e000000454c706402030000> present, Placement present).
  - Chestnut: active, `IOFunctionParent0000004E` registered (it is the phandle-0x4e function parent), but no DisplayPMUFunction children yet — secondary concern; functions are likely created on demand by consumers, recheck after the match is fixed.
  - Firmware: J71s.mtprops contains C1F5C,1 and C1F5C,2 (1x each) — exonerated.
  - DSC05 bytes still unknown (that run used the old script: only /System/Library/dyld tried, no arm64.05 there). `log show` sections empty (`command -v log` fails under ssh sh) -> script now calls /usr/bin/log directly and tries the Cryptexes path first.
- Host verification: current `04_build_dtree.py` (board n66ap) produces single-entry compatible `b"multi-touch,n66,2\x00"` (len 18) + function-power_ana, in both normal and ramdisk variants (assert at line ~292 also guards the first entry). So the builder is correct NOW; the on-device DT is **stale** — built from an intermediate m12-edit state (split format) and then frozen because the rev file already read `n66_j71_v4_mtpow`, so `ensure_n66ap_devicetree` skipped regeneration.
- Fix: DT rev bumped `n66_j71_v4_mtpow` -> `n66_j71_v5_mtcompat` in yigitzra1n.sh (all stamps/gates), forcing DT rebuild on next prepare. Same cycle as m17: user also deletes `build/bin/dscpatch_n71` to force patcher recompile.
- Verification targets next cycle (via updated diag_round2.sh): compatible single `<"multi-touch,n66,2">`; AppleMultitouchN1SPI instance + digitizer IOHIDDevice; m17 bytes on device (DSC05 GetterA load = 40 00 80 52, DSC13 sibling loads 60 00 80 52 / 60 00 80 52 / 20 00 80 52); IMEI/BasebandVersion non-empty.

## Device milestone 19 (2026-12-25): ACTIVATION SUCCESS via m17; touch still dead, diagnosis pending new diag run

- User screenshot (3uTools Batch Activation): device shows `iPhone 6s Plus 64GB/Rose Gold, SN C39RH5X8GRX4, iOS 16.7.16 | Active (Unconfigured)` + green **"Activation Successful"**. **m17 works**: forced capability getters/predicates (enum=2) let CommCenter build the QMI pool, IMEI/MEID become available, official activation completes. ("Unconfigured" = activated, SetupAssistant not yet walked through — needs touch or skip.)
- Touch STILL dead after the combined m17+DTv5 rebuild cycle. Unknown yet whether the DT rebuild actually landed single-entry compatible (needs the new diag run) or the driver now matches but fails downstream (firmware/power).
- Chestnut donor structure (host strings): the iphone10 `AppleChestnutDisplayPMU` bundle contains THREE classes — `AppleDisplayPMU` (base), `AppleDisplayPMUFunctionLDOEnable`, `AppleChestnutDisplayPMU`. Log strings: `AppleDisplayPMU::start: %s _pmuIICNub: %p`, `AppleChestnutDisplayPMU::handleStart: iic read failed`, `handleStart: failed to allocate lock`, `setLDO: iic read/write failed`. So handleStart performs I2C reads (chip probe) — the LDO function child is plausibly created only after a successful probe; on-device diagnostics showed the function class registered with 0 instances. ipad6f kc itself has NO DisplayPMU personalities (scan empty) — the grafted bundle is the sole source.
- Next evidence (user to rerun updated diag_round2.sh, send only diag_round2_out.txt): IODeviceTree compatible (single vs split), AppleMultitouchN1SPI instance count, chestnut subtree/DisplayPMUFunction presence, /usr/bin/log multitouch+chestnut lines (grep targets: "handleStart", "iic read failed", "setLDO", "AppleDisplayPMU::start"), m17 landing bytes (DSC05 GetterA load 40 00 80 52; DSC13 siblings), DSC05 correct-path resolution.
- If compatible is single but driver still absent/dead: focus chestnut handleStart I2C path (bus/reg/clock on hybrid DT) or grafted-kext child-instantiation correctness; if driver matches+starts but no digitizer HID: firmware/SPI stage via log lines.

## Device milestone 20 (2026-12-25): m17 bytes all landed + Activated on device; DT still split — stale builder/gate on Mac suspected, gate hardened (DT rev v6)

- Round-4 diag (new script, 07:55): `ideviceinfo` ActivationState=Activated, BasebandVersion=12.00.00. On-device DSC bytes ALL match m17 expectations: DSC05 capinit triple (e8 29 27 f0...), GetterA load `40 00 80 52`, GetterB `20 00 80 52`, DSC13 isMaverick entry (20 00 80 52 c0 03 5f d6), siblings (60 00 80 52 / 60 00 80 52 / 20 00 80 52). Device DSC path is /System/Library/Caches/com.apple.dyld/. **Touch still dead: compatible STILL <"multi-touch,n66","2"> split**, 0 multitouch instances, chestnut active without children (IOFunctionParent0000004E present). /usr/bin/log does not exist on device (log show sections empty; not needed).
- Host flow audit: prepare step 5/7 builds DT unconditionally via 04_build_dtree.py --board n66ap (main -> build_dtree ramdisk_mode=True, host-verified single-entry + assert); cmd_install (STEP1) calls ensure_n66ap_devicetree before restore and stages build/ im4p into hybrid_ipsw all_flash when cmp differs. With current files the split DT cannot be produced (builder assert) — so on the Mac either 04_build_dtree.py or yigitzra1n.sh is stale (sync gap), freezing the m12-era split im4p behind the rev gate.
- Hardening: DT rev bumped v5 -> v6 (4 stamps) AND ensure_n66ap_devicetree now also rebuilds when scripts/04_build_dtree.py is newer than the im4p (mtime condition), so a builder fix can never again be masked by a stamped-but-stale im4p. Payload synced.
- User actions: verify on Mac (`grep -n "mt compatible mismatch" scripts/04_build_dtree.py` must show the assert; `grep -c n66_j71_v6_mtcompat yigitzra1n.sh` >= 3), sync those two files if stale, delete DT caches (build/DeviceTree.n66ap.im4p, build/.n66ap_dt_rev, staged copies in hybrid_ipsw/ssh_ramdisk_ipsw all_flash), prepare, DFU STEP1/2/3, tap test, rerun diag (send diag_round2_out.txt only). Expected: compatible single <"multi-touch,n66,2">, multitouch instance appears. If driver then matches but digitizer still absent, next stage = chestnut handleStart I2C probe / function creation (log strings recorded in m19).

## Device milestone 21 (2026-12-25): Mac builder current, root script stale; DT self-verification added to ensure

- User Mac checks: `grep "mt compatible mismatch" scripts/04_build_dtree.py` FOUND (line 294) — builder current. `grep -c n66_j71_v6_mtcompat yigitzra1n.sh` = **0** — root script not synced since v5. So the split DT on device is an m12-intermediate artifact that successive partial syncs + rev gates never regenerated (prepare step5 builds DT from whatever 04_build_dtree.py is present; stages via 06 rootfs copy and ensure cmp-copy — all faithfully propagated the stale split im4p while it remained the newest builder output on disk at those times).
- Flow audit (host): only ONE multitouch-compatible writer exists (04_build_dtree.py:290, single-entry for n66ap, assert-guarded); 06_build_rootfs.sh:357 copies build/ DT into hybrid; cmd_install calls ensure_n66ap_devicetree before restore; ensure stages build/ -> hybrid/ssh_ramdisk all_flash on cmp-diff. No other DT writers. Kernel does NOT comma-split compatibles (device shows display-pmu,chestnut single; stock personality/DT both single-string and functional).
- Hardening (yigitzra1n.sh): new `dt_mt_ok` helper (pyimg4 decompress + byte checks: single-entry present AND split absent; rc 0 ok / 1 bad / 2 unverifiable). ensure_n66ap_devicetree now verifies every staged DT after the cmp-copy staging; a malformed copy is rebuilt in place via 04_build_dtree.py (and build/ copy refreshed), re-verified, and aborts with a clear error instead of flashing a touch-dead DT. set -e-safe rc capture (`|| dt_rc=$?`). Host-tested: current builder output -> rc 0; synthetic split DT (same-length byte swap) -> rc 1.
- User actions: sync yigitzra1n.sh (v6 + self-verify), delete DT caches (build im4p + rev + staged hybrid/ssh_ramdisk copies), prepare, DFU STEP1/2/3, tap test. With self-heal in ensure, STEP1 alone would also repair the staged DT; prepare kept for a clean full rebuild. If touch still dead after verified-single DT: next stage is chestnut handleStart I2C probe / LDO function creation (m19 log strings) and multitouch start stage — diag rerun (send diag_round2_out.txt only) decides.

## Device milestone 22 (2026-12-25): touch still dead after v6 instruction; diag upgraded with Mac preflight

- User reported "chua dc" (still no touch) after the m21 instruction, but no new diag file reached the workspace (latest upload still diag_round2_out-3.txt, the 07:55 m17-verified run) — so device-side DT state after the supposed v6 cycle is UNKNOWN: cannot yet distinguish (a) Mac never synced yigitzra1n.sh v6/self-verify, (b) STEP1 not re-flashed with new DT, (c) DT now single but driver start fails downstream (chestnut handleStart I2C / multitouch start).
- diag_round2.sh upgraded: new "MAC PREFLIGHT" section auto-reports on the Mac — grep counts for n66_j71_v6_mtcompat and dt_mt_ok in yigitzra1n.sh, builder assert count, build/.n66ap_dt_rev contents, and pyimg4 verdicts (SINGLE-OK / SPLIT-BAD / NO-MATCH-AT-ALL / MISSING) for build/DeviceTree.n66ap.im4p + hybrid + ssh_ramdisk staged copies. Host-tested against synthetic good (SINGLE-OK) and same-length split (SPLIT-BAD) im4ps; bash -n + embedded device sh -n (92 lines) OK.
- Device section additions: log-binary hunt (ls /usr/bin/*log*, find maxdepth1, /var/db/diagnostics) + LOG_BIN discovery used by both log-show sections (was hard-gated on absent /usr/bin/log); exact-node dumps `ioreg -p IODeviceTree -r -n multi-touch@0` and `-n display-pmu`.
- Next: user syncs newest diag_round2.sh, runs it (reboot prompt as before), sends ONLY the new diag_round2_out.txt; reading key: preflight SPLIT-BAD => sync/build-staging still stale; preflight SINGLE-OK x3 + device SPLIT => STEP1 did not flash new DT; device SINGLE + still deaf => driver-start stage (chestnut/multitouch), bootlog grep decides.

## Device milestone 23 (2026-12-25 21:39 PST): out-4 proves Mac ran the OLD root script; diag preflight learns to find the repo

- diag_round2_out-4 (21:39): all m17 DSC bytes correct on device (capinit/GetterA/GetterB/DSC13 loads). BUT multitouch compatible STILL split <"multi-touch,n66","2">; AppleMultitouchN1SPI empty; chestnut active, AppleDisplayPMUFunctionLDOEnable=0; firmware dir + DSC05 timestamps 21:04-21:06 (a prepare+install DID run that evening; boot 21:36). ActivationState read Unactivated at 3-min uptime with load avg 311 — bytes are correct, likely sampled before activation flipped; not treated as m17 regression, recheck next run.
- MAC PREFLIGHT in out-4: every item MISSING_FILE / (none) / pyimg4-unavailable — diag_round2.sh was run from a folder containing no repo files (script copied alone), so it checked the wrong directory and system python3 (no pyimg4). Inconclusive by itself, BUT combined with the host audit it closes the case: host chain (prepare step 5/7 unconditional 04_build_dtree.py --board n66ap build -> 06_build_rootfs.sh:357 cp to hybrid all_flash) provably emits single-entry (builder :290 + assert; main() both outputs board=args.board). A split DT flashing after a 21:04 prepare means the Mac executed the OLD yigitzra1n.sh (v6 grep count 0 confirmed earlier), whose DT flow kept the stale m12 split im4p behind its rev gate. Builder file on Mac is current; root script is the stale one. dt_mt_ok already uses ${VENV_PY:-python3} (repo .venv) — sound once synced.
- diag_round2.sh preflight hardened: locates the repo under $HOME (prefers the yigitzra1n.sh containing n66_j71_v6_mtcompat, then *n66ap* path), uses $REPO/.venv/bin/python3 for pyimg4 verdicts, count lines fixed (grep -c exit-1-on-zero-match no longer appends MISSING_FILE). Bootlog grep split: driver/kernel lines first (multitouch/chestnut/DisplayPMU), CommCenter/QMI second with libPCITransport/task spam filtered (out-4's 120-line budget was entirely CommCenter debug). Host-tested from /tmp: correctly found the n66ap repo (v6=4, dt_mt_ok=3, assert=1).
- User actions: copy BOTH yigitzra1n.sh (current) and diag_round2.sh into the Mac repo root (next to scripts/); verify grep counts (v6=4, dt_mt_ok>0); rm DT caches (build im4ps + .n66ap_dt_rev + both staged all_flash copies); ./yigitzra1n.sh prepare; DFU STEP1/2/3 plugged in; tap test. With the synced script, ensure_n66ap_devicetree now rebuilds + hard-verifies staged DTs and exits 1 on a malformed compatible instead of silently flashing it — a wrong sync can no longer produce another silent touch-dead cycle. If touch still dead with a verified-single DT: chestnut children (handleStart I2C) is the next stage, decided by the new diag's driver-lines bootlog section.

## Device milestone 24 (2026-12-25): Mac file is m20/v6, not pre-v6 — correction + m21 file handed over

- User Mac grep in repo root: `grep -c n66_j71_v6_mtcompat yigitzra1n.sh` = 4, `grep -c dt_mt_ok yigitzra1n.sh` = 0. So the Mac root script is the m20 version (v6 rev + builder-mtime gate, synced) but WITHOUT the m21 self-verify (dt_mt_ok). m23's "Mac ran the OLD pre-v6 script" was wrong; corrected. Host current file: v6 count 4, dt_mt_ok count 3.
- Open mechanical question: m20's prepare step 5/7 already builds DT unconditionally via 04_build_dtree.py CLI, yet the 21:04 prepare still flashed a split DT — so on the Mac either that builder invocation failed/no-opped silently (leaving the stale im4p for 06's cp), or the flashed DT did not come from build/DeviceTree.n66ap.im4p. The m21 file settles it: ensure_n66ap_devicetree hard-verifies staged copies (dt_mt_ok, VENV_PY-aware) and exits 1 if still malformed after in-place rebuild — next run either lands single-entry or aborts loudly at the exact stage.
- Handed user the exact host yigitzra1n.sh (dt_mt_ok=3) via file presentation for direct download into the Mac repo root; verify after copy: v6=4 AND dt_mt_ok>0. diag_round2.sh (m22/m23 preflight) sits beside it in repo root.

## Device milestone 25 (2026-12-26): still no touch; waiting on bisect data — diag_touch.sh (no-reboot mini diag)

- User reports touch still dead after the m21-file instruction; no new diag uploaded and no word on whether install aborted at the DT hard-verify. Device-side stage unknown (Mac-staged DT vs flashed DT vs driver start).
- New `diag_touch.sh` (repo root): no reboot prompt, ~40 lines of output. Mac part: locate repo (prefers dt_mt_ok-containing yigitzra1n.sh), v6/dt_mt_ok counts, rev stamp, .venv-python SINGLE/SPLIT verdicts for the 3 staged DT copies, ideviceinfo ActivationState. Device part (USB SSH, 12x5s retry): multi-touch@0 compatible + function-power_ana/ldo lines only, AppleMultitouchN1SPI instances, chestnut match/children + LDOEnable instances, IOHIDDevice class census, J71s.mtprops C1F5C keys. bash -n + device sh -n + py_compile + repo-locate functional test all OK.
- Reading: Mac SPLIT-BAD => sync/builder invocation still broken (install should have aborted — if it didn't, script on Mac still not m21). Mac SINGLE-OK + device split => flashed DT is not the verified staged copy (wrong hybrid/engine path). Device single + no multitouch instance => matching OK, start fails (chestnut LDO child / SPI probe) — next stage. Device single + instance present => HID/userspace stage.

## Device milestone 26 (2026-12-26): diag_touch SSH failed on Mac; patch retries + error surfacing

- User ran diag_touch.sh: SSH failed (only the tail line pasted back). Possible causes: phone in DFU/restore (no sshd concept there), phone still booting (out-4 showed load 311 at 3-min uptime; 12x5s retry window too short), or sshpass missing on the Mac (script silently never attempted). The decisive Mac-side section (repo counts, DT SINGLE/SPLIT verdicts, ideviceinfo) sits at the top of diag_touch_out.txt on the Mac — requested that part instead of a rerun.
- diag_touch.sh patched: 24x5s retries; `sshpass:` presence line in preflight; FAILED branch now prints the verbatim last SSH error (or brew-install hint). bash -n + device sh -n OK.
- Next: user sends top of existing diag_touch_out.txt + phone screen state (Hello vs logo vs DFU). If DFU/restore: finish STEP2/3 first, SSH only exists once booted with the sshd launcher payload.

## Device milestone 27 (2026-12-26 22:25 PST): Mac side now perfect (all DTs SINGLE-OK), device still carries old split flash

- diag_touch_out (22:25): Mac repo (~/Downloads/workspace-*/yigitzra1n-n66ap) v6=4, dt_mt_ok=3, rev stamp v6, and build/ + hybrid + ssh_ramdisk DeviceTree.n66ap.im4p ALL SINGLE-OK (26248 B). ideviceinfo: iPhone8,2, Baseband 12.00.00, ActivationState Unactivated (9-min uptime, load settled 1.88).
- Device (SSH worked this time): compatible STILL split <"multi-touch,n66","2">, power_ana/ldo present; no AppleMultitouchN1SPI; chestnut matched, no LDO children; HID census = AppleSPUHIDDevice only (no digitizer); J71s.mtprops C1F5C,1 + C1F5C,2 present.
- Host audits this round: stock 15.8.8 N66 DT compatible is SINGLE (byte-verified) — device split is our intermediate-build artifact, not stock. cmd_install STEP 2/3 restore = `engine_restore ... "$BUILD_DIR/hybrid_ipsw"`; run_engine_with_fast_dns adds only a DYLD dylib (no caching/copying). ensure_n66ap_devicetree runs at install start and re-verifies staged DTs. => If a full install had flashed the current hybrid, the device would be single. Conclusion: no full install has run since the Mac DTs became single (prepare does not touch the phone; the 22:16 boot was a reboot of the previous 21:36 split-flash install).
- Next: user runs full `./yigitzra1n.sh install` (STEP1 SHC -> STEP2 NAND restore -> STEP3 PTE -> boot, plugged in), then ./diag_touch.sh again. Expected: device compatible single-entry. If device STILL split after a confirmed full install, the restore path itself is suspect (engine component mapping) and gets staged+verified next. Activation Unactivated persists across boots — downstream of touch/SetupAssistant (or 3uTools re-activation); not the current blocker.

## Device milestone 28 (2026-12-26): user confirms install runs every cycle — verified hybrid is NOT what lands on device; hunt widens

- User: installs right after every prepare. m27's "no install since single" theory is WRONG; retracted. Fact pattern now: Mac build+hybrid+ssh_ramdisk DTs SINGLE-OK (26248 B, diag_touch 22:25) AND full install runs each cycle, yet device compatible stays split. So the flashed/booted DT is not the verified hybrid copy.
- Restore/boot audit: hybrid BuildManifest = stock 15.8.8 N66 manifest (06:335 unzip from IPSW_1588, only MinimumSystemPartition/SSV tweaks); STEP 2/3 engine_restore reads hybrid_ipsw live (run_engine_with_fast_dns = DYLD only, run_engine_clean cwd=ENGINE_DIR, no caching). pongo_boot.py contains zero DeviceTree references — boot DT comes from the NAND DT partition iBoot loaded, i.e. what STEP2 flashed. 06 writes DT only to Firmware/all_flash/DeviceTree.n66ap.im4p.
- Remaining suspects: (1) TWO repo copies on the Mac — diag_touch found ~/Downloads/workspace-<uuid>/yigitzra1n-n66ap (dt_mt_ok=3) via find, but the user's install terminal may sit in a different copy (their earlier dt_mt_ok=0 grep was in that shell's cwd); the Downloads copy may have been prepared once while installs run elsewhere with a stale split hybrid. (2) A hidden stale DeviceTree*.im4p (ramdisk variant / engine dir) or a manifest identity mapping DeviceTree to a different filename than the verified one.
- diag_touch.sh extended: lists ALL yigitzra1n.sh copies under HOME with v6/dt_mt_ok counts; recursively verdicts EVERY build/**/DeviceTree*.im4p; prints hybrid BuildManifest DeviceTree identity -> Path mapping. Host-tested on a synthetic tree (hidden split copies in build/ root ramdisk variant + engine/image4 both caught; manifest path printed). bash -n + sh -n + py_compile OK.
- Next: user reruns diag_touch (no reboot), sends file; also `pwd` + `grep -c dt_mt_ok yigitzra1n.sh` in the install terminal. If a second stale copy exists, ALL future prepare/install must run from the copy diag_touch reports with SINGLE-OK hybrid.

## Device milestone 29 (2026-12-26 22:30 PST): only one live repo copy (Downloads, all-DT-single); mtime bisect added

- diag_touch_out-2 inventory: HOME copies = ~/.Trash (v6=4, dt_mt_ok=0 — the m20 script file itself, trashed), ~/Downloads/workspace-01a2adee.../yigitzra1n-n66ap (v6=4, dt_mt_ok=3 — the live copy), ~/Downloads/workspace-01a2adb2.../yigitzra1n-n66ap (v6=0, dt_mt_ok=0 — older download). The m20 copy the user grepped (v6=4/dt_mt_ok=0) matches the now-trashed file's folder.
- In the live Downloads copy EVERY DeviceTree*.im4p verdicts SINGLE-OK: build n66ap + ramdisk variant (26248), hybrid + ssh_ramdisk n66ap (26248) and n66map (26126) copies. Hybrid manifest carries n66ap + n66map identities pointing at their respective all_flash files. No hidden split DT in the live copy.
- Device unchanged (same boot session 22:17, uptime 13 min at 22:30): split compatible, no multitouch instance, chestnut childless, Unactivated.
- Remaining ambiguity: installs may have run from the now-trashed m20 copy (whose hybrid evidently stayed split through many prepare+install cycles — mechanism still unexplained, possibly its prepare lacked the unconditional DT build or its builder copy predated the assert), OR the live copy's single DTs postdate the last STEP2 flash. diag_touch now prints mtimes (macOS stat) for build DTs, hybrid DT, manifest, rev stamp to compare against install time.
- Instructed: run prepare+install ONLY in the Downloads live copy (cd to the exact "repo dir used"), ignore/delete the adb2 stale download, never cd into other copies. If device still split after an install that postdates SINGLE-OK mtimes, restore-path (engine_restore identity/component) bug is confirmed and gets the fix next.

## Device milestone 30 (2026-12-26): ROOT CAUSE FOUND — install checkpoint resume silently skips the NAND restore; fixed in prepare/ensure/detect

- User confirms diag_touch_out-2 was taken AFTER a full restore cycle. Wrong-copy and not-yet-installed theories are dead. Mac live-copy hybrid DT is SINGLE-OK, device DT split, across many prepare->install cycles.
- Root cause in cmd_install state machine: INSTALL_STATE_FILE=build/.install_state persists STEP1_DONE/STEP2_RESTORE_DONE/STEP3B_PTE_DONE across runs. On resume (prompt defaults Y), STEP2_RESTORE_DONE+ => skip_step1=1 AND skip_step2=1 => install performs NO NAND restore (STEP3B also skipped when already PTE-done) and goes straight to boot. Worse, detect_install_state() synthesizes STEP2_RESTORE_DONE from mere artifact existence (signed-SEP.img4 + any block .bin) when the state file is absent — so the skip is effectively permanent once engine artifacts exist, even across prepare runs. This explains the entire arc: DT (and any NAND-side component) froze at the FIRST successful install's flash (split-era builder output), while kernel grafts still landed because cmd_boot uploads the fresh kernelcache via Pongo each boot, and DSC/rootfs tweaks landed via the SSH `patch` command — masking the dead restore for weeks.
- Fix (yigitzra1n.sh, host-verified bash -n + detect logic unit test):
  1. cmd_prepare end: fingerprint = sha256(DeviceTree.n66ap.im4p)/sha256(kernelcache.release.n66.im4p) -> build/.build_id and DT-only -> build/.dt_hash. Fingerprint change clears .install_state; DT-hash change ALSO deletes cached SHC/PTE boot blocks + archive (.prerestore) so STEP 1 recaptures fresh (covers the possibility that DT bytes ride inside boot blocks).
  2. detect_install_state(): if build/.build_id exists and state file is absent, return "" (deliberately cleared) instead of synthesizing STEP2_RESTORE_DONE from artifacts. Legacy installs without .build_id keep the old fallback.
  3. ensure_n66ap_devicetree DT-rebuild branch: same checkpoint+block clearing after a rebuild.
- diag_touch.sh extended: prints .install_state content + .build_id presence; python now byte-scans build/engine/block/*.bin, block/archive/*.prerestore, image4/* for single vs split multitouch DT patterns (host-tested: split block caught, clean block omitted, single block counted).
- Next: sync fixed yigitzra1n.sh into the live Downloads copy, run prepare (expect "[!] DeviceTree changed — cleared cached boot blocks..." and/or fingerprint line — first run after fix: .build_id/.dt_hash absent, so state clears via fingerprint path; blocks clear only if .dt_hash existed from a prior fixed prepare... NOTE: on the very first fixed-prepare, .dt_hash does not exist yet, so blocks are NOT deleted by fix-1's DT branch; but fingerprint branch clears state and detect no longer synthesizes resume, so STEP 1 runs — where the existing-block reuse prompt defaults Y. If the bin scan shows split DT bytes inside blocks, user must answer N to reuse (or delete build/engine/block/*.bin manually before install). Then full STEP1/2/3 -> boot -> tap test -> diag_touch (expect device single; bin scan + checkpoint lines included).
- Correction within m30: the DT-change block-clearing condition dropped its `-f .dt_hash` requirement (absent hash = changed), so even the FIRST fixed prepare clears suspect vintage boot blocks + checkpoint. No manual block deletion or STEP-1 reuse-prompt vigilance needed.

## Device milestone 31 (2026-12-26): fresh-workspace download + fixed script still no touch — checkpoint fix not sufficient; boot-block DT bytes are the next pinpoint

- User downloaded a fresh workspace (new folder, empty build/ except .cache), prepared + installed with the m30-fixed yigitzra1n.sh, still no touch. No diag uploaded yet.
- Fresh-folder install necessarily ran full STEP1 (no artifacts existed): SHC captured from the device in its pre-restore (split-DT) state, STEP2 flashed hybrid (SINGLE-OK DT), STEP3 PTE captured post-restore, boot still split. Therefore the checkpoint-resume bug (m30, real and fixed) was NOT the sole gate: the DT actually used at boot does not come from the STEP2-flashed NAND partition copy — prime suspect is DT bytes embedded in the SHC/PTE boot block bins (captured from the split-era device, uploaded by pongo_boot at SEP init, pongo_boot.py:697 uploads shcblock), surviving every reinstall because STEP1 always captures pre-restore state and reuse defaults to Y.
- Decisive next datum (no new cycle needed): updated diag_touch.sh (already in the fresh workspace) prints .install_state/.build_id and byte-scans build/engine/block/*.bin + archive + image4 for single-vs-split multitouch DT patterns. Split bytes in a .bin => delete blocks + reinstall (STEP1 recapture now reads a device whose NAND DT was flashed single by the previous STEP2) => boot single. All bins clean => engine_restore's STEP2 DT component flash itself is broken/mis-mapped (manifest identity/component path) and gets staged+verified next.

## Device milestone 32 (2026-12-26 23:25 PST): fresh-workspace install completes (STEP3B_PTE_DONE, .build_id present) yet device DT still split; engine bins clean of plaintext DT; post-STEP2 SHC recapture implemented

- diag_touch_out-3 (fresh b111 folder, fixed script): single live copy; all DT im4ps SINGLE-OK; engine bin scan found NO single/split multitouch DT byte patterns in block/*.bin, archive/*.prerestore, image4/* (plaintext-invisible: DT inside blocks would be compressed/encrypted img4 payload, so not excluded). mtimes prove ordering: DT built 22:51:10, hybrid staged 22:51:45, boot 23:20 — STEP2 flashed after the single DT existed. .install_state=STEP3B_PTE_DONE + .build_id present => the m30 checkpoint fix engaged and install completed STEP1/2/3 for real. ActivationState now Activated (side progress). Device compatible STILL split.
- Conclusion: boot DT does not come from the STEP2-flashed NAND DeviceTree partition copy. Prime suspect: DT bytes carried inside the SHC/PTE boot blocks (uploaded at boot by pongo_boot), captured pre-restore (STEP1, from the split-era device) and derived via --load-shcblock at STEP3 — a chain of custody that shadows the flashed DT forever.
- Fix implemented in cmd_install: after STEP2 restore runs (or when block/.dt_capture_hash is absent/mismatched vs current DT sha256), delete SHC/PTE blocks + archive and RECAPTURE SHC via DFU (STEP 2/3+ prompt), write .dt_capture_hash, refresh archive; STEP3A/B then alias/capture PTE from the fresh block. Marker prevents repeat DFU on later installs with unchanged DT. bash -n OK. diag_touch prints .dt_capture_hash state.
- Next: sync fixed yigitzra1n.sh to b111 folder; ./yigitzra1n.sh install (prepare optional — DT unchanged; resume prompt Y is fine, recapture triggers on absent marker); accept the extra recapture DFU; boot; tap test; diag_touch. If STILL split: STEP2's DT component flash/mapping is broken at engine_restore level — next step is verbose engine log (YIGITZRA1N_VERBOSE_ENGINE=1) component trace.

## Device milestone 33 (2026-12-26 23:42 PST): recapture cycle done, still split; diag predates capture-marker (skew); provenance/magic-stats diag added

- diag_touch_out-4 (23:42, boot 23:38): device compatible STILL split; all Mac DTs SINGLE-OK; .install_state STEP3B_PTE_DONE; .build_id present. The diag_touch copy on the Mac predates the m32 capture-marker print (no "block .dt_capture_hash" line), so whether the post-STEP2 SHC recapture actually ran is UNKNOWN from this output. (.Trash copy now also dt_mt_ok=3.)
- Host provenance comparison (parse_dt fixed: returns (node,offset)): stock 15.8.8 = single compatible (padded), no Placement, mesa_pwr PRESENT, nvram-bank-size/count = 0. cycle1 stale file = single compatible 18B, Placement=1, mesa_pwr absent, nvram 0x2000/2 — i.e. cycle1 is a builder vintage with the single fix already, differing from current build only elsewhere (143488 vs 143528 B). Current build identical fingerprint to cycle1 on these props. So the split DT on device is from a lost intermediate vintage; builder-vintage fingerprint for device checks: mesa_pwr absent + Placement=1 + nvram-bank-size 0x2000 => our builder lineage (vs stock).
- Boot-path audit: pongo_boot.py uploads NO DT (only SEP im4p payload + kernelcache via KPF); cmd_patch only stages DT into hybrid dirs host-side and runs patch_pmu.py over SSH — nothing writes a DT partition post-boot. linux_build_rootfs.py / 05_build_ramdisk.py / 02_patch_engine.py: zero DeviceTree references.
- diag_touch extended: Mac prints ls -l of engine/block + archive; engine scan now per-file stats (size, IMG4/im4p magic counts, "multi-touch" occurrences, single/split counts — detects compressed-payload img4 containers); device prints provenance props (function-mesa_pwr presence, nvram-bank-size/count, mt Placement). Validated bash -n / sh -n / py_compile + synthetic scan.
- Next: user re-downloads workspace, copies newest diag_touch.sh into b111 folder, runs diag ONLY (no install cycle), sends output; plus answers whether the "[!] Boot block predates..." recapture DFU appeared during the last install. Decision tree: provenance=builder-vintage + blocks contain im4p magic => DT rides in blocks; if recapture ran and still split => capture source is not device NAND DT (engine builds block from elsewhere or STEP2 never writes DT partition) => engine verbose log / ramdisk DT-partition write becomes the fix path.

## Device milestone 34 (2026-12-26): user theory validated — engine captures DT from device storage, turdus STEP2 never rewrites DT partition; direct DT-partition write planned

- User: recapture SHC doesn't help because PTE capture doesn't use that SHC. Code audit: STEP3B DOES pass --load-shcblock "$post_shc" (post_shc resolves to the recaptured block via the alias fallback), so the flag chain is wired — but engine_restore --get-pteblock runs on-device (iBSS/iBEC Pongo) and captures from DEVICE storage; and the m32 recapture likewise reads device storage. If turdus STEP2 (ramdisk OS restore) never writes the raw DeviceTree partition, device DT partition stays split-era forever and every capture (SHC or PTE, any order) re-reads split. That also explains why the split vintage (intermediate builder, since lost) is still the boot DT despite all single builds: it was flashed into the DT partition by an early idevicerestore-era install and never overwritten since. cmd_patch stages DT only host-side (no partition write); pongo_boot uploads no DT; engine_helper flags are only -T -X -P/-C/-i/-p (no DT override).
- Bypass plan: write the DT partition directly from the maintenance SSH ramdisk (existing cmd_ssh_ramdisk, iproxy 2222), identifying the partition READ-ONLY first by content (split pattern present + size), then dd our single DT payload, verify read-back, then reinstall/recapture blocks so blocks carry single DT. New diag_dtpart.sh: python (dd|grep fallback) per-partition size + single/split/IMG4/im4p counts + first multitouch offset over /dev/disk0s* + /dev/rdisk0s* (first 16MB), nothing written. bash -n/sh -n/py_compile OK.
- Next: user boots ./yigitzra1n.sh ssh-ramdisk in terminal 1 (keep running), runs ./diag_dtpart.sh in terminal 2, sends diag_dtpart_out.txt. Then implement the writer (new cmd or patch-ramdisk step) against the identified partition only.

## Device milestone 35 (2026-12-26 23:48 PST): SSH ramdisk is bare (dd/ls only, no python/grep/head); only disk0s1 node visible — diag v2 pulls partitions to Mac for analysis

- First diag_dtpart run in ramdisk: no uname/head/grep/python3/stat (command -v found only /var/jb/usr/bin/dd and ls); `ls /dev/disk0s* /dev/rdisk0s*` showed ONLY disk0s1+rdisk0s1 (other GPT partition nodes may not exist in devfs until opened, or ramdisk exposes only the container slice).
- diag_dtpart.sh rewritten (v2): device side enumerates full /dev, /var/jb/usr/bin, mount table, command -v for cat/diskutil/fdisk/gpt/mount/base64/xxd/hexdump/strings/wc/sed/awk, and dd 1-block probes for rdisk0s1..12; Mac side pulls first 4MB of rdisk0s1..12+disk0s1..12 via ssh dd stdout (binary-safe) and analyzes with python3 (single/split counts, mt-str, IMG4/im4p magic, first offset, head64 repr). Still strictly read-only. Validated bash -n / sh -n / py_compile + synthetic pull analysis.
- Next: user reboots ssh-ramdisk if needed, runs new diag_dtpart.sh, sends diag_dtpart_out.txt. Partition containing split pattern (or compressed IMG4 DT) becomes the write target for the fix step.

## Device milestone 36 (2026-12-26 23:50 PST): ramdisk /dev shows disk2 with 7 GPT slices — DT hunt moves to disk2s1..7 + GPT parse

- diag_dtpart_out-2 enumeration: /dev contains disk0+disk0s1 (APFS container; NXSB magic in first 4MB pull, no DT patterns), disk1 (whole only), and disk2 with disk2s1..disk2s7 + rdisk counterparts — the NAND GPT slice set. Tools in ramdisk: only cat/mount/sed/dd/ls (+ /var/jb/usr/bin: bash,cat,chmod,chown,cp,dd,kill,ls,mkdir,mv,rm,ssh-keygen,sync). rdisk0s2..12 don't exist; rdisk0s1 raw reads need 4096 alignment (512/1024 gave Invalid argument; cooked disk0s1 bs=1024 read fine).
- diag_dtpart.sh v3: device probes rdisk2s1..7; Mac pulls disk2/rdisk2/disk0/disk1 heads (1MB) + disk2s1..7 & rdisk2s1..7 first 4MB, parses GPT (512 or 4096 sector) for entry names/sizes, maps slice index -> GPT name, scans each chunk for single/split/IMG4/im4p. Validated incl. synthetic GPT (3 entries: iBoot/DeviceTree/OS; split pattern correctly attributed to slice 2 named DeviceTree).
- Next: rerun in ramdisk session, send output. Expect the DT slice identified by GPT name + split-present; then the writer step dd's our single DT payload into that slice only (content-verified before/after), followed by block recapture via install.
- Correction within m36: synthetic GPT test initially failed on a length guard in parse_gpt (512*9 min size rejected the small synthetic image); guard lowered to 1024 bytes, synthetic re-test passes (entries iBoot/DeviceTree/OS parsed, split slice attributed correctly). Device pulls are 1MB heads so the guard never bound in production, but parser is now honest.

## Device milestone 37 (2026-12-26 23:51 PST): disk2 firmware slices are EPERM-locked even in ramdisk — pivot to boot-block dissection (dtre payload hunt)

- diag_dtpart_out-3: rdisk2s1..7 reads = Permission denied (cooked pulls empty too); whole-disk rdisk2/rdisk1/rdisk0 readable; GPT parsed from disk0.bin = single 'Container' entry (64GB APFS). disk2's 7 slices are Apple-protected firmware partitions — no dd read/write path from the SSH ramdisk. Direct-partition-write plan is DEAD.
- Pivot: boot blocks are the DT carrier by elimination (STEP2 doesn't write DT partition; pongo_boot uploads no DT; blocks are uploaded at every boot). New diag_blockscan.sh (Mac-side only, no device needed): finds embedded IMG4/DER-IM4P images inside build/engine/block/*.bin + archive + image4/*, parses each with pyimg4 (fourcc 'dtre' = DeviceTree), decompresses DT payloads and classifies single vs split with offsets; strings-scans engine_helper/engine_restore/engine_boot/engine_ramdisk for devicetree/shcblock/pteblock/usage keywords. Host-verified: DT im4p fourcc='dtre'; pyimg4 parses embedded payloads with trailing junk; initial IMG4-literal scan missed DER im4p (no IMG4 magic in IM4P) — fixed with SEQUENCE walk-back from 'im4p'/'dtre' strings; synthetic block with split+single DTs at known offsets both found/classified correctly.
- Next: user copies diag_blockscan.sh into repo, runs it on Mac (no USB/DFU), sends diag_blockscan_out.txt. Outcomes: (a) split 'dtre' payload inside SHC/PTE block at offset X => patch payload in place (same raw length 143488; recompress and splice if block format is offset-based with padding, or rebuild block) then boot-test; (b) engine strings reveal a DT-load flag => pass hybrid DT at boot/install; (c) no DT in blocks => DT source is elsewhere (signed components in image4 or engine-side build from hybrid at capture) and strings output guides the next cut.

## Device milestone 38 (2026-12-26 23:54 PST): blockscan located ~/.Trash stray + system python (no pyimg4) and aborted — locate/python-selection fixed

- diag_blockscan_out-1: repo dir used=~/.Trash, pyimg4 unavailable in system python3 -> early exit, zero data. Causes: (1) repo-locate picked the first dt_mt_ok yigitzra1n.sh under HOME, which is a stray file in ~/.Trash (no build/ there); (2) PRE_PY fell back to system python3 because that wrong repo has no .venv.
- Fix in diag_blockscan.sh: repo location now prefers a copy that actually contains build/engine/block (skips .Trash-type strays), then dt_mt_ok currency; python selection probes candidate venvs + system python3 (via command -v + import test) and picks the first that imports pyimg4 (prints chosen interpreter). Host functional tests of locate+select pass.
- Next: rerun diag_blockscan.sh (Mac-only, no device), send diag_blockscan_out.txt. Still hunting: 'dtre' payload form inside SHC/PTE blocks + engine binary strings surface.

## Device milestone 39 (2026-12-26 23:56 PST): boot blocks are 288B SEP ciphertext only (no DT); engine_restore has DeviceTree/RestoreDeviceTree install code — hybrid *Tree* inventory + STEP2 log grep added

- diag_blockscan_out-2 (b111): SHC/PTE blocks are 288-byte files (23:37-23:38) = SEP ciphertext blocks for the SEPROM races (fwload/tz0) per engine usage strings; zero IMG4/DER candidates inside. Block-carried-DT theories (m31-m34) are DEAD. No .dt_capture_hash marker existed (m32 recapture likely never ran in that install — script version skew again).
- engine_restore/engine_boot/engine_ramdisk strings (same 3,249,888B binary): "DeviceTree", "RestoreDeviceTree", "Installing DeviceTree", "Unable to send DeviceTree", "RecoveryOSDeviceTree" — idevicerestore lineage WITH DT install support. Usage: --load-shcblock/--load-pteblock (SEP blocks), --get-shcblock/--get-pteblock (capture 288B blocks). engine_helper (2,680,800B): -P/-C block loads + SEP img4/im4p; one garbled string fragment mentions IODTree:/chosen (reads boot-manifest-hash from DT presumably).
- Prime suspect now: STEP2's DT install uses the manifest's **RestoreDeviceTree** component, whose hybrid file (stock-extracted by 06's unzip Firmware/*, never overwritten by our builder — zero RestoreDeviceTree references in all scripts) may be split-era or stock; every prior scan globbed DeviceTree* only and missed RestoreDeviceTree* files. Alternative: turdus STEP2 mode skips DT install entirely (strings present but path unused), leaving the partition frozen from an early flash.
- diag_blockscan.sh extended: hybrid+ssh_ramdisk *Tree*.im4p inventory with fourcc+single/split verdicts; manifest dump of DeviceTree AND RestoreDeviceTree paths per identity (+DeviceClass/ChipID/BoardID); engine_session.log grep for DeviceTree/Installing/Unable lines (mtime+size). Synthetic test: RestoreDeviceTree split file correctly flagged, manifest paths printed, log hits extracted. Strings keywords broadened (RestoreDeviceTree/nstalling/Unable).
- Next: rerun diag_blockscan.sh on Mac (no device), send output. If hybrid RestoreDeviceTree.* is split/absent-from-staging => stage build DT there too (06 + ensure + prepare) and reinstall. If it's single but STEP2 log lacks DT install lines => engine skips DT in turdus mode => flash DT via a dedicated idevicerestore-mode pass or RestoreOS path next.

## Device milestone 40 (2026-12-26 00:00 PST): RestoreDeviceTree==DeviceTree file (single) and STEP2 log DOES install DT; builder IM4P description='' vs stock 'EmbeddedDeviceTrees-6331...' — FUD gate prime suspect

- diag_blockscan_out-3 (b111, Mac-only): hybrid manifest maps BOTH DeviceTree and RestoreDeviceTree -> Firmware/all_flash/DeviceTree.n66ap.im4p (n66ap/n66map x Erase/Update); that file + n66map + ssh_ramdisk copies all SINGLE-OK (26248/26126 B). No separate RestoreDeviceTree file exists — m39 hypothesis DEAD. engine_session.log (mtime 23:38:48, the 23:37 install): "Installing DeviceTree (61)" x2 + "Installing kernelcache (27)" x2, zero "Unable to send DeviceTree". STEP2 attempts DT install every cycle.
- Host parse audit (04_build_dtree parse_dt): stock N66 mt compatible = b"multi-touch,n66,2\x00" value padded to 64B; cycle1 + fresh builder (ramdisk & normal) = 18B single-entry exact. Builder output is genuinely single at property level — classify/substring checks are sound.
- IM4P metadata audit: stock 15.8.8 desc='EmbeddedDeviceTrees-6331.140.11.700.2', J71s donor desc='EmbeddedDeviceTrees-7153.140.37.700.2'; OUR write_dt_im4p emits desc='' (pyimg4 default), compression=2 LZFSE 'bvx2' matching stock. 06_build_rootfs manifest patch touches only MinimumSystemPartition + SSV strip — never updates component Digests for our modified DT/kernelcache.
- Device DT is builder-lineage (m18: Placement + function-power_ana present, compatible split) => a builder DT DID persist at m12 era via STEP2. Current im4p differs from that era plausibly in wrapper metadata (desc preserved then vs '' now) and/or manifest-digest binding.
- Prime suspects: (1) FUD/ASR silently skips DT update when IM4P description is empty/unversioned, keeping the m12 split vintage in the partition forever; (2) engine personalizes DT with a TSS ticket bound to the stock manifest digest, device-side hash check rejects our payload; (3) "Installing DeviceTree" covers restore-RAM only and persistence rides a NORData/FUD path that fails (log context will show).
- diag_blockscan.sh v3: IM4P metadata (desc/comp/sha1) in inventory; recursive build/ dtre scan (<2MB); manifest Digest-vs-file-sha1 verdicts; log context +-8 lines around Installing DeviceTree/NORData + error-ish sample; strings deduped by md5 (+NORData/FUD/personal/ticket keywords). Synthetic-tested: mismatch/match digests, nested split dtre, context anchors all correct.
- Next: rerun diag_blockscan.sh (Mac-only, no DFU), send output. If desc='' + digest mismatch + clean ASR context => patch builder to preserve stock description + update hybrid manifest digests at staging, then prepare+install. If log context shows NORData/FUD failure => fix that path instead.

## Device milestone 41 (2026-12-26 00:04 PST): desc='' confirmed on Mac hybrid DTs; no manifest Digest fields; log shows DT personalized+sent standalone, NORData cycle follows (LLB/iBoot/SEP...) — DT membership in NORData still unseen

- diag_blockscan_out-4 (b111): every builder n66ap DT (build/, hybrid, ssh_ramdisk, ramdisk variant) desc='' comp=2; the untouched stock n66map DT in the same hybrid carries desc='EmbeddedDeviceTrees-6331.140.11.700.2'. Recursive scan: exactly 6 dtre files under build/, all single-OK. Manifest Info.Digest = None for DeviceTree/RestoreDeviceTree in all identities => plist-digest-mismatch theory DEAD (engine computes TSS digests from files).
- Log context (23:38 install): "About to send DeviceTree... Extracting DeviceTree.n66ap.im4p... Personalizing IMG4 component DeviceTree... Sending DeviceTree now... Done sending DeviceTree / Installing DeviceTree (61)" immediately followed by a NORData cycle (LLB, AppleLogo, iBoot, iBootTethered, RestoreSEP, SEP personalized, "Done sending NORData", Unmounting). DT personalization SUCCEEDS (only errors in whole log: RestoreRamDisk 'Tag not found' x5, benign turdus ramdisk path). Unseen middle chunk (lines 8093-8116 of first cycle) may still hide extra NOR components.
- Two candidate mechanisms left: (a) DT standalone send is iBEC RAM-only (RestoreOS boot) and persistence requires NORData membership — if DT is absent from NORData, FUD never rewrites the DT partition (frozen since m12; m12 persistence then implies that era's engine/flow differed); (b) DT is in NORData but FUD rejects our im4p wrapper (desc='' gate).
- diag_blockscan.sh v4 adds: all devicetree lines (case-insensitive — v3 hits filter was case-sensitive and missed them), unique Extracting paths, full last NORData section + extracting/personalizing lines of earlier sections. Synthetic-tested.
- Next: rerun diag_blockscan.sh (Mac-only), send output. DT absent from NOR => fix via engine binary patch (02_patch_engine.py precedent: byte-patch NOR component list) or manual FUD flash; DT present in NOR => builder desc patch (preserve stock 'EmbeddedDeviceTrees-6331.140.11.700.2') + reinstall.

## Device milestone 42 (2026-12-26 00:07 PST): DT IS in NORData and personalized fine every cycle — device-side FUD skip is the gate; builder now preserves+bump IM4P description (6331->7331)

- diag_blockscan_out-5 (b111): all 4 NORData sections contain "Extracting DeviceTree.n66ap.im4p... Personalizing IMG4 component DeviceTree..." (between BatteryPlugin and RecoveryMode); DFU phases send personalized RestoreDeviceTree IMG4 (32398 B) to iBEC. Zero DT personalization/send errors (only benign RestoreRamDisk tag errors). Host chain provably delivers our DT to FUD on every STEP2 — rejection/skip is device-side. Remaining wrapper diff vs stock: desc='' (ours) vs 'EmbeddedDeviceTrees-6331.140.11.700.2' (stock n66map in same hybrid).
- Working theory: FUD version-gates components by IM4P description train; empty desc = version 0 => silent skip, NORData still reports success, partition keeps m12 split vintage forever. m12 persistence fits a desc-preserving wrapper in that era's builder.
- Fix in scripts/04_build_dtree.py: write_dt_im4p(..., description=...) with round-trip assert; main() reads the stock 15.8.8 DT im4p description and bumps the train by +1000 via _bumped_dt_description (6331->7331, above stock 6331 and donor 7153), applied to both normal and ramdisk outputs; fail-soft warning if unreadable. Synthetic full-CLI test (fake ipsw zips from cached stock im4ps): desc='EmbeddedDeviceTrees-7331.140.11.700.2', im4p 26272 B (was 26248), payload 143488 B single-entry, comp=2. Payload scripts synced MATCH.
- User actions: copy scripts/04_build_dtree.py into Mac b111 repo; rm DT caches (build/DeviceTree.n66ap.im4p, build/DeviceTree.n66ap_ramdisk.im4p, build/.n66ap_dt_rev); ./yigitzra1n.sh prepare (expect "[*] DeviceTree IM4P description: 'EmbeddedDeviceTrees-6331...' -> 'EmbeddedDeviceTrees-7331...'" and Built lines with desc=); DFU install plugged in; boot; ./diag_touch.sh. Expected: device compatible single <"multi-touch,n66,2">, AppleMultitouchN1SPI instance appears, tap works. If still split: next suspects are engine personalization stripping desc in the IMG4 it builds (check signed-component desc preservation) or a FUD payload-hash whitelist — diag_blockscan metadata section confirms the new desc staged on Mac regardless.

## Device milestone 43 (2026-12-26): user reports touch still dead after desc-fix cycle — distinguishing datum pending (diag_touch rerun)

- User ran the m42 cycle (builder desc bump 6331->7331, prepare, DFU install) and reports touch still dead ("van dieu cam ung"). No diag output yet: UNKNOWN whether (a) device DT still split (FUD gate is not desc, or engine personalization strips desc when building IMG4, or builder copy on Mac was never actually replaced), or (b) device DT now single but AppleMultitouchN1SPI still not instantiating (chestnut LDO child stage).
- diag_touch.sh Mac verdicts now also print IM4P desc per DT file (proves whether the bumped-desc builder output is what staged). bash -n + py_compile OK.
- Next: user confirms prepare showed "[*] DeviceTree IM4P description: '...6331...' -> '...7331...'" and reruns newest diag_touch.sh, sends diag_touch_out.txt. Branch A (Mac desc=7331 + device split): desc theory dead -> inspect desc preservation through engine personalization (signed IMG4 desc) / FUD hash whitelist. Branch B (device single, no instance): matching solved, move to chestnut handleStart/LDO stage.

## Device milestone 44 (2026-12-26 00:59 PST): Branch A confirmed — Mac DT is the new desc-bumped build (26285 B) yet device DT still split; desc-on-IM4P insufficient, cache/strip suspects next

- diag_touch_out-5 (00:59:41, stale diag copy on Mac — no desc/provenance/checkpoint sections, core device data still valid): Mac build/hybrid/ssh DTs SINGLE-OK size 26285 B (= 26248 + 37 desc bytes: bumped-desc builder output WAS staged by prepare). Device (up 0:04): compatible STILL <"multi-touch,n66","2"> split, function-power_ana/ldo present, AppleMultitouchN1SPI empty, chestnut matched/active with IOFunctionParent0000004E=<>, mtprops C1F5C,1/2 present. ActivationState read Unactivated at 4-min uptime (early sample under load; was Activated in diag-4 — recheck next run, not the current blocker).
- Conclusion: FUD skip is NOT cured by IM4P description alone. Surviving device-side suspects: (1) engine personalization strips desc when building the IMG4 (FUD never sees 7331); (2) turdus engine disk-caches personalized components (signed-SEP.img4 persists in build/engine/image4) and may be re-sending an m12-era personalized DT IMG4 — all prior scans globbed *.im4p only, never *.img4; (3) TSS ticket bound to a stock digest so FUD hash-check rejects our payload.
- diag_blockscan.sh v5 adds: *.img4 hunt under build/ + ~/.cache with embedded-IM4P parse (fourcc/desc/comp, DT single/split classify, deduped); stock SEP im4p desc print for preservation comparison vs signed-SEP.img4; last-5 'Sending RestoreDeviceTree (N bytes)' log lines (32398 B = pre-fix/stock payload vs ~32435 B = desc-bumped payload distinguishes what engine actually personalized in the latest install); cache+tree log lines. Synthetic-tested: fake cached split DT .img4 flagged (split, desc=''), SEP desc parsed, send-size regex OK.
- Next: rerun diag_blockscan.sh (Mac-only), send diag_blockscan_out.txt. Also copy the NEWEST diag_touch.sh before next device run (the copy just run predates desc/provenance sections). Decision tree: stale cached DT .img4 found => delete cache + reinstall; SEP desc stripped by engine => desc route dead, pursue ticket/cache paths; sends still 32398 => engine never personalized the new file (cache or wrong source path).

## Device milestone 45 (2026-12-26 01:05 PST): cache/strip theories dead; ROOT CAUSE candidate found — BuildManifest entry Digest (SHA1 of stock im4p) binds TSS ticket to stock payload, FUD rejects ours; ensure now rewrites digests

- diag_blockscan_out-6 (b111): Mac DTs desc='EmbeddedDeviceTrees-7331.140.11.700.2' staged everywhere (sha1 15b6f6cdb404e9f9). IMG4 hunt: exactly ONE .img4 under build/ + ~/.cache (signed-SEP) — no cached personalized DT exists (disk-cache theory DEAD). SEP desc preserved through personalization (signed-SEP inner desc == stock n66m SEP desc) — desc-strip theory DEAD. Last RestoreDeviceTree sends = 32435 B (was 32398): engine personalizes the NEW desc-bumped hybrid file. Host chain is fully correct; FUD still refuses the flash.
- Root cause: BuildManifest Manifest entries carry an entry-level **Digest = SHA1(stock im4p file)** (sibling of Info; our diag printed Info.Digest=None and missed it). Host-verified: manifest Digest 639347e7... == sha1(dt_j71s_stock.im4p) exactly. The engine personalizes DeviceTree against this manifest Digest, so the TSS ticket binds the STOCK payload hash; FUD's payload-hash check then silently rejects our modified DT every STEP2. 06's manifest patch (MinimumSystemPartition/SSV) never updated component digests.
- Fix in yigitzra1n.sh ensure_n66ap_devicetree: after DT staging, rewrite entry Digest := SHA1(staged DeviceTree.n66ap.im4p) for DeviceTree+RestoreDeviceTree (n66ap path only; SEP/other boards untouched) in hybrid_ipsw and ssh_ramdisk_ipsw BuildManifest.plist, preserving XML/binary format, fail-soft with warning. Synthetic tests PASS: XML+binary manifests updated 2/2 entries, SEP/n66map untouched, idempotent rerun. bash -n OK, payload synced MATCH.
- User actions: copy yigitzra1n.sh into Mac repo root; `rm -f build/.install_state` (DT file unchanged, fingerprint resume would otherwise skip STEP2); ./yigitzra1n.sh install (DFU, plugged in) — expect "[+] ... updated 2/2 DeviceTree Digest entries to staged DT" lines; boot; newest diag_touch.sh (copy fresh — last run used a stale copy). Expected: device compatible single <"multi-touch,n66,2"> + AppleMultitouchN1SPI instance. If STEP2 now breaks at DT personalization (Tag not found / engine failure), Apple refuses custom digests -> next route is a manual FUD/NAND flash path; send the engine log tail then.

## Device milestone 46 (2026-12-26): user reports touch still dead after digest-fix install — verification pending; diag manifest section was reading the wrong Digest field

- User: still dead after the m45 install cycle. Unknowns: (a) did ensure actually print "updated 2/2 DeviceTree Digest entries" and rewrite the manifests (stale yigitzra1n.sh copy on Mac would silently skip it); (b) if digests were updated, did DT personalization now fail with "Tag not found" (Apple TSS refusing the custom digest) — STEP2 may have continued with an unpersonalized/rejected DT; (c) device-side state (needs newest diag_touch).
- Diag bug found: diag_blockscan manifest section printed Info.Digest (always None) instead of the entry-level Digest sibling — all previous "digest=None" readings were diag artifacts. Fixed: prints entry Digest + MATCH/MISMATCH vs sha1(staged file). Also added deduped Personalization-failed summary + last-10 error lines (previous sample only showed the first 15, all old RestoreRamDisk). Synthetic-tested: MATCH/MISMATCH per component, DT Tag-not-found line surfaced.
- Next: user reruns diag_blockscan.sh (Mac-only, no DFU), sends diag_blockscan_out.txt, and confirms whether the install printed the "updated 2/2" lines. Branches: digest MISMATCH => ensure never ran (stale copy/process) => sync+redo install; digest MATCH + DT Tag-not-found => Apple won't sign custom digests => manual FUD/NAND DT flash route; digest MATCH + clean personalization + device still split => FUD gate is ticket representation/hash definition, next cut via device restore log.

## Device milestone 47 (2026-12-26 03:15 PST): digests MATCH + clean DT personalization, device still split — root-prop diff isolates target-type=J71s (donor) vs stock N66; builder now emits stock target-type, mtprops staged under N66 name too

- diag_blockscan_out-7 (b111): n66ap DeviceTree+RestoreDeviceTree digests MATCH staged file (15b6f6cdb404e9f9...) in Erase+Update identities; personalization failures are ONLY RestoreRamDisk x11 (no DeviceTree Tag-not-found: the custom digest WAS signed); RestoreDeviceTree sends 32435 B. Host chain fully valid (single payload, desc 7331, manifest digest sha1(staged), ticket obtained) yet FUD does not flash. Gate is DT-content-based, device-side.
- Root-prop diff (host parse, fresh build vs stock 15.8.8): /device-tree — only-stock props: none; only-fresh: country-of-origin, target-sub-type; only VALUE diff: target-type stock=b'N66' fresh=b'J71s' (donor leak, builder explicitly set J71s). /chosen diffs: intended nvram changes + donor boot-type/unique-device-id extras (likely inert).
- Fix: 04_build_dtree.py target-type := stock mapping (n66ap->N66, n71ap/n71map->N71) + main prints "[*] DT target-type: b'N66\\x00' target-sub-type: b'N66AP\\x00'". Because the touch driver may key its mtprops lookup on target-type (original reason for J71s+J71s.mtprops workaround), 06_build_rootfs.sh and linux_build_rootfs.py now also stage stock N66 content as N66.mtprops (in addition to J71s.mtprops/N66AP.mtprops). Synthetic full-CLI PASS: target-type N66, sub-type N66AP, desc 7331, single-entry, raw 143484 B.
- diag_touch.sh device section extended: dumps /var/log restore/asr filtered tails (FUD flash-decision evidence) alongside provenance/compatible/instances.
- Caveat: the m12-era DT also carried target-type=J71s and reached the device by an unclear route (possibly not FUD), so this is prime suspect, not certainty. If still split: next candidates are version whitelist (exact stock desc 6331 now that digests are valid), chosen donor-prop leakage, and whatever the on-device FUD/restore log names.
- User actions: copy scripts/04_build_dtree.py + scripts/06_build_rootfs.sh + scripts/linux_build_rootfs.py into Mac repo; rm build/DeviceTree.n66ap*.im4p build/.n66ap_dt_rev build/.install_state; prepare (expect target-type line); DFU install plugged in; boot; newest diag_touch.sh.

## Device milestone 48 (2026-12-26): upstream-vs-port DT audit (baseband-style) — runtime DT is the Preboot devicetree.img4 installed by patch_pmu; frozen by the pmu_kernel_dt v2.4.0 version gate. Bumped to 2.5.0

- Audit scope (upstream n71 iPhone 6s tree vs N66AP port): 04_build_dtree.py, 06_build_rootfs.sh, linux_build_rootfs.py, 02_patch_engine.py, pongo_boot.py, patch_pmu.py, yigitzra1n.sh (prepare/install/boot/patch), config/firmware_urls.env. Same turdus runtime v1.3 archive both trees.
- Builder equivalence: upstream write_dt_im4p emits desc='' LZFSE, target-type = donor value (J71s/J71t), 06 manifest patch = MSP/SSV only (stock digests), STEP2 engine_restore invocation and engine_helper+pongo_boot boot flow identical. Upstream touch works (README) while violating the m42 (desc), m45 (digest) and m47 (target-type) theories -> all three REFUTED as the gate. Port-side differences that remain (single-entry mt compatible for the port kernel personality, display-pmu kept for chestnut rail, 1080x1920 timing) are payload-level and required.
- Actual runtime DT source (identical in both trees): patch_pmu's pmu_kernel_dt block installs kernelcache + DT into **Preboot** (/private/preboot/<uuid>/usr/standalone/firmware/devicetree.img4) via pack_with_ticket(dt_im4p, orig_img4, "dtre") over SSH; iBoot loads the boot DT from Preboot. The STEP2/FUD firmware-partition DT flashed every install cycle is the restore/DFU copy, not the running system's DT — which is why desc/digest/target-type cycles changed nothing at runtime.
- Freeze mechanism (third instance of the m30-class bug): the first patch run (m12 era, split-compatible vintage) recorded pmu_kernel_dt **v2.4.0** in the device patches.json. needs_patch() compares versions only; the port never bumped PATCH_VERSIONS despite DT payload changes (single compatible v5/v6, desc, target-type), so check_device_needs_kernel (force=False) and the apply plan skip the Preboot DT reinstall forever ("already has pmu_kernel_dt v2.4.0; skipping kernel/DT rebuild").
- Fix: PATCH_VERSIONS["pmu_kernel_dt"] 2.4.0 -> **2.5.0** in scripts/patch_pmu.py (sole reference). Isolated gate test PASS (device 2.4.0 -> needs update; 2.5.0 -> skip; none -> update). py_compile OK, payload synced MATCH. (`patch --force` also bypasses via plan force=args.force, but the bump is the durable fix.)
- User actions: copy scripts/patch_pmu.py (+ m47 builder/06/linux_build_rootfs if not yet synced); rm build/DeviceTree.n66ap*.im4p build/.n66ap_dt_rev build/.install_state; prepare; DFU install plugged in; boot into OS; **./yigitzra1n.sh patch** (expect "Device pmu_kernel_dt needs update (2.4.0 -> v2.5.0)" then "[+] pmu_kernel_dt v2.5.0: installed kernelcache (...) & DeviceTree (...)"); reboot the device normally; tap test; newest diag_touch.sh (expect compatible single <"multi-touch,n66,2"> + AppleMultitouchN1SPI instance; /var/log restore section may also show activity).

## Device milestone 49 (2026-12-26): reverted m42/m45/m47 experiments to upstream-original (desc='', stock digests, target-type=J71s, J71s/N66AP mtprops only) per user instruction + m48 audit; kept m48 version bump and port payload necessities

- Reverted: (1) m42 builder description bump — _bumped_dt_description/helper, description= plumbing, round-trip assert, desc prints all removed; write_dt_im4p back to pyimg4.IM4P(fourcc="dtre", payload=...) desc=''. (2) m45 ensure manifest-digest rewrite block removed from yigitzra1n.sh (manifests stay stock; prepare/06 re-unzips stock manifest each time anyway). (3) m47 target-type N66/N71 mapping + main print reverted to b"J71s" for n66ap/n71ap (upstream branch); N66.mtprops destination staging removed from 06_build_rootfs.sh + linux_build_rootfs.py (comment restored to m12 text).
- Kept (port necessities, not experiments): single-entry mt compatible + assert (port kernel personality), display-pmu NOT purged + power_ana assert (chestnut rail, m12), 1080x1920 timing for n66ap, target-sub-type N66AP, n66ap board plumbing; and the m48 fix PATCH_VERSIONS pmu_kernel_dt 2.5.0.
- Verification: bash -n + py_compile OK; residual greps clean (no description plumbing/7331/digest-rewrite/N66.mtprops dest; pmu 2.5.0 intact); synthetic full-CLI builder run reproduces the pre-m42 artifact exactly (desc='', target-type J71s, sub-type N66AP, raw 143488 B, im4p sha256 36c606d6db6005ce, single-entry). Builder-vs-upstream diff now shows only the port-necessity hunks listed above.
- User actions: copy yigitzra1n.sh + scripts/04_build_dtree.py + scripts/06_build_rootfs.sh + scripts/linux_build_rootfs.py + scripts/patch_pmu.py into the Mac repo; rm -f build/DeviceTree.n66ap.im4p build/DeviceTree.n66ap_ramdisk.im4p build/.n66ap_dt_rev build/.install_state; prepare; DFU install plugged in; boot into OS; ./yigitzra1n.sh patch (expect pmu_kernel_dt 2.4.0 -> v2.5.0 install into Preboot); reboot normally; tap test; newest diag_touch.sh.

## Device milestone 50 (2026-12-26): prepare in fresh workspace-01a2b5d5 failed at kernel step [4b/9] — donor cache missing + DNS resolution failure for updates.cdn-apple.com

- User downloaded a fresh workspace copy (workspace-XXXX — now the live Mac repo; b111 superseded). Prepare steps [1/9]-[4/9] passed (local IPSWs present), then relink_chestnut [4b/9] failed: ensure_donor_macho found no .cache/iphone10_donor/kernelcache.iphone10.macho (>40MB) and fell back to HTTP Range fetch from Apple CDN, which died with curl exit 6 / gaierror "Could not resolve host: updates.cdn-apple.com".
- Fix communicated: copy .cache/iphone10_donor from the old b111 workspace into the new workspace .cache/ (offline, deterministic), then rerun prepare. Fallback if old workspace is gone: retry prepare on a working network (range fetch only needs the donor kernelcache member), or extract kernelcache.release.iphone10 from the iPhone8 16.7.16 IPSW into .cache/iphone10_donor/.
- No code change needed. Next: prepare completes (DT rebuild with reverted upstream wrapper), install, boot, patch (pmu_kernel_dt 2.5.0 -> Preboot DT), reboot, tap test, diag_touch.

## Device milestone 51 (2026-12-26): patch run in new workspace shows pmu_kernel_dt v2.5.0 already recorded on device (skipping)

- User pasted a patch run (fresh workspace-01a2b5d5, board=n66ap detected OK, manifest loaded from /usr/local/share/yigitzra1n/patches.json): plan shows pmu_kernel_dt v2.5.0 "up to date (skipping)" along with all other patches. So the device manifest already records 2.5.0 before this run — meaning an earlier patch run in this cycle already executed the v2.5.0 block (installed Preboot kernelcache+DT and recorded the version), and this paste is a subsequent no-op run; OR the manifest was seeded/recorded 2.5.0 without the DT block actually installing (record-path quirk). Distinguishing test communicated: reboot normally + tap test + newest diag_touch (device compatible is ground truth). If still split/dead: run ./yigitzra1n.sh patch --force (plan force bypasses the gate), reboot, diag_touch again.

## Device milestone 52 (2026-12-26): touch still dead after patch cycle — distinguishing diag pending

- User reports touch still dead after the m48/m49 cycle (prepare+install+patch in fresh workspace-01a2b5d5, pmu_kernel_dt v2.5.0 recorded). Unknown which sub-state: (a) Preboot DT never actually replaced (patch block skipped/poisoned record, or --force/reboot order not done), runtime DT still split; (b) Preboot DT replaced and runtime DT now single but AppleMultitouchN1SPI still not instantiating (chestnut childless stage). No diag_touch output received yet for this cycle.
- Requested: patch --force (watch for the "[+] pmu_kernel_dt v2.5.0: installed ... DeviceTree" line), normal reboot, then newest diag_touch.sh (with /var/log section) copied into the 01a2b5d5 repo. Device compatible in diag is ground truth for branching.

## Device milestone 53 (2026-12-26): seed-side freeze found — 06 seeds patches.json with CURRENT versions into the hybrid rootfs at prepare, so a fresh install's first patch always skips Preboot DT; seed pmu_kernel_dt=0.0.0. Diag-6 also ran in the wrong (b111) workspace

- diag_touch_out-6 (20:36, repo used = OLD b111 workspace, DT artifacts desc='EmbeddedDeviceTrees-7331...' from 00:10 — stale copy again): device runtime DT STILL split <"multi-touch,n66","2">, builder-vintage provenance (nvram-bank-size 0x2000, Placement present, mesa_pwr absent), no multitouch instance, chestnut childless. ActivationState Unactivated at up 0:01 (early sample). Device data valid regardless of which Mac repo drove SSH.
- Seed mechanism (host audit): 06_build_rootfs.sh:974 (and linux_build_rootfs.py:928) run patch_pmu --write-initial-manifest into the hybrid rootfs at prepare time; build_initial_manifest stamps EVERY patch at its current PATCH_VERSIONS version. STEP2 lays that rootfs down, so the device patches.json already claims pmu_kernel_dt=<current> before any patch run — needs_patch then skips the Preboot kernelcache+DT install on every fresh install. This is why the m48 bump (2.4.0->2.5.0) had no effect when prepare ran after syncing it: the seed moved with the bump. Upstream has the same seeding; upstream survives it because a previously-stock Preboot DT already satisfies its kernel personality, so the skip is invisible there.
- Fix: build_initial_manifest now seeds pmu_kernel_dt as 0.0.0 (payloads live in Preboot, not rootfs); all other patches keep seeded-current semantics (their payloads ARE in the rootfs). Isolated test PASS (seeded 0.0.0 -> needs update; recorded 2.5.0 -> skip; thermal seed untouched). Immediate unblock without resync: ./yigitzra1n.sh patch --force (plan force bypasses gate), reboot.
- diag_touch device section extended: Preboot devicetree.img4 ls + sha256sum + patches.json pmu entry (compare sha prefix with the "installed ... DeviceTree (<sha>)" patch line to prove replacement).
- Next: user copies newest diag_touch.sh INTO the 01a2b5d5 repo (diag-6 ran from b111), runs ./yigitzra1n.sh patch --force there, reboots, reruns diag_touch from 01a2b5d5. Also sync fixed patch_pmu.py so future prepares seed 0.0.0.

## Device milestone 54 (2026-12-26): diag-7 is byte-identical stale b111 run (desc 7331, no Preboot-sha section) — patch --force execution still unproven; host plumbing verified correct

- diag_touch_out-7 (20:43:09): repo used STILL workspace-01a2b111; DT artifacts desc='EmbeddedDeviceTrees-7331.140.11.700.2' 26285B mtimes Dec 26 00:10 (same as diag-6); NO "Preboot DT sha" section -> newest diag_touch.sh never copied anywhere the user runs it from. Device: up 0:01 load 110.75 at 20:43 (rebooted ~20:42, cf. up 0:01 at 20:37 diag-6), ActivationState Unactivated (early sample), compatible STILL <"multi-touch,n66","2"> split, builder-vintage provenance, no multitouch instance, chestnut childless, mtprops C1F5C,1/2 x1 each. Device-side data valid; Mac-side data stale.
- Host audit this turn: --force plumbing is correct end-to-end. yigitzra1n.sh cmd_patch: FORCE=1 -> need_build=1 (rebuilds 03 kernel + 04 DT into build/, restages hybrid/ssh copies) AND pm_args+=(--force) -> patch_pmu.py plan[name]=needs_patch(...,force=args.force) -> if force: (True,...) -> apply block runs: verify prints "DeviceTree (n66ap) OK (... dec_sha256=...)" then either "[=] pmu_kernel_dt: ... already match v2.5.0" (skip path: packed new bytes sha == Preboot orig sha) or scp .new -> on-device sha256 verify -> mv into place -> "[+] pmu_kernel_dt v2.5.0: installed kernelcache (...) & DeviceTree (...)".
- Conclusion: runtime DT still split at 20:43 means one of: (a) patch --force never executed the block in any workspace (failed earlier in need_build 03/04, e.g. donor/IPSW cache, or never run), (b) block ran but took the "already match" skip (would require packed bytes == split Preboot bytes — implausible given local single payload, but unproven), (c) install threw (scp/sha256/readonly Preboot) before mv. Diag alone cannot distinguish; patch output can.
- diag_touch header now prints "diag_touch VERSION m54-prebootsha" so stale Mac copies are identifiable at a glance (absent in diag-6/7 headers).
- Next (user): in workspace-01a2b5d5 repo: ./yigitzra1n.sh patch --force 2>&1 | tee patch_force_out.txt, send that file. Branch on its lines: installed -> reboot normal + tap + diag; already-match -> pack_with_ticket semantics bug, fix host-side; error tail -> fix that step. Do NOT re-run install/DFU cycles until this is resolved.

## Device milestone 55 (2026-12-26): patch --force EXECUTED and took "already match" branch — Preboot KC/DT byte-identical to fresh build (pack_with_ticket faithful, no no-op path) => runtime DT is NOT sourced from Preboot; m48 premise half-wrong

- patch_force_out.txt (workspace-01a2b5d5, device clock sync 20:46:55 PST): need_build ran FULL 03 build (chestnut graft PASS, kc im4p f50c8ce6b10c2b9c dec ee12fdc4ea7355ab) + 04 DT (raw 143488B im4p 26248B sha256 7b8b2483f5952490; verify dec_sha256=1ad5345cf260b473 == host dt_cycle1.fdt sha256, the current single-entry payload). patch_pmu --force: plan "[*] pmu_kernel_dt: v2.5.0 -> v2.5.0", verify prints KC OK / DT (n66ap) OK, then "[=] pmu_kernel_dt: Preboot kernelcache (9aed77ba46b430d1) & DeviceTree (d8c5f032dec0a9ec) already match v2.5.0", other patches applied, final "Preboot was already up to date — no reboot required."
- pack_with_ticket audit (host): packed = IMG4(im4p=new_im4p, im4m=orig.im4m).output() with round-trip ticket/fourcc asserts; raises on any mismatch. NO no-op/return-orig path. Byte-equality of packed-new vs Preboot-orig therefore means Preboot payload == current payload: Preboot devicetree.img4 IS the new single DT (dec 1ad5345cf260b473, packed sha prefix d8c5f032dec0a9ec) and Preboot kernelcache IS the current built KC. An earlier --force run (~20:40, before the 20:42 reboot visible as up 0:01 in diag-7) installed them.
- CONCLUSION: runtime DT still split (<"multi-touch,n66","2">, builder vintage) after that reboot => under the user's boot flow the running DT is NOT loaded from Preboot devicetree.img4. m48 found a real install path but wrongly assumed it is the runtime source. Remaining candidates: (A) firmware-partition DeviceTree flashed by STEP2 FUD (m12 split vintage persisting there), (B) multiple Preboot UUIDs with patch/detect targeting a non-booting one, (C) tethered Pongo boot DT path (engine_helper -T/-P flow).
- diag_touch m55 (header m55-prebootpull): new Mac-side section pulls EVERY /private/preboot/*/usr/standalone/firmware/devicetree.img4 via scp into build/pull/, prints Preboot entry list + per-file sha256 (expect d8c5f032dec0a9ec), dec_sha256 (expect 1ad5345cf260b473), single/split verdict. bash -n OK.
- Asked user which boot method the 20:42 reboot used (power button vs ./yigitzra1n.sh boot tethered) — weights A vs C.
- Next branches: pull shows SPLIT or sha!=d8c5... on the booting UUID => patch target wrong, fix install path. Pull SINGLE-OK everywhere + runtime still split => runtime DT = STEP2 firmware-partition copy => attack STEP2 DT persistence (verify STEP2 actually executes with current fingerprint; FUD-side install acceptance; revisit m45 digest only with verified execution).

## Device milestone 56 (diag-8 20:49 PST): Preboot definitively SINGLE-OK (sole UUID, pulled+parsed on Mac) — multi-UUID theory DEAD; boot-flow audit => runtime DT from STEP2-flashed firmware partition; m56 fix: format-preserving BuildManifest Digest rewrite in ensure_n66ap_devicetree

- diag_touch_out-8 (header m55-prebootpull; repo dir b111 again — Mac-side stale, device/pull data valid): Preboot entries = Cryptexes, <PREBOOT_UUID_1>, active; only FA9D... holds devicetree.img4 (size 32398, mtime Dec 26 22:07). Device sha256sum = d8c5f032dec0a9ec... (full match). Pulled file Mac verdict: fourcc dtre, desc='', payload 143488, dec_sha256 1ad5345cf260b473, single=1 splitrem=0 SINGLE-OK. patches.json pmu_kernel_dt 2.5.0 @2026-12-28T04:46:06Z. Runtime: up 0:07, compatible STILL <"multi-touch,n66","2">, no multitouch instance, chestnut childless. => Preboot single-but-unused PROVEN; multiple-UUID candidate DEAD.
- Boot-flow audit (host code): cmd_boot Stage1 = engine_helper -T -X -P pteblock (or -C shcblock -i signed-SEP.img4 -p SEP.im4p) — SEP init only. Stage2 = pongo_boot.py --already-pongo --post-sep: uploads hw_init_probe.bin + KPF module, xargs, bootux. pongo_boot --ibec-sep path uploads SEP (rsep/manifest/shcblock) only + optional boothash override. NO stage uploads kernelcache or DT. KC at runtime == our Preboot KC (m55 equality), so NAND iBoot/Pongo loads KC from Preboot; DT != Preboot (split vs single) => DT loaded from firmware-partition DeviceTree — the copy STEP2/FUD flashes.
- STEP2 audit: engine_restore -y -o --allow-unsupport --load-{pte,shc}block hybrid_ipsw. Hybrid BM comes from stock 15.8.8 (06 patches MinimumSystemPartition=9000 + strips SSV keys only) => DeviceTree/RestoreDeviceTree Digest = stock sha1 != sha1(custom staged im4p). Working hypothesis: FUD/SEP only installs partition DT when manifest digest matches payload (valid personalization); the "Sending RestoreDeviceTree OK" logs come from STEP1/STEP3 capture invocations loading the ramdisk DT under pwnDFU (bypass), not from STEP2 flashing. This also explains the m45 cycle still-split result: that install's STEP2 was very likely checkpoint-skipped, so MATCH-digest flashing never actually executed (unproven then; now forced-verifiable).
- Fix (m56, in yigitzra1n.sh): new rewrite_dt_manifest_digests() called at the end of ensure_n66ap_devicetree() (reached by install/boot/ramdisk paths before STEP2). Format-preserving <data> base64 rewrite: Digest := sha1(staged DeviceTree.n66ap.im4p) for DeviceTree+RestoreDeviceTree entries whose Info.Path basename is DeviceTree.n66ap.im4p, in hybrid+ssh BuildManifests; idempotent; stdlib-only python. Synthetic tests PASS: fixture (DT+RDT rewritten, SEP untouched) + real stock BM copy (4 entries rewritten, plistlib parses, Digest bytes == sha1(file); note real BM top key is BuildIdentities). bash -n OK. This resurrects the m45 idea at the correct layer (install-time staging, post-restage) — m49 revert removed it from yigitzra1n.sh when Preboot was (wrongly) blamed.
- Next user cycle (workspace-01a2b5d5 ONLY): sync yigitzra1n.sh (+ patch_pmu.py m53 seed fix if not yet synced, + newest diag_touch.sh), rm -f build/.install_state build/engine/block/*.bin build/engine/block/archive/*.prerestore to force STEP1 recapture + STEP2 execution, DFU install plugged in, boot, tap test, diag_touch from 01a2b5d5 (repo-dir header must show 01a2b5d5). Watch install log for the "[+] DT manifest digest rewrite" line and STEP 2/3 actually running. Verdict = runtime compatible. If still split after verified STEP2 with MATCH digest: next is device-side FUD install acceptance (engine_session.log Installing lines / read firmware partition), not more host theories.

## Device milestone 57 (diag-9 21:26 PST): device SSH section timed out (no compatible verdict) BUT pull proves STEP2 executed this cycle — Preboot UUID changed FA9D->34E0, new Preboot DT SINGLE-OK; rerun diag for runtime verdict

- diag_touch_out-9 (header m55; repo dir STILL b111): ideviceinfo partial (ProductType only), then SSH "Connection timed out during banner exchange" — device section produced NO compatible/chestnut lines (SSH_OK never achieved within 24x5s; device likely still settling right after install+boot). No runtime verdict in this file.
- Mac-side pull seconds later SUCCEEDED (SSH came up right after the device section gave up): /private/preboot now = <PREBOOT_UUID_2> (NEW), Cryptexes, active. FA9D... is GONE from the device — a NAND restore recreated the Preboot volume between diag-8 (20:49) and diag-9 (21:26): the m56 forced STEP2 cycle executed. New Preboot DT pulled: size 32398, sha256 1b1c8bdd91d35fbd (new ticket => different packed sha), desc='', payload 143488, dec_sha256 1ad5345cf260b473 UNCHANGED, single=1 splitrem=0 SINGLE-OK. (The FA9D verdict line also printed is a stale leftover file in build/pull from diag-8 — glob artifact, not on device anymore.)
- Open: runtime compatible after this verified STEP2 (with MATCH-digest rewrite armed in ensure) is still UNKNOWN. This is the sole pending verdict of the m56 fix.
- diag_touch m57 (header m57-prebootpull2): SSH retries 24->36 (device still booting under load is slow to banner), pull dir cleaned before pulling (no stale-file verdicts). bash -n OK.
- Next (user): tap test now (device SSH-up at pull time), rerun newest diag_touch FROM workspace-01a2b5d5 (repo-dir header must show 01a2b5d5), send diag_touch_out + one line tap result. Branches: compatible single + tap dead => chestnut childless is the remaining gate (focus there). Compatible still split => STEP2 with MATCH digest still did not land partition DT; next evidence = diag_blockscan from 01a2b5d5 (engine_session.log STEP2 Installing/personalization lines for this cycle), not another blind cycle.

## Device milestone 58 (diag-10 21:29 PST): verified STEP2 cycle complete in 01a2b5d5 (fresh blocks 21:22, install STEP3B done, new Preboot UUID) — runtime compatible STILL split; two unknowns remain (rewrite-in-BM? FUD NOR flash?) — next: diag_blockscan + m58 NOR-read

- diag_touch_out-10 (header m57, repo dir CORRECTLY 01a2b5d5): Mac DTs desc='' 26248B (20:46 build), hybrid BM mtime 21:23:11, engine blocks recaptured 21:22, .install_state STEP3B_PTE_DONE, .dt_capture_hash 7b8b2483... (= current DT sha). Install in 01a2b5d5 ran the full forced cycle (STEP1 recapture -> STEP2 -> STEP3B) and device booted tethered (up 0:05 at 21:29).
- Device verdict: compatible STILL <"multi-touch,n66","2"> split; no AppleMultitouchN1SPI; chestnut childless; Preboot DT (34E0...) pulled SINGLE-OK again (sha 1b1c8bdd...). => Even with a verified STEP2 execution (digest rewrite armed in ensure), runtime DT did not become the staged single DT.
- Unknowns: (1) Did rewrite_dt_manifest_digests actually run/write this cycle? BM mtime 21:23:11 is ambiguous vs blocks 21:22; user has not confirmed seeing the "[+] DT manifest digest rewrite" line (also possible yigitzra1n.sh m56 was not synced into 01a2b5d5 — diag counts cannot distinguish). (2) If BM digest was MATCH, did FUD flash DeviceTree to the NOR firmware partition, or is turdus STEP2 only installing Preboot/OS (runtime DT source still unconfirmed by direct read).
- diag_touch m58 (header m58-norread): new read-only device section — ls /dev/disk2*, per-slice (rdisk2s1..7) first-16MiB dd + grep -a -o 'multi-touch,n66[a-z0-9,]*' uniq counts (single entry prints "...n66,2", split prints "...n66"), plus bounded whole-disk2 first-256MiB scan if slices are unreadable. Prior EPERM result was from the SSH RAMDISK; booted-OS root SSH may differ. bash -n OK.
- Next (user, all from 01a2b5d5): (a) diag_blockscan.sh v6 — answers BM Digest MATCH/MISMATCH vs sha1(staged) + this cycle's engine_session.log STEP2 lines (Installing DeviceTree, personalization outcomes). (b) diag_touch.sh m58 — NOR read attempt. (c) answer whether the install log showed the DT manifest digest rewrite line. Branches: BM still MISMATCH => sync/execution problem, fix and redo STEP2 only. BM MATCH + log clean + NOR still split => turdus STEP2 does not flash NOR DT (or FUD rejects silently); options then: direct NOR slice write investigation (only if writable + exact img4 offset proven), idevicerestore_fork full-restore flash path, or kernel-personality workaround for the split compatible (03 builder) — decide on evidence.

## Device milestone 59 (diag_blockscan-8 + diag_touch-11): host chain FULLY exonerated — BM digest MATCH (rewrite ran), STEP2 personalized+sent DT with zero DT failures, FUD "Installing DeviceTree (61)" x2, NORData x4 all include DT; runtime still split => device-side NOR flash/source is the last unknown; diag-11 was stale m57 (no NOR section) so NOR still unread — m59 hunt added (fourcc-offset scan, payload is compressed)

- diag_blockscan_out-8 (21:30:57, 01a2b5d5): hybrid BM n66ap DeviceTree+RestoreDeviceTree Digest d90982c17a13e370... MATCH sha1(staged 26248B im4p) in Erase+Update — m56 rewrite DID run and persist (user confirmation unnecessary). Engine log (mtime 21:23:34, this cycle): 4 NORData sections, each Extracting DeviceTree.n66ap.im4p + "Personalizing IMG4 component DeviceTree..." with NO failure (deduped failures = RestoreRamDisk Tag not found x7 only); two main phases "About to send DeviceTree / Sending DeviceTree now / Done sending DeviceTree / Installing DeviceTree (61)"; RestoreDeviceTree sends 32398B x9. Host-side chain is clean end to end.
- diag_touch_out-11 (21:31:11): header m57-prebootpull2 (stale copy in 01a2b5d5 — m58 NOR section absent, m59 not yet copied): runtime compatible STILL split, Preboot (34E0) SINGLE-OK pulled again. NOR contents still unread.
- Remaining unknowns are device-side only: (a) did FUD persist DT into the NOR firmware slice (NORData includes DT; "Installing DeviceTree" may target Preboot path only — Preboot DT IS single after STEP2), (b) which store the tethered-boot iBoot/Pongo path actually loads DT from (NOR slice vs system-volume /usr/standalone/firmware vs Cryptexes).
- diag_touch m59 (header m59-norfind): replaces the m58 plaintext-grep NOR section (payload is LZSS-compressed in img4 — plaintext 'multi-touch,n66' grep on raw NOR would miss; comp=2 in inventories). New read-only hunt: ls /dev/disk2* + slice EPERM probes; ls system-volume firmware dir + Cryptexes; scan rdisk2 first 512MiB for plaintext 'dtre' fourcc offsets (grep -a -b -o), pull 160KiB windows around first 12 hits to /tmp/nor_dt_N.bin; Mac-side scp pull + pyimg4 walk-back parse + decompress verdict (single/split, dec_sha256 — our DT = 1ad5345cf260b473, old split vintage = 7e8b3b9ba5c362a8 if dt_realbuild). Pull-dir cleanup extended to nor_dt_*.bin. bash -n OK.
- Next (user): copy diag_touch.sh m59 into 01a2b5d5 (overwrite m57), run ./diag_touch.sh ONLY (blockscan done), send diag_touch_out.txt. Branches: NOR window SPLIT (dec != 1ad5345c) => NOR holds old DT, runtime source = NOR confirmed, FUD NOR flash rejected/skipped despite clean host log => attack flash acceptance (device FUD log / alternative flash path / direct slice write only if writable+offset proven). NOR window SINGLE (1ad5345c) => runtime source is a third store (system volume/Cryptexes ls lines in same output will point) => target that path. No 'dtre' hits / EPERM everywhere in booted OS => read NOR from SSH ramdisk instead (whole-disk rdisk2 was readable at 4MB/s in m34-37 hunt).

## Device milestone 60 (diag-12 21:33 PST): NOR disk2 DOES contain our SINGLE DT (4 parseable copies, dec 1ad5345c, in first 2MiB) — STEP2 NOR flash landed somewhere; runtime still split => boot path reads a different DT copy/slot/store; m60 = full-disk enumeration + robust parse + system-volume pull

- diag_touch_out-12 (header m59, 01a2b5d5): runtime compatible STILL split (up 0:10). Booted OS exposes only whole /dev/disk2 + /dev/rdisk2 (no rdisk2sN slices in booted OS — slice nodes were ramdisk-only; probes "No such file"). Other locations: /usr/standalone/firmware/devicetree.img4 exists (32398B, Dec 27 21:07, same size as Preboot single) + iBoot.img4/sep-firmware.img4; Cryptexes contains App/ and OS/.
- NOR hunt v1 results: 'dtre' offsets in first 512MiB (head-truncated at 12): 256689, 714572, 734007, 744631, 749831, 777066, 796036, 899607, 925804, 1114515, 1209881, 1652886 — all <2MiB. Mac verdict: windows 2-5 parseable IM4P, desc='', payload 143488, dec_sha256 1ad5345cf260b473, SINGLE-OK (may be 1-2 distinct img4 copies seen via overlapping windows/'dtre' in IM4M). Windows 1,6-12: no parseable IM4P within 24B walk-back (coincidental 'dtre' in compressed blobs, IM4M strings, or another copy with different framing).
- Interpretation: STEP2 NORData flash DID persist our single DT into NOR (at least one slot). Yet tethered-boot runtime DT remains the split builder vintage. Remaining candidates: (a) iBoot/Pongo reads DT from a specific NOR slot/slice that STEP2 did not update (second slot, or hits beyond the head-12 truncation / 512MiB cap — full enumeration unknown), (b) a slot whose img4 our walk-back failed to parse (windows 1,6-12), (c) third store: system-volume /usr/standalone/firmware/devicetree.img4 (size matches single; verdict pending pull) or Cryptexes/OS.
- diag_touch m60 (header m60-norfull): full-disk2 'dtre' enumeration (no 512MiB cap, no head-12; diskutil list attempt; Cryptexes/OS ls), windows for first 40 hits, Mac verdict v2 (dtre walk-back 24B + IM4P-literal-anchored starts within 8KiB, deduped, up to 6 parses/window), plus scp pull of system-volume DT into the Preboot verdict glob (preboot-sysvol-...). bash -n OK.
- Next (user): copy m60 diag_touch into 01a2b5d5, run ./diag_touch.sh only, send output. Branches: any window SPLIT with dec_sha != 1ad5345c => that offset/slot is the un-updated copy iBoot reads — then target flash/write for that specific slot. All NOR copies SINGLE + sysvol SINGLE => runtime source is elsewhere entirely (Pongo bootux DT load path — inspect turdus/Pongo module behavior, e.g. DT loaded from kernelcache-adjacent file or from ramdisk image at Stage1) — next would be boot-path instrumentation, not storage hunts.

## Device milestone 61 (diag-13 21:35 PST): FULL disk2 scan — only 13 'dtre' hits, all <2.1MiB; exactly ONE parseable DT img4 on NOR and it is SINGLE (other hits are the same img4 via overlapping windows + unparseable strings); system-volume DT byte-identical SINGLE; runtime STILL split => every readable stored DT copy is single, boot-time load path must differ

- diag_touch_out-13 (header m60, 01a2b5d5): whole-rdisk2 'dtre' enumeration = 13 offsets total (256689..2110641, all <2.1MiB; no DT fourcc beyond). Robust v2 parser: windows 2-5 parse the SAME IM4P (absolute ~749819, fourcc 749831) — desc='', payload 143488, dec 1ad5345cf260b473 SINGLE-OK; windows 1,6-13 no parseable IM4P (coincidental strings / IM4M tags in compressed blobs). So disk2 contains exactly one DT img4 copy and it is our single DT.
- System-volume DT pulled: preboot-sysvol-devicetree.img4 size 32398 sha256 1b1c8bdd91d35fbd — byte-identical to Preboot copy, SINGLE-OK. Cryptexes has App/ + OS/ (unexplored deeper). diskutil absent on device (command not found).
- Runtime (up 0:12): compatible STILL split, chestnut childless. Stored copies exhausted: Preboot single, system-volume single, NOR single (sole copy), host artifacts single. The split DT passed to the kernel at tethered boot therefore does NOT come from any stored .img4 we can read — remaining candidates: (a) a NOR GPT slot whose DT is stored in non-img4 framing (full scan found no other parseable img4; GPT map will show partition layout + which partition holds offset 749819 and the unparseable-hit partitions), (b) rdisk1 (never scanned — booted-OS ls in m60 only globbed disk2; m61 scans rdisk1), (c) Pongo bootux loads DT from a path we have not checked (Preboot kernelcaches dir siblings; Cryptexes/OS), (d) Stage1/bootux constructs or selects DT in memory by a path not involving a stored file named devicetree.img4.
- diag_touch m61 (header m61-norgpt): ls ALL /dev/disk*; ls Preboot kernelcaches + firmware dirs; ioreg -l target-type/model fingerprint of the PASSED runtime DT (builder J71s vs stock N66 tells which vintage was actually passed); pull disk2 head 4MiB -> Mac GPT parse (partition names/bounds + dtre offset->partition mapping); rdisk1 'dtre' scan + windows; verdict glob widened to *dt_*.bin. bash -n OK (one stray heredoc terminator from the edit was found and removed, re-verified).
- Next (user): copy m61 into 01a2b5d5, run ./diag_touch.sh only, send output. Branches: GPT shows DeviceTree-named partition WITHOUT the parseable copy (749819 in another partition) + an unparseable hit inside it => boot source slot identified, inspect its framing/offset hex on Mac next. rdisk1 hit parseable SPLIT => third store found. target-type=J71s (builder) with all stores single => bootux in-memory/selection path; next step becomes boot-path experiment (marker DT in Preboot via patch, or Pongo module strings on Mac for DT load path).

## Device milestone 62 (diag-14 21:37 PST): passed DT fingerprint = builder J71s (split vintage confirmed in memory); disk layout corrected — disk1 is the GPT firmware disk (7 slices, rdisk1 'dtre' hits all unparseable), disk2 is raw/non-GPT (m61 GPT parse garbage, false 'EFI PART' at 2023030); Preboot kernelcaches dir has only kernelcache; m62: GPT-parse disk1, plaintext raw-DT whole-disk scans, Cryptexes find

- diag_touch_out-14 (header m61, 01a2b5d5): runtime compatible STILL split. NEW: ioreg root fingerprint of the PASSED DT: target-type=<"J71s">, model=<"iPhone8,2"> — the DT actually handed to the kernel at boot is builder-made (donor J71s leak), i.e. the split builder vintage, definitively not any stored single copy read so far.
- Booted-OS disk layout (corrects ramdisk-era summary): disk0 = APFS whole (+disk0s1), disk1 = GPT with disk1s1..7 slices, disk2 = whole device WITHOUT slices. m61 GPT parse ran on disk2 head: no real GPT header in first 4MiB ('EFI PART' first found at byte 2023030 inside a blob -> garbage entry counts, all offsets UNMAPPED) — disk2 is raw-layout (fixed-offset firmware area; the sole parseable DT img4 at ~749819 lives there).
- rdisk1 (GPT firmware disk, >=6.1GB span seen): 'dtre' hits >=20 (634934525...6110711925, head-capped), ALL 20 pulled windows unparseable as IM4P with the robust parser — either coincidental fourcc strings inside compressed firmware blobs (SEP/iBoot payloads) or DT stored in non-img4 framing. Preboot kernelcaches dir contains ONLY the kernelcache file (no sibling DT for Pongo to load from there).
- Working hypothesis shift: the split DT handed at boot may be stored RAW (uncompressed FDT/iBoot DT blob without img4 wrapper) somewhere on disk1/disk2 — a scan class never yet run (all previous scans searched the 'dtre' fourcc). Plaintext 'multi-touch,n66' grep distinguishes: single-entry bytes = "multi-touch,n66,2\0", split = "multi-touch,n66\0" (+ "2\0" entry). Also Cryptexes/OS DT path still unexplored.
- diag_touch m62 (header m62-rawfind): (1) find devicetree.img4 under /private/preboot/Cryptexes (maxdepth 5), copy first hit to /tmp/cx_dt.img4 for Mac verdict via the Preboot glob; (2) pull rdisk1 head 4MiB -> Mac GPT parse (real GPT now) mapping diag-14's embedded rdisk1 'dtre' offset list + in-head hits to partition names/bounds; (3) whole-disk plaintext 'multi-touch,n66' scans on rdisk1 AND rdisk2 (head-40 offsets), 12KiB windows per hit named by offset, Mac classification of context bytes (SINGLE-entry-plaintext / SPLIT-entry-plaintext / OTHER). bash -n OK.
- Next (user): copy m62 into 01a2b5d5, run ./diag_touch.sh only, send output. Branches: a SPLIT-entry-plaintext window => raw split DT located (offset+disk known) => boot source found; fix = rewrite that raw blob's compatible bytes in place (same-length patch: "multi-touch,n66\0" + "2\0" -> need single-entry layout... careful: in-place byte patch of raw DT property requires shifting subsequent data or padding scheme — analyze window bytes first) or reflash that slice. All plaintext hits SINGLE/OTHER + GPT DeviceTree partition containing only unparseable hits => inspect that partition's bytes on Mac (pull full partition) next. Cryptex DT verdict SPLIT => replace via patch-style install into Cryptexes path.

## Device milestone 63 (diag-15 21:41 PST): BREAKTHROUGH — plaintext split DT found RAW on rdisk2 at offset 2021075 (adjacent 'multi-touch,n66\0' + 'multi-touch,n66,...' strings); rdisk1 zero plaintext hits; Cryptexes has no devicetree.img4; m62 GPT section invalid (scp overwrite bug, fixed); m63 pulls 512KiB window for framing/context

- diag_touch_out-15 (header m62, 01a2b5d5): runtime STILL split (up 0:17). Cryptexes find (maxdepth 5): NO devicetree.img4 anywhere under Cryptexes — cryptex DT theory dead.
- Plaintext 'multi-touch,n66' whole-disk scans: rdisk1 = ZERO hits (no raw DT on GPT disk). rdisk2 = TWO hits at offsets 2021075 and 2021091 (16B apart = len("multi-touch,n66\0")). Context from first hit: b'multi-touch,n66\x00multi-touch,n66,' (32B truncated) — a raw (uncompressed, non-img4) DT region on disk2 carrying adjacent multi-touch,n66 strings. This is the first split-form DT bytes found anywhere on the device.
- Open detail: full second string (",2\0" vs "\0"...) and node framing. Runtime ioreg compatible = ["multi-touch,n66","2"]; the raw bytes show a second full 'multi-touch,n66' string — either compatible entries ["multi-touch,n66","multi-touch,n66,2"] in this copy, two adjacent nodes, or FDT string-table adjacency. m63 resolves with a 512KiB window (rdisk2 bytes 1757184..2281472, covers a full 143456B DT blob wherever it starts around the hit) + Mac strings/context dump around the hit (node names, neighbouring props).
- m62 GPT section was invalid: the m61 scp line for old /tmp/nor_head.bin (device /tmp persists across runs) overwrote the freshly pulled rdisk1 head, so GPT parse re-read disk2 head (same false 'EFI PART' @2023030, garbage). Removed that stale scp line in m63; disk1 GPT map remains unparsed but is now deprioritized (zero plaintext + zero parseable DT on disk1). Also removed a stray 'PYEOF3' command line (cosmetic stderr).
- diag_touch m63 (header m63-rawdt): device pulls the window to /tmp/rawdt.bin; Mac PYEOF5 prints mt/node hits with 48B context + all printable strings within ±4KiB of first hit. bash -n OK.
- Next (user): copy m63 into 01a2b5d5, run ./diag_touch.sh only, send output. Branches: window contains a full parseable raw DT (builder parse_dt from blob start on Mac next round) with split compatible at the hit => boot source located on disk2. Fix options then: (a) rebuild raw blob with single-entry compatible via builder serialize_dt and rewrite the exact blob span in the disk2 slot (only if slot bounds fit 143488B and start/end are pinned), (b) in-place compatible byte patch if layout allows same-length encoding, (c) kernel-personality workaround in 03 as fallback. Do NOT write anything until blob extent + framing are pinned from the pulled window.

## Device milestone 64 (diag-16 21:45 PST): plaintext 'split' hits are iBootStage2 binary template strings on rdisk2 (@~2021075, surrounded by iBoot-7459.140.15 strings; mt ctx = "multi-touch,n66\0multi-touch,n66,2\0arm-io/mipi-ds...") — iBoot applies board fixups after loading the single DT img4, producing the split compatible handed to the kernel; fix at matching layer: N1SPI personality also matches "multi-touch,n66" (03 builder, same-length j72-slot reuse)

- diag_touch_out-16 (header m63, 01a2b5d5): runtime still split (up 0:21). Raw window (rdisk2 1757184..2281472) strings around the mt hits are unambiguously iBootStage2 binary rodata: "/pmgr", "arm-io", nvme_* messages, "iBoot-7459.140.15", "UpdateDeviceTree: failed to find the /chosen node", "chosen/manifest-properties", "loaded device tree at %p of size 0x%zx", "Kernelcache too large", SDOM/CPID serial formats, "arm-io/spi2/multi-touch" immediately before the mt strings, "arm-io/mipi-dsim/lcd" immediately after. Full contexts: hit1 "multi-touch,n66\0multi-touch,n66,2\0arm-io/mipi-ds...", hit2 "multi-touch,n66,2\0arm-io/mipi-dsim/lcd\0...". So the rdisk2 raw area at ~2.02MB is the (uncompressed) iBootStage2 image; there is NO raw split DT blob — the "split plaintext" was iBoot's embedded fixup/template strings.
- Interpretation: NAND iBoot loads the DT img4 (single, everywhere on disk) and then applies board fixups from its embedded template table (the arm-io/* path + value strings region), which rewrites the multi-touch node's compatible into the split form ["multi-touch,n66","2"] seen by the kernel (passed-DT fingerprint target-type J71s from diag-14 = builder DT img4 + iBoot fixups). This explains the entire m48-m63 arc: every stored DT was always single; Preboot/NOR/sysvol installs were all correct but irrelevant to the final passed DT. Upstream n71 survives because its iBoot template presumably writes a compatible its personality matches (or stock-matching entry).
- Fix (m64, scripts/03_build_kernel.py): in the board-n66 substitution chain for MULTITOUCH_N71_XML, replace the (useless) "<string>multi-touch,j72</string>" entry with "<string>multi-touch,n66</string>" instead of deleting it — same length (32B), template length unchanged, pad invariant preserved. Resulting AppleMultitouchN1SPI personality IONameMatch = ["multi-touch,n66,2", "multi-touch,n66"], mt-merge C1F5C,2. The iPad-base kernel has no competing personality for "multi-touch,n66" (base has only C1,J72; our builder replaces the C1F15 personality), consistent with the node being wholly unmatched at runtime. Synthetic test PASS (length/pad boundary, both strings present, no j72/C1F5B residue). py_compile OK.
- Next (user, 01a2b5d5): sync scripts/03_build_kernel.py; ./yigitzra1n.sh patch --force (rebuilds KC with new personality, installs KC+DT to Preboot — no DFU/install cycle needed); reboot tethered via ./yigitzra1n.sh boot; tap test; ./diag_touch.sh (m63 copy). Verdict: AppleMultitouchN1SPI instance present? Branches: instance appears + HID multitouch classes => matching fixed, tap should work unless chestnut rail blocks probe (next gate: chestnut childless -> investigate display-pmu I2C/child creation). Instance still empty => personality matching detail differs (IONameMatch vs compatible semantics) or start() fails instantly and terminates; next evidence = ioreg instance grep for AppleMultitouchSPI (generic) + kernel panic/IOKit log via diag extension.
- Alternative/complementary path if personality matching alone insufficient: patch the iBoot template strings pre-flash in hybrid iBoot (iBootpatch2 staging in ensure_n66ap_devicetree) — needs xref analysis of iBootStage2 to know which string(s) iBoot writes for BDID 0x06; keep as fallback. Note the NOR iBoot copy is img4-verified by LLB on stock boot, but turdus boot already runs iBootpatch2-modified iBoot, so a build-time string patch there is viable if needed.

## Device milestone 65: TOUCH WORKS (user-confirmed on device)

- User reports touch working after m64 cycle (03 personality patch matching "multi-touch,n66" + patch --force + tethered boot). Root cause closed: NAND iBoot applies board fixups from its embedded template strings after loading the (always single-entry) DT img4, handing the kernel a split compatible ["multi-touch,n66","2"]; the AppleMultitouchN1SPI personality now matches the split first entry, so the driver binds. No DFU/install cycle was needed for the fix — patch --force (Preboot KC reinstall) + tethered boot sufficed.
- Full arc closed: m48 Preboot version freeze (real but insufficient), m49 revert of desc/digest/target-type exps, m53 seed freeze, m56 digest rewrite (host-clean, irrelevant to passed DT), m57-63 storage hunts proving every stored DT single, m64 personality-match fix.
- Remaining known limitations (accept for now): Touch ID not expected to work (upstream parity); chestnut childless did not block touch in practice. Next: walk SetupAssistant with working touch; activation already device-verified at m17 (diag Unactivated readings were early-boot samples).

## Device milestone 66: PORT COMPLETE (user-confirmed)

- Touch works (m65) and official activation completed through SetupAssistant (user report, this turn): "thế là port thành coo". iPhone 6s Plus (n66ap) now runs iOS 16.7.16 via the yigitzra1n turdus port with working touch + official activation.
- Known limitations to remember: tethered boot required after every reboot/power loss (DFU + ./yigitzra1n.sh boot); Touch ID not expected to work (upstream parity); this is a heavily patched hybrid (donor iPad/iPhone7 components), so treat OS updates/restores as risky.
- Root-cause chain for touch (closed): iBoot board fixups split the multi-touch compatible at boot despite all stored DTs being single-entry; fixed by matching "multi-touch,n66" in the AppleMultitouchN1SPI personality (m64, 03_build_kernel.py).

## Device milestone 67: ios16 project frozen as memorial; ios18 project started

- User confirmed the full iOS 16 workspace is saved on the Mac, so this repo (commit be7708c) is frozen as the completed iOS 16.7.16 memorial. New port effort runs in the sibling workspace `../yigitzra1n-n66ap-ios18`, based on upstream v5.4.10 (08a5623) and its `targets/d111_ios18` implementation (J171AP iOS 18.7.12 donor kernel/DT/cryptexes, SEP chipid patch, 18-kext graft bindings). Plan: `PORT_IOS18_NOTES.md` in that repo. This memorial repo should not be modified further except archival notes like this one.
