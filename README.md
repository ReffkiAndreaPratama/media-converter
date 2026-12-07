# Media Converter

A small conversion queue for your home network: upload a video, audio or image
from your phone, pick a preset (compress video, extract MP3, compress image),
and ffmpeg does the work on your PC. Jobs run one at a time, with a log and the
finished files available for download.

![Platform: Windows](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)
![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)
![ffmpeg](https://img.shields.io/badge/ffmpeg-required-important)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

Bahasa Indonesia: [README.id.md](README.id.md)

## Features

- Upload from the phone (PUT, streamed to disk - no memory blow-up).
- Presets from `config/converter.json`: video compress (H.264), audio extract
  (MP3), image compress (JPEG) - easy to add your own.
- Queue with one running job at a time, per-job status and log.
- Download the converted files from the outputs list.
- Phone-friendly web UI.

## Requirements

- PowerShell 5.1+ (built into Windows 10/11)
- [ffmpeg](https://ffmpeg.org) on `PATH`, or set the full path in `config/converter.json`

## Usage

```powershell
.\Start-Converter.ps1              # port from config (8766) + open the browser
.\Start-Converter.ps1 -Port 9000   # custom port
.\Start-Converter.ps1 -NoBrowser   # server only (tests / CI)
```

Open `http://<PC-IP>:8766/` from your phone.

## Configuration - `config/converter.json`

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

Add a preset by adding a key with `label`, `ext` and the ffmpeg `args` (the input
`-i` and the output path are added automatically).

## API

| Endpoint | Method | Body / query | Purpose |
| --- | --- | --- | --- |
| `/api/info` | GET | - | IP, port, hostname, ffmpeg |
| `/api/presets` | GET | - | Available presets |
| `/api/upload?name=<file>` | PUT/POST | binary | Store an upload |
| `/api/jobs` | POST | `{"file":"x.mp4","preset":"audio-extract"}` | Queue a job |
| `/api/jobs` | GET | - | Queue + status (also starts the next job) |
| `/api/jobs?id=<id>` | DELETE | - | Remove a job |
| `/api/log?id=<id>` | GET | - | Job log |
| `/api/outputs` | GET | - | Finished files |
| `/output/<name>` | GET | - | Download a finished file |

## Data

`data/` (uploads, queue, job status, logs) and `output/` are runtime folders -
they are git-ignored.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File .\Test-Converter.ps1
```

10 checks: presets, upload, invalid preset, unknown file, queue add/list, log,
delete, outputs, static page - in an isolated temporary folder. No real ffmpeg
run is needed.

## License

[MIT](LICENSE) © Reffki Andrea Pratama
