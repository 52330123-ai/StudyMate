# Builds the release APK against the hosted API.
#   .\build_apk.ps1 -ApiUrl https://your-account.alwaysdata.net/api
param([Parameter(Mandatory = $true)][string]$ApiUrl)

if ($ApiUrl -notmatch '^https://') { throw 'The API address must start with https://' }
$ApiUrl = $ApiUrl.TrimEnd('/')

# Fail early if the server or its database is not answering.
$health = Invoke-RestMethod "$ApiUrl/health" -TimeoutSec 20
if ($health.data.database -ne 'ok') { throw 'Health check failed.' }

Set-Location $PSScriptRoot
flutter build apk --release "--dart-define=API_BASE_URL=$ApiUrl"
if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
New-Item -ItemType Directory -Force ..\dist | Out-Null
Copy-Item build\app\outputs\flutter-apk\app-release.apk ..\dist\StudyMate.apk -Force
Write-Host "APK ready: dist\StudyMate.apk (server: $ApiUrl)"
