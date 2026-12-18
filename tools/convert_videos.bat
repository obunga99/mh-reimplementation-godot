@echo off
rem Convert every .bik file in the given root folder into an .ogv next to it.
rem Usage: convert_videos.bat [root]
rem The root defaults to %USERPROFILE%\Manhunt (the game's user data folder on Windows).
setlocal enabledelayedexpansion
set "ROOT=%~1"
if "%ROOT%"=="" set "ROOT=%USERPROFILE%\Manhunt"
where ffmpeg >nul 2>nul
if errorlevel 1 (
	echo ffmpeg not found on PATH. Install ffmpeg (e.g. from https://ffmpeg.org)
	exit /b 1
)
set "found="
for %%i in ("%ROOT%\*.bik") do (
	if exist "%%~fi" (
		set "found=1"
		set "out=%%~fi"
		set "out=!out:.bik=.ogv!"
		echo Converting: "%%~fi" -^> "!out!"
		ffmpeg -hide_banner -loglevel error -i "%%~fi" -c:v libtheora -q:v 7 -c:a libvorbis "!out!"
	)
)
if not defined found echo No .bik files found in %ROOT%
endlocal
