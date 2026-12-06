<#
.SYNOPSIS
    Process sampler for the Nerdium monitor: one JSON line per interval on stdout.

.DESCRIPTION
    {"uptime": <seconds>, "procs": [{"pid", "name", "cpu" (% of the whole machine), "mem" (bytes)}]}
    CPU is the change in each process's processor time since the last sample, divided by the time
    passed and the number of logical processors. The monitor starts this while it is open and
    stops it when it closes.
#>
param([int]$IntervalMs = 2000, [int]$Top = 60)

$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
$cores = [Environment]::ProcessorCount
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
$previous = @{}
$previousTime = [DateTime]::UtcNow

while ($true) {
    $now = [DateTime]::UtcNow
    $elapsed = [Math]::Max(0.001, ($now - $previousTime).TotalSeconds)
    $current = @{}
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($p in [System.Diagnostics.Process]::GetProcesses()) {
        $cpuSeconds = $null
        try { $cpuSeconds = $p.TotalProcessorTime.TotalSeconds } catch { }
        $key = "$($p.Id):$($p.ProcessName)"
        $pct = 0.0
        if ($null -ne $cpuSeconds) {
            $current[$key] = $cpuSeconds
            if ($previous.ContainsKey($key)) { $pct = [Math]::Max(0, ($cpuSeconds - $previous[$key]) / $elapsed / $cores * 100) }
        }
        $mem = 0
        try { $mem = $p.WorkingSet64 } catch { }
        if ($p.Id -ne 0) { $rows.Add([ordered]@{ pid = $p.Id; name = $p.ProcessName; cpu = [Math]::Round($pct, 1); mem = $mem }) }
    }
    $previous = $current
    $previousTime = $now
    $sorted = $rows | Sort-Object @{ e = { $_.cpu }; Descending = $true }, @{ e = { $_.mem }; Descending = $true } | Select-Object -First $Top
    $line = [ordered]@{ uptime = [int]((Get-Date) - $boot).TotalSeconds; count = $rows.Count; procs = @($sorted) } | ConvertTo-Json -Depth 4 -Compress
    [Console]::Out.WriteLine($line)
    [Console]::Out.Flush()
    Start-Sleep -Milliseconds $IntervalMs
}
