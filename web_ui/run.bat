@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ==================================================
echo   Crunchyroll Downloader Web UI - All-in-One Setup
echo ==================================================
echo.

if not exist "*.wvd" if not exist "..\*.wvd" (
    echo [WARNING] No .wvd file found in %CD%
    echo Place your .wvd file ^(e.g., ns.wvd^) in this folder before downloading.
    echo.
)

:: 1. Check / Install Python
python --version >nul 2>&1
if errorlevel 1 (
    echo [1/6] Python not found. Installing Python 3.12...
    winget --version >nul 2>&1
    if not errorlevel 1 (
        winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
    ) else (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -Uri 'https://www.python.org/ftp/python/3.12.7/python-3.12.7-amd64.exe' -OutFile 'python-installer.exe'"
        if exist "python-installer.exe" (
            python-installer.exe /quiet InstallAllUsers=0 PrependPath=1 Include_test=0
            del /f /q "python-installer.exe"
        )
    )
    for /f "tokens=2*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul') do set "USER_PATH=%%B"
    for /f "tokens=2*" %%A in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "SYS_PATH=%%B"
    set "PATH=!USER_PATH!;!SYS_PATH!;%LOCALAPPDATA%\Programs\Python\Python312;%LOCALAPPDATA%\Programs\Python\Python312\Scripts"
) else (
    echo [1/6] Python is already installed.
)

:: 2. Install Python dependencies
echo [2/6] Installing Flask and curl_cffi...
python -m pip install --upgrade pip >nul 2>&1
python -m pip install "Flask>=3.0.0" "curl_cffi>=0.7.0"
if errorlevel 1 (
    echo [ERROR] Failed to install Python packages.
    pause
    exit /b 1
)

:: 3. Check / Download FFmpeg
if not exist "ffmpeg.exe" if not exist "..\ffmpeg.exe" (
    echo [3/6] Downloading FFmpeg for Windows...
    curl -L -s -o ffmpeg.zip "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip"
    if exist "ffmpeg.zip" (
        python -c "import zipfile, shutil, pathlib; zipfile.ZipFile('ffmpeg.zip').extractall('ffmpeg_tmp'); exes = list(pathlib.Path('ffmpeg_tmp').rglob('ffmpeg.exe')); exes and shutil.copy2(exes[0], 'ffmpeg.exe')"
        del /f /q "ffmpeg.zip"
    )
    if exist "ffmpeg_tmp" rmdir /s /q "ffmpeg_tmp"
) else (
    echo [3/6] ffmpeg.exe is already present.
)

:: 4. Check / Download Crunchyroll Downloader
if not exist "crunchyroll-downloader.exe" if not exist "..\crunchyroll-downloader.exe" (
    echo [4/6] Downloading crunchyroll-downloader.exe...
    python -c "import json, re, shutil, urllib.request, zipfile, pathlib; req = urllib.request.Request('https://api.github.com/repos/CuteTenshii/crunchyroll-downloader/releases/latest', headers={'User-Agent':'Mozilla/5.0'}); rel = json.loads(urllib.request.urlopen(req, timeout=20).read()); assets = [a for a in rel.get('assets', []) if re.search(r'windows|win64|win', a['name'], re.I) and re.search(r'\.(exe|zip)$', a['name'], re.I)]; url = assets[0]['browser_download_url'] if assets else ''; name = assets[0]['name'] if assets else ''; url and urllib.request.urlretrieve(url, 'cr_asset'); name.lower().endswith('.zip') and (zipfile.ZipFile('cr_asset').extractall('cr_tmp'), shutil.copy2(list(pathlib.Path('cr_tmp').rglob('*.exe'))[0], 'crunchyroll-downloader.exe')) if url else None; (not name.lower().endswith('.zip') and url) and shutil.move('cr_asset', 'crunchyroll-downloader.exe')"
    if exist "cr_asset" del /f /q "cr_asset"
    if exist "cr_tmp" rmdir /s /q "cr_tmp"
) else (
    echo [4/6] crunchyroll-downloader.exe is already present.
)

:: 5. Check / Download Cloudflared (for accessing RDP web UI from your PC)
if not exist "cloudflared.exe" (
    echo [5/6] Downloading cloudflared.exe for public tunnel URL...
    curl -L -s -o cloudflared.exe "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe"
) else (
    echo [5/6] cloudflared.exe is already present.
)

:: 6. Write app.py and templates\index.html automatically
echo [6/6] Writing app.py and templates\index.html...
if not exist "templates" mkdir "templates"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "$p = '%~f0'; " ^
    "$lines = [System.IO.File]::ReadAllLines($p, [System.Text.Encoding]::UTF8); " ^
    "$i1 = [Array]::IndexOf($lines, ':: ===APP_PY_START==='); " ^
    "$i2 = [Array]::IndexOf($lines, ':: ===INDEX_HTML_START==='); " ^
    "$enc = New-Object System.Text.UTF8Encoding $false; " ^
    "if ($i1 -ge 0 -and $i2 -gt $i1) { " ^
    "  [System.IO.File]::WriteAllLines((Join-Path (Get-Location) 'app.py'), $lines[($i1 + 1)..($i2 - 1)], $enc); " ^
    "  [System.IO.File]::WriteAllLines((Join-Path (Get-Location) 'templates\index.html'), $lines[($i2 + 1)..($lines.Length - 1)], $enc); " ^
    "}"

:: 7. Save / Load optional password & etp-rt in web_config.bat
if not exist "web_config.bat" (
    if "%AUTO_START%"=="1" (
        echo Auto-start mode: skipping interactive config prompt.
    ) else (
        echo.
        echo --- First-time Web UI Config ---
        set /p WEB_PASSWORD="Set a Web UI access password (recommended for tunnel, or Enter to skip): "
        set /p USER_ETP_RT="Enter default Crunchyroll etp-rt (or Enter to use built-in): "
        (
            echo @echo off
            echo set "WEB_PASSWORD=!WEB_PASSWORD!"
            if not "!USER_ETP_RT!"=="" (
                echo set "ETP_RT=!USER_ETP_RT!"
            )
        ) > "web_config.bat"
        echo Saved config to web_config.bat
    )
)

if exist "web_config.bat" call "web_config.bat"

echo.
echo Starting Flask Web Server on port 5000...
if not "%AUTO_START%"=="1" goto :interactive_mode

