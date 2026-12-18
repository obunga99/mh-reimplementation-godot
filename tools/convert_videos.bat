@echo off
rem Convert every .bik file under the given root folder into an .ogv next to it.
rem Usage: convert_videos.bat [root]
rem The root defaults to %USERPROFILE%\Manhunt (the game's user data folder on Windows).
setlocal
set "ROOT=%~1"
if "%ROOT%"=="" set "ROOT=%USERPROFILE%\Manhunt"
where ffmpeg >nul 2>nul
if errorlevel 1 (
	echo ffmpeg not found on PATH. Install ffmpeg (e.g. from https://ffmpeg.org)
	exit /b 1
)
set "found="
for /f "delims=" %%i in ('dir /s /b "%ROOT%\*.bik" 2^>nul') do (
	if exist "%%i" (
		set "found=1"
		set "out=%%~i"
		set "out=!out:.bik=.ogv!"
		echo Converting: "%%i" -^> "!out!"
		ffmpeg -hide_banner -loglevel error -i "%%i" -c:v libtheora -q:v 7 -c:a libvorbis "!out!"
	)
)
if not defined found echo No .bik files found in %ROOT%
endlocal
