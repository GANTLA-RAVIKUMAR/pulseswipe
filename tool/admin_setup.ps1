# Shows the admin.instanews.live login and connects the GitHub key that lets
# the admin site and the hourly timer start the newsroom. Nothing is printed;
# the key goes straight to Supabase (and .env.local, which git ignores).
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$root = Split-Path $PSScriptRoot
$envFile = Join-Path $root '.env.local'
$conf = @{}
Get-Content $envFile | ForEach-Object { if ($_ -match '^\s*(\w+)\s*=\s*(.*)$') { $conf[$matches[1]] = $matches[2].Trim().Trim('"') } }
$tokenPage = 'https://github.com/settings/personal-access-tokens/new?name=Instanews+newsroom&description=Starts+the+hourly+news+update&target_name=GANTLA-RAVIKUMAR&expires_in=365&actions=write'

$form = New-Object Windows.Forms.Form -Property @{ Text = 'Instanews admin'; ClientSize = '520,400'; StartPosition = 'CenterScreen'; TopMost = $true; FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; Font = (New-Object Drawing.Font 'Segoe UI', 10) }
function Add($type, $props) { $c = New-Object "Windows.Forms.$type" -Property $props; $form.Controls.Add($c); $c }
$bold = New-Object Drawing.Font 'Segoe UI', 11, ([Drawing.FontStyle]::Bold)

Add Label @{ Text = '1. Login for admin.instanews.live/admin'; Left = 20; Top = 16; Width = 480; Font = $bold } | Out-Null
Add Label @{ Text = 'Username'; Left = 20; Top = 53; Width = 90 } | Out-Null
Add TextBox @{ Text = $conf.WEB_ADMIN_USERNAME; Left = 115; Top = 50; Width = 270; ReadOnly = $true } | Out-Null
Add Label @{ Text = 'Password'; Left = 20; Top = 88; Width = 90 } | Out-Null
$pw = Add TextBox @{ Text = $conf.WEB_ADMIN_PASSWORD; Left = 115; Top = 85; Width = 270; ReadOnly = $true }
$copy = Add Button @{ Text = 'Copy'; Left = 395; Top = 83; Width = 105; Height = 30 }
$copy.Add_Click({ [Windows.Forms.Clipboard]::SetText($pw.Text); $copy.Text = 'Copied' })

Add Label @{ Text = '2. Connect the GitHub key'; Left = 20; Top = 140; Width = 480; Font = $bold } | Out-Null
$open = Add Button @{ Text = 'Open GitHub'; Left = 20; Top = 172; Width = 140; Height = 34 }
$open.Add_Click({ Start-Process $tokenPage })
Add Label @{ Text = "Repository access: Only select repositories > pulseswipe`nThen Generate token, copy it, and paste it here:"; Left = 170; Top = 170; Width = 335; Height = 42 } | Out-Null
$box = Add TextBox @{ Left = 20; Top = 226; Width = 480; UseSystemPasswordChar = $true }
$save = Add Button @{ Text = 'Save key'; Left = 20; Top = 266; Width = 140; Height = 36 }
$msg = Add Label @{ Left = 20; Top = 316; Width = 480; Height = 70 }

$save.Add_Click({
  $key = $box.Text.Trim()
  $save.Enabled = $false
  try {
    if ($key -notmatch '^github_pat_\w{50,}$') { throw 'This is not a fine-grained GitHub key (it starts with github_pat_).' }
    $msg.ForeColor = 'Black'; $msg.Text = 'Checking the key...'; $form.Refresh()
    $h = @{ Authorization = "Bearer $key"; Accept = 'application/vnd.github+json'; 'User-Agent' = 'instanews-setup' }
    $api = 'https://api.github.com/repos/GANTLA-RAVIKUMAR/pulseswipe/actions/workflows/daily-newsroom.yml'
    # Enabling an enabled workflow changes nothing, but needs the same right.
    try { Invoke-RestMethod "$api/enable" -Method Put -Headers $h | Out-Null }
    catch { throw 'GitHub does not accept this key for pulseswipe. Check: repository pulseswipe selected, and Permissions > Actions > Read and write.' }
    $msg.Text = 'Saving...'; $form.Refresh()
    $tmp = [IO.Path]::GetTempFileName()
    try {
      [IO.File]::WriteAllText($tmp, "GITHUB_NEWSROOM_TOKEN=$key`n")
      Push-Location $root
      & npx.cmd -y supabase secrets set --remote --yes --env-file $tmp *> $null
      $ok = $LASTEXITCODE -eq 0
      Pop-Location
    } finally { Remove-Item $tmp -Force }
    if (-not $ok) { throw 'Supabase did not save the key. Please try again.' }
    $lines = @(Get-Content $envFile | Where-Object { $_ -notmatch '^\s*GITHUB_NEWSROOM_TOKEN\s*=' }) + "GITHUB_NEWSROOM_TOKEN=$key"
    [IO.File]::WriteAllLines($envFile, $lines)
    $box.Clear(); [Windows.Forms.Clipboard]::Clear()
    $msg.ForeColor = 'DarkGreen'; $msg.Text = 'Connected. The Fetch latest news button and the hourly timer work now. You can close this window.'
  } catch { $msg.ForeColor = 'Firebrick'; $msg.Text = $_.Exception.Message }
  $save.Enabled = $true
})
[void]$form.ShowDialog()
