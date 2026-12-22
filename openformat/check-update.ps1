$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$updatesUrl = 'https://aman-infor.github.io/openformat'
$installed = [version](Get-Content -LiteralPath "$PSScriptRoot/runtime-version.txt" -Raw).Trim()
$release = Invoke-RestMethod -Uri "$updatesUrl/latest.json" -TimeoutSec 20 -MaximumRedirection 0
if ($release.tag_name -isnot [string] -or $release.tag_name -cnotmatch '^v([0-9]+\.[0-9]+\.[0-9]+)\z') { throw 'Unexpected release version.' }
$version = $Matches[1]
if ([version]$version -le $installed) { Write-Host "OpenFormat $installed is up to date."; return }
$name = "OpenFormat-Windows-$version.zip"
$asset = @($release.assets | Where-Object name -ceq $name)
if ($asset.Count -ne 1 -or $asset[0].digest -isnot [string] -or $asset[0].digest -cnotmatch '^sha256:([a-fA-F0-9]{64})\z') {
    throw "Release v$version is missing the expected Windows ZIP or SHA-256 digest."
}
$hash = $asset[0].digest.Substring(7)
if ((Read-Host "OpenFormat $version is available (installed $installed). Download? [y/N]") -notin 'y','yes') { return }
$folder = New-Item -ItemType Directory -Path "$PSScriptRoot/updates" -Force
$destination = Join-Path $folder.FullName $name
if (Test-Path -LiteralPath $destination) {
    if ((Get-FileHash -LiteralPath $destination).Hash -ne $hash) { throw "Existing download has an unexpected checksum: $destination" }
} else {
    $temp = "$destination.$([guid]::NewGuid()).tmp"
    try {
        Invoke-WebRequest -UseBasicParsing -Uri "$updatesUrl/$name" -OutFile $temp -TimeoutSec 300 -MaximumRedirection 0
        if ((Get-FileHash -LiteralPath $temp).Hash -ne $hash) { throw 'Downloaded ZIP failed verification.' }
        [IO.File]::Move($temp,$destination)
    } finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp } }
}
$receipt = "$destination.sha256"
if (![IO.File]::Exists($receipt)) {
    $temp = "$receipt.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($temp,$hash)
        try { [IO.File]::Move($temp,$receipt) } catch [IO.IOException] {
            if (![IO.File]::Exists($receipt)) { throw }
        }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}
if ([IO.File]::ReadAllText($receipt).Trim() -ne $hash) { throw 'Saved checksum differs from release.' }
Write-Host "Verified download: $destination"
Write-Host 'The launcher will use this update the next time you start the server.'
