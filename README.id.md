# Media Converter

Antrean konversi kecil untuk jaringan rumah: unggah video, audio atau gambar
dari HP, pilih preset (kompres video, ekstrak MP3, kompres gambar), dan ffmpeg
bekerja di PC. Job jalan satu per satu, ada log dan file hasil bisa diunduh.

![Platform: Windows](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)
![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)
![ffmpeg](https://img.shields.io/badge/ffmpeg-required-important)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

English: [README.md](README.md)

## Fitur

- Unggah dari HP (PUT, langsung ke disk - memori tidak membengkak).
- Preset dari `config/converter.json`: kompres video (H.264), ekstrak audio
  (MP3), kompres gambar (JPEG) - gampang ditambah sendiri.
- Antrean dengan satu job berjalan, status dan log per job.
- Unduh file hasil dari daftar output.
- Web UI nyaman dipakai dari HP.

## Kebutuhan

- PowerShell 5.1+ (sudah ada di Windows 10/11)
- [ffmpeg](https://ffmpeg.org) di `PATH`, atau isi path lengkapnya di `config/converter.json`

## Pemakaian

```powershell
.\Start-Converter.ps1              # port dari config (8766) + buka browser
.\Start-Converter.ps1 -Port 9000   # port lain
.\Start-Converter.ps1 -NoBrowser   # server saja (tes / CI)
```

Buka `http://IP-PC:8766/` dari HP.

## Konfigurasi - `config/converter.json`

```json
{
  "port": 8766,
  "outDir": "output",
  "ffmpeg": "ffmpeg",
  "presets": {
    "audio-extract": { "label": "Ekstrak audio (MP3)", "ext": "mp3", "args": ["-vn", "-c:a", "libmp3lame", "-q:a", "4"] }
  }
}
```

Tambah preset dengan menambah key berisi `label`, `ext` dan `args` ffmpeg
(input `-i` dan path output ditambahkan otomatis).

## API

| Endpoint | Method | Body / query | Kegunaan |
| --- | --- | --- | --- |
| `/api/info` | GET | - | IP, port, hostname, ffmpeg |
| `/api/presets` | GET | - | Preset yang tersedia |
| `/api/upload?name=<file>` | PUT/POST | binary | Simpan upload |
| `/api/jobs` | POST | `{"file":"x.mp4","preset":"audio-extract"}` | Masukkan job |
| `/api/jobs` | GET | - | Antrean + status (sekalian menjalankan job berikutnya) |
| `/api/jobs?id=<id>` | DELETE | - | Hapus job |
| `/api/log?id=<id>` | GET | - | Log job |
| `/api/outputs` | GET | - | File hasil |
| `/output/<name>` | GET | - | Unduh file hasil |

## Data

`data/` (upload, antrean, status job, log) dan `output/` adalah folder runtime -
di-ignore git.

## Tes

```powershell
powershell -ExecutionPolicy Bypass -File .\Test-Converter.ps1
```

10 pemeriksaan: preset, upload, preset asing, file hantu, tambah/daftar antrean,
log, hapus, outputs, halaman statis - di folder sementara yang terisolasi. Tidak
perlu menjalankan ffmpeg sungguhan.

## Lisensi

[MIT](LICENSE) © Reffki Andrea Pratama
