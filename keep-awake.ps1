<#
.SYNOPSIS
    Prevents Windows from entering sleep, lock, or screensaver state.

.DESCRIPTION
    A lightweight utility that keeps Windows awake using one of three strategies:

    - Display (default): Calls SetThreadExecutionState Win32 API with
      ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED flags.
      This is the same mechanism media players and presentation software use.
      Clean, non-intrusive, no simulated input.

    - Input: Sends paired Scroll Lock key presses via COM Wscript.Shell.
      Useful as a fallback when Group Policy overrides execution state flags.

    - MouseMove: Calls mouse_event Win32 API to nudge the cursor by 1px.
      Less intrusive than keyboard simulation for active-input scenarios.

    Press Ctrl+C to stop. Execution state flags are restored on exit.

.PARAMETER Method
    Keep-awake strategy: Display (default), Input, or MouseMove.

.PARAMETER IntervalSeconds
    Seconds between keep-awake signals. Range: 30-600. Default: 60.

.PARAMETER Quiet
    Suppress periodic status messages. Startup and shutdown messages still appear.

.EXAMPLE
    .\keep-awake.ps1
    Run with defaults: Display method, 60-second interval.

.EXAMPLE
    .\keep-awake.ps1 -Method Input -IntervalSeconds 120
    Simulate keyboard input every 2 minutes.

.EXAMPLE
    .\keep-awake.ps1 -Method MouseMove -Quiet
    Use mouse movement, suppress status output.

.NOTES
    Author  : Ahmed H Ebrahim
    License : MIT
#>

[CmdletBinding()]
param(
    [ValidateSet("Display", "Input", "MouseMove")]
    [string]$Method = "Display",

    [ValidateRange(30, 600)]
    [int]$IntervalSeconds = 60,

    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ── Win32 interop ──────────────────────────────────────────────────────────────
# Compiled once at runtime via .NET's built-in compiler. No external dependencies.

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class KeepAwakeNative
{
    // SetThreadExecutionState - tells Windows the thread is still active
    private const uint ES_CONTINUOUS       = 0x80000000;
    private const uint ES_SYSTEM_REQUIRED  = 0x00000001;
    private const uint ES_DISPLAY_REQUIRED = 0x00000002;

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint SetThreadExecutionState(uint esFlags);

    public static void PreventSleep()
    {
        uint result = SetThreadExecutionState(
            ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED
        );
        if (result == 0)
            throw new InvalidOperationException("SetThreadExecutionState failed.");
    }

    public static void AllowSleep()
    {
        SetThreadExecutionState(ES_CONTINUOUS);
    }

    // mouse_event - minimal cursor movement for MouseMove strategy
    [DllImport("user32.dll")]
    private static extern void mouse_event(
        uint dwFlags, int dx, int dy, uint dwData, IntPtr dwExtraInfo
    );

    private const uint MOUSEEVENTF_MOVE = 0x0001;

    public static void NudgeCursor()
    {
        mouse_event(MOUSEEVENTF_MOVE, 1, 0, 0, IntPtr.Zero);
        mouse_event(MOUSEEVENTF_MOVE, -1, 0, 0, IntPtr.Zero);
    }
}
"@

# ── Helpers ────────────────────────────────────────────────────────────────────

function Write-Status {
    param([string]$Message)
    $ts = Get-Date -Format "HH:mm:ss"
    Write-Host "[$ts] $Message"
}

# ── Main ───────────────────────────────────────────────────────────────────────

Clear-Host
Write-Status "Keep-Awake started | Method: $Method | Interval: ${IntervalSeconds}s"
Write-Status "Press Ctrl+C to stop."
Write-Host ""

# Initialize COM shell only if needed
$shell = $null
if ($Method -eq "Input") {
    $shell = New-Object -ComObject "Wscript.Shell"
}

try {
    $cycles = 0

    while ($true) {
        switch ($Method) {
            "Display" {
                [KeepAwakeNative]::PreventSleep()
            }
            "Input" {
                # Paired press-release leaves Scroll Lock state unchanged
                $shell.SendKeys("{SCROLLLOCK}")
                Start-Sleep -Milliseconds 80
                $shell.SendKeys("{SCROLLLOCK}")
            }
            "MouseMove" {
                [KeepAwakeNative]::NudgeCursor()
            }
        }

        $cycles++

        if (-not $Quiet -and ($cycles % 5 -eq 0)) {
            $elapsed = [timespan]::FromSeconds($cycles * $IntervalSeconds)
            Write-Status "Active for $($elapsed.ToString('hh\:mm\:ss'))"
        }

        Start-Sleep -Seconds $IntervalSeconds
    }
}
finally {
    # Restore power policy and release COM resources
    if ($Method -eq "Display") {
        [KeepAwakeNative]::AllowSleep()
    }
    if ($null -ne $shell) {
        [System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) | Out-Null
    }

    Write-Host ""
    Write-Status "Stopped. System power policy restored."
}
