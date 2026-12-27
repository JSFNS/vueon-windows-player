# VueOn Windows Player - deployment and acceptance (v1.0.1)

## Preconditions

- [ ] Spare Windows 11 Home or Pro PC, activated and updated
- [ ] Microsoft Defender and Windows Update enabled
- [ ] Working internet; Edge loads https://portal.vueon.app/pair/
- [ ] Known original maintenance administrator password, kept securely
- [ ] Keyboard, mouse, display and physical security
- [ ] Two unique strong account passwords for each device

## Installer steps

1. Download the latest versioned release ZIP, extract it, and run **Install-VueOn.cmd as administrator**.
2. Installer creates local VueOnAdmin (administrator) and VueOnPlayer (standard user) if absent. Existing accounts and pairing are preserved.
3. It stages desktop, lock/login-screen and account-picture images from `Branding/`, then configures Edge, watchdog and no-sleep settings.
4. If you choose Y for automatic login, Windows verifies the VueOnPlayer password using LogonUser. The Microsoft-signed Autologon utility opens. Enter VueOnPlayer, domain = PC name and the same verified password; click Enable.
5. Installer checks Winlogon username/domain/flag afterwards. It **cannot verify the password retyped inside Microsoft's GUI**, so reboot remains essential.
6. If auto login is skipped, sign in manually with `.\VueOnPlayer`.
7. Pair and assign content via VueOn. Test another reboot.

## Original VueOn artwork

| Path under C:\ProgramData\VueOnPlayer\Branding | Effect |
|---|---|
| VueOn-Wallpaper.png | Auto-applied desktop background on first VueOnPlayer login |
| VueOn-LockScreen.png | Enterprise/Education local lock screen policy if no conflicting policy. Home/Pro: choose in Settings manually or use supported Intune/CSP |
| VueOn-Account.png | Account picture: select in Settings > Accounts > Your info |

Never use an unsupported Pro local Group Policy registry hack to force the lock/login image.

## Acceptance tests

| Test | Pass criteria |
|---|---|
| Account | VueOnPlayer exists and is a standard user |
| Autologon | Cold boot logs into VueOnPlayer without human input (if selected) |
| Manual recovery | Separate administrator password works |
| Branding | Desktop displays VueOn; lock/login artwork staged and visually checked |
| Browser | Edge opens VueOn full screen |
| Pairing persistence | Correct assigned content survives restart |
| Watchdog | Alt+F4 causes viewer to relaunch |
| Offline recovery | Reconnect internet without re-pairing |
| Overnight | 24 hours without dialogs or blank screen |
| Security | Defender, updates, account isolation retained |
| Report | `deployment-report.json` accurate and never contains passwords |

Watchdog checks Edge process activity, not the web page's actual rendering.

## BIOS support

Dell requires Dell Command Configure for optional AC-power recovery; HP and Lenovo likewise need supported official tooling. Normal installation does **not** change BIOS or flash firmware. Manufacturer warnings are advisory.

## Troubleshooting / rollback

If automatic login fails, do **not reset Windows**. Use the known administrator account; test manual login using `.\VueOnPlayer` and its actual password, then rerun the installer and choose Y or use the official Microsoft Autologon utility. Device sign-in policies, ActiveSync restrictions or legal notices may prevent automatic login even when Winlogon reports configured.

A fresh Windows install may lack DefaultUserName/AutoAdminLogon registry values; this is not an installation error.

From elevated PowerShell:

~~~powershell
& 'C:\ProgramData\VueOnPlayer\Maintenance\Enter-Maintenance.ps1'
& 'C:\ProgramData\VueOnPlayer\Maintenance\Exit-Maintenance.ps1'
& 'C:\ProgramData\VueOnPlayer\Maintenance\Get-Status.ps1'
& 'C:\ProgramData\VueOnPlayer\Maintenance\Uninstall-VueOn.ps1'
~~~

Uninstall disables the VueOn startup task and VueOn-owned automatic login where possible. It preserves Windows local accounts, branding assets, browser pairing and logs.

## Operating limitations and commissioning gate

The Windows Player is a full version but not a Windows Assigned Access kiosk. Scripts are unsigned; there is no MSI signing certificate. No app-level web-render heartbeat yet, so the watchdog checks process presence rather than actual pixels. Each device must pass cold boot, automatic sign-in, five-minute lock recovery, branding, paired playback, overnight run, Windows Update restart, and actual hardware power recovery before being considered commissioned.


## Windows 11 branding repair on an existing player

Do not reset Windows or change the existing working Autologon configuration. Download/extract a fresh v1.0.0 source ZIP and, **while signed in as VueOnPlayer**, double-click **Repair-VueOn-Branding.cmd** (no administrator elevation). This applies and verifies the per-user wallpaper using the Windows desktop API and copies the lock-screen/account images to the user Pictures folder.

On Windows 11 Pro/Home, the lock-screen image is staged but requires a user selection under **Settings → Personalization → Lock screen**. Enable its sign-in-screen display toggle where available. Managed Pro requires its own Intune/Personalization CSP policy.

The running viewer's 30-second branding check needs the v1.0.0 runtime. An existing v0.1.6 installation can still be fixed immediately using the standalone repair command without reinstalling.


## Five-minute secure screensaver diagnosis and repair (21 December 2026)

Evidence: automatic VueOnPlayer logon succeeded (Security 4624 at 08:20:36); Windows locked the workstation (4800 at 08:26:10). SYSTEM read the VueOnPlayer registry hive: `ScreenSaveActive=1`, `ScreenSaverIsSecure=1`, `ScreenSaveTimeOut=300`, with no machine inactivity limit reported. User then changed all three values to **0**, verified successfully. This is a strong screensaver-lock diagnosis, distinct from the earlier unexplained Event 41/6008 power disruption.

