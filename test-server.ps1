$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\server.ps1" -LibraryOnly

function Assert($Condition, [string]$Message) {
  if (-not $Condition) { throw $Message }
}

$valid = [pscustomobject]@{ messages = @(
  [pscustomobject]@{ role = 'user'; content = 'Bonjour' },
  [pscustomobject]@{ role = 'assistant'; content = 'Hello' },
  [pscustomobject]@{ role = 'user'; content = 'Québec' }
) }
$messages = Get-ValidMessages $valid
Assert ($messages.Count -eq 3) 'Expected all valid messages.'
foreach ($invalid in @(
  [pscustomobject]@{ messages = @() },
  [pscustomobject]@{ messages = @([pscustomobject]@{ role = 'system'; content = 'No' }) },
  [pscustomobject]@{ messages = @([pscustomobject]@{ role = 'user'; content = ('x' * 4001) }) },
  [pscustomobject]@{ messages = @([pscustomobject]@{ role = 'assistant'; content = 'No' }) }
)) {
  $rejected = $false
  try { $null = Get-ValidMessages $invalid } catch { $rejected = $true }
  Assert $rejected 'Invalid message input was accepted.'
}

function Invoke-RestMethod {
  param($Uri, $Method, $Headers, $ContentType, $Body, $TimeoutSec)
  $payload = [System.Text.Encoding]::UTF8.GetString($Body) | ConvertFrom-Json
  Assert ($Uri -eq 'https://api.openai.com/v1/responses') 'Wrong API endpoint.'
  Assert ($Headers.Authorization -eq 'Bearer test-key') 'Wrong authorization header.'
  Assert ($payload.store -eq $false) 'Response storage should be disabled.'
  Assert ($payload.input.Count -eq 3 -and $payload.input[2].content -eq 'Québec') 'Conversation encoding was not preserved.'
  return [pscustomobject]@{
    status = 'completed'
    output = @([pscustomobject]@{
      type = 'message'
      content = @([pscustomobject]@{ type = 'output_text'; text = 'Test response' })
    })
  }
}

Assert ((Get-AssistantReply -Messages $messages -ApiKey 'test-key') -eq 'Test response') 'Assistant response was not extracted.'
Write-Output 'Backend tests passed.'
