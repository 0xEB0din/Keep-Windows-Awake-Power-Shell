# Keep-Awake

A configurable PowerShell utility that prevents Windows from sleeping, locking, or activating the screensaver. Lightweight, non-intrusive, and dependency-free.

## Why This Exists

Corporate environments enforce aggressive power and lock policies via Group Policy — 5-minute screen locks, VPN disconnects on idle, forced sleep timers. These are reasonable security defaults, but they break legitimate long-running workflows: large file transfers, remote sessions, CI pipeline monitoring, lab environments, extended builds.

This tool addresses that without requiring admin privileges, registry edits, or third-party software installs.

## How It Works

Three interchangeable strategies, selectable at runtime:

| Method | Mechanism | Intrusiveness | When to Use |
|--------|-----------|:---:|-------------|
| **Display** *(default)* | `SetThreadExecutionState` Win32 API — signals the OS that the system and display are in use | None | General use. Same API that media players and presentation apps use |
| **Input** | Paired Scroll Lock key presses via COM `Wscript.Shell` | Low | When Group Policy overrides execution state flags |
| **MouseMove** | `mouse_event` Win32 API — nudges cursor ±1px | Minimal | When keyboard simulation interferes with active input |

The script runs in a loop, re-asserting the keep-awake signal at a configurable interval (default: 60s). Press `Ctrl+C` to stop — execution state flags are cleaned up on exit via a `finally` block.

## Quick Start

```powershell
# Default — Win32 API method, 60-second interval
.\keep-awake.ps1

# Keyboard simulation, every 2 minutes
.\keep-awake.ps1 -Method Input -IntervalSeconds 120

# Mouse movement, suppress status messages
.\keep-awake.ps1 -Method MouseMove -Quiet
```

### Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `-Method` | String | `Display` | Strategy: `Display`, `Input`, or `MouseMove` |
| `-IntervalSeconds` | Int | `60` | Signal interval in seconds (30–600) |
| `-Quiet` | Switch | Off | Suppress periodic status output |

### Requirements

- Windows PowerShell 5.1+ or PowerShell 7+ (Windows only)
- No elevated privileges required
- No external modules or dependencies

## Architecture Decisions

**Why `SetThreadExecutionState` as the default?**
It's the documented, supported Windows API for exactly this purpose. Unlike input simulation, it doesn't interfere with user activity, doesn't fire input event handlers in running applications, and is transparent to the OS power management subsystem. Media players, VLC, Teams, and PowerPoint all use this API during playback and presentations.

**Why keep fallback methods?**
Some enterprise environments deploy Group Policy settings that specifically ignore `SetThreadExecutionState` from non-whitelisted processes. Input simulation bypasses this because Windows treats it as genuine user activity. Multiple strategies mean the tool works across different policy configurations without code changes.

**Why P/Invoke instead of a PowerShell module?**
Zero external dependencies. The `Add-Type` block compiles C# interop code at runtime using the .NET compiler already present on every Windows machine. Deployment is one file — copy it, run it.

**Why Scroll Lock for input simulation?**
Least disruptive key available. It doesn't produce visible characters, rarely triggers application shortcuts, and its toggle state has no practical effect on modern hardware. The paired press-release cycle leaves the toggle state unchanged.

## Security Model

This tool was designed with a few security principles in mind:

- **No elevated privileges** — runs entirely in user-space, no UAC prompts
- **No persistence** — doesn't write to the registry, startup folders, Task Scheduler, or WMI subscriptions. Runs only while the terminal window is open
- **No network activity** — fully offline, no telemetry, no update checks, no outbound connections
- **Transparent operation** — all activity is timestamped and logged to the console; nothing runs hidden
- **Deterministic cleanup** — `finally` block resets `SetThreadExecutionState` even on abnormal termination; COM objects are explicitly released to avoid resource leaks
- **Execution policy compliance** — respects PowerShell's execution policy. If your policy blocks unsigned scripts, the correct fix is to sign the script or adjust the policy deliberately, not to bypass it

### Misuse Considerations

Any keep-awake tool can be used to circumvent security controls. This tool intentionally avoids features that would make misuse easier:

- No silent or hidden mode — always shows a visible console window
- No auto-start capability — requires manual launch each session
- No log suppression — activity is timestamped to stdout by default
- No privilege escalation — cannot override admin-enforced power policies

## Limitations & Tradeoffs

| Area | Detail |
|------|--------|
| **Platform** | Windows only. Uses Win32 APIs and COM objects. macOS and Linux equivalents (`caffeinate`, `systemd-inhibit`) would need separate implementations |
| **Session scope** | `SetThreadExecutionState` is per-thread. If the PowerShell process is killed forcefully (e.g., `taskkill /F`), the flag is orphaned — though Windows cleans these up on process exit at the kernel level |
| **No GUI** | Terminal-only. Users who want system tray icons or taskbar integration need a different approach |
| **Group Policy limits** | Domain-joined machines with restrictive GP settings may enforce sleep regardless of execution state flags. The `Input` fallback helps, but isn't guaranteed against all policy configurations |
| **No instance awareness** | Doesn't detect if another keep-awake mechanism is already active (e.g., another script instance, caffeine.exe, presentation mode) |
| **Scroll Lock edge cases** | The `Input` method assumes Scroll Lock is effectively a no-op. Specialized software (some terminal emulators, legacy spreadsheet apps) may respond to it |

## Future Improvements

Planned enhancements — these haven't been prioritized yet:

- [ ] **System tray mode** — .NET `NotifyIcon` integration for minimize-to-tray with a status indicator
- [ ] **Duration limit** — `-TimeoutMinutes` parameter to auto-stop after a defined period
- [ ] **Power source detection** — detect AC vs. battery, optionally pause on battery to save power
- [ ] **Windows Event Log integration** — write start/stop events to the Event Log for audit trails in enterprise environments
- [ ] **Group Policy detection** — query relevant GP objects (`HKLM:\SOFTWARE\Policies\Microsoft\Power\`) and warn if they may override the selected method
- [ ] **Configuration file** — persist preferred settings to a JSON config file
- [ ] **Cross-platform support** — abstract the strategy interface to support `caffeinate` (macOS) and `systemd-inhibit` / `xdg-screensaver` (Linux)
- [ ] **Pester tests** — unit tests for parameter validation and strategy selection logic
- [ ] **Script signing walkthrough** — document how to sign the script with a self-signed or CA-issued certificate
- [ ] **Idle detection** — pause keep-awake after extended genuine user inactivity (e.g., 8+ hours) as a safety net

## License

[MIT](LICENSE)
