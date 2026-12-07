# Changelog

All notable changes to Media Converter are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project uses [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-07

### Added

- Web UI to upload files from any LAN device, pick a preset and follow the queue.
- Preset-based conversion via ffmpeg: video compress (H.264 MP4), audio extract (MP3), image compress (JPEG).
- Sequential on-disk queue with per-job status (`queued`, `running`, `done`, `error`) and logs.
- Background worker (`worker.ps1`) that survives page reloads and server restarts.
- Downloadable results from `output/`.
- HTTP API: `/api/info`, `/api/presets`, `/api/upload`, `/api/jobs`, `/api/log`, `/api/outputs`, `/output/<name>`.
- Configurable port, output directory and ffmpeg path in `config/converter.json`.
- `Test-Converter.ps1` smoke test that runs without ffmpeg, plus GitHub Actions CI workflow.
- English and Indonesian documentation.
