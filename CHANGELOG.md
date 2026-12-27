# VueOn Windows Player changelog

## 1.0.1 (27 December 2026)

- Correct technician documentation to use `Get-Status.ps1 -Json` and the actual 22-field health contract.
- Add an independent, read-only local monitor compatible with v1.0.0 and v1.0.1; no external monitoring platform required.
- Classify explicit configuration problems, unknown evidence and maintenance separately. Positive viewer process evidence does not verify pairing or playback.
- Add Windows regression coverage for the collector, documentation, exit codes and standalone monitor.
- Preserve the original v1.0.0 health collector, maintenance scripts, installer behaviour and runtime; only the installer version is incremented.

## 1.0.0 (22 December 2026)

First versioned full release of the Windows 11 player.

- Guided installation with separate local administrator and standard signage accounts.
- Optional Windows automatic login through Microsoft's signed Sysinternals Autologon.
- Persistent Microsoft Edge pairing profile, watchdog and no-sleep AC settings.
- Original VueOn wallpaper and staged lock-screen/account artwork.
- Scoped screensaver protection preventing the observed five-minute player lock.
- Per-file access-permission repair and safer upgrade behaviour.
- New read-only health diagnostics, deployment checks, and versioned release ZIP with SHA-256 checksum.

### Operating limitations

Not a locked-down kiosk or code-signed MSI. Windows 11 Home/Pro lock-screen image needs manual configuration. Manufacturer-specific recovery after AC-power loss requires separate BIOS support. Windows Update and Defender are retained. Physical hardware reboot, overnight and power-loss acceptance tests are required before a customer screen is considered commissioned.

## Development preview history

- 0.1.8: repaired player-only screensaver lock.
- 0.1.7: added recurring desktop wallpaper verification.
- 0.1.6: integrated optional Microsoft Autologon setup.
- 0.1.5: handled missing Winlogon registry fields on new installations.
- 0.1.3–0.1.4: recovered Windows file ACLs and separated initial authentication.
