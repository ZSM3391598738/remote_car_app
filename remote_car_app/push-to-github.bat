@echo off
chcp 437 >nul
setlocal
cd /d "%~dp0"

echo ============================================================
echo   Push remote_car_app to GitHub
echo ============================================================
echo.

git --version >nul 2>&1
if errorlevel 1 (
  echo [ERROR] git not found in PATH.
  echo         Install Git for Windows, or use the web upload method.
  pause
  exit /b 1
)

echo [1/3] Checking connection to github.com ...
curl -s -o nul --max-time 10 https://github.com
if errorlevel 1 (
  echo.
  echo [WARNING] Cannot reach github.com from the command line.
  echo           Your browser may work through a proxy/VPN that git does not use.
  echo           If the push below fails, use the browser upload method instead.
  echo.
) else (
  echo       OK
)

echo.
echo [2/3] Configuring remote ...
git remote get-url origin >nul 2>&1
if not errorlevel 1 goto :have_remote

echo.
echo   Paste your repository URL, for example:
echo   https://github.com/yourname/remote_car_app.git
echo.
set /p REPO=  URL: 
if "%REPO%"=="" (
  echo [ERROR] Empty URL.
  pause
  exit /b 1
)
git remote add origin "%REPO%"
echo   remote added.
goto :push

:have_remote
echo   remote already configured:
git remote get-url origin

:push
echo.
echo [3/3] Pushing (a login window may pop up - sign in with your browser) ...
echo.
git push -u origin main
if not errorlevel 1 goto :done

echo.
echo   Push rejected, retrying with rebase (repo already has commits) ...
git pull --rebase origin main
git push -u origin main
if not errorlevel 1 goto :done

echo.
echo ============================================================
echo   [FAILED]
echo   1. If it says "could not resolve host" or times out:
echo      your network cannot reach GitHub from the terminal.
echo      -> Use the browser upload method (docs/build_apk.md).
echo   2. If it says "Authentication failed":
echo      use a Personal Access Token as the password, not your login password.
echo   3. If it says "rejected / fetch first":
echo      the repo was created with a README. Run:
echo        git pull --rebase origin main
echo        git push -u origin main
echo ============================================================
pause
exit /b 1

:done
echo.
echo ============================================================
echo   [OK] Code pushed.
echo   Open your repository page and click the "Actions" tab.
echo   First build takes about 8-12 minutes.
echo   APK will be under "Artifacts" at the bottom of the run page.
echo ============================================================
pause
