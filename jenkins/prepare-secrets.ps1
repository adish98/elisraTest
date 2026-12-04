$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$envPath = Join-Path $PSScriptRoot '.env'
$lines = [IO.File]::ReadAllLines($envPath)
$secretDir = Join-Path $PSScriptRoot 'secrets'
[void][IO.Directory]::CreateDirectory($secretDir)
foreach ($key in 'DOCKERHUB_TOKEN', 'JENKINS_ADMIN_PASSWORD') {
    $path = Join-Path $secretDir $key.ToLowerInvariant()
    $entry = @($lines | Where-Object { $_.StartsWith("$key=") })
    if ($entry.Count -gt 1) { throw "Duplicate $key entry" }
    if ($entry.Count) {
        $value = $entry[0].Substring($key.Length + 1)
        if (!$value -or $value -match '^(change-me|dckr_pat_xxxx)') { throw "Missing $key" }
        if ((Test-Path $path) -and [IO.File]::ReadAllText($path) -cne $value) {
            throw "Resolve conflicting values for $key before migration"
        }
    } elseif ((Test-Path $path) -and (Get-Item $path).Length) {
        continue
    } else {
        $secret = Read-Host "Enter $key" -AsSecureString
        $value = (New-Object Net.NetworkCredential('', $secret)).Password
        if (!$value) { throw "Missing $key" }
    }
    [IO.File]::WriteAllText($path, $value, $utf8)
}
$publicLines = $lines | Where-Object { $_ -notmatch '^(DOCKERHUB_TOKEN|JENKINS_ADMIN_PASSWORD)=' }
[IO.File]::WriteAllLines($envPath, [string[]]$publicLines, $utf8)
Write-Output 'Compose secret files are ready.'
