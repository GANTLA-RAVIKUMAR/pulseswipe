<#
.SYNOPSIS
  Validates PulseSwipe API configuration WITHOUT printing key values.
  Reads .env.local (gitignored) if present, else process/user env vars.
  Applies the Vapi setup-api-key workflow + set-up-supabase rules:
  report present/missing + HTTP status codes only, reject secret keys
  in client config.
.EXAMPLE
  powershell -File tool\check_api_keys.ps1
#>
$ErrorActionPreference = 'Continue'

function Read-LocalEnv {
  $values = @{}
  $path = Join-Path (Split-Path -Parent $PSScriptRoot) '.env.local'
  if (Test-Path $path) {
    foreach ($line in Get-Content $path) {
      $trimmed = $line.Trim()
      if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
      $idx = $trimmed.IndexOf('=')
      if ($idx -lt 1) { continue }
      $key = $trimmed.Substring(0, $idx).Trim()
      $value = $trimmed.Substring($idx + 1).Trim().Trim('"').Trim("'")
      $values[$key] = $value
    }
  }
  return $values
}

$localEnv = Read-LocalEnv

function Get-ConfigValue([string]$Name) {
  if ($localEnv.ContainsKey($Name) -and $localEnv[$Name] -ne '') {
    return $localEnv[$Name]
  }
  $processValue = [Environment]::GetEnvironmentVariable($Name, 'Process')
  if ($processValue) { return $processValue }
  $userValue = [Environment]::GetEnvironmentVariable($Name, 'User')
  if ($userValue) { return $userValue }
  return ''
}

function Test-Http([string]$Label, [string]$Url, [hashtable]$Headers) {
  try {
    $response = Invoke-WebRequest -Uri $Url -Headers $Headers -UseBasicParsing -TimeoutSec 20
    Write-Host "$Label => HTTP $($response.StatusCode)"
  } catch {
    $status = $null
    if ($_.Exception.Response) {
      $status = [int]$_.Exception.Response.StatusCode
    }
    if ($status) {
      Write-Host "$Label => HTTP $status"
    } else {
      Write-Host "$Label => request failed (no HTTP response)"
    }
  }
}

$supabaseUrl = Get-ConfigValue 'SUPABASE_URL'
$supabaseKey = Get-ConfigValue 'SUPABASE_PUBLISHABLE_KEY'
$vapiKey = Get-ConfigValue 'VAPI_API_KEY'

Write-Host '== PulseSwipe API configuration (values hidden) =='

if ($supabaseUrl) { Write-Host 'SUPABASE_URL: set' } else { Write-Host 'SUPABASE_URL: MISSING' }
if ($supabaseKey) {
  if ($supabaseKey.StartsWith('sb_secret_')) {
    Write-Host 'SUPABASE_PUBLISHABLE_KEY: ERROR - secret key must never be in app config'
  } elseif ($supabaseKey.StartsWith('sb_publishable_')) {
    Write-Host 'SUPABASE_PUBLISHABLE_KEY: set (sb_publishable_...)'
  } elseif ($supabaseKey.StartsWith('eyJ')) {
    Write-Host 'SUPABASE_PUBLISHABLE_KEY: set (legacy JWT style - migrate to publishable key)'
  } else {
    Write-Host 'SUPABASE_PUBLISHABLE_KEY: set (unrecognized format)'
  }
} else {
  Write-Host 'SUPABASE_PUBLISHABLE_KEY: MISSING'
}

if ($supabaseUrl -and $supabaseKey -and -not $supabaseKey.StartsWith('sb_secret_')) {
  $base = $supabaseUrl.TrimEnd('/')
  # New Supabase keys are sent in the apikey header (not Authorization Bearer).
  Test-Http 'Supabase GET news_cards' "$base/rest/v1/news_cards?select=id&limit=1" @{ apikey = $supabaseKey }
} else {
  Write-Host 'Supabase GET news_cards: skipped (URL/key not configured)'
}

if ($vapiKey) {
  Write-Host 'VAPI_API_KEY: set (hidden)'
  # setup-api-key skill step 2: validate with Bearer token, expect HTTP 200.
  Test-Http 'Vapi GET /assistant' 'https://api.vapi.ai/assistant' @{ Authorization = "Bearer $vapiKey" }
} else {
  Write-Host 'VAPI_API_KEY: MISSING (create at https://dashboard.vapi.ai/org/api-keys)'
}

$geminiKey = Get-ConfigValue 'GEMINI_API_KEY'
if ($geminiKey) {
  Write-Host 'GEMINI_API_KEY: set (hidden)'
  Test-Http 'Gemini GET models' 'https://generativelanguage.googleapis.com/v1beta/models' @{ 'x-goog-api-key' = $geminiKey }
} else {
  Write-Host 'GEMINI_API_KEY: MISSING (create at https://aistudio.google.com/apikey)'
}
