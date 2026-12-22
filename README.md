# Arke XP Luna Cloud Builder

Automated GitHub Actions build pipeline for applying `patches/XP-Luna.patch` onto upstream [Koimsurai/Arke](https://github.com/Koimsurai/Arke) and publishing Windows x64 `arke.exe` releases.

- **No local Rust or Visual Studio MSVC required** on Windows.
- **Daily automatic check** at 04:00 UTC (12:00 HKT) for new upstream releases, plus manual `workflow_dispatch`.
- **Lightweight Windows sync script** (`scripts/Sync-Arke-Luna.ps1`) checks the latest GitHub Release, verifies SHA-256, and replaces `%LOCALAPPDATA%\Programs\Arke\arke.exe` in place without leaving old backups or build artifacts.

## Local Windows Sync Setup

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Luna-SyncTask.ps1
```

## Manual Sync

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Sync-Arke-Luna.ps1
```

## License

GNU AGPL version 3 only, inherited from upstream Arke. See `LICENSE` and `NOTICE`.
