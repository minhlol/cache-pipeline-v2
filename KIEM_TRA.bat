@echo off
cd /d "%~dp0"
where py >nul 2>nul
if errorlevel 1 (python run.py all) else (py -3 run.py all)
if errorlevel 1 (
 echo FAIL. See docs\CAI_DAT_VA_CHAY.md and build\verified logs.
 pause
 exit /b 1
)
echo PASS. Open MO_DEMO.bat to view results.
pause
