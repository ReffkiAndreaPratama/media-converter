# Media Converter

**Server konversi media kecil untuk jaringan rumah - unggah dari HP, konversi di PC.**

Kirim video, audio, atau gambar dari perangkat mana pun di Wi-Fi Anda, pilih preset, lalu PC
mengantrekan dan mengonversinya dengan ffmpeg di latar belakang. Hasilnya tampil di halaman
dan bisa diunduh kembali ke HP. Servernya PowerShell Windows biasa; pekerjaan beratnya
dilakukan `ffmpeg` di proses worker.

![Platform: Windows 10/11](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)
![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)
![ffmpeg](https://img.shields.io/badge/requires-ffmpeg-007808)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

## Fitur

- **Unggah dari perangkat mana pun** - file dialirkan langsung ke disk (`data/uploads`), tanpa batas ukuran dari aplikasi.
- **Job berbasis preset** - tiap preset menentukan ekstensi hasil dan argumen ffmpeg.
- **Antrean berurutan** - satu konversi pada satu waktu; job lain menunggu giliran.
- **Log dan status per job** - `queued`, `running`, `done` atau `error`, lengkap dengan keluaran ffmpeg yang bisa dilihat di UI.
- **Unduh hasil** - file hasil ada di `output/` dan disajikan kembali lewat halaman.
- **Tanpa dependensi web** - UI HTML/CSS/JS dan server HTTP PowerShell di atas `TcpListener`.

Antarmuka web berbahasa Indonesia; kode dan dokumentasi berbahasa Inggris.

## Kebutuhan

- Windows 10 atau 11 dengan Windows PowerShell 5.1 (sudah terpasang).
- [ffmpeg](https://ffmpeg.org/) terpasang dan tersedia di `PATH` (atau isi path absolut di `config/converter.json`).

## Mulai cepat

```powershell
powershell -ExecutionPolicy Bypass -File .\Start-Converter.ps1
```

Browser terbuka di `http://localhost:8766/` dan terminal menampilkan alamat LAN untuk
dibuka dari HP.

### Opsi launcher

| Opsi | Arti |
| --- | --- |
| `-Port 8767` | Pakai port lain (default dari `config/converter.json`, `8766`). |
| `-NoBrowser` | Jangan buka browser saat start. |

## Konfigurasi

`config/converter.json`:

| Kunci | Arti |
| --- | --- |
| `port` | Port HTTP default (`8766`). |
| `outDir` | Tempat hasil ditulis (`output`, relatif ke proyek atau absolut). |
| `ffmpeg` | Eksekutabel ffmpeg (`ffmpeg` = pakai `PATH`, atau path absolut seperti `C:\ffmpeg\bin\ffmpeg.exe`). |
| `presets` | Preset bernama: `label`, `ext` dan `args` ffmpeg. |

Preset bawaan: `video-compress` (MP4 H.264), `audio-extract` (MP3) dan `image-compress` (JPEG).

## Cara kerja

1. Halaman mengunggah file ke `data/uploads`.
2. Job masuk antrean di `data/queue.json`.
3. `worker.ps1` menjalankan perintah ffmpeg di proses PowerShell tersembunyi, menulis log ke
   `data/logs/<id>.log` dan status ke `data/jobs/<id>.json`.
4. File hasil muncul di `output/` dan terdaftar di UI.

Konversi tidak hilang saat halaman dimuat ulang karena antrean tersimpan di disk. Restart
server pun tidak menghapus job yang masih menunggu.

### Folder runtime (tidak pernah di-commit)

| Path | Isi |
| --- | --- |
| `data/uploads/` | File input yang diunggah. |
| `data/queue.json` | Antrean job. |
| `data/jobs/` | File status per job. |
| `data/logs/` | Log ffmpeg per job. |
| `output/` | Hasil konversi. |

Semuanya dibuat saat runtime dan dikecualikan oleh `.gitignore`.

## HTTP API

| Metode | Path | Keterangan |
| --- | --- | --- |
| GET | `/api/info` | IP LAN, port, hostname dan ffmpeg yang dikonfigurasi. |
| GET | `/api/presets` | Preset tersedia (`id`, `label`, `ext`). |
| PUT | `/api/upload?name=file.mp4` | Unggah file (body mentah). Nama duplikat mendapat akhiran `(1)`. |
| POST | `/api/jobs` | Antrekan job: `{ "file": "file.mp4", "preset": "video-compress" }`. |
| GET | `/api/jobs` | Daftar job beserta status (sekaligus memicu penjadwal). |
| DELETE | `/api/jobs?id=<id>` | Hapus job yang sudah selesai. |
| GET | `/api/log?id=<id>` | Baca log sebuah job. |
| GET | `/api/outputs` | Daftar file hasil konversi. |
| GET | `/output/<name>` | Unduh file hasil konversi. |

## Struktur proyek

```
media-converter/
|-- Start-Converter.ps1   # launcher: config, browser, loop server
|-- worker.ps1            # menjalankan satu job dan menulis status + log
|-- config/converter.json # port, folder output, path ffmpeg, preset
|-- server/
|   |-- HttpServer.ps1    # server HTTP minimal di atas TcpListener
|   |-- Queue.ps1        # antrean + status job di disk
|   `-- Routes.ps1       # API + file statis + unduhan hasil
|-- public/               # UI web (HTML/CSS/JS)
|-- Test-Converter.ps1    # smoke test (menjalankan server di port bebas)
`-- .github/workflows/ci.yml
```

## Pengujian

```powershell
powershell -ExecutionPolicy Bypass -File .\Test-Converter.ps1
```

**ffmpeg tidak diperlukan untuk tes.** Smoke test menjalankan server di port bebas, memeriksa
info/preset/UI statis, mengunggah file dummy kecil (termasuk penanganan nama duplikat),
memvalidasi permintaan job yang salah, mengantrekan satu job asli dan menunggu worker mencapai
status terminal (`done` atau `error`), lalu membaca log dan menghapus job. Konversi file dummy
akan gagal bahkan dengan ffmpeg terpasang, jadi tes memverifikasi alur antrean/worker, bukan
codec. Konversi sungguhan membutuhkan ffmpeg.

Skrip yang sama dijalankan di CI pada `windows-latest` - jadi CI juga berjalan tanpa ffmpeg.

## Catatan keamanan

Tidak ada login. Siapa pun di jaringan Anda yang bisa menjangkau port dapat mengunggah file
dan mengantrekan job, jadi jalankan hanya di jaringan yang dipercaya dan jangan pernah
mengeksposnya ke internet.

## Lisensi

[MIT](LICENSE) - Copyright (c) 2026 Reffki Andrea Pratama
