# POSGEX 远程执行端（Windows / PowerShell）
# 用法：右键「以管理员身份运行 PowerShell」，然后：
#   Set-ExecutionPolicy Bypass -Scope Process -Force
#   .\agent.ps1 -Token posgex2026 -Port 8000

param(
    [string]$Token = "posgex2026",
    [int]$Port = 8000,
    [string]$WorkDir = "$env:USERPROFILE\posgex"
)

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://+:$Port/")
try { $listener.Start() }
catch {
    Write-Host "监听失败：需要用管理员权限运行" -ForegroundColor Red
    exit 1
}

Write-Host "监听 http://0.0.0.0:$Port/  token=$Token  工作目录=$WorkDir" -ForegroundColor Green
Write-Host "自测: curl -s -X POST -H `"X-Token: $Token`" -d '{\`"cmd\`":\`"whoami\`"}' http://127.0.0.1:$Port/run"

function Send-Json($ctx, $code, $obj) {
    $json = $obj | ConvertTo-Json -Depth 5 -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = "application/json; charset=utf-8"
    $ctx.Response.Headers.Add("Access-Control-Allow-Origin", "*")
    $ctx.Response.Headers.Add("Access-Control-Allow-Headers", "X-Token, Content-Type")
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
}

while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $req = $ctx.Request
    $path = $req.Url.AbsolutePath

    if ($req.HttpMethod -eq "OPTIONS") {
        $ctx.Response.StatusCode = 204
        $ctx.Response.Headers.Add("Access-Control-Allow-Origin", "*")
        $ctx.Response.Headers.Add("Access-Control-Allow-Headers", "X-Token, Content-Type")
        $ctx.Response.Headers.Add("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
        $ctx.Response.Close(); continue
    }

    if ($path -eq "/ping") {
        Send-Json $ctx 200 @{ ok = $true; dir = $WorkDir; host = $env:COMPUTERNAME }
        continue
    }

    if ($path -ne "/run") { Send-Json $ctx 404 @{ error = "not found" }; continue }

    if ($Token -and $req.Headers["X-Token"] -ne $Token) {
        Send-Json $ctx 401 @{ error = "bad token" }; continue
    }

    $reader = New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)
    $body = $reader.ReadToEnd()
    $cmd = ""
    try { $cmd = ($body | ConvertFrom-Json).cmd } catch {}
    if (-not $cmd) { Send-Json $ctx 400 @{ error = "empty cmd" }; continue }

    try {
        Push-Location $WorkDir
        $out = & cmd.exe /c "$cmd 2>&1" | Out-String
        Pop-Location
        Send-Json $ctx 200 @{ code = 0; out = $out }
    }
    catch {
        Send-Json $ctx 200 @{ code = -1; out = "[错误] $($_.Exception.Message)" }
    }
}
