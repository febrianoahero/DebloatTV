<p align="center">
  <img src="SS/banner.png" alt="DebloatTV" width="100%">
</p>

# DebloatTV

GUI Windows untuk **debloat Android TV / Google TV lewat Wi-Fi**, memasang launcher dan aplikasi pilihan, memulihkan kembali (restore), serta menghapus aplikasi dari TV. Semuanya lewat satu jendela, tanpa perlu menghafal perintah `adb`.

DebloatTV adalah pembungkus (GUI) di atas [CleanYourTV](https://github.com/gathin23/cleanyourtv) buatan Gathin23. Proses nonaktifkan paket dan restore dikerjakan oleh skrip PowerShell dari CleanYourTV (`tools\disable.ps1` dan `tools\restore.ps1`), sedangkan launcher dan aplikasi dipasang dari APK yang sudah Anda siapkan. Tidak perlu root, tidak perlu kabel, dan tidak perlu coding assistant.

> [!WARNING]
> Gunakan hanya pada TV milik Anda sendiri dan risiko ditanggung sendiri. Mengubah perangkat lunak TV dapat memengaruhi garansi. Debloat hanya **menonaktifkan** paket (bukan menghapusnya) sehingga bisa dipulihkan, tetapi menonaktifkan paket yang salah tetap bisa membuat TV tidak stabil. Baca tab Restore dan bagian [Restore](#restore) sebelum mulai.

## Isi

- [Tampilan](#tampilan)
- [Fitur](#fitur)
- [Persyaratan](#persyaratan)
- [Struktur folder](#struktur-folder)
- [Instalasi](#instalasi)
- [Cara pakai](#cara-pakai)
- [Daftar launcher dan aplikasi](#daftar-launcher-dan-aplikasi)
- [Menambah APK sendiri](#menambah-apk-sendiri)
- [Restore](#restore)
- [Pemecahan masalah](#pemecahan-masalah)
- [Catatan keamanan](#catatan-keamanan)
- [Kredit dan lisensi](#kredit-dan-lisensi)

## Tampilan

**Debloat**: pilih list debloat, launcher, dan aplikasi, lalu mulai.

<img src="SS/Debloat.png" alt="Tab Debloat" width="720">

**Restore**: aktifkan kembali paket yang dimatikan saat debloat.

<img src="SS/Restore.png" alt="Tab Restore" width="720">

**Install APK**: pasang APK dari folder `Launcher` dan `App`, atau seret file `.apk` ke jendela.

<img src="SS/InstallAPK.png" alt="Tab Install APK" width="720">

**Uninstall**: muat daftar aplikasi dari TV lalu hapus yang tidak dipakai.

<img src="SS/UninstallAPK.png" alt="Tab Uninstall" width="720">

## Fitur

| Tab | Fungsi |
| --- | --- |
| **Debloat** | Membaca info TV, memilih list debloat yang cocok dari `cleanyourtv\examples\`, membuat backup daftar paket, memasang launcher lalu aplikasi terpilih, membantu menjadikan launcher sebagai Home, dan menonaktifkan paket bloatware lewat CleanYourTV. |
| **Restore** | Mengaktifkan kembali paket yang dinonaktifkan saat debloat, memakai catatan yang disimpan CleanYourTV di laptop ini. |
| **Install APK** | Memasang APK pilihan (launcher dan aplikasi) ke TV lewat `adb install`. |
| **Uninstall** | Memuat daftar aplikasi terpasang di TV (opsional termasuk aplikasi sistem) dan menghapus yang dicentang. Launcher yang sedang aktif dikunci agar tidak terhapus. |

Fitur lain:

- Launcher dipilih otomatis dari semua file `.apk` di folder `Launcher\`, dan aplikasi dari folder `App\`.
- APK yang ditambahkan lewat tombol **Tambah APK** atau drag-and-drop disalin otomatis ke folder `App\`.
- List debloat dipilih otomatis berdasarkan model TV yang terdeteksi, dengan pilihan manual jika tidak ada yang cocok.
- Alamat IP, launcher terakhir, dan status centang disimpan di `config.json`.

## Persyaratan

| Kebutuhan | Keterangan |
| --- | --- |
| **Windows 10 / 11** | GUI memakai WPF, jadi hanya untuk Windows. PowerShell 5.1 sudah bawaan Windows. |
| **adb** | Android platform-tools. Dipasang otomatis oleh `Install-Requirements.bat`. |
| **Python 3** | Dipakai skrip CleanYourTV (virtualenv dibuat otomatis saat pertama kali debloat atau restore). Dipasang otomatis oleh `Install-Requirements.bat` (Python 3.12). |
| **Git for Windows** | Untuk mengambil repo ini. Git for Windows sudah menyertakan **Git LFS**, yang dipakai untuk file APK. |
| **TV Android TV / Google TV** | Satu jaringan Wi-Fi dengan laptop dan **ADB debugging** aktif. |

JDK dan Android SDK yang disebut di README CleanYourTV **tidak diperlukan** di sini. Keduanya hanya dipakai untuk membangun launcher bawaan CleanYourTV, sedangkan DebloatTV memasang launcher dari APK jadi di folder `Launcher\`.

TV non-Android (Samsung Tizen, LG webOS, Roku, Vizio, Hisense VIDAA) tidak didukung karena tidak punya ADB. Untuk Fire TV, hanya bagian debloat yang berfungsi. Detail platform ada di [dokumentasi CleanYourTV](https://github.com/gathin23/cleanyourtv#supported-tvs).

## Struktur folder

```
DebloatTV/
├── App/                        APK aplikasi tambahan (SmartTube, Nuvio, dst.)
├── Launcher/                   APK launcher (ArsyanTV, GlassTV, tvOS)
├── cleanyourtv/                salinan repo CleanYourTV (lisensi MIT)
├── SS/                         screenshot untuk README
├── DebloatTV-GUI.ps1           GUI utama
├── DebloatTV-GUI.bat           menjalankan GUI tanpa jendela konsol
├── DebloatTV-GUI-debug.bat     menjalankan GUI dengan konsol, untuk melihat pesan error
├── Install-Requirements.ps1    pemasang adb dan Python 3.12
├── Install-Requirements.bat    pembungkus untuk Install-Requirements.ps1
└── README.md
```

File berikut dibuat otomatis saat GUI dipakai dan tidak ikut di repo: `config.json` (IP TV dan pilihan terakhir), `gui-log.txt` (log), dan folder `backup\` (daftar paket TV sebelum debloat, per tanggal dan jam).

## Instalasi

### 1. Ambil repo

Gunakan `git clone`, **jangan** tombol *Download ZIP*. File APK disimpan lewat Git LFS, dan ZIP dari GitHub hanya berisi file penunjuk kecil, bukan APK sebenarnya.

```powershell
git clone https://github.com/GANTI-USERNAME/GANTI-NAMA-REPO.git C:\DebloatTV
cd C:\DebloatTV
```

Lokasi folder bebas, `C:\DebloatTV` hanya contoh. Folder `cleanyourtv\` sudah ikut di repo, jadi tidak perlu mengambilnya terpisah.

### 2. Pasang adb dan Python

Klik dua kali **`Install-Requirements.bat`**. Skrip ini:

- memasang adb (platform-tools terbaru dari dl.google.com) ke `%LOCALAPPDATA%\Android\platform-tools`;
- memasang Python 3.12 dari python.org (tanda tangan installer diperiksa dulu);
- menambahkan keduanya ke `PATH` **akun Anda saja** (tidak perlu hak admin);
- melewati komponen yang sudah terpasang, lalu memverifikasi `adb`, `python`, `pip`, dan `venv`.

Setelah selesai, **tutup semua jendela GUI atau terminal yang sedang terbuka** lalu buka lagi, supaya `PATH` yang baru terbaca.

Jika ingin memaksa pemasangan ulang: `powershell -ExecutionPolicy Bypass -File Install-Requirements.ps1 -ForcePython` atau `-ForceAdb`.

### 3. Aktifkan ADB debugging di TV

1. Buka **Settings → Device Preferences → About**, lalu tekan OK pada **Build** sebanyak 7 kali.
2. Kembali, buka **Developer options**, lalu aktifkan **USB debugging**. Jika ada pilihan *Network debugging* atau *ADB debugging*, aktifkan juga.
3. Catat alamat IP TV di **Settings → Network & Internet** (pada jaringan yang terhubung) atau **About → Status**. Biarkan TV tetap menyala.

### 4. Taruh APK

- APK launcher di folder **`Launcher\`**
- APK aplikasi lain di folder **`App\`**

### 5. Jalankan

Klik dua kali **`DebloatTV-GUI.bat`**. Jika jendela tidak muncul atau muncul error, jalankan `DebloatTV-GUI-debug.bat` untuk melihat pesannya.

## Cara pakai

### Debloat

1. Masukkan IP TV (misalnya `192.168.1.50`; port bawaan 5555) lalu klik **Hubungkan**.
2. Di TV, setujui *Allow USB debugging?* dan centang **Always allow**. Model TV akan terbaca di bagian atas jendela.
3. Pilih **list debloat**. Jika ada yang cocok dengan model TV, list dipilih otomatis (ditandai *Cocok*). Klik **Lihat isi** untuk memeriksa paket apa saja yang akan dinonaktifkan.
4. Pilih **launcher** dan centang aplikasi yang ingin dipasang.
5. Klik **Mulai debloat**, periksa ringkasannya, lalu **Setuju, mulai**.
6. Alurnya:
   - **Backup**: daftar paket TV disimpan di `backup\<tanggal-jam>\`.
   - **[1/3] Install**: launcher dipasang lebih dulu, lalu aplikasi yang dicentang. Jika launcher gagal terpasang, debloat dibatalkan supaya TV tidak kehilangan launcher.
   - **[2/3] Jadikan launcher default**: di TV, tekan tombol **HOME** di remote, pilih launcher, lalu pilih **Always / Selalu**. Jika pilihan tidak muncul, buka launcher dari Settings → Apps lalu tekan HOME lagi. Konfirmasi di GUI jika Home sudah mengarah ke launcher.
   - **[3/3] Debloat**: jendela konsol CleanYourTV terbuka. TV akan meminta persetujuan *Allow USB debugging?* sekali lagi untuk tool Python (centang **Always allow**). Tekan Enter di akhir untuk menutup jendela itu.
7. Jika diminta, reboot TV.

### Restore

1. Pilih list debloat yang **sama** dengan yang dipakai saat debloat.
2. Klik **Restore**. Proses berjalan di jendela konsol terpisah dan TV akan meminta persetujuan debugging lagi.
3. Reboot TV setelah selesai.

### Install APK

Centang APK yang ingin dipasang (launcher dan aplikasi ditampilkan dengan label `[Launcher]` atau `[App]`), lalu klik **Install terpilih**. APK dipasang dengan `adb install -r -g`, yaitu menimpa versi lama dan memberikan izin yang diminta aplikasi. Klik **Muat ulang** setelah menaruh file APK baru secara manual di folder.

### Uninstall

Klik **Muat daftar** untuk membaca aplikasi dari TV, centang yang ingin dihapus, lalu **Uninstall terpilih**. Opsi *Tampilkan app sistem* menampilkan paket sistem juga; paket sistem hanya dicopot untuk user 0 dan berisiko, jadi centang dengan hati-hati. Launcher yang sedang aktif dikunci dan tidak bisa dipilih.

## Daftar launcher dan aplikasi

Ukuran adalah ukuran file saat ini dan bisa berbeda untuk versi lain.

### Launcher (folder `Launcher\`)

Launcher adalah aplikasi layar utama (Home) pengganti tampilan bawaan TV yang penuh iklan dan rekomendasi. Launcher dipasang lebih dulu saat debloat dan dijadikan Home, sehingga TV tetap punya layar utama setelah launcher bawaan dinonaktifkan.

| Launcher | Ukuran | Deskripsi |
| --- | ---: | --- |
| **ArsyanTV** | 3,3 MB | Launcher pengganti home screen bawaan TV. |
| **GlassTV** | 2,1 MB | Launcher pengganti home screen bawaan TV. |
| **tvOS** | 7,0 MB | Launcher pengganti home screen bawaan TV. |

### Aplikasi (folder `App\`)

| Aplikasi | Ukuran | Deskripsi |
| --- | ---: | --- |
| **SmartTube** | 33,9 MB | Klien YouTube gratis dan open-source untuk Android TV: tanpa iklan, antarmuka dirancang untuk layar TV dan remote, mendukung login akun YouTube. [Situs resmi](https://smartyoutubetv.github.io/) |
| **Nuvio TV** (`app-full-universal-release.apk`) | 132,1 MB | Pemutar media open-source (GPLv3) untuk Android TV, dibangun dengan Kotlin dan Jetpack Compose, yang memakai ekosistem addon Stremio. Aplikasinya sendiri tidak berisi konten; sumber tayangan ditentukan oleh addon yang Anda pasang. [Repo resmi](https://github.com/NuvioMedia/NuvioTV) |
| **Idlix** | 4,0 MB | Aplikasi streaming film dan serial pihak ketiga. |
| **MovieBox** | 39,7 MB | Aplikasi streaming film dan serial pihak ketiga. |
| **DopamineTV** | 8,6 MB | _(deskripsi belum diisi)_ |

<!-- PERIKSA: pastikan app-full-universal-release.apk memang Nuvio TV; ganti nama file menjadi Nuvio.apk agar tampil jelas di GUI. -->

> [!NOTE]
> Semua launcher dan aplikasi di atas adalah karya pihak ketiga dan **tidak berafiliasi** dengan repo ini. Hak cipta dan lisensi tetap milik masing-masing pengembang, dan APK disertakan apa adanya demi kemudahan. Anda bertanggung jawab atas penggunaan aplikasi dan konten yang diaksesnya, sesuai hukum hak cipta dan ketentuan layanan di wilayah Anda. Jika Anda pemilik salah satu APK dan ingin dihapus dari repo ini, silakan buka *issue*.

## Menambah APK sendiri

- **Launcher**: taruh file `.apk` di `Launcher\`, lalu klik **Muat ulang** di tab Install APK. Nama file (tanpa `.apk`) akan muncul di pilihan **Launcher** pada tab Debloat.
- **Aplikasi**: taruh file `.apk` di `App\`, atau klik **Tambah APK**, atau seret file `.apk` ke jendela GUI. File dari lokasi lain disalin otomatis ke `App\`.
- Nama file dipakai sebagai nama yang tampil di GUI, jadi ganti nama file yang terlalu teknis (misalnya `app-full-universal-release.apk` menjadi `Nuvio.apk`).

## Restore

- **Debloat hanya menonaktifkan paket** dengan `pm disable-user`. Tidak ada yang dihapus, jadi semuanya bisa diaktifkan kembali. Penghapusan baru terjadi jika Anda memakai tab **Uninstall**.
- Sebelum menonaktifkan apa pun, CleanYourTV mencatat kondisi TV di laptop ini. Restore memakai catatan itu, jadi **jalankan Restore dari laptop yang sama** dan dengan list yang sama.
- Tanpa laptop: **Settings → Apps** di TV juga bisa mengaktifkan kembali paket yang dinonaktifkan.
- Launcher yang sudah dipasang tetap terpasang setelah restore. Hapus lewat tab Uninstall atau Settings → Apps jika tidak dibutuhkan.
- Setelah update firmware TV, paket yang dinonaktifkan biasanya kembali aktif dan Home kembali ke launcher bawaan. Ulangi debloat dengan list yang sama.

## Pemecahan masalah

| Masalah | Solusi |
| --- | --- |
| **"adb tidak ditemukan di PATH"** | Jalankan `Install-Requirements.bat`, lalu tutup dan buka lagi GUI. Cek dengan `adb version` di terminal baru. |
| **"Python 3 tidak ditemukan"** | Jalankan `Install-Requirements.bat`. Jika masih gagal, pastikan `py -3 --version` berjalan di terminal baru. `python.exe` dari Microsoft Store (alias kosong) tidak dihitung. |
| **Gagal terhubung ke TV** | Pastikan laptop dan TV di Wi-Fi yang sama, ADB debugging aktif, TV menyala, dan prompt *Allow USB debugging?* disetujui. Format IP: `192.168.1.50` atau `192.168.1.50:5555`. |
| **Daftar launcher kosong** | Taruh minimal satu `.apk` di `Launcher\` lalu klik **Muat ulang** di tab Install APK. |
| **File APK hanya beberapa KB / gagal dipasang** | Repo diambil lewat *Download ZIP*. Ambil ulang dengan `git clone` (Git LFS aktif), atau jalankan `git lfs pull` di folder repo. |
| **Home tidak berpindah ke launcher** | Tekan HOME di remote lalu pilih launcher dan **Always**. Jika tidak muncul, buka launcher dari Settings → Apps, lalu tekan HOME lagi. |
| **"Repo cleanyourtv tidak ditemukan"** | Pastikan folder `cleanyourtv\` ada di sebelah `DebloatTV-GUI.ps1` dan berisi `tools\disable.ps1`. |
| **Install APK gagal** | Pesan error dari adb muncul di log pada jendela dan tersimpan di `gui-log.txt`. Penyebab umum: ruang penyimpanan TV penuh atau APK tidak cocok dengan arsitektur TV. |
| **GUI tidak muncul** | Jalankan `DebloatTV-GUI-debug.bat` dan baca pesan di jendela konsol. |

Masalah khusus model TV tertentu: lihat [Troubleshooting CleanYourTV](https://github.com/gathin23/cleanyourtv/blob/main/docs/TROUBLESHOOTING.md).

## Catatan keamanan

- ADB lewat jaringan tidak terenkripsi (port 5555) dan pada sebagian firmware perangkat lain di jaringan yang sama bisa mendapat akses shell. Setelah selesai, matikan **USB debugging**, **Network/ADB debugging**, dan **Wireless debugging** di Developer options TV, lalu cabut otorisasi USB debugging.
- `config.json` menyimpan alamat IP TV dan `backup\` menyimpan daftar paket TV Anda. Keduanya sengaja diabaikan oleh `.gitignore` agar tidak terunggah ke repo.
- Unduh APK hanya dari sumber yang Anda percaya dan periksa kembali sebelum dipasang.

## Kredit dan lisensi

- Mesin debloat dan restore: **[CleanYourTV](https://github.com/gathin23/cleanyourtv)** oleh Gathin23 dan kontributornya, lisensi **MIT**. Folder `cleanyourtv\` adalah salinan dari repo tersebut beserta file `LICENSE`-nya. Untuk versi dan list TV terbaru, lihat repo aslinya atau [cleanyour.tv](https://cleanyour.tv).
- SmartTube, Nuvio TV, dan aplikasi atau launcher lain di folder `App\` dan `Launcher\` adalah milik masing-masing pengembang (lihat catatan di bagian [Daftar launcher dan aplikasi](#daftar-launcher-dan-aplikasi)).
- GUI dan skrip pemasang (`DebloatTV-GUI.ps1`, `Install-Requirements.ps1`, file `.bat`): _(isi lisensi repo ini, misalnya MIT, lalu tambahkan file `LICENSE`)_.
