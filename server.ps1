# YouTube -> MP3 local server (yt-dlp + ffmpeg)
# Start with baslat.bat, then open http://localhost:8765
$ErrorActionPreference = 'Stop'
$port = 8765
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

# Refresh PATH so tools installed by winget are found
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$ytdlp = (Get-Command yt-dlp -ErrorAction SilentlyContinue).Source
$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
if (-not $ytdlp) { Write-Host 'yt-dlp bulunamadi. Kur: winget install yt-dlp.yt-dlp'; Read-Host; exit 1 }
if (-not $ffmpeg) { Write-Host 'ffmpeg bulunamadi. Kur: winget install Gyan.FFmpeg'; Read-Host; exit 1 }
$ffmpegDir = Split-Path -Parent $ffmpeg

$allowedHosts = @("localhost:$port", "127.0.0.1:$port")
$selfOrigins = @("http://localhost:$port", "http://127.0.0.1:$port")

function Add-SecurityHeaders($ctx) {
    $h = $ctx.Response.Headers
    $h['X-Content-Type-Options'] = 'nosniff'
    $h['X-Frame-Options'] = 'DENY'
    $h['Referrer-Policy'] = 'no-referrer'
    $h['Cache-Control'] = 'no-store'
    $h['Content-Security-Policy'] = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
}

# Blocks other websites from using this local server:
# - Host check stops DNS-rebinding attacks
# - Origin / Sec-Fetch-Site checks stop cross-site requests
# - The custom header forces a CORS preflight, which this server never approves
function Test-TrustedApiRequest($req) {
    if ($allowedHosts -cnotcontains $req.Headers['Host']) { return $false }
    $origin = $req.Headers['Origin']
    if ($origin -and ($selfOrigins -cnotcontains $origin)) { return $false }
    $site = $req.Headers['Sec-Fetch-Site']
    if ($site -and $site -ne 'same-origin') { return $false }
    if ($req.Headers['X-Augmentum'] -ne '1') { return $false }
    return $true
}

function Send-Json($ctx, [int]$code, $obj) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($obj | ConvertTo-Json -Compress))
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = 'application/json; charset=utf-8'
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
}

function Invoke-Download([string]$url) {
    $work = Join-Path ([IO.Path]::GetTempPath()) ('yt2mp3_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $out = Join-Path $work '%(title)s.%(ext)s'
    # bestaudio + mp3 320 kbps (highest MP3 quality), cover art + tags
    $argStr = @(
        '--no-playlist', '--no-progress', '--windows-filenames',
        '-f', 'bestaudio/best',
        '-x', '--audio-format', 'mp3', '--audio-quality', '320K',
        '--embed-thumbnail', '--embed-metadata',
        '--ffmpeg-location', ('"' + $ffmpegDir + '"'),
        '-o', ('"' + $out + '"'),
        '--', $url
    ) -join ' '
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $ytdlp
    $psi.Arguments = $argStr
    $psi.UseShellExecute = $false
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardOutput = $true
    $psi.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($psi)
    $stdoutTask = $p.StandardOutput.ReadToEndAsync()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    $null = $stdoutTask.Result
    $mp3 = Get-ChildItem -LiteralPath $work -Filter *.mp3 | Select-Object -First 1
    return @{ ok = ($p.ExitCode -eq 0 -and $mp3); file = $mp3; dir = $work; err = $err }
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://localhost:$port/")
$listener.Start()
Write-Host "Calisiyor: http://localhost:$port  (kapatmak icin bu pencereyi kapat)"
if (-not $env:AUGMENTUM_NO_BROWSER) { Start-Process "http://localhost:$port/" }

while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    try {
        $path = $ctx.Request.Url.AbsolutePath
        Add-SecurityHeaders $ctx
        if ($allowedHosts -cnotcontains $ctx.Request.Headers['Host']) {
            $ctx.Response.StatusCode = 403; $ctx.Response.Close(); continue
        }
        if ($ctx.Request.HttpMethod -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $root 'index.html'))
            $ctx.Response.ContentType = 'text/html; charset=utf-8'
            $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            $ctx.Response.Close()
        }
        elseif ($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/api/download') {
            if (-not (Test-TrustedApiRequest $ctx.Request)) {
                Send-Json $ctx 403 @{ error = 'forbidden' }; continue
            }
            $url = $ctx.Request.QueryString['url']
            if (-not $url -or $url.Length -gt 300 -or $url -cnotmatch '^https?://(www\.|m\.|music\.)?(youtube\.com|youtu\.be)/[A-Za-z0-9_?=&/.%-]+$') {
                Send-Json $ctx 400 @{ error = 'invalid_url' }; continue
            }
            Write-Host "Indiriliyor: $url"
            $r = Invoke-Download $url
            if (-not $r.ok) {
                Write-Host $r.err
                Remove-Item -LiteralPath $r.dir -Recurse -Force -ErrorAction SilentlyContinue
                Send-Json $ctx 500 @{ error = 'download_failed'; detail = ($r.err -split "`n" | Where-Object { $_ -match 'ERROR' } | Select-Object -First 1) }
                continue
            }
            $name = $r.file.Name
            $enc = [Uri]::EscapeDataString($name)
            $ctx.Response.ContentType = 'audio/mpeg'
            $ctx.Response.AddHeader('Content-Disposition', "attachment; filename=`"audio.mp3`"; filename*=UTF-8''$enc")
            $ctx.Response.AddHeader('X-Filename', $enc)
            $ctx.Response.ContentLength64 = $r.file.Length
            $fs = [IO.File]::OpenRead($r.file.FullName)
            try { $fs.CopyTo($ctx.Response.OutputStream) } finally { $fs.Close() }
            $ctx.Response.Close()
            Remove-Item -LiteralPath $r.dir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "Tamam: $name"
        }
        else {
            $ctx.Response.StatusCode = 404; $ctx.Response.Close()
        }
    } catch {
        Write-Host "Hata: $_"
        try { $ctx.Response.StatusCode = 500; $ctx.Response.Close() } catch {}
    }
}
