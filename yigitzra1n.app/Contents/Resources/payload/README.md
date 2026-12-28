# yigitzra1n N66AP — iOS 16.7.16 cho iPhone 6s Plus (Samsung A9)

Bản port từ [yigitzra1n](https://github.com/yigitocak0-sys/yigitzra1n) (MIT, © Yigit Ocak)
lên **iPhone 6s Plus bản Samsung A9** (`iPhone8,2` / `N66AP`, CPID `0x8000`, BDID `0x06`).
Bản TSMC (`N66mAP`, CPID `0x8003`) **không** được hỗ trợ.

Khác với bản gốc (chỉ hỗ trợ iPhone 6s 4.7" N71/N71m), bản này:

- Nhận diện đúng máy: `iPhone8,2` / N66AP / BDID 0x06 ở mọi tầng (env check, doctor, Pongo boot, local API).
- IPSW stock: `iPhone_5.5_15.8.8_19H422_Restore.ipsw` (SHA-1
  `e44b9964d6a1cdaf8f3ed5d1675959da806301cf`), donor iPhone 8 Plus
  `iPhone_5.5_P3_16.7.16_20H392_Restore.ipsw`, donor SEP/kernel iPad 16.7.16 như bản gốc.
- SEP thật iOS 16: donor `sep-firmware.j72s` (Samsung) → `sep-firmware.n66`, cá nhân hoá qua Apple TSS.
- Kernelcache graft từ kernel iPad (`ipad6f`) + kext relink từ kernel stock N66; DeviceTree graft
  15.8.8 (N66AP) ↔ 16.7.16 (J71s); display timing 1080×1920; iBoot.n66 patch bằng kbag key 19H422
  công khai (The Apple Wiki).
- Cài thẳng vào `disk0s1s1` kiểu yigitzra1n (wipe dữ liệu, mất rollback stock — muốn về stock
  phải restore 15.8.8 từ DFU). Tethered boot sau mỗi lần tắt máy.
- Self-update đã tắt (upstream sẽ ghi đè bản fork này bằng build N71).

Chi tiết từng file đã sửa + các điểm **chưa kiểm chứng trên máy thật**: xem `PORT_NOTES.md`.

## Yêu cầu

- iPhone 6s Plus **Samsung A9 (N66AP)** đang chạy stock iOS 15.8.8 (19H422) đã activate.
  Kiểm tra: DFU + `irecovery -q` cần `PRODUCT: iPhone8,2`, `CPID: 0x8000`, `BDID: 0x06`.
- Mac (hoặc Linux x86_64 như upstream), Xcode Command Line Tools, Homebrew:
  `brew install zstd libimobiledevice libirecovery libusb`
- Cáp **USB-A → Lightning** cắm thẳng (tránh hub/USB-C — hay kẹt DFU/Pongo trên A9).
- ~30 GB trống. Lệnh `prepare` tự tải 3 IPSW + turdus runtime và build toàn bộ.
  macOS sẽ hỏi mật khẩu admin ở khâu build RootFS (điều này bình thường).

## Chạy

```bash
bash fix-permissions.sh            # chỉ lần đầu (cấp exec-bit đệ quy)
./yigitzra1n.sh --no-update doctor
./yigitzra1n.sh --no-update prepare
./yigitzra1n.sh --no-update install   # DFU theo từng STEP; wipe dữ liệu
./yigitzra1n.sh --no-update boot      # tethered boot sau mỗi lần tắt máy (--verbose để debug)
./yigitzra1n.sh --no-update patch     # patch bổ sung qua USB SSH sau khi lên iOS 16
```

`install` gồm 3 STEP kiểu yigitzra1n: (1) capture SHC boot block (DFU #1),
(2) restore hybrid iOS 16 + SEP thật (DFU #2), (3) capture PTE boot block (DFU #3).

## Trạng thái kiểm chứng

Đã kiểm chứng host-side trong môi trường phát triển: cú pháp toàn bộ shell/python,
payload local API (iPhone8,2/N66AP/BDID 6/SHA-1 stock 5.5"), board-detection của
`patch_pmu`, và audit tĩnh không còn đường nhận diện `iPhone8,1`/BDID 0x04 trong script chính.

**Chưa chạy trên máy thật.** Các điểm cần xác thực ở lần test đầu (cellular qua DSC/bbupdater
product constants, cảm ứng màn hình Plus, độ phân giải hiển thị, hw_init_probe cho N66)
được liệt kê kèm cách kiểm tra trong `PORT_NOTES.md`. Đừng coi đây là bản đã dùng ổn định
cho máy chính.

## License

MIT — xem `LICENSE`. Dự án gốc: yigitzra1n của Yigit Ocak.
Runtime turdus_merula được tải lúc `prepare` từ nguồn upstream (sep.lol), không đóng gói trong repo này.
