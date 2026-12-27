# VueOn Windows Player v1.0.1

Health-check documentation and independent monitoring patch for the full Windows 11 player. The original v1.0.0 release and assets are preserved.

## Changes

- Correct the technician command to use the supported `-Json` switch and document all 22 actual collector fields.
- Include `Tools/Test-PlayerHealth.ps1`, a standalone, read-only monitor compatible with existing v1.0.0 and v1.0.1 installations, without a monitoring-platform dependency.
- Report IndicatorsOK, Maintenance, Attention or Unknown with distinct exit codes; unknown readings are not confirmed failures. Maintenance suppresses health alerts without changing the flag.
- Explicitly separate process/profile/log evidence from confirmed pairing, watchdog liveness and visible content.
- Add Windows PowerShell regression coverage for the real collector, field contract, documentation, monitor output and exit codes.

No changes to the viewer runtime, maintenance scripts, collector JSON schema, pairing, account handling or installer behaviour beyond version metadata. The standalone monitor can be run against an existing v1.0.0 installation without reinstalling.

## Download and use

Download `VueOn-Windows-Player-v1.0.1.zip` and `SHA256SUMS.txt` under **Assets**. Verify the ZIP hash according to your deployment policy.

From the extracted folder, use an elevated 64-bit Windows PowerShell 5.1 session:

```powershell
powershell.exe -NoProfile -File ".\Tools\Test-PlayerHealth.ps1" -Json
```

Add `-ExpectAutoLogin` only for devices explicitly configured for unattended automatic login. Follow your approved execution policy. See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for the complete field contract and exit-code meanings.

For fresh installations or upgrades, follow [START-HERE.md](START-HERE.md). Preserve working autologon settings and pairing when upgrading; no upgrade is required solely for the monitor.

## Deployment considerations

The package remains unsigned PowerShell, not a signed MSI or hardened kiosk. Physical-security, Windows update/Defender, commissioning and hardware-recovery requirements are unchanged. Automated Windows validation does not prove correct playback on a physical display. The standalone monitor has not yet been validated on a commissioned physical Windows 11 player; complete the on-device acceptance checks before relying on it for customer deployments.
