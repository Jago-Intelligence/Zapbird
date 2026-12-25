@echo off
rem Runs zapbird from this repository, for Windows. Put this bin folder on
rem PATH, or install a built copy with bin\install.ps1.
dart run "%~dp0..\packages\zapbird_cli\bin\zapbird.dart" %*
exit /b %ERRORLEVEL%
