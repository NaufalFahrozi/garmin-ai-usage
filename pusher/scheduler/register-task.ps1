# Daftarkan pusher ke Task Scheduler Windows: jalan tiap 1 menit selama Nopal login.
# Tiap run ringan: refresh T3 paling sering tiap 3 menit, kirim cuma kalau angka berubah
# (+ heartbeat 10 menit). Hitungan kuota Upstash/Vercel: docs/kuota-layanan.md.
# BELUM pernah dijalankan. Jalankan manual kalau sudah siap:
#   powershell -NoProfile -ExecutionPolicy Bypass -File pusher\scheduler\register-task.ps1            # mode kirim (butuh pusher\.env)
#   powershell -NoProfile -ExecutionPolicy Bypass -File pusher\scheduler\register-task.ps1 -DryRun    # cuma nulis out\snapshot.json
# Hapus lagi: pusher\scheduler\unregister-task.ps1
#
# conhost --headless dipakai supaya nggak ada jendela konsol yang kedip tiap menit (Windows 11).
# Task jalan sebagai user saat ini, hanya saat login (token T3 butuh app T3 jalan juga).

param(
    [switch]$DryRun,
    [int]$IntervalMinutes = 1,
    [string]$TaskName = 'garmin-ai-usage-pusher'
)

$ErrorActionPreference = 'Stop'
$pusherDir = Split-Path -Parent $PSScriptRoot
$script = Join-Path $pusherDir 'push.mjs'
$logDir = Join-Path $pusherDir 'out'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'pusher.log'

$node = (Get-Command node.exe -ErrorAction Stop).Source
$mode = if ($DryRun) { '--dry-run' } else { '' }
# push.mjs menulis log sendiri (--log, dirotasi di 1 MB); log nggak pernah berisi token.
$action = New-ScheduledTaskAction -Execute 'conhost.exe' `
    -Argument "--headless `"$node`" `"$script`" $mode --log `"$log`"" -WorkingDirectory $pusherDir
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 3) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings `
    -Principal $principal -Description 'Kirim snapshot usage AI (T3 Code) untuk glance Garmin' -Force | Out-Null

Write-Host "Task '$TaskName' terdaftar, tiap $IntervalMinutes menit. Log: $log"
