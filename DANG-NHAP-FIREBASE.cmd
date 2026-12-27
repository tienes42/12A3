@echo off
setlocal
cd /d "%~dp0"
if not exist "tools\node_modules\.bin\firebase.cmd" (
  call npm ci --prefix tools --no-audit --no-fund
  if errorlevel 1 goto done
)
call "tools\node_modules\.bin\firebase.cmd" login
if errorlevel 1 goto done
call "tools\node_modules\.bin\firebase.cmd" projects:list
:done
pause
endlocal
