param(
  [int]$Port = 8765,
  [switch]$LibraryOnly
)

$ErrorActionPreference = 'Stop'
$SiteRoot = $PSScriptRoot
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

function Get-ValidMessages {
  param($InputData)

  if ($null -eq $InputData -or $InputData.messages -isnot [array] -or
      $InputData.messages.Count -lt 1 -or $InputData.messages.Count -gt 20) {
    throw 'Provide between 1 and 20 chat messages.'
  }
  $messages = @()
  foreach ($message in $InputData.messages) {
    $maxLength = if ($message.role -eq 'assistant') { 16000 } else { 4000 }
    if ($message.role -notin @('user', 'assistant') -or
        $message.content -isnot [string] -or
        [string]::IsNullOrWhiteSpace($message.content) -or
        $message.content.Length -gt $maxLength) {
      throw 'A chat message contains invalid or oversized text.'
    }
    $messages += @{ role = $message.role; content = $message.content }
  }
  if ($messages[$messages.Count - 1].role -ne 'user') {
    throw 'The last message must be from the user.'
  }
  return ,$messages
}

function Get-AssistantReply {
  param([array]$Messages, [string]$ApiKey)

  $model = if ([string]::IsNullOrWhiteSpace($env:OPENAI_MODEL)) { 'gpt-4.1-mini' } else { $env:OPENAI_MODEL }
  $body = @{
    model = $model
    store = $false
    max_output_tokens = 1000
    instructions = 'You are a helpful assistant for people with questions about doing business in Canada. Be clear about uncertainty and recommend checking official government sources for current requirements. Do not claim to access accounts, application statuses, or change records. Do not invent citations. You are not a lawyer or tax adviser.'
    input = $Messages
  } | ConvertTo-Json -Depth 10 -Compress
  $result = Invoke-RestMethod -Uri 'https://api.openai.com/v1/responses' -Method Post `
    -Headers @{ Authorization = "Bearer $ApiKey" } -ContentType 'application/json' `
    -Body ([System.Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 60

  if ($result.status -ne 'completed') {
    throw 'The assistant did not complete its response.'
  }
  $parts = @(
    foreach ($item in $result.output) {
      if ($item.type -eq 'message') {
        foreach ($content in $item.content) {
          if ($content.type -eq 'output_text' -and $content.text) { $content.text }
          if ($content.type -eq 'refusal' -and $content.refusal) { $content.refusal }
        }
      }
    }
  )
  if ($parts.Count -eq 0) { throw 'The assistant returned no text.' }
  return ($parts -join "`n")
}

function Send-Response {
  param($Response, [int]$Status, [string]$ContentType, [byte[]]$Bytes)
  $Response.StatusCode = $Status
  $Response.ContentType = $ContentType
  $Response.Headers['X-Content-Type-Options'] = 'nosniff'
  $Response.Headers['Cache-Control'] = 'no-store'
  $Response.ContentLength64 = $Bytes.Length
  $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
  $Response.Close()
}

function Send-Json {
  param($Response, [int]$Status, $Value)
  $json = ConvertTo-Json -InputObject $Value -Compress -Depth 8
  Send-Response $Response $Status 'application/json; charset=utf-8' ([System.Text.Encoding]::UTF8.GetBytes($json))
}

if ($LibraryOnly) { return }
if ($Port -lt 1 -or $Port -gt 65535) { throw 'Port must be between 1 and 65535.' }

$listener = New-Object System.Net.HttpListener
$origin = "http://localhost:$Port"
$listener.Prefixes.Add("$origin/")
try {
  $listener.Start()
  Write-Host "Open $origin/ in a browser. Press Ctrl+C to stop."
  if ([string]::IsNullOrWhiteSpace($env:OPENAI_API_KEY)) {
    Write-Warning 'OPENAI_API_KEY is not set. Chat will report an error until the server is restarted with a key.'
  }
  while ($listener.IsListening) {
    $context = $listener.GetContext()
    $request = $context.Request
    $response = $context.Response
    try {
      if ($request.Headers['Host'] -ne "localhost:$Port") {
        Send-Json $response 403 @{ error = 'Invalid host.' }
      } elseif ($request.HttpMethod -eq 'POST' -and $request.Url.AbsolutePath -eq '/api/chat') {
        if ($request.Headers['Origin'] -ne $origin -or
            $request.ContentType -notmatch '^application/json(?:\s*;|$)') {
          Send-Json $response 403 @{ error = 'Requests must come from this local application.' }
        } elseif ($request.ContentLength64 -lt 1 -or $request.ContentLength64 -gt 65536) {
          Send-Json $response 413 @{ error = 'Chat request is too large or empty.' }
        } elseif ([string]::IsNullOrWhiteSpace($env:OPENAI_API_KEY)) {
          Send-Json $response 503 @{ error = 'OPENAI_API_KEY is not set on the server. Set it and restart the server.' }
        } else {
          try {
            $reader = New-Object System.IO.StreamReader($request.InputStream, [System.Text.Encoding]::UTF8)
            try { $inputData = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
            $messages = Get-ValidMessages $inputData
          } catch {
            Send-Json $response 400 @{ error = 'Invalid chat request. Check the message length and retry.' }
            continue
          }
          try {
            $answer = Get-AssistantReply -Messages $messages -ApiKey $env:OPENAI_API_KEY
            Send-Json $response 200 @{ reply = $answer }
          } catch {
            $upstreamStatus = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 'unavailable' }
            Write-Warning "OpenAI request failed (HTTP status: $upstreamStatus)."
            Send-Json $response 502 @{ error = 'The OpenAI request failed. Check the server console, API key, model access, and billing, then retry.' }
          }
        }
      } elseif ($request.HttpMethod -eq 'GET') {
        $path = $request.Url.AbsolutePath
        if ($path -eq '/') { $path = '/index.html' }
        if ($path -eq '/index.html' -or $path -eq '/dashboard.html') {
          $file = Join-Path $SiteRoot ($path.Substring(1))
          $contentType = 'text/html; charset=utf-8'
        } elseif ($path -match '^/assets/[a-zA-Z0-9._-]+\.(svg|css|js|woff2)$') {
          $file = Join-Path (Join-Path $SiteRoot 'assets') ($path.Substring(8))
          $contentType = switch ($Matches[1]) {
            'svg' { 'image/svg+xml' }
            'css' { 'text/css; charset=utf-8' }
            'js' { 'text/javascript; charset=utf-8' }
            'woff2' { 'font/woff2' }
          }
        } else {
          Send-Json $response 404 @{ error = 'Not found.' }
          continue
        }
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
          Send-Json $response 404 @{ error = 'Not found.' }
        } else {
          Send-Response $response 200 $contentType ([System.IO.File]::ReadAllBytes($file))
        }
      } else {
        Send-Json $response 404 @{ error = 'Not found.' }
      }
    } catch {
      Write-Warning "Request failed: $($_.Exception.Message)"
      if ($response.OutputStream.CanWrite) {
        Send-Json $response 500 @{ error = 'The local server could not process the request.' }
      }
    }
  }
} finally {
  $listener.Close()
}
