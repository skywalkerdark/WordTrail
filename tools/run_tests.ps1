param(
    [string]$GodotExecutable = "",
    [string[]]$Only = @(),
    [ValidateRange(1, 600)][int]$TestTimeoutSeconds = 120
)

$projectDir = Split-Path -Parent $PSScriptRoot
if (-not $GodotExecutable) {
    $installed = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($installed) { $GodotExecutable = $installed.Source }
}
if (-not $GodotExecutable) {
    # Portable installations are often kept beside the Games directory.
    $workDir = Split-Path -Parent (Split-Path -Parent $projectDir)
    $portable = Get-ChildItem -LiteralPath $workDir -Directory -Filter 'Godot*' -ErrorAction SilentlyContinue |
        ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -File -Filter '*console.exe' } |
        Select-Object -First 1
    if ($portable) { $GodotExecutable = $portable.FullName }
}
if (-not $GodotExecutable -or -not (Test-Path -LiteralPath $GodotExecutable -PathType Leaf)) {
    throw 'Godot was not found. Pass -GodotExecutable with its executable path.'
}
$logDir = Join-Path $projectDir '.godot\verification\test-logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$tests = Get-ChildItem -LiteralPath (Join-Path $projectDir 'tests') -Filter '*_test.gd' -File | Sort-Object Name
if ($Only.Count) {
    $tests = @($tests | Where-Object { $Only -contains $_.BaseName -or $Only -contains $_.Name })
    if (-not $tests.Count) { throw 'No test names matched -Only.' }
}
$failed = @()
Write-Host "Godot: $GodotExecutable"
foreach ($test in $tests) {
    $stdout = Join-Path $logDir ($test.BaseName + '.stdout.log')
    $stderr = Join-Path $logDir ($test.BaseName + '.stderr.log')
    $arguments = @('--headless', '--audio-driver', 'Dummy')
    # Real network deadlines must use wall-clock frame timing, not accelerated simulation.
    if ($test.BaseName -ne 'server_courses_test') { $arguments += @('--fixed-fps', '60') }
    $arguments += @('--path', ('"' + $projectDir + '"'), '--script', ('res://tests/' + $test.Name))
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo.FileName = $GodotExecutable
    $process.StartInfo.Arguments = $arguments -join ' '
    $process.StartInfo.WorkingDirectory = $projectDir
    $process.StartInfo.UseShellExecute = $false
    $process.StartInfo.CreateNoWindow = $true
    $process.StartInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $process.StartInfo.RedirectStandardOutput = $true
    $process.StartInfo.RedirectStandardError = $true
    $null = $process.Start()
    $outTask = $process.StandardOutput.ReadToEndAsync()
    $errTask = $process.StandardError.ReadToEndAsync()
    $timedOut = -not $process.WaitForExit($TestTimeoutSeconds * 1000)
    if ($timedOut) {
        # The console executable launches a child Godot process on Windows.
        & taskkill.exe /PID $process.Id /T /F | Out-Null
    }
    $process.WaitForExit()
    $exitCode = $process.ExitCode
    $outText = $outTask.GetAwaiter().GetResult()
    $errText = $errTask.GetAwaiter().GetResult()
    [System.IO.File]::WriteAllText($stdout, $outText)
    [System.IO.File]::WriteAllText($stderr, $errText)
    $output = $outText + $errText
    $bad = $timedOut -or $exitCode -ne 0 -or $output -match '(?m)^(SCRIPT ERROR:|ERROR:)'
    $summary = ($output -split "`n" | Where-Object { $_ -match 'TESTS?:|checks' } | Select-Object -Last 1)
    if ($bad) {
        $failed += $test.Name
        Write-Host "FAIL $($test.Name): timeout=$timedOut; see $logDir" -ForegroundColor Red
    } else {
        Write-Host "PASS $($test.Name): $summary" -ForegroundColor Green
    }
}
Write-Host "$($tests.Count - $failed.Count) / $($tests.Count) test scripts passed. Logs: $logDir"
if ($failed.Count) { exit 1 }