start "Crunchyroll Web UI" /b cmd /c "python app.py > web_ui.log 2>&1"
timeout /t 3 /nobreak >nul
if not exist "cloudflared.exe" exit /b 0
del /f /q "cloudflared.log" >nul 2>&1
start "Cloudflare Tunnel" /b cmd /c "cloudflared.exe tunnel --url http://localhost:5000 --logfile cloudflared.log"
python -c "import os, re, time, urllib.parse, urllib.request; cf=''; [((cf:=re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()).group(0)) if os.path.exists('cloudflared.log') and re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()) else time.sleep(2)) for _ in range(15) if not cf]; print('Cloudflare URL:', cf); tok=os.environ.get('TELEGRAM_BOT_TOKEN','').strip(); cid=os.environ.get('TELEGRAM_CHAT_ID','').strip(); ts=os.environ.get('TAILSCALE_IP','').strip(); msg='Crunchyroll Web UI is Ready!\nCloudflare URL: '+cf+('\nTailscale URL: http://'+ts+':5000\nRDP: '+ts+' (User: RDP)' if ts else ''); (urllib.request.urlopen(urllib.request.Request('https://api.telegram.org/bot'+tok+'/sendMessage', data=urllib.parse.urlencode({'chat_id':cid,'text':msg}).encode())) and print('Sent link to Telegram!')) if (tok and cid and cf) else None"
exit /b 0

:interactive_mode
start "Crunchyroll Web UI" /min cmd /c "python app.py"
timeout /t 2 /nobreak >nul
if not exist "cloudflared.exe" (
    echo [WARNING] cloudflared.exe not found. Open http://localhost:5000 or http://YOUR_RDP_IP:5000
    pause
    exit /b 0
)
echo.
echo Starting Cloudflare Tunnel...
echo Look for the https://....trycloudflare.com link below and open it on your PC!
echo.
del /f /q "cloudflared.log" >nul 2>&1
start "" /b python -c "import os, re, time, urllib.parse, urllib.request; cf=''; [((cf:=re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()).group(0)) if os.path.exists('cloudflared.log') and re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()) else time.sleep(2)) for _ in range(15) if not cf]; tok=os.environ.get('TELEGRAM_BOT_TOKEN','').strip(); cid=os.environ.get('TELEGRAM_CHAT_ID','').strip(); (urllib.request.urlopen(urllib.request.Request('https://api.telegram.org/bot'+tok+'/sendMessage', data=urllib.parse.urlencode({'chat_id':cid,'text':'Crunchyroll Web UI is Ready!\nCloudflare URL: '+cf}).encode()))) if (tok and cid and cf) else None"
cloudflared.exe tunnel --url http://localhost:5000 --logfile cloudflared.log
exit /b

:: ===APP_PY_START===
import collections
import glob
import json
import os
import re
import subprocess
import threading
import time
import urllib.parse
import urllib.request
import uuid
from pathlib import Path
from typing import Any, Optional

from flask import Flask, jsonify, redirect, render_template, request, send_file, session, url_for

try:
    from curl_cffi import requests as cffi_requests
except ImportError:
    cffi_requests = None

app = Flask(__name__)
app.secret_key = os.environ.get("FLASK_SECRET_KEY", uuid.uuid4().hex)

# --- CONFIGURATION ---
WEB_PASSWORD = os.environ.get("WEB_PASSWORD", "").strip()
DEFAULT_ETP_RT = os.environ.get("ETP_RT", "a0e7be44-6fb0-4d02-91fa-499a174cf488").strip()
BASE_DIR = Path(__file__).resolve().parent
# Look for binary in web_ui/ first, then parent folder
_BIN_NAME = "crunchyroll-downloader.exe" if os.name == "nt" else "crunchyroll-downloader"
BINARY = str(BASE_DIR / _BIN_NAME if (BASE_DIR / _BIN_NAME).exists() else BASE_DIR.parent / _BIN_NAME)
CR_BASIC_AUTH = "Basic bm9haWhkZXZtXzZpeWcwYThsMHE6"

download_tasks: dict[str, dict[str, Any]] = {}
_cr_tokens: dict[str, tuple[str, float]] = {}


def _http_request(
    method: str,
    url: str,
    headers: Optional[dict[str, str]] = None,
    cookies: Optional[dict[str, str]] = None,
    data: Optional[dict[str, str]] = None,
) -> tuple[int, dict[str, Any]]:
    headers = headers or {}
    if cffi_requests is not None:
        resp = cffi_requests.request(
            method,
            url,
            headers=headers,
            cookies=cookies,
            data=data,
            impersonate="firefox",
            timeout=15,
        )
        try:
            body = resp.json()
        except Exception:
            body = {}
        return resp.status_code, body

    encoded_data = urllib.parse.urlencode(data).encode("utf-8") if data else None
    req = urllib.request.Request(url, data=encoded_data, headers=headers, method=method)
    if cookies:
        req.add_header("Cookie", "; ".join(f"{k}={v}" for k, v in cookies.items()))
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        return err.code, {}


def _normalize_cr_url(url: str) -> str:
    url = url.strip().split("?", 1)[0].split("#", 1)[0].rstrip("/")
    # Strip optional locale prefix like crunchyroll.com/es-es/watch/... -> crunchyroll.com/watch/...
    url = re.sub(
        r"(https?://(?:www\.)?crunchyroll\.com)/[a-z]{2}(?:-[a-z]{2,4})?/(watch|series)/",
        r"\1/\2/",
        url,
        flags=re.IGNORECASE,
    )
    return url


def _get_cr_access_token(etp_rt: str) -> tuple[Optional[str], bool]:
    now = time.time()
    cached = _cr_tokens.get(etp_rt)
    if cached and now < cached[1] - 30:
        return cached[0], True

    token_url = "https://www.crunchyroll.com/auth/v1/token"
    headers = {
        "Authorization": CR_BASIC_AUTH,
        "Content-Type": "application/x-www-form-urlencoded",
    }

    if etp_rt:
        status, body = _http_request(
            "POST",
            token_url,
            headers=headers,
            cookies={"etp_rt": etp_rt},
            data={"grant_type": "etp_rt_cookie"},
        )
        if status == 200 and body.get("access_token"):
            tok = body["access_token"]
            _cr_tokens[etp_rt] = (tok, now + int(body.get("expires_in", 300)))
            return tok, True

    status, body = _http_request(
        "POST",
        token_url,
        headers=headers,
        data={"grant_type": "client_id"},
    )
    if status == 200 and body.get("access_token"):
        tok = body["access_token"]
        return tok, False

    return None, False


