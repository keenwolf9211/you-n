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
if exist "ffmpeg.exe" goto :ffmpeg_ok
if exist "..\ffmpeg.exe" goto :ffmpeg_ok
echo [3/6] Downloading FFmpeg for Windows...
curl -L -s -o ffmpeg.zip "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip"
if exist "ffmpeg.zip" python -c "import zipfile, shutil, pathlib; zipfile.ZipFile('ffmpeg.zip').extractall('ffmpeg_tmp'); exes = list(pathlib.Path('ffmpeg_tmp').rglob('ffmpeg.exe')); exes and shutil.copy2(exes[0], 'ffmpeg.exe')"
if exist "ffmpeg.zip" del /f /q "ffmpeg.zip"
if exist "ffmpeg_tmp" rmdir /s /q "ffmpeg_tmp"
goto :ffmpeg_done
:ffmpeg_ok
echo [3/6] ffmpeg.exe is already present.
:ffmpeg_done

:: 4. Check / Download Crunchyroll Downloader
if exist "crunchyroll-downloader.exe" goto :crdl_ok
if exist "..\crunchyroll-downloader.exe" goto :crdl_ok
echo [4/6] Downloading crunchyroll-downloader.exe...
python -c "import re, shutil, urllib.request, zipfile, pathlib; h={'User-Agent':'Mozilla/5.0'}; r=urllib.request.urlopen(urllib.request.Request('https://github.com/CuteTenshii/crunchyroll-downloader/releases/latest', headers=h), timeout=20); tag=r.geturl().rstrip('/').split('/')[-1]; html=urllib.request.urlopen(urllib.request.Request('https://github.com/CuteTenshii/crunchyroll-downloader/releases/expanded_assets/'+tag, headers=h), timeout=20).read().decode('utf-8','ignore'); m=re.findall(r'href=\x22(/CuteTenshii/crunchyroll-downloader/releases/download/[^\x22]+)\x22', html); w=[u for u in m if re.search(r'windows|win64|win', u, re.I) and re.search(r'\.(exe|zip)$', u, re.I)]; url='https://github.com'+w[0] if w else ''; print('Asset:', url); url and urllib.request.urlretrieve(url, 'cr_asset'); url.lower().endswith('.zip') and (zipfile.ZipFile('cr_asset').extractall('cr_tmp'), shutil.copy2(list(pathlib.Path('cr_tmp').rglob('*.exe'))[0], 'crunchyroll-downloader.exe')) if url else None; (not url.lower().endswith('.zip') and url) and shutil.move('cr_asset', 'crunchyroll-downloader.exe')"
if exist "cr_asset" del /f /q "cr_asset"
if exist "cr_tmp" rmdir /s /q "cr_tmp"
if not exist "crunchyroll-downloader.exe" echo [WARNING] Failed to download crunchyroll-downloader.exe!
goto :crdl_done
:crdl_ok
echo [4/6] crunchyroll-downloader.exe is already present.
:crdl_done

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
python -c "import time; time.sleep(3)"
if not exist "cloudflared.exe" exit /b 0
del /f /q "cloudflared.log" >nul 2>&1
start "Cloudflare Tunnel" /b cmd /c "cloudflared.exe tunnel --url http://localhost:5000 --logfile cloudflared.log"
python -c "import os, re, time, urllib.parse, urllib.request; cf=''; [((cf:=re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()).group(0)) if os.path.exists('cloudflared.log') and re.search(r'https://[a-z0-9-]+\.trycloudflare\.com', open('cloudflared.log', errors='ignore').read()) else time.sleep(2)) for _ in range(15) if not cf]; print('Cloudflare URL:', cf); tok=os.environ.get('TELEGRAM_BOT_TOKEN','').strip(); cid=os.environ.get('TELEGRAM_CHAT_ID','').strip(); ts=os.environ.get('TAILSCALE_IP','').strip(); msg='Crunchyroll Web UI is Ready!\nCloudflare URL: '+cf+('\nTailscale URL: http://'+ts+':5000\nRDP: '+ts+' (User: RDP)' if ts else ''); (urllib.request.urlopen(urllib.request.Request('https://api.telegram.org/bot'+tok+'/sendMessage', data=urllib.parse.urlencode({'chat_id':cid,'text':msg}).encode())) and print('Sent link to Telegram!')) if (tok and cid and cf) else None"
exit /b 0

:interactive_mode
start "Crunchyroll Web UI" /min cmd /c "python app.py"
python -c "import time; time.sleep(2)"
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


