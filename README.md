# VueOn Windows Player

**VueOn Windows Player v1.0.1 — full version for Windows 11 Home and Pro.** Each device requires the commissioning checklist before customer use. This is not a hardened Windows kiosk or a signed MSI installer.

Turn a Windows 11 PC into a VueOn signage player. The installer creates a dedicated standard user, installs the Edge viewer/watchdog, stages the **official VueOn artwork**, and **offers automatic Windows sign-in** using Microsoft's signed Sysinternals Autologon tool.

## Get started

1. **[Download the latest full release](https://github.com/JSFNS/vueon-windows-player/releases/latest)** and select the versioned ZIP under Assets. GitHub sign-in is not required.
2. Extract the ZIP, then right-click **Install-VueOn.cmd → Run as administrator**.
3. Create distinct passwords for **VueOnAdmin** and **VueOnPlayer**.
4. When asked, choose **Y** to configure automatic login or **N** to skip. If Y, the installer verifies the Windows password, then opens the *Microsoft Autologon* dialog. Enter VueOnPlayer, this PC's name, and the verified password; click **Enable**.
5. Restart. VueOn should open in Edge full screen at **https://portal.vueon.app/pair/**. Pair and test another reboot.

**[Read the complete step-by-step installation guide](START-HERE.md)**, including Windows Home/Pro sign-in artwork limitations and troubleshooting.

**Repair branding on an existing PC without reinstalling:** download/extract the latest ZIP, sign into **VueOnPlayer**, then double-click **Repair-VueOn-Branding.cmd**. It fixes only the current user's wallpaper and places the lock/account PNGs in Pictures\\VueOn for selection in Settings. Do **not** run this repair as administrator.

## Branding included

The downloadable ZIP includes original VueOn imagery:

- **Branding/VueOn-Wallpaper.png** → desktop wallpaper (automatically applied and verified after the VueOnPlayer desktop loads; retried periodically if Windows changes it).
- **Branding/VueOn-LockScreen.png** → branded Windows lock/sign-in background (automatically configured with a supported Enterprise/Education local policy; choose the image manually under Windows 11 Home/Pro, or deploy through Intune/CSP).
- **Branding/VueOn-Account.png** → original VueOn icon for the player's Windows account photo (select in **Settings → Accounts → Your info**).

Files are copied to **C:\ProgramData\VueOnPlayer\Branding**. Existing custom artwork can be supplied in the package's `Branding/` folder and will be used instead of generated placeholder assets.

## Unattended screensaver protection

The dedicated `VueOnPlayer` Windows session disables its **own** password-protected screensaver when it signs in, then checks its settings periodically. This addresses an observed five-minute session lock after successful automatic login. The change does **not** alter other Windows accounts or machine-wide inactivity/Windows Update/Defender policies.

For an existing machine, use `Maintenance/Repair-PlayerScreenSaver.ps1` from a freshly extracted ZIP in a SYSTEM/elevated PowerShell session while the VueOnPlayer user hive is loaded. Sign out and back in afterwards. Do not reinstall or reset Windows.

## Security and limitations

- User credentials are checked locally using Windows **LogonUser** before autologon can be enabled.
- The optional Microsoft tool is downloaded from the official Sysinternals site and its **Microsoft Authenticode signature is verified** before opening. The installer does **not** pass passwords in command-line arguments, write them into logs, or commit them to GitHub.
- Automatic login is **optional**; a manual sign-in remains available. Microsoft's LSA-protected password is still recoverable by a local administrator.
- Dedicated VueOnPlayer account is **not an administrator**. Keep a separate admin account for maintenance, use a unique password per device, and protect against physical access.
- Windows 11 Home/Pro cannot force a default lock-screen picture through the local **Enterprise/Education** Group Policy mechanism; unmanaged devices must choose the staged picture in Windows Settings. Intune/Personalization CSP is a separate supported option for managed Pro.
- Existing Windows 11 installation, working internet and Edge are prerequisites. BIOS power-on-after-outage changes are *not* performed by default. Windows Defender and Windows Update remain enabled.
- The bundled PowerShell files are unsigned and this is **not a hardened Windows kiosk**. A completed automatic login still requires a real-device reboot test.

**Dell notice:** "Install Dell Command Configure manually" is for optional AC-power recovery and is not a normal-installation failure.

## Stable downloads and health checks

Official downloads live under [GitHub Releases](https://github.com/JSFNS/vueon-windows-player/releases/latest), with a versioned ZIP and SHA-256 checksum. The repository Code → Download ZIP is source-only and is **not** the preferred deployment package.

Run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\VueOnPlayer\Maintenance\Get-Status.ps1" -Json` from a 64-bit Windows PowerShell administrator/SYSTEM session for a read-only health report. This reports the last installer version, automatic login settings, viewer process presence, five-minute lock settings and scheduled task. Pairing and content playback still need a screen/portal check. See [the health contract and standalone monitor](docs/DEPLOYMENT.md#health-report-v100) for field definitions, unknown readings and maintenance handling.

The v1.0.1 package includes the [standalone read-only monitor](Tools/Test-PlayerHealth.ps1), which can also be run against an existing v1.0.0 installation without reinstalling or integrating a monitoring platform.

**Commissioning requirement:** test a cold reboot, verify automatic sign-in, pairing persistence, browser recovery, 15-minute and overnight unattended playback, network recovery and AC-power restoration. The previously observed Event 41/6008 unexpected shutdown remains a separate hardware/site investigation.

## Downloads and support

- **[Download VueOn Windows Player v1.0.1](https://github.com/JSFNS/vueon-windows-player/releases/download/v1.0.1/VueOn-Windows-Player-v1.0.1.zip)**
- **[Release notes and SHA-256 checksum](https://github.com/JSFNS/vueon-windows-player/releases/latest)**
- **[Version history](CHANGELOG.md)**

The package is for dedicated signage devices. It is not code-signed; keep physical access restricted and use your standard endpoint security.

## More documentation

- **[Installation guide](START-HERE.md)**
- **[Deployment checks and recovery](docs/DEPLOYMENT.md)**
- **[Microsoft Autologon documentation](https://learn.microsoft.com/en-us/sysinternals/downloads/autologon)**

The release build checks PowerShell syntax, ACL recovery, original image assets, wallpaper/runtime repair wiring, local password verification, the downloaded Microsoft Autologon signature, and stable release contracts. These tests cannot prove a particular physical PC will boot and pair correctly. Verify on spare hardware before any customer deployment.

## Release and support

- [Latest versioned release](https://github.com/JSFNS/vueon-windows-player/releases/latest)
- [v1.0.1 release notes](RELEASE-NOTES.md)
- [Version history](CHANGELOG.md)
- To upgrade an existing player, extract a fresh release ZIP and rerun `Install-VueOn.cmd` as administrator. Choose **N** for Autologon if the existing configuration is working; this preserves pairing and credentials. Then reboot and verify the live screen.
