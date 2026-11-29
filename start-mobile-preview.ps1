$ErrorActionPreference = 'Stop'

$projectRoot = 'D:\XTB'
$port = 8768
$address = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object {
        $_.IPAddress -notlike '127.*' -and
        $_.IPAddress -notlike '169.254.*' -and
        $_.PrefixOrigin -ne 'WellKnown'
    } |
    Sort-Object InterfaceMetric |
    Select-Object -First 1 -ExpandProperty IPAddress

if (-not $address) {
    throw 'Nebyla nalezena lokální IPv4 adresa počítače.'
}

Write-Host "XTB mobile preview: http://$address`:$port/"
Write-Host 'Telefon musí být ve stejné Wi-Fi síti. Ukončení: Ctrl+C.'
Set-Location -LiteralPath $projectRoot
$env:XTB_PORT = $port
node .\mobile-server.js
