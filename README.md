# forex-indicator — aplikasi iOS

Aplikasi iOS untuk https://app.forexindicator.app. Isinya WKWebView ditambah fitur native:

- push notification APNs: alert harga, robot, order
- Quick Actions di ikon aplikasi
- layar offline
- Share Sheet untuk gambar chart dan kartu P&L

Tidak memakai CocoaPods, SPM, atau dependency lain.

| | |
|---|---|
| Bundle ID bawaan | `app.forexindicator.ios` |
| Minimum iOS | 16.0 (iPhone & iPad) |
| Xcode | 16 ke atas |
| Versi | `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` di `project.yml` |

## Build & upload ke App Store

1. Buka `ForexIndicator.xcodeproj` di Xcode.
2. Target **ForexIndicator** › **Signing & Capabilities**:
   - **Team**: pilih akun Apple Developer yang akan mengunggah.
   - **Bundle Identifier**: biarkan `app.forexindicator.ios`, atau ganti dengan milik Anda. Kalau diganti, beri tahu pemilik aplikasi (lihat bagian push di bawah).
   - Pastikan capability **Push Notifications** aktif. Entitlement-nya sudah ada di `App/App.entitlements`.
3. Naikkan **Build** (`CURRENT_PROJECT_VERSION`) setiap kali mengunggah ulang.
4. **Product › Archive**, lalu **Distribute App › App Store Connect**.

Lewat command line:

```bash
xcodebuild -project ForexIndicator.xcodeproj -scheme ForexIndicator -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/ForexIndicator.xcarchive \
  DEVELOPMENT_TEAM=<TEAM_ID> -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/ForexIndicator.xcarchive -exportPath build/ipa \
  -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
```

`project.yml` adalah sumber project untuk [XcodeGen](https://github.com/yonaskolb/XcodeGen). Kalau mengubahnya, jalankan `xcodegen generate`. Kalau tidak, cukup pakai `.xcodeproj` yang sudah ada.

## Push notification: kirimkan ke pemilik aplikasi

Server mengirim push langsung ke APNs. Setelah aplikasi dibuat di akun Anda, kirimkan data berikut ke pemilik aplikasi. Pemilik akan mengisinya di **Admin › Pengaturan › Aplikasi HP & desktop**.

1. **Team ID** (10 karakter).
2. **Key ID** dan **file `AuthKey_XXXXXXXXXX.p8`**. Buat di Certificates, IDs & Profiles › Keys › tombol +, lalu centang *Apple Push Notifications service (APNs)*.
3. **Bundle ID** yang dipakai.

Tanpa data ini aplikasi tetap berjalan, tetapi notifikasi push tidak terkirim.

## Catatan untuk App Review

- **Akun demo:** minta email dan password akun demo dari pemilik aplikasi, lalu isi di App Store Connect › App Review Information.
- **Login:** di aplikasi iOS hanya tersedia login email. Login Google/Facebook disembunyikan oleh mode iOS di situs (penanda `FIiOS/` di user agent), jadi Sign in with Apple tidak wajib.
- **Privasi:** `App/PrivacyInfo.xcprivacy` sudah menyatakan pemakaian UserDefaults. Isi App Privacy di App Store Connect sesuai data yang dikumpulkan situs: email akun, data pemakaian, dan device token untuk push.
- **Izin yang diminta:** notifikasi (saat pengguna menyalakan push di Pengaturan aplikasi), kamera/foto (foto profil), simpan ke Foto (gambar chart). Teks izin ada di `App/Info.plist`.

## Struktur

```
App/
  AppDelegate.swift        siklus aplikasi, APNs, Quick Actions, buka halaman dari notifikasi
  WebViewController.swift  WKWebView, navigasi, unduhan → Share Sheet, layar offline
  Push.swift               izin notifikasi & token APNs (gateway sandbox/production otomatis)
  bridge.js                pengganti Service Worker/Push API di halaman → native
  Info.plist  App.entitlements  PrivacyInfo.xcprivacy  Assets.xcassets/
project.yml                definisi project (XcodeGen)
ExportOptions.plist        ekspor untuk App Store Connect
```