def _fetch_season_audio(season_id: str, token: str) -> list[str]:
    if not season_id:
        return []
    url = (
        f"https://www.crunchyroll.com/content/v2/cms/seasons/{season_id}/episodes"
        "?preferred_audio_language=ja-JP&locale=en-US"
    )
    status, body = _http_request("GET", url, headers={"Authorization": f"Bearer {token}"})
    if status != 200 or not body.get("data"):
        return []
    aud: list[str] = []
    for ep in body["data"]:
        for v in ep.get("versions") or []:
            loc = v.get("audio_locale")
            if loc and loc not in aud:
                aud.append(loc)
        loc = ep.get("audio_locale")
        if loc and loc not in aud:
            aud.append(loc)
    return aud


LOGIN_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Login - Crunchyroll Downloader</title>
<style>
  body { margin:0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:#0e1015; color:#f3f4f6; display:flex; align-items:center; justify-content:center; min-height:100vh; padding:16px; }
  .box { width:100%; max-width:380px; background:#171a23; border:1px solid #2c3242; border-radius:14px; padding:28px; box-shadow:0 18px 40px rgba(0,0,0,0.4); }
  h2 { margin:0 0 18px; color:#f47521; text-align:center; }
  input { width:100%; box-sizing:border-box; padding:11px 14px; border-radius:9px; border:1px solid #2c3242; background:#1f2430; color:#f3f4f6; font-size:14px; margin-bottom:14px; }
  button { width:100%; padding:12px; border:none; border-radius:9px; background:#f47521; color:#fff; font-weight:600; font-size:15px; cursor:pointer; }
  .err { color:#fca5a5; font-size:13px; margin-bottom:12px; text-align:center; }
</style>
</head>
<body>
  <form class="box" method="POST">
    <h2>Crunchyroll Downloader</h2>
    {% if error %}<div class="err">{{ error }}</div>{% endif %}
    <input type="password" name="password" placeholder="Enter access password" required autofocus>
    <button type="submit">Unlock</button>
  </form>
</body>
</html>"""


@app.before_request
def require_login():
    if not WEB_PASSWORD:
        return None
    if request.endpoint in ("login", "static"):
        return None
    if not session.get("authed"):
        if request.path.startswith("/api/"):
            return jsonify({"error": "Unauthorized"}), 401
        return redirect(url_for("login"))
    return None


@app.route("/login", methods=["GET", "POST"])
def login():
    if not WEB_PASSWORD:
        return redirect(url_for("index"))
    error = ""
    if request.method == "POST":
        if (request.form.get("password") or "") == WEB_PASSWORD:
            session["authed"] = True
            return redirect(url_for("index"))
        error = "Incorrect password."
    from flask import render_template_string
    return render_template_string(LOGIN_HTML, error=error)


@app.route("/", methods=["GET"])
def index():
    return render_template("index.html", default_etp_rt=DEFAULT_ETP_RT)


def _pick_image(images_obj: dict[str, Any], key: str, target_width: int = 360) -> str:
    variants = (images_obj or {}).get(key) or []
    if not variants or not isinstance(variants[0], list):
        return ""
    sizes = variants[0]
    if not sizes:
        return ""
    best = min(sizes, key=lambda s: abs(int(s.get("width", 0)) - target_width))
    return best.get("source") or ""


@app.route("/api/search", methods=["POST"])
def search_anime():
    payload = request.get_json(silent=True) or {}
    query = (payload.get("query") or "").strip()
    etp_rt = (payload.get("etp_rt") or DEFAULT_ETP_RT).strip()
    if not query:
        return jsonify({"error": "Please enter a search query."}), 400

    token, _ = _get_cr_access_token(etp_rt)
    if not token:
        return jsonify({"error": "Could not authenticate with Crunchyroll."}), 502

    api_url = (
        "https://www.crunchyroll.com/content/v2/discover/search"
        f"?q={urllib.parse.quote(query)}&n=12&type=series&ratings=true&locale=en-US"
    )
    status, body = _http_request("GET", api_url, headers={"Authorization": f"Bearer {token}"})
    if status != 200:
        return jsonify({"error": f"Crunchyroll search failed (HTTP {status})."}), 502

    results = []
    for group in body.get("data") or []:
        for item in group.get("items") or []:
            if item.get("type") not in ("series", None):
                continue
            sid = item.get("id") or ""
            slug = item.get("slug_title") or "series"
            meta = item.get("series_metadata") or {}
            results.append(
                {
                    "id": sid,
                    "title": item.get("title") or "",
                    "url": f"https://www.crunchyroll.com/series/{sid}/{slug}",
                    "poster": _pick_image(item.get("images") or {}, "poster_tall", 360),
                    "season_count": meta.get("season_count") or 0,
                    "episode_count": meta.get("episode_count") or 0,
                }
            )
    return jsonify({"results": results})


@app.route("/api/season_episodes", methods=["POST"])
def season_episodes():
    payload = request.get_json(silent=True) or {}
    season_id = (payload.get("season_id") or "").strip()
    etp_rt = (payload.get("etp_rt") or DEFAULT_ETP_RT).strip()
    if not season_id:
        return jsonify({"episodes": []})

    token, _ = _get_cr_access_token(etp_rt)
    if not token:
        return jsonify({"episodes": []})

    api_url = (
        f"https://www.crunchyroll.com/content/v2/cms/seasons/{season_id}/episodes"
        "?preferred_audio_language=ja-JP&locale=en-US"
    )
    status, body = _http_request("GET", api_url, headers={"Authorization": f"Bearer {token}"})
    if status != 200:
        return jsonify({"episodes": []})

    episodes = []
    for ep in body.get("data") or []:
        ep_id = ep.get("id") or ""
        slug = ep.get("slug_title") or "episode"
        ep_num = ep.get("episode_number")
        versions = ep.get("versions") or []
        aud = [v.get("audio_locale") for v in versions if v.get("audio_locale")]
        if not aud and ep.get("audio_locale"):
            aud = [ep["audio_locale"]]
        episodes.append(
            {
                "id": ep_id,
                "episode_number": ep_num if ep_num is not None else "",
                "title": ep.get("title") or f"Episode {ep_num}",
                "url": f"https://www.crunchyroll.com/watch/{ep_id}/{slug}",
                "thumbnail": _pick_image(ep.get("images") or {}, "thumbnail", 320),
                "audio_locales": list(dict.fromkeys(aud)),
            }
        )
    return jsonify({"episodes": episodes})


@app.route("/api/fetch_info", methods=["POST"])
def fetch_info():
    payload = request.get_json(silent=True) or {}
    url = _normalize_cr_url(payload.get("url") or "")
    etp_rt = (payload.get("etp_rt") or DEFAULT_ETP_RT).strip()

    if "crunchyroll.com" not in url:
        return jsonify({"error": "Please enter a valid Crunchyroll URL."}), 400

    token, etp_ok = _get_cr_access_token(etp_rt)
    series_match = re.search(r"/series/([A-Z0-9]+)", url)
    watch_match = re.search(r"/watch/([A-Z0-9]+)", url)

    if series_match:
        series_id = series_match.group(1)
        seasons_out = []
        title = ""
        if token:
            api_url = (
                f"https://www.crunchyroll.com/content/v2/cms/series/{series_id}/seasons"
                "?force_locale=&preferred_audio_language=ja-JP&locale=en-US"
            )
            status, body = _http_request(
                "GET", api_url, headers={"Authorization": f"Bearer {token}"}
            )
            if status == 200 and body.get("data"):
                for item in body["data"]:
                    if not title:
                        title = item.get("series_title") or ""
                    sid = str(item.get("id") or "")
                    s_num = str(item.get("season_number") or "")
                    s_title = item.get("title") or f"Season {s_num}"
                    ep_count = int(item.get("number_of_episodes") or 0)
                    aud = list(dict.fromkeys(item.get("audio_locales") or []))
                    ep_aud = _fetch_season_audio(sid, token)
                    merged_aud = list(dict.fromkeys(ep_aud + aud))
                    if s_num:
                        seasons_out.append(
                            {
                                "season_id": sid,
                                "season_number": s_num,
                                "title": s_title,
                                "episode_count": ep_count,
                                "audio_locales": merged_aud,
                            }
                        )
                seasons_out.sort(
                    key=lambda s: int(s["season_number"])
                    if s["season_number"].isdigit()
                    else 999
                )

        return jsonify(
            {
                "type": "series",
                "title": title,
                "seasons": seasons_out,
                "audio_locales": [],
            }
        )

    if watch_match:
        ep_id = watch_match.group(1)
        title = ""
        aud: list[str] = []
        if token:
            api_url = (
                f"https://www.crunchyroll.com/content/v2/cms/objects/{ep_id}"
                "?ratings=true&preferred_audio_language=ja-JP&locale=en-US"
            )
            status, body = _http_request(
                "GET", api_url, headers={"Authorization": f"Bearer {token}"}
            )
            if status == 200 and body.get("data"):
                item = body["data"][0]
                ep_meta = item.get("episode_metadata") or {}
                series_title = ep_meta.get("series_title") or ""
                s_num = ep_meta.get("season_number")
                e_num = ep_meta.get("episode_number")
                ep_title = item.get("title") or ""
                if series_title and s_num is not None and e_num is not None:
                    title = f"{series_title} S{s_num}E{e_num}" + (
                        f" - {ep_title}" if ep_title else ""
                    )
                else:
                    title = ep_title
                versions = ep_meta.get("versions") or []
                aud = [v.get("audio_locale") for v in versions if v.get("audio_locale")]
                if not aud and ep_meta.get("audio_locale"):
                    aud = [ep_meta["audio_locale"]]
                aud = list(dict.fromkeys(aud))

        return jsonify(
            {
                "type": "episode",
                "title": title,
                "seasons": [],
                "audio_locales": aud,
            }
        )

    return jsonify({"type": "episode", "title": "", "seasons": [], "audio_locales": []})


def _run_download(task_id: str, command: list[str]) -> None:
    task = download_tasks[task_id]
    existing_mkvs = set(glob.glob(str(BASE_DIR / "**" / "*.mkv"), recursive=True))
    start_time = time.time()
    recent_lines: collections.deque[str] = collections.deque(maxlen=15)

    sub_env = os.environ.copy()
    sub_env["PATH"] = f"{BASE_DIR}{os.pathsep}{BASE_DIR.parent}{os.pathsep}{sub_env.get('PATH', '')}"

    try:
        process = subprocess.Popen(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
            cwd=str(BASE_DIR),
            env=sub_env,
        )
        assert process.stdout is not None
        for line in process.stdout:
            for part in re.split(r"[\r\n]+", line):
                part = part.strip()
                if not part:
                    continue
                task["status"] = part[:200]
                recent_lines.append(part[:200])
                match = re.search(r"(\d+(?:\.\d+)?)%", part)
                if match:
                    task["percent"] = round(float(match.group(1)))
        process.wait()

        if process.returncode != 0:
            task["status"] = f"Downloader failed (exit code {process.returncode})."
            logs_str = "\n".join(recent_lines)
            if "getEpisodeInfo" in logs_str and "index out of range" in logs_str:
                logs_str += (
                    "\n\nHint: Crunchyroll returned no matching track — either the selected "
                    "Audio Language is not available for this episode (try ja-JP or ALL), "
                    "or your etp-rt cookie is expired."
                )
            task["logs"] = logs_str
        else:
            current_mkvs = set(glob.glob(str(BASE_DIR / "**" / "*.mkv"), recursive=True))
            new_mkvs = sorted(current_mkvs - existing_mkvs, key=os.path.getmtime)
            if not new_mkvs:
                new_mkvs = sorted(
                    [f for f in current_mkvs if os.path.getmtime(f) >= start_time - 1],
                    key=os.path.getmtime,
                )
            if new_mkvs:
                task["files"] = [
                    {
                        "name": os.path.basename(f),
                        "size": os.path.getsize(f),
                        "path": f,
                    }
                    for f in new_mkvs
                ]
                task["percent"] = 100
                task["success"] = True
                task["status"] = f"Ready! {len(new_mkvs)} file(s) downloaded."
            else:
                task["status"] = "Download finished, but no MKV file was found."
                task["logs"] = "\n".join(recent_lines)
    except Exception as exc:
        task["status"] = f"Error: {exc}"
    finally:
        task["done"] = True


@app.route("/api/start_download", methods=["POST"])
def start_download():
    payload = request.get_json(silent=True) or {}
    url = _normalize_cr_url(payload.get("url") or "")
    etp_rt = (payload.get("etp_rt") or DEFAULT_ETP_RT).strip()
    quality = (payload.get("quality") or "480p").strip()
    season = (payload.get("season") or "").strip()
    audio_langs = payload.get("audio_langs") or ["ja-JP"]
    if isinstance(audio_langs, list):
        audio_arg = ",".join(audio_langs) if audio_langs else "ja-JP"
    else:
        audio_arg = str(audio_langs).strip() or "ja-JP"

    if "crunchyroll.com" not in url:
        return jsonify({"error": "Invalid Crunchyroll URL."}), 400
    if not os.path.exists(BINARY):
        return jsonify({"error": f"Downloader binary not found at {BINARY}"}), 500

    command = [
        BINARY,
        "--url",
        url,
        "--etp-rt",
        etp_rt,
        "--video-quality",
        quality,
        "--audio-lang",
        audio_arg,
    ]
    if "/series/" in url and season and season != "ALL":
        command.extend(["--season", season])

    task_id = uuid.uuid4().hex[:12]
    download_tasks[task_id] = {
        "percent": 0,
        "status": "Starting...",
        "done": False,
        "success": False,
        "files": [],
        "logs": "",
    }
    thread = threading.Thread(target=_run_download, args=(task_id, command), daemon=True)
    thread.start()
    return jsonify({"task_id": task_id})


@app.route("/api/progress/<task_id>", methods=["GET"])
def get_progress(task_id: str):
    task = download_tasks.get(task_id)
    if not task:
        return jsonify({"error": "Task not found"}), 404
    return jsonify(
        {
            "percent": task["percent"],
            "status": task["status"],
            "done": task["done"],
            "success": task["success"],
            "logs": task["logs"],
            "files": [
                {"index": i, "name": f["name"], "size": f["size"]}
                for i, f in enumerate(task["files"])
                if os.path.exists(f["path"])
            ],
        }
    )


@app.route("/download/<task_id>/<int:file_idx>", methods=["GET"])
def download_file(task_id: str, file_idx: int):
    task = download_tasks.get(task_id)
    if not task or file_idx < 0 or file_idx >= len(task["files"]):
        return "File not found.", 404
    filepath = task["files"][file_idx]["path"]
    if not os.path.exists(filepath):
        return "File was already removed.", 404
    return send_file(filepath, as_attachment=True)


@app.route("/api/delete/<task_id>/<int:file_idx>", methods=["POST"])
def delete_file(task_id: str, file_idx: int):
    task = download_tasks.get(task_id)
    if not task or file_idx < 0 or file_idx >= len(task["files"]):
        return jsonify({"error": "File not found"}), 404
    filepath = task["files"][file_idx]["path"]
    try:
        if os.path.exists(filepath):
            os.remove(filepath)
        parent = os.path.dirname(filepath)
        if parent and os.path.abspath(parent) != str(BASE_DIR):
            if os.path.exists(parent) and not os.listdir(parent):
                os.rmdir(parent)
        return jsonify({"deleted": True})
    except OSError as exc:
        return jsonify({"error": str(exc)}), 500


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 5000)))
:: ===INDEX_HTML_START===
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Crunchyroll Downloader</title>
    <style>
        :root {
            --bg: #0e1015;
            --card: #171a23;
            --card-2: #1f2430;
            --border: #2c3242;
            --accent: #f47521;
            --accent-hover: #ff8533;
            --text: #f3f4f6;
            --muted: #9ca3af;
            --success: #22c55e;
            --danger: #ef4444;
        }
        * { box-sizing: border-box; }
        body {
            margin: 0;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Inter, sans-serif;
            background: radial-gradient(circle at top, #1b1e2b 0%, var(--bg) 60%);
            color: var(--text);
            min-height: 100vh;
            padding: 28px 16px;
        }
        .wrap { max-width: 860px; margin: 0 auto; }
        .header { text-align: center; margin-bottom: 22px; }
        .header h1 {
            margin: 0 0 6px;
            font-size: 28px;
            color: var(--accent);
            letter-spacing: -0.4px;
        }
        .header p { margin: 0; color: var(--muted); font-size: 14px; }
        .card {
            background: var(--card);
            border: 1px solid var(--border);
            border-radius: 14px;
            padding: 22px;
            box-shadow: 0 18px 40px rgba(0, 0, 0, 0.35);
            margin-bottom: 18px;
        }
        .field { margin-bottom: 16px; }
        label {
            display: block;
            font-size: 12px;
            font-weight: 700;
            color: var(--muted);
            margin-bottom: 7px;
            text-transform: uppercase;
            letter-spacing: 0.5px;
        }
        .input-row { display: flex; gap: 10px; }
        input[type="text"] {
            width: 100%;
            background: var(--card-2);
            color: var(--text);
            border: 1px solid var(--border);
            border-radius: 9px;
            padding: 11px 14px;
            font-size: 14px;
            outline: none;
            transition: border-color 0.2s;
        }
        input:focus { border-color: var(--accent); }
        .btn {
            border: none;
            border-radius: 9px;
            padding: 11px 18px;
            font-size: 14px;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.15s ease;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
            white-space: nowrap;
        }
        .btn-primary { background: var(--accent); color: #fff; }
        .btn-primary:hover:not(:disabled) { background: var(--accent-hover); }
        .btn-secondary { background: var(--card-2); color: var(--text); border: 1px solid var(--border); }
        .btn-secondary:hover:not(:disabled) { border-color: var(--accent); }
        .btn-success { background: var(--success); color: #052e16; text-decoration: none; }
        .btn-danger { background: rgba(239, 68, 68, 0.15); color: #fca5a5; border: 1px solid rgba(239, 68, 68, 0.35); }
        .btn:disabled { opacity: 0.5; cursor: not-allowed; }
        .btn-full { width: 100%; padding: 13px; font-size: 15px; }

        /* Search Results Poster Grid */
        .search-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(145px, 1fr));
            gap: 12px;
            margin-top: 14px;
        }
        .anime-card {
            background: var(--card-2);
            border: 1px solid var(--border);
            border-radius: 10px;
            overflow: hidden;
            cursor: pointer;
            transition: transform 0.15s ease, border-color 0.15s ease;
            display: flex;
            flex-direction: column;
        }
        .anime-card:hover {
            transform: translateY(-3px);
            border-color: var(--accent);
        }
        .anime-card img {
            width: 100%;
            aspect-ratio: 2 / 3;
            object-fit: cover;
            background: #11131a;
            display: block;
        }
        .anime-card-body { padding: 9px 10px; }
        .anime-card-title {
            font-size: 13px;
            font-weight: 600;
            line-height: 1.3;
            display: -webkit-box;
            -webkit-line-clamp: 2;
            -webkit-box-orient: vertical;
            overflow: hidden;
        }
        .anime-card-meta {
            font-size: 11px;
            color: var(--muted);
            margin-top: 4px;
        }

        /* Episode Grid */
        .ep-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(190px, 1fr));
            gap: 10px;
            max-height: 310px;
            overflow-y: auto;
            padding-right: 4px;
            margin-top: 10px;
        }
        .ep-card {
            background: var(--card-2);
            border: 1px solid var(--border);
            border-radius: 9px;
            overflow: hidden;
            cursor: pointer;
            transition: border-color 0.15s ease;
        }
        .ep-card:hover { border-color: var(--accent); }
        .ep-card.active {
            border-color: var(--accent);
            background: rgba(244, 117, 33, 0.15);
        }
        .ep-card img {
            width: 100%;
            aspect-ratio: 16 / 9;
            object-fit: cover;
            background: #11131a;
            display: block;
        }
        .ep-card-body { padding: 8px 10px; }
        .ep-num { font-size: 11px; font-weight: 700; color: var(--accent); }
        .ep-title {
            font-size: 12px;
            font-weight: 500;
            margin-top: 2px;
            display: -webkit-box;
            -webkit-line-clamp: 2;
            -webkit-box-orient: vertical;
            overflow: hidden;
        }

        .chips { display: flex; flex-wrap: wrap; gap: 8px; }
        .chip {
            background: var(--card-2);
            color: var(--text);
            border: 1px solid var(--border);
            border-radius: 999px;
            padding: 8px 14px;
            font-size: 13px;
            font-weight: 500;
            cursor: pointer;
            transition: all 0.15s ease;
            user-select: none;
        }
        .chip:hover { border-color: var(--accent); }
        .chip.active {
            background: rgba(244, 117, 33, 0.18);
            border-color: var(--accent);
            color: #ffb27d;
        }
        .title-badge {
            display: inline-flex;
            align-items: center;
            gap: 8px;
            background: rgba(244, 117, 33, 0.12);
            border: 1px solid rgba(244, 117, 33, 0.35);
            color: #ffb27d;
            padding: 8px 12px;
            border-radius: 8px;
            font-size: 14px;
            font-weight: 600;
            margin-bottom: 16px;
        }
        .progress-track {
            width: 100%;
            height: 14px;
            background: var(--card-2);
            border-radius: 999px;
            overflow: hidden;
            margin: 12px 0;
            border: 1px solid var(--border);
        }
        .progress-fill {
            height: 100%;
            width: 0%;
            background: linear-gradient(90deg, var(--accent), #ff9e44);
            transition: width 0.3s ease;
        }
        .status-line { font-size: 13px; color: var(--muted); word-break: break-word; }
        .file-item {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 12px;
            padding: 12px 14px;
            background: var(--card-2);
            border: 1px solid var(--border);
            border-radius: 10px;
            margin-top: 10px;
            flex-wrap: wrap;
        }
        .file-meta { font-size: 14px; font-weight: 500; word-break: break-all; }
        .file-size { font-size: 12px; color: var(--muted); margin-top: 2px; }
        .file-actions { display: flex; gap: 8px; }
        .error-box {
            background: rgba(239, 68, 68, 0.12);
            border: 1px solid rgba(239, 68, 68, 0.35);
            color: #fca5a5;
            padding: 12px 14px;
            border-radius: 9px;
            font-size: 13px;
            white-space: pre-wrap;
            margin-top: 12px;
        }
        .hidden { display: none; }
    </style>
</head>
<body>
<div class="wrap">
    <div class="header">
        <h1>Crunchyroll Downloader</h1>
        <p>Search anime with posters, pick an episode or whole season, and download MKV directly</p>
    </div>

    <!-- Search Card -->
    <div class="card">
        <div class="field">
            <label for="etp_rt">Crunchyroll etp-rt Cookie</label>
            <input type="text" id="etp_rt" placeholder="Paste your etp_rt cookie" value="{{ default_etp_rt }}">
        </div>

        <div class="field">
            <label for="searchQuery">Search Anime</label>
            <div class="input-row">
                <input type="text" id="searchQuery" placeholder="Search e.g. Solo Leveling, One Piece, Demon Slayer..." onkeydown="if(event.key==='Enter') searchAnime()">
                <button class="btn btn-primary" id="searchBtn" onclick="searchAnime()">Search</button>
            </div>
        </div>

        <div id="searchError" class="error-box hidden"></div>
        <div id="searchResults" class="search-grid hidden"></div>

        <div class="field" style="margin-top:16px; margin-bottom:0;">
            <label for="url">Or Paste Direct Crunchyroll URL</label>
            <div class="input-row">
                <input type="text" id="url" placeholder="https://www.crunchyroll.com/series/... or /watch/...">
                <button class="btn btn-secondary" id="fetchBtn" onclick="fetchInfo()">Fetch Info</button>
            </div>
        </div>
    </div>

    <!-- Options Card -->
    <div class="card hidden" id="optionsSection">
        <div id="mediaTitle" class="title-badge hidden"></div>

        <div class="field hidden" id="seasonField">
            <label>Season</label>
            <div class="chips" id="seasonChips"></div>
        </div>

        <div class="field hidden" id="episodeField">
            <label>Download Scope</label>
            <div class="chips" style="margin-bottom:8px;">
                <div class="chip active" id="wholeSeasonChip" onclick="selectWholeSeason()">Download Whole Season</div>
            </div>
            <div id="episodesLoading" class="status-line hidden">Loading episodes...</div>
            <div id="episodeGrid" class="ep-grid hidden"></div>
        </div>

        <div class="field">
            <label>Video Quality</label>
            <div class="chips" id="qualityChips">
                <div class="chip" data-q="1080p" onclick="selectQuality('1080p')">1080p FHD</div>
                <div class="chip" data-q="720p" onclick="selectQuality('720p')">720p HD</div>
                <div class="chip active" data-q="480p" onclick="selectQuality('480p')">480p SD</div>
            </div>
        </div>

        <div class="field">
            <label>Audio Language(s)</label>
            <div class="chips" id="audioChips"></div>
        </div>

        <button class="btn btn-primary btn-full" id="startBtn" onclick="startDownload()">Start Download</button>
        <div id="fetchError" class="error-box hidden"></div>
    </div>

    <!-- Progress Card -->
    <div class="card hidden" id="progressCard">
        <div style="display:flex; justify-content:space-between; align-items:center;">
            <strong>Download Status</strong>
            <span id="percentText" style="font-weight:700; color:var(--accent);">0%</span>
        </div>
        <div class="progress-track"><div class="progress-fill" id="progressFill"></div></div>
        <div class="status-line" id="statusText">Starting...</div>
        <div id="logsBox" class="error-box hidden"></div>
        <div id="filesList"></div>
    </div>
</div>

<script>
const LOCALE_NAMES = {
    "hi-IN": "Hindi (hi-IN)",
    "en-US": "English (en-US)",
    "en-IN": "English IN (en-IN)",
    "ja-JP": "Japanese (ja-JP)",
    "ta-IN": "Tamil (ta-IN)",
    "te-IN": "Telugu (te-IN)",
    "es-419": "Spanish LA (es-419)",
    "es-ES": "Spanish ES (es-ES)",
    "pt-BR": "Portuguese (pt-BR)",
    "fr-FR": "French (fr-FR)",
    "de-DE": "German (de-DE)",
    "it-IT": "Italian (it-IT)",
    "ru-RU": "Russian (ru-RU)",
    "ar-SA": "Arabic (ar-SA)",
    "ko-KR": "Korean (ko-KR)",
    "zh-CN": "Chinese (zh-CN)",
    "id-ID": "Indonesian (id-ID)",
    "ALL": "All Audio (ALL)"
};

let state = {
    type: "episode",
    seriesUrl: "",
    seasons: [],
    selectedSeason: "",
    selectedEpisodeUrl: "",
    selectedQuality: "480p",
    selectedAudio: ["ja-JP"],
    taskId: null
};

const savedEtp = localStorage.getItem("cr_etp_rt");
if (savedEtp) document.getElementById("etp_rt").value = savedEtp;
document.getElementById("etp_rt").addEventListener("change", (e) => {
    localStorage.setItem("cr_etp_rt", e.target.value.trim());
});

function formatBytes(bytes) {
    const units = ["B", "KB", "MB", "GB"];
    let i = 0;
    while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
    return `${bytes.toFixed(1)} ${units[i]}`;
}

function selectQuality(q) {
    state.selectedQuality = q;
    document.querySelectorAll("#qualityChips .chip").forEach(el => {
        el.classList.toggle("active", el.dataset.q === q);
    });
}

function renderAudioChips(locales) {
    const list = (locales && locales.length) ? [...locales] : ["ja-JP", "en-US", "hi-IN", "ta-IN", "te-IN"];
    if (!list.includes("ALL")) list.push("ALL");

    const valid = state.selectedAudio.filter(a => list.includes(a));
    state.selectedAudio = valid.length ? valid : [list[0]];

    const container = document.getElementById("audioChips");
    container.innerHTML = "";
    list.forEach(code => {
        const chip = document.createElement("div");
        chip.className = "chip" + (state.selectedAudio.includes(code) ? " active" : "");
        chip.innerText = LOCALE_NAMES[code] || code;
        chip.onclick = () => {
            if (state.selectedAudio.includes(code)) {
                state.selectedAudio = state.selectedAudio.filter(x => x !== code);
            } else {
                state.selectedAudio.push(code);
            }
            chip.classList.toggle("active");
        };
        container.appendChild(chip);
    });
}

async function searchAnime() {
    const query = document.getElementById("searchQuery").value.trim();
    const etp_rt = document.getElementById("etp_rt").value.trim();
    const errBox = document.getElementById("searchError");
    const grid = document.getElementById("searchResults");
    errBox.classList.add("hidden");

    if (!query) return;
    const btn = document.getElementById("searchBtn");
    btn.disabled = true;
    btn.innerText = "Searching...";

    try {
        const res = await fetch("/api/search", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ query, etp_rt })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error || "Search failed.");

        grid.innerHTML = "";
        if (!data.results || !data.results.length) {
            errBox.innerText = "No anime found for that search.";
            errBox.classList.remove("hidden");
            grid.classList.add("hidden");
            return;
        }

        data.results.forEach(item => {
            const card = document.createElement("div");
            card.className = "anime-card";
            const imgHtml = item.poster ? `<img src="${item.poster}" alt="">` : `<div style="aspect-ratio:2/3;background:#11131a;"></div>`;
            const meta = [
                item.season_count ? `${item.season_count}S` : "",
                item.episode_count ? `${item.episode_count} Eps` : ""
            ].filter(Boolean).join(" • ");
            card.innerHTML = `
                ${imgHtml}
                <div class="anime-card-body">
                    <div class="anime-card-title">${item.title}</div>
                    <div class="anime-card-meta">${meta}</div>
                </div>
            `;
            card.onclick = () => {
                document.getElementById("url").value = item.url;
                fetchInfo();
                document.getElementById("optionsSection").scrollIntoView({ behavior: "smooth" });
            };
            grid.appendChild(card);
        });
        grid.classList.remove("hidden");
    } catch (err) {
        errBox.innerText = err.message;
        errBox.classList.remove("hidden");
    } finally {
        btn.disabled = false;
        btn.innerText = "Search";
    }
}

function selectWholeSeason() {
    state.selectedEpisodeUrl = "";
    document.getElementById("wholeSeasonChip").classList.add("active");
    document.querySelectorAll("#episodeGrid .ep-card").forEach(el => el.classList.remove("active"));
    document.getElementById("startBtn").innerText =
        state.selectedSeason === "ALL" ? "Download All Seasons" : `Download Season ${state.selectedSeason}`;
}

async function loadSeasonEpisodes(seasonObj) {
    const epField = document.getElementById("episodeField");
    const epGrid = document.getElementById("episodeGrid");
    const epLoading = document.getElementById("episodesLoading");

    if (!seasonObj || !seasonObj.season_id) {
        epGrid.classList.add("hidden");
        return;
    }

    epField.classList.remove("hidden");
    epGrid.classList.add("hidden");
    epLoading.classList.remove("hidden");
    epGrid.innerHTML = "";

    try {
        const res = await fetch("/api/season_episodes", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                season_id: seasonObj.season_id,
                etp_rt: document.getElementById("etp_rt").value.trim()
            })
        });
        const data = await res.json();
        const eps = data.episodes || [];
        if (eps.length) {
            eps.forEach(ep => {
                const card = document.createElement("div");
                card.className = "ep-card";
                const thumb = ep.thumbnail ? `<img src="${ep.thumbnail}" alt="">` : "";
                card.innerHTML = `
                    ${thumb}
                    <div class="ep-card-body">
                        <div class="ep-num">Episode ${ep.episode_number}</div>
                        <div class="ep-title">${ep.title}</div>
                    </div>
                `;
                card.onclick = () => {
                    state.selectedEpisodeUrl = ep.url;
                    document.getElementById("wholeSeasonChip").classList.remove("active");
                    document.querySelectorAll("#episodeGrid .ep-card").forEach(el => el.classList.remove("active"));
                    card.classList.add("active");
                    if (ep.audio_locales && ep.audio_locales.length) {
                        renderAudioChips(ep.audio_locales);
                    }
                    document.getElementById("startBtn").innerText = `Download Episode ${ep.episode_number}`;
                };
                epGrid.appendChild(card);
            });
            epGrid.classList.remove("hidden");
        }
    } finally {
        epLoading.classList.add("hidden");
    }
}

function selectSeason(seasonNum) {
    state.selectedSeason = seasonNum;
    state.selectedEpisodeUrl = "";
    document.querySelectorAll("#seasonChips .chip").forEach(el => {
        el.classList.toggle("active", el.dataset.s === seasonNum);
    });
    if (seasonNum === "ALL") {
        const allAud = [...new Set(state.seasons.flatMap(s => s.audio_locales || []))];
        renderAudioChips(allAud);
        document.getElementById("episodeField").classList.add("hidden");
        document.getElementById("startBtn").innerText = "Download All Seasons";
    } else {
        const matched = state.seasons.find(s => s.season_number === seasonNum);
        renderAudioChips(matched ? matched.audio_locales : []);
        selectWholeSeason();
        loadSeasonEpisodes(matched);
    }
}

async function fetchInfo() {
    const url = document.getElementById("url").value.trim();
    const etp_rt = document.getElementById("etp_rt").value.trim();
    localStorage.setItem("cr_etp_rt", etp_rt);

    const errBox = document.getElementById("fetchError");
    errBox.classList.add("hidden");

    const btn = document.getElementById("fetchBtn");
    btn.disabled = true;
    btn.innerText = "Fetching...";

    try {
        const res = await fetch("/api/fetch_info", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ url, etp_rt })
        });
        const data = await res.json();
        if (!res.ok) throw new Error(data.error || "Failed to fetch info.");

        state.type = data.type;
        state.seriesUrl = url;
        state.seasons = data.seasons || [];
        state.selectedEpisodeUrl = "";

        const titleEl = document.getElementById("mediaTitle");
        if (data.title) {
            titleEl.innerText = (data.type === "series" ? "Series: " : "Episode: ") + data.title;
            titleEl.classList.remove("hidden");
        } else {
            titleEl.classList.add("hidden");
        }

        const seasonField = document.getElementById("seasonField");
        const seasonChips = document.getElementById("seasonChips");
        seasonChips.innerHTML = "";

        if (data.type === "series") {
            seasonField.classList.remove("hidden");
            const seasonsList = state.seasons.length
                ? state.seasons
                : [{ season_id: "", season_number: "1", title: "Season 1", episode_count: 0, audio_locales: [] }];

            seasonsList.forEach(s => {
                const chip = document.createElement("div");
                chip.className = "chip";
                chip.dataset.s = s.season_number;
                const eps = s.episode_count ? ` (${s.episode_count} eps)` : "";
                chip.innerText = `S${s.season_number}: ${s.title}${eps}`;
                chip.onclick = () => selectSeason(s.season_number);
                seasonChips.appendChild(chip);
            });

            if (seasonsList.length > 1) {
                const allChip = document.createElement("div");
                allChip.className = "chip";
                allChip.dataset.s = "ALL";
                allChip.innerText = "All Seasons";
                allChip.onclick = () => selectSeason("ALL");
                seasonChips.appendChild(allChip);
            }
            selectSeason(seasonsList[0].season_number);
        } else {
            seasonField.classList.add("hidden");
            document.getElementById("episodeField").classList.add("hidden");
            state.selectedSeason = "";
            renderAudioChips(data.audio_locales || []);
            document.getElementById("startBtn").innerText = "Start Download";
        }

        document.getElementById("optionsSection").classList.remove("hidden");
    } catch (err) {
        errBox.innerText = err.message;
        errBox.classList.remove("hidden");
    } finally {
        btn.disabled = false;
        btn.innerText = "Fetch Info";
    }
}

async function startDownload() {
    const startBtn = document.getElementById("startBtn");
    const prevText = startBtn.innerText;
    startBtn.disabled = true;
    startBtn.innerText = "Downloading...";

    const targetUrl = state.selectedEpisodeUrl || document.getElementById("url").value.trim();
    const targetSeason = state.selectedEpisodeUrl ? "" : state.selectedSeason;

    document.getElementById("progressCard").classList.remove("hidden");
    document.getElementById("filesList").innerHTML = "";
    document.getElementById("logsBox").classList.add("hidden");
    document.getElementById("progressFill").style.width = "0%";
    document.getElementById("percentText").innerText = "0%";
    document.getElementById("statusText").innerText = "Starting...";

    const res = await fetch("/api/start_download", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            url: targetUrl,
            etp_rt: document.getElementById("etp_rt").value.trim(),
            quality: state.selectedQuality,
            season: targetSeason,
            audio_langs: state.selectedAudio
        })
    });
    const data = await res.json();
    if (!res.ok) {
        document.getElementById("statusText").innerText = data.error || "Failed to start.";
        startBtn.disabled = false;
        startBtn.innerText = prevText;
        return;
    }
    state.taskId = data.task_id;
    pollProgress(prevText);
}

async function deleteFile(idx, rowId) {
    await fetch(`/api/delete/${state.taskId}/${idx}`, { method: "POST" });
    const row = document.getElementById(rowId);
    if (row) row.remove();
}

async function pollProgress(btnLabel) {
    const res = await fetch(`/api/progress/${state.taskId}`);
    const data = await res.json();

    document.getElementById("statusText").innerText = data.status || "";
    if (data.percent !== undefined && data.percent !== null) {
        document.getElementById("progressFill").style.width = data.percent + "%";
        document.getElementById("percentText").innerText = data.percent + "%";
    }

    if (data.done) {
        const startBtn = document.getElementById("startBtn");
        startBtn.disabled = false;
        startBtn.innerText = btnLabel || "Start Download";

        if (data.success && data.files && data.files.length) {
            const list = document.getElementById("filesList");
            list.innerHTML = "";
            data.files.forEach(f => {
                const rowId = `file-row-${f.index}`;
                const item = document.createElement("div");
                item.className = "file-item";
                item.id = rowId;
                item.innerHTML = `
                    <div>
                        <div class="file-meta">${f.name}</div>
                        <div class="file-size">${formatBytes(f.size)}</div>
                    </div>
                    <div class="file-actions">
                        <a class="btn btn-success" href="/download/${state.taskId}/${f.index}">Download MKV</a>
                        <button class="btn btn-danger" onclick="deleteFile(${f.index}, '${rowId}')">Delete</button>
                    </div>
                `;
                list.appendChild(item);
            });
        } else if (data.logs) {
            const logsBox = document.getElementById("logsBox");
            logsBox.innerText = data.logs;
            logsBox.classList.remove("hidden");
        }
    } else {
        setTimeout(() => pollProgress(btnLabel), 1000);
    }
}
</script>
</body>
</html>
