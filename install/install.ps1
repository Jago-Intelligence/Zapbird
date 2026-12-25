# Installs zapbird, then the runner SDK for this computer. In PowerShell:
#   irm https://get.zapbird.dev/cli/install.ps1 | iex
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$base = if ($env:ZAPBIRD_DOWNLOAD_URL) { $env:ZAPBIRD_DOWNLOAD_URL } else { 'https://get.zapbird.dev/cli' }
$target = if ($env:ZAPBIRD_BIN) { $env:ZAPBIRD_BIN } else { Join-Path $env:USERPROFILE '.zapbird\bin' }

if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
  throw "zapbird supports 64-bit Intel/AMD Windows only (this is $($env:PROCESSOR_ARCHITECTURE))."
}
$name = 'zapbird-windows-x64.exe'

$work = Join-Path ([IO.Path]::GetTempPath()) ("zapbird-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $work | Out-Null
try {
  Write-Host 'Downloading zapbird for windows-x64...'
  Invoke-WebRequest -UseBasicParsing "$base/$name" -OutFile (Join-Path $work $name)
  $expected = ((Invoke-WebRequest -UseBasicParsing "$base/$name.sha256").Content -split '\s+')[0].Trim().ToLower()
  $actual = (Get-FileHash (Join-Path $work $name) -Algorithm SHA256).Hash.ToLower()
  if ($expected -ne $actual) { throw 'The download does not match its checksum. Nothing was installed.' }

  # The program is signed with the publisher's key. OpenSSL checks it when it is there.
  $openssl = (Get-Command openssl -ErrorAction SilentlyContinue).Source
  if (-not $openssl) {
    $openssl = @("$env:ProgramFiles\Git\mingw64\bin\openssl.exe", "$env:ProgramFiles\Git\usr\bin\openssl.exe") |
      Where-Object { Test-Path $_ } | Select-Object -First 1
  }
  if ($openssl) {
    $keyFile = Join-Path $work 'key.pem'
    Set-Content -Path $keyFile -Encoding ascii -Value @'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEmH+4VivN9DKmXV4oFvDDZpxDDcPx
gIzy7k+0gH8ALu/qPGUWQ0IpIQ/atkSXGZTDc3oCWfs9SQkjjFLPrWRqgQ==
-----END PUBLIC KEY-----
'@
    $sigText = (Invoke-WebRequest -UseBasicParsing "$base/$name.sig").Content.Trim()
    [IO.File]::WriteAllBytes((Join-Path $work 'sig.bin'), [Convert]::FromBase64String($sigText))
    & $openssl dgst -sha256 -verify $keyFile -signature (Join-Path $work 'sig.bin') (Join-Path $work $name) | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'The download is not signed by the publisher. Nothing was installed.' }
  } else {
    Write-Host 'Warning: OpenSSL was not found, so only the checksum was checked, not the publisher signature. Install Git for Windows to check it.'
  }

  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Copy-Item (Join-Path $work $name) (Join-Path $target 'zapbird.exe') -Force
} finally {
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
Write-Host "Installed $target\zapbird.exe"

$user = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($user -split ';') -notcontains $target) {
  [Environment]::SetEnvironmentVariable('Path', "$user;$target", 'User')
  Write-Host 'Added zapbird to your PATH. Open a new PowerShell to use it.'
}

if (-not (Get-Command openssl -ErrorAction SilentlyContinue) -and
    -not (Test-Path "$env:ProgramFiles\Git\mingw64\bin\openssl.exe") -and
    -not (Test-Path "$env:ProgramFiles\Git\usr\bin\openssl.exe")) {
  Write-Host 'Note: zapbird needs OpenSSL. Install Git for Windows (git-scm.com), which includes it.'
}

Write-Host ''
Write-Host 'Installing the runner SDK for this computer...'
& (Join-Path $target 'zapbird.exe') sdk install
if ($LASTEXITCODE -eq 0) {
  Write-Host ''
  Write-Host 'Done. Check everything with: zapbird doctor'
} else {
  Write-Host 'zapbird is installed, but the SDK was not. Try again later with: zapbird sdk install'
}