def _get_binary() -> str:
    local = BASE_DIR / _BIN_NAME
    if local.exists():
        return str(local)
    parent = BASE_DIR.parent / _BIN_NAME
    if parent.exists():
        return str(parent)
    return str(local)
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
        f"?q={urllib.parse.quote(query)}&n=16&type=series,movie_listing&ratings=true&locale=en-US"
    )
    status, body = _http_request("GET", api_url, headers={"Authorization": f"Bearer {token}"})
    if status != 200:
        return jsonify({"error": f"Crunchyroll search failed (HTTP {status})."}), 502

    results = []
    for group in body.get("data") or []:
        for item in group.get("items") or []:
            item_type = item.get("type")
            if item_type not in ("series", "movie_listing", None):
                continue
            sid = item.get("id") or ""
            slug = item.get("slug_title") or "series"
            meta = item.get("series_metadata") or {}
            is_film = item_type == "movie_listing"
            results.append(
                {
                    "id": sid,
                    "type": "film" if is_film else "series",
                    "title": item.get("title") or "",
                    "url": f"https://www.crunchyroll.com/series/{sid}/{slug}",
                    "poster": _pick_image(item.get("images") or {}, "poster_tall", 360),
                    "season_count": 0 if is_film else (meta.get("season_count") or 0),
                    "episode_count": 0 if is_film else (meta.get("episode_count") or 0),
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

            # Fallback for anime films / movie_listings under /series/{id}/...
            if not seasons_out:
                movies_url = (
                    f"https://www.crunchyroll.com/content/v2/cms/movie_listings/{series_id}/movies"
                    "?preferred_audio_language=ja-JP&locale=en-US"
                )
                m_status, m_body = _http_request(
                    "GET", movies_url, headers={"Authorization": f"Bearer {token}"}
                )
                if m_status == 200 and m_body.get("data"):
                    movies_out = []
                    film_aud: list[str] = []
                    for mv in m_body["data"]:
                        mv_id = mv.get("id") or ""
                        mv_slug = mv.get("slug_title") or "movie"
                        mv_title = mv.get("title") or title or "Film"
                        if not title:
                            title = mv_title
                        versions = mv.get("versions") or []
                        mv_aud = [v.get("audio_locale") for v in versions if v.get("audio_locale")]
                        if not mv_aud and mv.get("audio_locale"):
                            mv_aud = [mv["audio_locale"]]
                        for a in mv_aud:
                            if a not in film_aud:
                                film_aud.append(a)
                        movies_out.append(
                            {
                                "id": mv_id,
                                "title": mv_title,
                                "url": f"https://www.crunchyroll.com/watch/{mv_id}/{mv_slug}",
                                "thumbnail": _pick_image(mv.get("images") or {}, "thumbnail", 320),
                                "audio_locales": list(dict.fromkeys(mv_aud)),
                            }
                        )
                    return jsonify(
                        {
                            "type": "film",
                            "title": title,
                            "seasons": [],
                            "movies": movies_out,
                            "audio_locales": film_aud,
                        }
                    )

        return jsonify(
            {
                "type": "series" if seasons_out else "film",
                "title": title,
                "seasons": seasons_out,
                "movies": [],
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


def _run_download(task_id: str, commands: list[list[str]]) -> None:
    task = download_tasks[task_id]
    existing_mkvs = set(glob.glob(str(BASE_DIR / "**" / "*.mkv"), recursive=True))
    start_time = time.time()
    recent_lines: collections.deque[str] = collections.deque(maxlen=15)

    sub_env = os.environ.copy()
    sub_env["PATH"] = f"{BASE_DIR}{os.pathsep}{BASE_DIR.parent}{os.pathsep}{sub_env.get('PATH', '')}"

    total_cmds = len(commands)
    try:
        for cmd_idx, command in enumerate(commands, start=1):
            if cmd_idx > 1:
                task["status"] = f"[{cmd_idx}/{total_cmds}] Waiting 20s to avoid Crunchyroll stream limit..."
                time.sleep(20)
            prefix = f"[{cmd_idx}/{total_cmds}] " if total_cmds > 1 else ""
            task["status"] = f"{prefix}Starting..."
            process = subprocess.Popen(
                command,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                bufsize=0,
                cwd=str(BASE_DIR),
                env=sub_env,
            )
            task["process"] = process
            assert process.stdout is not None
            buf = ""
            while True:
                chunk = process.stdout.read(512)
                if not chunk:
                    break
                buf += chunk.decode("utf-8", errors="replace")
                parts = re.split(r"[\r\n]+", buf)
                buf = parts[-1]
                for part in parts[:-1]:
                    part = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", part).strip()
                    if not part:
                        continue
                    task["status"] = f"{prefix}{part[:185]}"
                    recent_lines.append(f"{prefix}{part[:185]}")
                    match = re.search(r"(\d+(?:\.\d+)?)%", part)
                    if match:
                        item_pct = float(match.group(1))
                        overall_pct = ((cmd_idx - 1) * 100.0 + item_pct) / total_cmds
                        task["percent"] = round(overall_pct)
                        if round(item_pct) >= 100 and "mux" not in part.lower():
                            task["status"] = f"{prefix}Finalizing / muxing MKV (ffmpeg)..."
            if buf.strip():
                last_p = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", buf).strip()
                if last_p:
                    task["status"] = f"{prefix}{last_p[:185]}"
                    recent_lines.append(f"{prefix}{last_p[:185]}")
            process.wait()
            if task.get("cancelled"):
                task["status"] = "Download cancelled."
                return

            if process.returncode != 0:
                task["status"] = f"{prefix}Downloader failed (exit code {process.returncode})."
                logs_str = "\n".join(recent_lines)
                if "getEpisodeInfo" in logs_str and "index out of range" in logs_str:
                    logs_str += (
                        "\n\nHint: Crunchyroll returned no matching track — either the selected "
                        "Audio Language is not available for this episode (try ja-JP or ALL), "
                        "or your etp-rt cookie is expired."
                    )
                task["logs"] = logs_str
                return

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
    raw_urls = payload.get("urls") or []
    urls = [_normalize_cr_url(u) for u in raw_urls if isinstance(u, str) and "crunchyroll.com" in u]

    etp_rt = (payload.get("etp_rt") or DEFAULT_ETP_RT).strip()
    quality = (payload.get("quality") or "480p").strip()

    raw_seasons = payload.get("seasons") or []
    if not raw_seasons and payload.get("season"):
        raw_seasons = [payload.get("season")]
    seasons = [str(s).strip() for s in raw_seasons if str(s).strip()]

    audio_langs = payload.get("audio_langs") or ["ja-JP"]
    if isinstance(audio_langs, list):
        audio_arg = ",".join(audio_langs) if audio_langs else "ja-JP"
    else:
        audio_arg = str(audio_langs).strip() or "ja-JP"

    binary_path = _get_binary()
    if not urls and "crunchyroll.com" not in url:
        return jsonify({"error": "Invalid Crunchyroll URL."}), 400
    if not os.path.exists(binary_path):
        return jsonify({"error": f"Downloader binary not found at {binary_path}"}), 500

    commands: list[list[str]] = []
    if urls:
        for ep_url in urls:
            commands.append(
                [
                    binary_path,
                    "--url",
                    ep_url,
                    "--etp-rt",
                    etp_rt,
                    "--video-quality",
                    quality,
                    "--audio-lang",
                    audio_arg,
                ]
            )
    elif "/series/" in url and seasons and "ALL" not in seasons:
        for s_num in seasons:
            commands.append(
                [
                    binary_path,
                    "--url",
                    url,
                    "--etp-rt",
                    etp_rt,
                    "--video-quality",
                    quality,
                    "--audio-lang",
                    audio_arg,
                    "--download-delay",
                    "30s",
                    "--season",
                    s_num,
                ]
            )
    else:
        cmd = [
            binary_path,
            "--url",
            url,
            "--etp-rt",
            etp_rt,
            "--video-quality",
            quality,
            "--audio-lang",
            audio_arg,
        ]
        if "/series/" in url:
            cmd.extend(["--download-delay", "30s"])
        commands.append(cmd)

    task_id = uuid.uuid4().hex[:12]
    download_tasks[task_id] = {
        "percent": 0,
        "status": "Starting...",
        "done": False,
        "success": False,
        "files": [],
        "logs": "",
    }
    thread = threading.Thread(target=_run_download, args=(task_id, commands), daemon=True)
    thread.start()
    return jsonify({"task_id": task_id})


@app.route("/api/cancel/<task_id>", methods=["POST"])
def cancel_download(task_id: str):
    task = download_tasks.get(task_id)
    if not task:
        return jsonify({"error": "Task not found"}), 404
    task["cancelled"] = True
    proc = task.get("process")
    if proc and proc.poll() is None:
        try:
            proc.terminate()
        except Exception:
            pass
    return jsonify({"cancelled": True})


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
    <title>Crunchyroll Studio — Downloader</title>
    <style>
        :root {
            --bg: #07080c;
            --surface: rgba(18, 21, 30, 0.78);
            --surface-solid: #12151e;
            --surface-2: rgba(28, 33, 47, 0.85);
            --border: rgba(255, 255, 255, 0.08);
            --border-strong: rgba(255, 255, 255, 0.16);
            --accent: #f47521;
            --accent-2: #ff9a44;
            --accent-glow: rgba(244, 117, 33, 0.32);
            --text: #f8fafc;
            --muted: #94a3b8;
            --success: #22c55e;
            --danger: #ef4444;
        }
        * { box-sizing: border-box; }
        html { scroll-behavior: smooth; }
        body {
            margin: 0;
            font-family: Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            background-color: var(--bg);
            background-image:
                radial-gradient(ellipse 80% 50% at 50% -15%, rgba(244, 117, 33, 0.18), transparent 65%),
                radial-gradient(ellipse 60% 40% at 90% 20%, rgba(99, 102, 241, 0.10), transparent 60%),
                radial-gradient(ellipse 50% 40% at 10% 80%, rgba(244, 117, 33, 0.08), transparent 60%);
            color: var(--text);
            min-height: 100vh;
            -webkit-font-smoothing: antialiased;
        }

        /* Top Glass Navbar */
        .topbar {
            position: sticky;
            top: 0;
            z-index: 50;
            backdrop-filter: blur(18px);
            -webkit-backdrop-filter: blur(18px);
            background: rgba(7, 8, 12, 0.72);
            border-bottom: 1px solid var(--border);
        }
        .topbar-inner {
            max-width: 1040px;
            margin: 0 auto;
            padding: 14px 20px;
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 12px;
        }
        .brand {
            display: flex;
            align-items: center;
            gap: 11px;
            font-weight: 800;
            font-size: 17px;
            letter-spacing: -0.3px;
        }
        .brand-logo {
            width: 34px;
            height: 34px;
            border-radius: 10px;
            background: linear-gradient(135deg, var(--accent), var(--accent-2));
            display: grid;
            place-items: center;
            color: #fff;
            font-size: 16px;
            box-shadow: 0 6px 18px var(--accent-glow);
        }
        .cookie-pill {
            display: inline-flex;
            align-items: center;
            gap: 8px;
            padding: 7px 13px;
            border-radius: 999px;
            background: var(--surface-2);
            border: 1px solid var(--border);
            color: var(--muted);
            font-size: 12px;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.2s;
        }
        .cookie-pill:hover { border-color: var(--accent); color: var(--text); }
        .dot {
            width: 8px;
            height: 8px;
            border-radius: 50%;
            background: var(--success);
            box-shadow: 0 0 8px var(--success);
        }

        /* Main Container */
        .wrap { max-width: 1040px; margin: 0 auto; padding: 34px 20px 64px; }
        .hero { text-align: center; margin-bottom: 30px; }
        .hero-tag {
            display: inline-block;
            padding: 5px 12px;
            border-radius: 999px;
            background: rgba(244, 117, 33, 0.12);
            border: 1px solid rgba(244, 117, 33, 0.3);
            color: var(--accent-2);
            font-size: 11px;
            font-weight: 700;
            letter-spacing: 0.9px;
            text-transform: uppercase;
            margin-bottom: 12px;
        }
        .hero h1 {
            margin: 0 0 10px;
            font-size: clamp(28px, 4.5vw, 42px);
            font-weight: 800;
            letter-spacing: -1px;
            background: linear-gradient(180deg, #ffffff 20%, #cbd5e1 100%);
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
        }
        .hero p { margin: 0 auto; max-width: 560px; color: var(--muted); font-size: 15px; line-height: 1.5; }

        /* Glass Cards */
        .card {
            background: var(--surface);
            backdrop-filter: blur(20px);
            -webkit-backdrop-filter: blur(20px);
            border: 1px solid var(--border);
            border-radius: 18px;
            padding: 24px;
            box-shadow: 0 24px 60px rgba(0, 0, 0, 0.45);
            margin-bottom: 22px;
            animation: fadeUp 0.28s ease;
        }
        @keyframes fadeUp {
            from { opacity: 0; transform: translateY(8px); }
            to { opacity: 1; transform: translateY(0); }
        }

        .field { margin-bottom: 20px; }
        .field:last-child { margin-bottom: 0; }
        label {
            display: block;
            font-size: 11px;
            font-weight: 700;
            color: var(--muted);
            margin-bottom: 9px;
            text-transform: uppercase;
            letter-spacing: 0.8px;
        }

        /* Inputs & Buttons */
        .input-group {
            display: flex;
            gap: 10px;
            background: rgba(10, 12, 18, 0.75);
            border: 1px solid var(--border-strong);
            border-radius: 13px;
            padding: 6px;
            transition: border-color 0.2s, box-shadow 0.2s;
        }
        .input-group:focus-within {
            border-color: var(--accent);
            box-shadow: 0 0 0 3px rgba(244, 117, 33, 0.15);
        }
        .input-group input {
            flex: 1;
            background: transparent;
            border: none;
            color: var(--text);
            padding: 10px 12px;
            font-size: 14px;
            outline: none;
            min-width: 0;
        }
        .solo-input {
            width: 100%;
            background: rgba(10, 12, 18, 0.75);
            color: var(--text);
            border: 1px solid var(--border-strong);
            border-radius: 11px;
            padding: 11px 14px;
            font-size: 13px;
            font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
            outline: none;
        }
        .solo-input:focus { border-color: var(--accent); }

        .btn {
            border: none;
            border-radius: 10px;
            padding: 11px 20px;
            font-size: 14px;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.18s ease;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
            white-space: nowrap;
        }
        .btn-primary {
            background: linear-gradient(135deg, var(--accent), var(--accent-2));
            color: #fff;
            box-shadow: 0 8px 22px var(--accent-glow);
        }
        .btn-primary:hover:not(:disabled) {
            transform: translateY(-1px);
            box-shadow: 0 12px 28px rgba(244, 117, 33, 0.45);
        }
        .btn-secondary {
            background: var(--surface-2);
            color: var(--text);
            border: 1px solid var(--border);
        }
        .btn-secondary:hover:not(:disabled) { border-color: var(--accent); color: #fff; }
        .btn-success {
            background: linear-gradient(135deg, #22c55e, #16a34a);
            color: #fff;
            text-decoration: none;
            box-shadow: 0 6px 16px rgba(34, 197, 94, 0.28);
        }
        .btn-danger {
            background: rgba(239, 68, 68, 0.14);
            color: #fca5a5;
            border: 1px solid rgba(239, 68, 68, 0.3);
        }
        .btn-danger:hover { background: rgba(239, 68, 68, 0.25); }
        .btn:disabled { opacity: 0.5; cursor: not-allowed; transform: none !important; }
        .btn-full { width: 100%; padding: 15px; font-size: 15px; font-weight: 700; border-radius: 12px; }

        /* Poster Grid */
        .search-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(156px, 1fr));
            gap: 14px;
            margin-top: 18px;
        }
        .anime-card {
            position: relative;
            background: var(--surface-solid);
            border: 1px solid var(--border);
            border-radius: 13px;
            overflow: hidden;
            cursor: pointer;
            transition: transform 0.22s cubic-bezier(0.2, 0.8, 0.2, 1), border-color 0.2s, box-shadow 0.22s;
        }
        .anime-card:hover {
            transform: translateY(-5px) scale(1.01);
            border-color: var(--accent);
            box-shadow: 0 16px 32px rgba(0, 0, 0, 0.55), 0 0 0 1px var(--accent-glow);
        }
        .anime-card img {
            width: 100%;
            aspect-ratio: 2 / 3;
            object-fit: cover;
            display: block;
            background: #0d0f17;
        }
        .anime-card-body {
            position: absolute;
            inset: auto 0 0 0;
            padding: 36px 11px 11px;
            background: linear-gradient(180deg, transparent 0%, rgba(7, 8, 12, 0.88) 45%, rgba(7, 8, 12, 0.98) 100%);
        }
        .anime-card-title {
            font-size: 13px;
            font-weight: 700;
            line-height: 1.3;
            color: #fff;
            display: -webkit-box;
            -webkit-line-clamp: 2;
            -webkit-box-orient: vertical;
            overflow: hidden;
        }
        .anime-card-meta {
            font-size: 11px;
            color: var(--accent-2);
            font-weight: 600;
            margin-top: 4px;
        }

        /* Episode Grid */
        .ep-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(205px, 1fr));
            gap: 12px;
            max-height: 360px;
            overflow-y: auto;
            padding: 4px 6px 4px 2px;
            margin-top: 10px;
        }
        .ep-grid::-webkit-scrollbar { width: 6px; }
        .ep-grid::-webkit-scrollbar-thumb { background: var(--border-strong); border-radius: 999px; }
        .ep-card {
            position: relative;
            background: var(--surface-2);
            border: 1px solid var(--border);
            border-radius: 11px;
            overflow: hidden;
            cursor: pointer;
            transition: all 0.16s ease;
        }
        .ep-card:hover { border-color: rgba(244, 117, 33, 0.6); transform: translateY(-2px); }
        .ep-card.active {
            border-color: var(--accent);
            background: rgba(244, 117, 33, 0.14);
            box-shadow: 0 0 0 1px var(--accent), 0 8px 20px rgba(244, 117, 33, 0.18);
        }
        .ep-card.active::after {
            content: "✓";
            position: absolute;
            top: 8px;
            right: 8px;
            width: 24px;
            height: 24px;
            border-radius: 50%;
            background: var(--accent);
            color: #fff;
            font-size: 13px;
            font-weight: 800;
            display: grid;
            place-items: center;
            box-shadow: 0 4px 10px rgba(0,0,0,0.4);
        }
        .ep-card img {
            width: 100%;
            aspect-ratio: 16 / 9;
            object-fit: cover;
            display: block;
            background: #0d0f17;
        }
        .ep-card-body { padding: 9px 11px; }
        .ep-num { font-size: 11px; font-weight: 800; color: var(--accent-2); letter-spacing: 0.4px; }
        .ep-title {
            font-size: 12px;
            font-weight: 500;
            color: var(--text);
            margin-top: 3px;
            display: -webkit-box;
            -webkit-line-clamp: 2;
            -webkit-box-orient: vertical;
            overflow: hidden;
        }

        /* Chips & Pills */
        .chips { display: flex; flex-wrap: wrap; gap: 8px; }
        .chip {
            background: var(--surface-2);
            color: var(--muted);
            border: 1px solid var(--border);
            border-radius: 10px;
            padding: 9px 15px;
            font-size: 13px;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.15s ease;
            user-select: none;
        }
        .chip:hover { border-color: var(--border-strong); color: var(--text); }
        .chip.active {
            background: rgba(244, 117, 33, 0.16);
            border-color: var(--accent);
            color: #fff;
            box-shadow: 0 0 0 1px rgba(244, 117, 33, 0.25);
        }

        .title-badge {
            display: inline-flex;
            align-items: center;
            gap: 10px;
            background: linear-gradient(90deg, rgba(244, 117, 33, 0.16), rgba(244, 117, 33, 0.04));
            border: 1px solid rgba(244, 117, 33, 0.35);
            color: #fff;
            padding: 10px 15px;
            border-radius: 11px;
            font-size: 15px;
            font-weight: 700;
            margin-bottom: 20px;
        }

        /* Progress Bar */
        .progress-track {
            width: 100%;
            height: 12px;
            background: rgba(10, 12, 18, 0.9);
            border-radius: 999px;
            overflow: hidden;
            margin: 14px 0;
            border: 1px solid var(--border);
        }
        .progress-fill {
            height: 100%;
            width: 0%;
            border-radius: 999px;
            background: linear-gradient(90deg, var(--accent), var(--accent-2), #fbbf24);
            background-size: 200% 100%;
            animation: shimmer 2s linear infinite;
            transition: width 0.3s ease;
        }
        @keyframes shimmer {
            0% { background-position: 0% 0%; }
            100% { background-position: 200% 0%; }
        }
        .status-line { font-size: 13px; color: var(--muted); word-break: break-word; }

        .file-item {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 14px;
            padding: 14px 16px;
            background: var(--surface-2);
            border: 1px solid var(--border);
            border-radius: 12px;
            margin-top: 12px;
            flex-wrap: wrap;
        }
        .file-meta { font-size: 14px; font-weight: 600; word-break: break-all; }
        .file-size { font-size: 12px; color: var(--accent-2); font-weight: 600; margin-top: 3px; }
        .file-actions { display: flex; gap: 8px; }

        .error-box {
            background: rgba(239, 68, 68, 0.1);
            border: 1px solid rgba(239, 68, 68, 0.35);
            color: #fca5a5;
            padding: 13px 15px;
            border-radius: 11px;
            font-size: 13px;
            white-space: pre-wrap;
            margin-top: 14px;
        }
        .hidden { display: none !important; }
    </style>
</head>
<body>

<nav class="topbar">
    <div class="topbar-inner">
        <div class="brand">
            <div class="brand-logo">▶</div>
            <span>Crunchyroll Studio</span>
        </div>
        <button class="cookie-pill" onclick="toggleCookieDrawer()">
            <span class="dot"></span>
            <span>etp-rt Cookie</span>
        </button>
    </div>
</nav>

<div class="wrap">
    <div class="hero">
        <div class="hero-tag">Direct MKV Studio</div>
        <h1>Search, Pick &amp; Download Anime</h1>
        <p>Browse Crunchyroll series with posters, multi-select seasons or episodes, and stream MKV files straight to your browser.</p>
    </div>

    <!-- Cookie Drawer (collapsible, saved in localStorage) -->
    <div class="card hidden" id="cookieCard">
        <div class="field">
            <label for="etp_rt">Crunchyroll etp-rt Session Cookie</label>
            <input type="text" class="solo-input" id="etp_rt" placeholder="Paste your etp_rt cookie" value="{{ default_etp_rt }}">
        </div>
    </div>

    <!-- Search & URL Card -->
    <div class="card">
        <div class="field">
            <label for="searchQuery">Search Anime Catalog</label>
            <div class="input-group">
                <input type="text" id="searchQuery" placeholder="Search Solo Leveling, One Piece, Demon Slayer..." onkeydown="if(event.key==='Enter') searchAnime()">
                <button class="btn btn-primary" id="searchBtn" onclick="searchAnime()">Search</button>
            </div>
        </div>

        <div id="searchError" class="error-box hidden"></div>
        <div id="searchResults" class="search-grid hidden"></div>

        <div class="field" style="margin-top:18px;">
            <label for="url">Or Paste Direct Crunchyroll URL</label>
            <div class="input-group">
                <input type="text" id="url" placeholder="https://www.crunchyroll.com/series/... or /watch/...">
                <button class="btn btn-secondary" id="fetchBtn" onclick="fetchInfo()">Fetch Info</button>
            </div>
        </div>
    </div>

    <!-- Configuration Studio Card -->
    <div class="card hidden" id="optionsSection">
        <div id="mediaTitle" class="title-badge hidden"></div>

        <div class="field hidden" id="seasonField">
            <label>Season(s) — Multi-select</label>
            <div class="chips" id="seasonChips"></div>
        </div>

        <div class="field hidden" id="episodeField">
            <label>Episodes — Multi-select (optional)</label>
            <div class="chips" style="margin-bottom:10px;">
                <div class="chip active" id="wholeSeasonChip" onclick="clearEpisodeSelection()">Whole Selected Season(s)</div>
                <div class="chip" onclick="selectAllLoadedEpisodes()">Select All Shown</div>
                <div class="chip" onclick="clearEpisodeSelection()">Clear Episodes</div>
            </div>
            <div id="episodesLoading" class="status-line hidden">Loading episodes...</div>
            <div id="episodeGrid" class="ep-grid hidden"></div>
        </div>

        <div class="field">
            <label>Video Quality</label>
            <div class="chips" id="qualityChips">
                <div class="chip" data-q="1080p" onclick="selectQuality('1080p')">1080p Full HD</div>
                <div class="chip" data-q="720p" onclick="selectQuality('720p')">720p HD</div>
                <div class="chip active" data-q="480p" onclick="selectQuality('480p')">480p SD</div>
            </div>
        </div>

        <div class="field">
            <label>Audio Track(s)</label>
            <div class="chips" id="audioChips"></div>
        </div>

        <button class="btn btn-primary btn-full" id="startBtn" onclick="startDownload()">Start Download</button>
        <div id="fetchError" class="error-box hidden"></div>
    </div>

    <!-- Live Download Deck -->
    <div class="card hidden" id="progressCard">
        <div style="display:flex; justify-content:space-between; align-items:center; gap:10px;">
            <strong style="font-size:15px;">Download Telemetry</strong>
            <div style="display:flex; align-items:center; gap:12px;">
                <button class="btn btn-danger" id="cancelBtn" style="padding:6px 12px; font-size:12px;" onclick="cancelDownload()">Stop</button>
                <span id="percentText" style="font-weight:800; font-variant-numeric:tabular-nums; color:var(--accent-2); font-size:18px;">0%</span>
            </div>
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
    selectedSeasons: [],
    selectedEpisodeUrls: [],
    loadedEpisodes: [],
    selectedQuality: "480p",
    selectedAudio: ["ja-JP"],
    taskId: null
};

const savedEtp = localStorage.getItem("cr_etp_rt");
if (savedEtp) document.getElementById("etp_rt").value = savedEtp;
document.getElementById("etp_rt").addEventListener("change", (e) => {
    localStorage.setItem("cr_etp_rt", e.target.value.trim());
});

function toggleCookieDrawer() {
    document.getElementById("cookieCard").classList.toggle("hidden");
}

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
            const imgHtml = item.poster ? `<img src="${item.poster}" alt="">` : `<div style="aspect-ratio:2/3;background:#0d0f17;"></div>`;
            const meta = item.type === "film"
                ? "Film / Movie"
                : [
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

function updateStartButtonText() {
    const btn = document.getElementById("startBtn");
    if (state.type !== "series") {
        btn.innerText = "Start Download";
        return;
    }
    if (state.selectedEpisodeUrls.length > 0) {
        btn.innerText = `Download ${state.selectedEpisodeUrls.length} Selected Episode(s)`;
    } else if (state.selectedSeasons.includes("ALL")) {
        btn.innerText = "Download All Seasons";
    } else if (state.selectedSeasons.length > 1) {
        btn.innerText = `Download ${state.selectedSeasons.length} Selected Seasons (${state.selectedSeasons.map(s => "S" + s).join(", ")})`;
    } else if (state.selectedSeasons.length === 1) {
        btn.innerText = `Download Season ${state.selectedSeasons[0]}`;
    } else {
        btn.innerText = "Select a Season or Episode";
    }
}

function clearEpisodeSelection() {
    state.selectedEpisodeUrls = [];
    document.getElementById("wholeSeasonChip").classList.add("active");
    document.querySelectorAll("#episodeGrid .ep-card").forEach(el => el.classList.remove("active"));
    updateStartButtonText();
}

function selectAllLoadedEpisodes() {
    state.loadedEpisodes.forEach(ep => {
        if (!state.selectedEpisodeUrls.includes(ep.url)) {
            state.selectedEpisodeUrls.push(ep.url);
        }
    });
    document.getElementById("wholeSeasonChip").classList.remove("active");
    document.querySelectorAll("#episodeGrid .ep-card").forEach(el => {
        if (state.selectedEpisodeUrls.includes(el.dataset.url)) {
            el.classList.add("active");
        }
    });
    updateStartButtonText();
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
    state.loadedEpisodes = [];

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
        state.loadedEpisodes = eps;
        if (eps.length) {
            eps.forEach(ep => {
                const card = document.createElement("div");
                const isSel = state.selectedEpisodeUrls.includes(ep.url);
                card.className = "ep-card" + (isSel ? " active" : "");
                card.dataset.url = ep.url;
                const thumb = ep.thumbnail ? `<img src="${ep.thumbnail}" alt="">` : "";
                card.innerHTML = `
                    ${thumb}
                    <div class="ep-card-body">
                        <div class="ep-num">EPISODE ${ep.episode_number}</div>
                        <div class="ep-title">${ep.title}</div>
                    </div>
                `;
                card.onclick = () => {
                    if (state.selectedEpisodeUrls.includes(ep.url)) {
                        state.selectedEpisodeUrls = state.selectedEpisodeUrls.filter(u => u !== ep.url);
                        card.classList.remove("active");
                    } else {
                        state.selectedEpisodeUrls.push(ep.url);
                        card.classList.add("active");
                    }
                    document.getElementById("wholeSeasonChip").classList.toggle(
                        "active",
                        state.selectedEpisodeUrls.length === 0
                    );
                    if (ep.audio_locales && ep.audio_locales.length) {
                        renderAudioChips(ep.audio_locales);
                    }
                    updateStartButtonText();
                };
                epGrid.appendChild(card);
            });
            epGrid.classList.remove("hidden");
        }
    } finally {
        epLoading.classList.add("hidden");
    }
}

function toggleSeason(seasonNum) {
    if (seasonNum === "ALL") {
        state.selectedSeasons = ["ALL"];
        state.selectedEpisodeUrls = [];
        document.getElementById("episodeField").classList.add("hidden");
    } else {
        state.selectedSeasons = state.selectedSeasons.filter(s => s !== "ALL");
        if (state.selectedSeasons.includes(seasonNum)) {
            if (state.selectedSeasons.length > 1) {
                state.selectedSeasons = state.selectedSeasons.filter(s => s !== seasonNum);
            }
        } else {
            state.selectedSeasons.push(seasonNum);
        }
        const matched = state.seasons.find(s => s.season_number === seasonNum);
        if (matched && state.selectedSeasons.includes(seasonNum)) {
            loadSeasonEpisodes(matched);
        }
    }

    document.querySelectorAll("#seasonChips .chip").forEach(el => {
        el.classList.toggle("active", state.selectedSeasons.includes(el.dataset.s));
    });

    if (state.selectedSeasons.includes("ALL")) {
        const allAud = [...new Set(state.seasons.flatMap(s => s.audio_locales || []))];
        renderAudioChips(allAud);
    } else {
        const selObjs = state.seasons.filter(s => state.selectedSeasons.includes(s.season_number));
        const mergedAud = [...new Set(selObjs.flatMap(s => s.audio_locales || []))];
        renderAudioChips(mergedAud);
    }
    updateStartButtonText();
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
        state.selectedSeasons = [];
        state.selectedEpisodeUrls = [];
        state.loadedEpisodes = [];

        const titleEl = document.getElementById("mediaTitle");
        if (data.title) {
            const labelPrefix = data.type === "series" ? "Series: " : (data.type === "film" ? "Film: " : "Episode: ");
            titleEl.innerText = labelPrefix + data.title;
            titleEl.classList.remove("hidden");
        } else {
            titleEl.classList.add("hidden");
        }

        const seasonField = document.getElementById("seasonField");
        const seasonChips = document.getElementById("seasonChips");
        seasonChips.innerHTML = "";

        if (data.type === "series" && state.seasons.length > 0) {
            seasonField.classList.remove("hidden");
            const seasonsList = state.seasons;

            seasonsList.forEach(s => {
                const chip = document.createElement("div");
                chip.className = "chip";
                chip.dataset.s = s.season_number;
                const eps = s.episode_count ? ` (${s.episode_count} eps)` : "";
                chip.innerText = `S${s.season_number}: ${s.title}${eps}`;
                chip.onclick = () => toggleSeason(s.season_number);
                seasonChips.appendChild(chip);
            });

            if (seasonsList.length > 1) {
                const allChip = document.createElement("div");
                allChip.className = "chip";
                allChip.dataset.s = "ALL";
                allChip.innerText = "All Seasons";
                allChip.onclick = () => toggleSeason("ALL");
                seasonChips.appendChild(allChip);
            }
            toggleSeason(seasonsList[0].season_number);
        } else {
            seasonField.classList.add("hidden");
            document.getElementById("episodeField").classList.add("hidden");
            if (data.movies && data.movies.length === 1 && data.movies[0].url) {
                state.selectedEpisodeUrls = [data.movies[0].url];
            }
            renderAudioChips(data.audio_locales || []);
            updateStartButtonText();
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

    document.getElementById("progressCard").classList.remove("hidden");
    document.getElementById("cancelBtn").classList.remove("hidden");
    document.getElementById("cancelBtn").disabled = false;
    document.getElementById("filesList").innerHTML = "";
    document.getElementById("logsBox").classList.add("hidden");
    document.getElementById("progressFill").style.width = "0%";
    document.getElementById("percentText").innerText = "0%";
    document.getElementById("statusText").innerText = "Starting...";

    const res = await fetch("/api/start_download", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            url: document.getElementById("url").value.trim(),
            urls: state.selectedEpisodeUrls,
            etp_rt: document.getElementById("etp_rt").value.trim(),
            quality: state.selectedQuality,
            seasons: state.selectedEpisodeUrls.length ? [] : state.selectedSeasons,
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

async function cancelDownload() {
    if (!state.taskId) return;
    document.getElementById("cancelBtn").disabled = true;
    await fetch(`/api/cancel/${state.taskId}`, { method: "POST" });
}

async function deleteFile(idx, rowId) {
    await fetch(`/api/delete/${state.taskId}/${idx}`, { method: "POST" });
    const row = document.getElementById(rowId);
    if (row) row.remove();
}

async function pollProgress(btnLabel) {
    try {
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
            document.getElementById("cancelBtn").classList.add("hidden");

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
    } catch (err) {
        setTimeout(() => pollProgress(btnLabel), 2000);
    }
}
</script>
</body>
</html>