The v1.0.0 player runs `Set-VueOnPlayerScreenSaverOff` at logon and checks every 60 seconds. It only changes the dedicated player's HKCU values; it does not override organization-managed screen saver policy or weaken administrator accounts. The SYSTEM repair `Maintenance\Repair-PlayerScreenSaver.ps1` targets only `HKEY_USERS\<VueOnPlayer SID>\Control Panel\Desktop` if the user hive is loaded. After repair sign out/in, confirm no Security 4800 after 15 minutes of idle.

Machine-wide inactivity and unexpected shutdowns are independent problems; do not silently disable Windows updates, account security controls or machine policies to work around them.


## Health report (v1.0.0)

The v1.0.0 collector and JSON contract are unchanged in the v1.0.1 package.

Run from 64-bit Windows PowerShell 5.1 as administrator or SYSTEM:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\VueOnPlayer\Maintenance\Get-Status.ps1" -Json
```

Without `-Json`, the installed script formats a human-readable list. JSON mode emits the following fields; it does not return a health verdict.

| JSON field | Meaning / limitations |
|---|---|
| `Computer` | Local computer name |
| `Installed` | Deployment report file exists, not proof of a working installation |
| `InstalledVersion` | Version from deployment report; blank or `Unreadable` if unavailable |
| `PlayerAccountPresent` | Local VueOnPlayer account was observed |
| `PlayerAccountEnabled` | Observed account is enabled; false also when no account was observed |
| `AutoLoginEnabled` | Winlogon AutoAdminLogon equals 1; optional |
| `AutoLoginUser` | Configured Winlogon username, possibly blank |
| `AutoLoginDomain` | Configured Winlogon domain, possibly blank |
| `StartupTaskPresent` | VueOnPlayer-Start scheduled task was observed |
| `StartupTaskState` | Task state string, or `Missing` when not observed |
| `MaintenanceMode` | Presence of maintenance.flag; the watchdog intentionally suppresses viewer relaunch |
| `PlayerProfileLoaded` | Player registry hive observed loaded |
| `ScreenSaverActive` | Player registry string 0 or 1, blank or `Not checked (player profile unavailable)` |
| `SecureScreenSaver` | Player registry string 0 or 1, blank or `Unknown` |
| `ScreenSaverTimeoutSeconds` | Player registry string in seconds, blank or `Unknown` |
| `MachineInactivityLimitSeconds` | Machine policy registry string in seconds, blank if absent or unreadable |
| `ViewerProcessCount` | Number of observed msedge.exe command lines containing both EdgeProfile and --app=; not a rendering or session check |
| `EdgePairingProfileExists` | Edge profile directory observed; not proof of pairing |
| `WatchdogLogExists` | Watchdog log file observed; no freshness or liveness guarantee |
| `LastBoot` | OS last boot time |
| `LastUnexpectedShutdownEvent` | Most recent observed System event 41/6008 in past 14 days, or null |
| `PairingAndContent` | Explicit reminder to verify visually |

The v1.0.0 collector suppresses some lookup errors. A false presence flag, zero viewer count, a blank/unknown string or null event may mean no evidence **or** an unavailable reading. Do not infer that the player is down, that a missing policy is disabled or that no unexpected shutdown occurred. A positive process count does not establish correct playback, pairing, page rendering or watchdog liveness. Even configured autologon does not verify credentials or a successful login.

### Standalone local monitor (v1.0.0 and v1.0.1)

Run the trusted `Tools/Test-PlayerHealth.ps1` from the extracted v1.0.1 release package or source folder (it does not need installation or any monitoring platform). It calls the existing installed collector with `-Json` and uses its actual fields. No reinstall is needed. From the extracted folder:

```powershell
powershell.exe -NoProfile -File ".\Tools\Test-PlayerHealth.ps1" -Json
```

Omit `-Json` for a concise text summary; add `-ExpectAutoLogin` only on devices explicitly configured to require unattended Windows login. If local execution policy requires it, follow your approved script-execution policy. Run elevated in 64-bit Windows PowerShell 5.1. A trusted alternative collector path can be specified with `-StatusScriptPath`.

| Status | Exit | Interpretation |
|---|---:|---|
| IndicatorsOK | 0 | Required local indicators observed; playback still unverified |
| Maintenance | 0 | Maintenance flag observed; suppress health alerts without changing the flag |
| Attention | 1 | Explicit configuration issue observed (e.g. disabled account/task, enabled player screensaver) |
| Unknown | 2 | Missing, ambiguous, invalid or unavailable required evidence; investigate, not a playback failure |

JSON contains `Status`, `ExitCode`, `PlaybackVerified` (always false), `Failures`, `Unknowns`, `Advisories` and `Readings` (the collector's fields). A confirmed configuration issue takes precedence over unknowns; maintenance takes precedence over both. If the collector fails or maintenance state is unavailable, the monitor returns Unknown, not a failure or positive health claim. Optional machine policy and historical shutdown readings are advisory. A task Ready state is not watchdog liveness.

The monitor never changes maintenance, accounts, credentials, profiles, registry, tasks, processes or power settings, and does not contact a monitoring service. Run it only on intended VueOn players. Verify pairing and visible content separately at the display and in VueOn.

### Release package and upgrades

Install from the versioned asset in [GitHub Releases](https://github.com/JSFNS/vueon-windows-player/releases/latest). Verify the supplied `SHA256SUMS.txt` if required by your policy. Existing v1.0.0 release assets remain unchanged. If upgrading, retain the VueOnPlayer Edge profile and accounts and decline autologon reconfiguration when already successful. Device-specific BIOS power restore settings and Windows 11 Home/Pro lock picture are not applied automatically.
