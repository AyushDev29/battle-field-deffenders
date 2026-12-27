@echo off
setlocal
cd /d "%~dp0build\web"
if not exist "index.html" (
	 echo Could not find build\web\index.html. Export the Web build first.
	 pause
	 exit /b 1
)
node "%~dp0preview_web_server.js"
pause
