# Hapus task pusher dari Task Scheduler.
param([string]$TaskName = 'garmin-ai-usage-pusher')
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
Write-Host "Task '$TaskName' dihapus (kalau tadinya ada)."
