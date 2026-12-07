# Media Converter

Konversi media dari HP/PC lewat browser: unggah file, pilih preset, PC yang memproses
dengan ffmpeg. Antrean berjalan di latar belakang, hasilnya bisa diunduh.

## Preset bawaan (`config/converter.json`)

| Preset | Hasil |
| --- | --- |
| `video-compress` | MP4 H.264 (CRF 28) |
| `audio-extract` | MP3 dari video/audio apa pun |
| `image-compress` | JPEG maks 1600px |

Bisa ditambah/diubah sendiri: `{ "label": ..., "ext": ..., "args": ["-vcodec", ...] }`.
Command menjadi: `ffmpeg -y -i <input> <args...> <output>`.

## Jalankan

```powershell
.\Start-Converter.bat
```

Butuh **ffmpeg** terpasang (`winget install Gyan.FFmpeg`).
Buka `http://localhost:8766/` atau `http://IP-PC:8766/` dari HP.

## API

| Endpoint | Method | Keterangan |
| --- | --- | --- |
| `/api/presets` | GET | daftar preset |
| `/api/upload?name=` | PUT | unggah file (body biner) |
| `/api/jobs` | GET/POST/DELETE | lihat / `{file, preset}` / hapus `?id=` |
| `/api/log?id=` | GET | log ffmpeg per job |
| `/api/outputs` | GET | daftar hasil |
| `/output/<nama>` | GET | unduh hasil |

## Sudah diuji

- WAV → MP3 (13.718 B) dan PNG → JPG lewat antrean; hasil terunduh identik dengan yang tersimpan.
- Bug ditemukan & diperbaiki: field `command` terbuang saat menyimpan antrean sehingga
  worker tidak pernah berjalan; dan antrean macet setelah job pertama karena tidak ada
  pemicu berikutnya - sekarang job berikutnya dijalankan otomatis saat status dibaca.
  Perbaikan kedua juga diterapkan ke `media-downloader`.
