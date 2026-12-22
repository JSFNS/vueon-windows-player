# VueOn Windows Player v1.0.0

The first full, versioned public release of VueOn's Windows 11 digital signage player.

## Included

- Guided installation for Windows 11 Home/Pro (64-bit) using `Install-VueOn.cmd`.
- Dedicated `VueOnPlayer` standard Windows account and separate `VueOnAdmin` maintenance administrator.
- Optional automatic Windows sign-in with password verification and Microsoft-signed Sysinternals Autologon.
- Branded desktop wallpaper, with original VueOn images for optional lock-screen and account artwork.
- Microsoft Edge full-screen viewer with a persistent pairing profile and five-second relaunch watchdog.
- Dedicated-player screen saver protection, preventing the documented five-minute secure screensaver lock without changing other accounts.
- Safe upgrades that preserve account credentials, pairing and existing auto-login settings when skipped.
- Read-only, RMM-friendly device health report, installer diagnostics and non-destructive repair tools.
- Public, versioned ZIP archive with SHA-256 checksum and automated Windows validation.

## Installation

1. Download `VueOn-Windows-Player-v1.0.0.zip` under **Assets** in this release.
2. Download `SHA256SUMS.txt` and verify the ZIP hash if your deployment policy requires it.
3. Extract the ZIP and run `Install-VueOn.cmd` using **Run as administrator**.
4. Follow the prompts for unique device passwords and optional automatic sign-in.
5. Restart, pair in the VueOn portal, and verify unattended playback.

Read [START-HERE.md](START-HERE.md) for the full installer/upgrade instructions.

## Deployment considerations

The ZIP contains **unsigned PowerShell scripts**, not a code-signed MSI/EXE. Microsoft's separately downloaded Autologon utility is verified against its Authenticode signature. Download only from this official public repository.

This is a **standard-user signage player**, not a hardened public-access Windows kiosk. Physical security and device management remain the customer's responsibility.

Windows 11 Home/Pro need a one-time Windows Settings selection for a custom lock/sign-in background; the installer stages the VueOn image. Manufacturer-specific power-on-after-AC-outage configuration isn't automatic.

Automated Windows source, credential, permissions and image checks passed in the release workflow. Each device still requires on-hardware acceptance: cold boot, automatic login, playlist pairing, watch-dog recovery, overnight running and power recovery. The previously observed unexpected shutdown (Windows Event 41/6008) was not attributable to VueOn and remains a hardware/site investigation.

Full deployment checks: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).
