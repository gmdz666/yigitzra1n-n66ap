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
