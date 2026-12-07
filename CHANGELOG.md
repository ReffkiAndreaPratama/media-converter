# Changelog

All notable changes to Media Converter are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project uses [Semantic Versioning](https://semver.org/).

## 1.0.0 - 2026-12-06

First public release.

### Added

- Upload endpoint (PUT/POST) that streams the body straight to disk.
- Conversion queue with presets (video H.264, MP3 extract, JPEG compress),
  one running job at a time, per-job status and log.
- Outputs list and download of finished files.
- Configurable port, output folder, ffmpeg path and presets (`config/converter.json`).
- Phone-friendly web UI.
- Self test (10 checks, no real ffmpeg run needed) and GitHub Actions CI.
