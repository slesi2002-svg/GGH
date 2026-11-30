$ErrorActionPreference = 'Stop'

$projectRoot = 'D:\XTB'
$templatePath = Join-Path $projectRoot 'index.template.html'
$outputPath = Join-Path $projectRoot 'index.html'

if (-not (Test-Path -LiteralPath $templatePath)) {
    throw "Missing template: $templatePath"
}

$html = Get-Content -LiteralPath $templatePath -Raw
$assets = [ordered]@{
    'icon-512.png?v=8' = 'icon-512.png'
    'photo-ui/portfolio-track.png?v=8' = 'photo-ui\portfolio-track.png'
    'photo-ui/nav-portfolio.png?v=8' = 'photo-ui\nav-portfolio.png'
    'photo-ui/markets-header.png?v=8' = 'photo-ui\markets-header.png'
    'photo-ui/markets-track.png?v=8' = 'photo-ui\markets-track.png'
    'photo-ui/nav-markets.png?v=8' = 'photo-ui\nav-markets.png'
    'photo-ui/positions-header.png?v=8' = 'photo-ui\positions-header.png'
    'photo-ui/positions-track.png?v=8' = 'photo-ui\positions-track.png'
    'photo-ui/nav-portfolio-glyphs.png?v=11' = 'photo-ui\nav-portfolio-glyphs.png'
    'photo-ui/nav-markets-glyphs.png?v=11' = 'photo-ui\nav-markets-glyphs.png'
    'photo-ui/splash-01.png?v=13' = 'photo-ui\splash-01.png'
    'photo-ui/splash-02.png?v=13' = 'photo-ui\splash-02.png'
    'photo-ui/splash-03.png?v=13' = 'photo-ui\splash-03.png'
}

1..15 | ForEach-Object {
    $number = '{0:D2}' -f $_
    $assets["photo-ui/splash-dense-$number.png?v=14"] = "photo-ui\splash-dense-$number.png"
}

foreach ($entry in $assets.GetEnumerator()) {
    $assetPath = Join-Path $projectRoot $entry.Value
    if (-not (Test-Path -LiteralPath $assetPath)) {
        throw "Missing inline asset: $assetPath"
    }
    $base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($assetPath))
    $html = $html.Replace($entry.Key, "data:image/png;base64,$base64")
}

Set-Content -LiteralPath $outputPath -Value $html -Encoding utf8
Write-Output "Built self-contained mobile HTML: $outputPath"
