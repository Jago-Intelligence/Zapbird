# Puts zapbird on your PATH. Run it once from PowerShell, from anywhere:
#   powershell -ExecutionPolicy Bypass -File bin\install.ps1
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$target = if ($env:ZAPBIRD_BIN) { $env:ZAPBIRD_BIN } else { Join-Path $env:USERPROFILE '.zapbird\bin' }

if (-not (Get-Command dart -ErrorAction SilentlyContinue)) {
  throw 'Dart was not found. Install Flutter (flutter.dev), then open a new PowerShell.'
}

New-Item -ItemType Directory -Force -Path $target | Out-Null
Push-Location $repo
try {
  Write-Host 'Building zapbird...'
  # flutter fetches the Flutter packages a fresh SDK does not have yet.
  if (Get-Command flutter -ErrorAction SilentlyContinue) { flutter pub get | Out-Null } else { dart pub get | Out-Null }
  if ($LASTEXITCODE -ne 0) { throw 'Getting the packages failed. Run flutter pub get in this folder to see why.' }
  dart compile exe packages\zapbird_cli\bin\zapbird.dart -o (Join-Path $target 'zapbird.exe') | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'dart compile failed' }
} finally {
  Pop-Location
}
Write-Host "Installed $target\zapbird.exe"

$user = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($user -split ';') -notcontains $target) {
  [Environment]::SetEnvironmentVariable('Path', "$user;$target", 'User')
  Write-Host 'Added it to your PATH. Open a new PowerShell, then try: zapbird --version'
} else {
  Write-Host 'It is already on your PATH. Try: zapbird --version'
}

if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
  $git = @("$env:ProgramFiles\Git\mingw64\bin\openssl.exe", "$env:ProgramFiles\Git\usr\bin\openssl.exe")
  if (-not ($git | Where-Object { Test-Path $_ })) {
    Write-Host 'Note: zapbird needs OpenSSL. Install Git for Windows (git-scm.com), which includes it.'
  }
}
