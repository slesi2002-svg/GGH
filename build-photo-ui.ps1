$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

$projectRoot = 'D:\XTB'
$outputDir = Join-Path $projectRoot 'photo-ui'
$proofDir = Join-Path $outputDir 'proofs'
$selectedDir = Join-Path $projectRoot 'selected-reference-frames'
$reviewDir = Join-Path $projectRoot 'review-frames-2fps'

New-Item -ItemType Directory -Force -Path $outputDir, $proofDir | Out-Null

function New-Rect([int]$x, [int]$y, [int]$w, [int]$h) {
    return [System.Drawing.Rectangle]::new($x, $y, $w, $h)
}

function Open-Bitmap([string]$path) {
    $source = [System.Drawing.Bitmap]::FromFile($path)
    try {
        $copy = [System.Drawing.Bitmap]::new(
            $source.Width,
            $source.Height,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
        )
        $graphics = [System.Drawing.Graphics]::FromImage($copy)
        try {
            $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
            $graphics.DrawImageUnscaled($source, 0, 0)
        }
        finally {
            $graphics.Dispose()
        }
        return $copy
    }
    finally {
        $source.Dispose()
    }
}

function Copy-Pixels(
    [System.Drawing.Bitmap]$source,
    [System.Drawing.Rectangle]$sourceRect,
    [System.Drawing.Bitmap]$target,
    [System.Drawing.Point]$targetPoint
) {
    for ($y = 0; $y -lt $sourceRect.Height; $y++) {
        for ($x = 0; $x -lt $sourceRect.Width; $x++) {
            $target.SetPixel(
                $targetPoint.X + $x,
                $targetPoint.Y + $y,
                $source.GetPixel($sourceRect.X + $x, $sourceRect.Y + $y)
            )
        }
    }
}

function Tile-SourcePixels(
    [System.Drawing.Bitmap]$source,
    [System.Drawing.Rectangle]$sourceRect,
    [System.Drawing.Bitmap]$target,
    [System.Drawing.Rectangle]$targetRect
) {
    for ($y = 0; $y -lt $targetRect.Height; $y++) {
        for ($x = 0; $x -lt $targetRect.Width; $x++) {
            $sampleX = $sourceRect.X + ($x % $sourceRect.Width)
            $sampleY = $sourceRect.Y + ($y % $sourceRect.Height)
            $target.SetPixel(
                $targetRect.X + $x,
                $targetRect.Y + $y,
                $source.GetPixel($sampleX, $sampleY)
            )
        }
    }
}

function Get-RegionHash(
    [System.Drawing.Bitmap]$bitmap,
    [System.Drawing.Rectangle]$rect
) {
    $bytes = [byte[]]::new($rect.Width * $rect.Height * 4)
    $offset = 0
    for ($y = 0; $y -lt $rect.Height; $y++) {
        for ($x = 0; $x -lt $rect.Width; $x++) {
            $color = $bitmap.GetPixel($rect.X + $x, $rect.Y + $y)
            $bytes[$offset] = $color.B
            $bytes[$offset + 1] = $color.G
            $bytes[$offset + 2] = $color.R
            $bytes[$offset + 3] = $color.A
            $offset += 4
        }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

$proofRecords = [System.Collections.Generic.List[object]]::new()

function Add-Proof(
    [string]$label,
    [string]$sourceFile,
    [System.Drawing.Bitmap]$sourceBitmap,
    [System.Drawing.Rectangle]$sourceRect,
    [string]$targetFile,
    [System.Drawing.Bitmap]$targetBitmap,
    [System.Drawing.Rectangle]$targetRect
) {
    $sourceHash = Get-RegionHash $sourceBitmap $sourceRect
    $targetHash = Get-RegionHash $targetBitmap $targetRect
    $proofRecords.Add([pscustomobject]@{
        label = $label
        sourceFile = $sourceFile
        sourceRect = [pscustomobject]@{ x = $sourceRect.X; y = $sourceRect.Y; width = $sourceRect.Width; height = $sourceRect.Height }
        targetFile = $targetFile
        targetRect = [pscustomobject]@{ x = $targetRect.X; y = $targetRect.Y; width = $targetRect.Width; height = $targetRect.Height }
        sourcePixelSha256 = $sourceHash
        targetPixelSha256 = $targetHash
        exactPixelMatch = ($sourceHash -eq $targetHash)
        resized = $false
    })
}

function Save-Png([System.Drawing.Bitmap]$bitmap, [string]$path) {
    $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
}

function New-StackedImage([string]$outputPath, [array]$segments) {
    $height = ($segments | Measure-Object -Property height -Sum).Sum
    $canvas = [System.Drawing.Bitmap]::new(592, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($canvas)
    try {
        $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
        $cursorY = 0
        foreach ($segment in $segments) {
            $source = Open-Bitmap $segment.path
            try {
                $sourceRect = New-Rect $segment.x $segment.y 592 $segment.height
                $crop = $source.Clone($sourceRect, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
                try {
                    $graphics.DrawImageUnscaled($crop, 0, $cursorY)
                }
                finally {
                    $crop.Dispose()
                }
                $cursorY += $segment.height
            }
            finally {
                $source.Dispose()
            }
        }
        Save-Png $canvas $outputPath
    }
    finally {
        $graphics.Dispose()
        $canvas.Dispose()
    }
}

function New-Crop([string]$sourcePath, [System.Drawing.Rectangle]$rect, [string]$outputPath) {
    $source = Open-Bitmap $sourcePath
    try {
        $crop = $source.Clone($rect, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            Save-Png $crop $outputPath
        }
        finally {
            $crop.Dispose()
        }
    }
    finally {
        $source.Dispose()
    }
}

function New-NavGlyphLayer([string]$sourcePath, [string]$outputPath) {
    $source = Open-Bitmap $sourcePath
    $layer = [System.Drawing.Bitmap]::new(592, 125, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $glyphRegions = @(
        (New-Rect 82 20 38 40),
        (New-Rect 78 61 42 25),
        (New-Rect 176 20 40 40),
        (New-Rect 152 61 82 25),
        (New-Rect 282 20 40 40),
        (New-Rect 246 61 104 25),
        (New-Rect 389 20 40 40),
        (New-Rect 364 61 88 25),
        (New-Rect 478 20 46 40),
        (New-Rect 468 61 64 25)
    )
    try {
        foreach ($region in $glyphRegions) {
            for ($y = $region.Y; $y -lt ($region.Y + $region.Height); $y++) {
                for ($x = $region.X; $x -lt ($region.X + $region.Width); $x++) {
                    $color = $source.GetPixel($x, $y)
                    $peak = [Math]::Max($color.R, [Math]::Max($color.G, $color.B))
                    if ($peak -gt 60) {
                        $alpha = [Math]::Min(255, [Math]::Max(0, [int](($peak - 45) * 2.4)))
                        $layer.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($alpha, $color.R, $color.G, $color.B))
                    }
                }
            }
        }
        Save-Png $layer $outputPath
    }
    finally {
        $source.Dispose()
        $layer.Dispose()
    }
}

function New-PortfolioNavGlyphLayer(
    [string]$cleanBasePath,
    [string]$portfolioSourcePath,
    [string]$outputPath
) {
    $base = Open-Bitmap $cleanBasePath
    try {
        foreach ($spec in @(
            @{ rect = (New-Rect 82 20 38 40); red = 255; green = 255; blue = 255 },
            @{ rect = (New-Rect 176 20 40 40); red = 218; green = 36; blue = 43 }
        )) {
            $rect = $spec.rect
            for ($y = $rect.Y; $y -lt ($rect.Y + $rect.Height); $y++) {
                for ($x = $rect.X; $x -lt ($rect.X + $rect.Width); $x++) {
                    $color = $base.GetPixel($x, $y)
                    if ($color.A -gt 0) {
                        $base.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($color.A, $spec.red, $spec.green, $spec.blue))
                    }
                }
            }
        }
        Save-Png $base $outputPath
    }
    finally {
        $base.Dispose()
    }
}

function New-OverlayFromRegions(
    [string]$sourcePath,
    [System.Drawing.Rectangle]$cropRect,
    [string]$outputPath,
    [array]$regions
) {
    $source = Open-Bitmap $sourcePath
    $overlay = [System.Drawing.Bitmap]::new(
        $cropRect.Width,
        $cropRect.Height,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
    )
    try {
        # Start with the untouched source pixels. Below the solid top bar, the
        # page background becomes a full-width vertical fade, matching the
        # native XTB sticky header. The real button fills, outlines, icons and
        # labels inside the declared regions stay fully opaque and unscaled.
        Copy-Pixels $source $cropRect $overlay ([System.Drawing.Point]::new(0, 0))

        for ($y = 100; $y -lt $overlay.Height; $y++) {
            $progress = [Math]::Min(1, ($y - 100) / 45.0)
            $fadeAlpha = [int][Math]::Round(230 * [Math]::Pow(1 - $progress, 1.1))
            for ($x = 0; $x -lt $overlay.Width; $x++) {
                $color = $overlay.GetPixel($x, $y)

                $insideControl = $false
                foreach ($region in $regions) {
                    if (
                        $x -ge $region.x -and $x -lt ($region.x + $region.width) -and
                        $y -ge $region.y -and $y -lt ($region.y + $region.height)
                    ) {
                        $radius = [Math]::Min(35.0, [Math]::Min($region.width, $region.height) / 2.0)
                        $innerLeft = $region.x + $radius
                        $innerRight = $region.x + $region.width - 1 - $radius
                        $innerTop = $region.y + $radius
                        $innerBottom = $region.y + $region.height - 1 - $radius
                        $nearestX = [Math]::Max($innerLeft, [Math]::Min($x, $innerRight))
                        $nearestY = [Math]::Max($innerTop, [Math]::Min($y, $innerBottom))
                        $dx = $x - $nearestX
                        $dy = $y - $nearestY
                        $insideControl = (($dx * $dx) + ($dy * $dy)) -le ($radius * $radius)
                        break
                    }
                }

                $alpha = if ($insideControl) {
                    $color.A
                } else {
                    [Math]::Min($color.A, $fadeAlpha)
                }
                $overlay.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($alpha, $color.R, $color.G, $color.B))
            }
        }
        Save-Png $overlay $outputPath
    }
    finally {
        $source.Dispose()
        $overlay.Dispose()
    }
}

$portfolioTopSource = Join-Path $selectedDir '04-portfolio-top.png'
$portfolioLowerSource = Join-Path $selectedDir '05-portfolio-lower.png'
$marketSource = Join-Path $reviewDir 'frame-016.png'
$portfolioTopModifiedPath = Join-Path $proofDir 'portfolio-top-modified.png'
$portfolioLowerModifiedPath = Join-Path $proofDir 'portfolio-lower-modified.png'
$marketModifiedPath = Join-Path $proofDir 'markets-top-modified.png'
$positionsHeaderSource = Join-Path $reviewDir 'frame-030.png'
$positionsHeaderModifiedPath = Join-Path $proofDir 'positions-header-modified.png'

# Large portfolio total: 38 122.10 EUR -> 188 122.10 EUR.
# Every glyph is copied at its native size from the same original amount row.
$topOriginal = Open-Bitmap $portfolioTopSource
$topModified = Open-Bitmap $portfolioTopSource
try {
    Tile-SourcePixels $topOriginal (New-Rect 105 205 8 8) $topModified (New-Rect 95 205 400 60)

    $largeOne = New-Rect 215 212 22 44
    $largeEight = New-Rect 163 212 31 44
    $largeSuffix = New-Rect 215 212 244 44
    $largeChevron = New-Rect 465 220 26 35

    Copy-Pixels $topOriginal $largeOne $topModified ([System.Drawing.Point]::new(103, 212))
    Copy-Pixels $topOriginal $largeEight $topModified ([System.Drawing.Point]::new(130, 212))
    Copy-Pixels $topOriginal $largeEight $topModified ([System.Drawing.Point]::new(163, 212))
    Copy-Pixels $topOriginal $largeSuffix $topModified ([System.Drawing.Point]::new(215, 212))
    Copy-Pixels $topOriginal $largeChevron $topModified ([System.Drawing.Point]::new(465, 220))

    Add-Proof 'portfolio-large-prefix-1' $portfolioTopSource $topOriginal $largeOne $portfolioTopModifiedPath $topModified (New-Rect 103 212 22 44)
    Add-Proof 'portfolio-large-prefix-first-8' $portfolioTopSource $topOriginal $largeEight $portfolioTopModifiedPath $topModified (New-Rect 130 212 31 44)
    Add-Proof 'portfolio-large-prefix-8' $portfolioTopSource $topOriginal $largeEight $portfolioTopModifiedPath $topModified (New-Rect 163 212 31 44)
    Add-Proof 'portfolio-large-existing-suffix-122.10-EUR' $portfolioTopSource $topOriginal $largeSuffix $portfolioTopModifiedPath $topModified $largeSuffix
    Add-Proof 'portfolio-large-existing-chevron' $portfolioTopSource $topOriginal $largeChevron $portfolioTopModifiedPath $topModified $largeChevron

    Save-Png $topModified $portfolioTopModifiedPath
}
finally {
    $topOriginal.Dispose()
    $topModified.Dispose()
}

# Compact portfolio total plus the two account-card amounts.
$lowerOriginal = Open-Bitmap $portfolioLowerSource
$lowerModified = Open-Bitmap $portfolioLowerSource
try {
    Tile-SourcePixels $lowerOriginal (New-Rect 190 104 8 8) $lowerModified (New-Rect 195 103 205 34)

    $compactOne = New-Rect 261 111 11 19
    $compactEight = New-Rect 240 111 13 19
    $compactSuffix = New-Rect 261 111 127 19

    Copy-Pixels $lowerOriginal $compactOne $lowerModified ([System.Drawing.Point]::new(210, 111))
    Copy-Pixels $lowerOriginal $compactEight $lowerModified ([System.Drawing.Point]::new(224, 111))
    Copy-Pixels $lowerOriginal $compactEight $lowerModified ([System.Drawing.Point]::new(238, 111))
    Copy-Pixels $lowerOriginal $compactSuffix $lowerModified ([System.Drawing.Point]::new(257, 111))

    Add-Proof 'portfolio-compact-prefix-1' $portfolioLowerSource $lowerOriginal $compactOne $portfolioLowerModifiedPath $lowerModified (New-Rect 210 111 11 19)
    Add-Proof 'portfolio-compact-prefix-first-8' $portfolioLowerSource $lowerOriginal $compactEight $portfolioLowerModifiedPath $lowerModified (New-Rect 224 111 13 19)
    Add-Proof 'portfolio-compact-prefix-8' $portfolioLowerSource $lowerOriginal $compactEight $portfolioLowerModifiedPath $lowerModified (New-Rect 238 111 13 19)
    Add-Proof 'portfolio-compact-existing-suffix-122.10-EUR' $portfolioLowerSource $lowerOriginal $compactSuffix $portfolioLowerModifiedPath $lowerModified (New-Rect 257 111 127 19)

    # 36 052.61 EUR -> 146 052.61 EUR. Prefix 1, 4, 6 is assembled from
    # native-size glyphs already present in the two adjacent card rows.
    Tile-SourcePixels $lowerOriginal (New-Rect 350 635 8 8) $lowerModified (New-Rect 365 637 52 31)
    $cardOne = New-Rect 482 644 11 17
    $cardFour = New-Rect 466 848 13 17
    $cardSix = New-Rect 397 644 14 17
    $tradeSuffix = New-Rect 417 644 127 17

    Copy-Pixels $lowerOriginal $cardOne $lowerModified ([System.Drawing.Point]::new(367, 644))
    Copy-Pixels $lowerOriginal $cardFour $lowerModified ([System.Drawing.Point]::new(381, 644))
    Copy-Pixels $lowerOriginal $cardSix $lowerModified ([System.Drawing.Point]::new(397, 644))
    Copy-Pixels $lowerOriginal $tradeSuffix $lowerModified ([System.Drawing.Point]::new(417, 644))

    Add-Proof 'trades-prefix-1-from-trades-row' $portfolioLowerSource $lowerOriginal $cardOne $portfolioLowerModifiedPath $lowerModified (New-Rect 367 644 11 17)
    Add-Proof 'trades-prefix-4-from-plan-row' $portfolioLowerSource $lowerOriginal $cardFour $portfolioLowerModifiedPath $lowerModified (New-Rect 381 644 13 17)
    Add-Proof 'trades-prefix-6-from-trades-row' $portfolioLowerSource $lowerOriginal $cardSix $portfolioLowerModifiedPath $lowerModified (New-Rect 397 644 14 17)
    Add-Proof 'trades-existing-suffix-052.61-EUR' $portfolioLowerSource $lowerOriginal $tradeSuffix $portfolioLowerModifiedPath $lowerModified $tradeSuffix

    # 2 069.49 EUR -> 12 069.49 EUR, again using only untouched card glyphs.
    Tile-SourcePixels $lowerOriginal (New-Rect 350 840 8 8) $lowerModified (New-Rect 375 841 41 31)
    $cardTwo = New-Rect 397 848 12 17
    $planSuffix = New-Rect 416 848 128 17

    Copy-Pixels $lowerOriginal $cardOne $lowerModified ([System.Drawing.Point]::new(383, 848))
    Copy-Pixels $lowerOriginal $cardTwo $lowerModified ([System.Drawing.Point]::new(397, 848))
    Copy-Pixels $lowerOriginal $planSuffix $lowerModified ([System.Drawing.Point]::new(416, 848))

    Add-Proof 'plan-prefix-1-from-trades-row' $portfolioLowerSource $lowerOriginal $cardOne $portfolioLowerModifiedPath $lowerModified (New-Rect 383 848 11 17)
    Add-Proof 'plan-prefix-2-from-plan-row' $portfolioLowerSource $lowerOriginal $cardTwo $portfolioLowerModifiedPath $lowerModified (New-Rect 397 848 12 17)
    Add-Proof 'plan-existing-suffix-069.49-EUR' $portfolioLowerSource $lowerOriginal $planSuffix $portfolioLowerModifiedPath $lowerModified $planSuffix

    Save-Png $lowerModified $portfolioLowerModifiedPath
}
finally {
    $lowerOriginal.Dispose()
    $lowerModified.Dispose()
}

# Sticky open-positions header: 36 052.61 EUR -> 146 052.61 EUR.
# The 4 is copied from the card row above, whose glyph is exactly the same height.
$positionsOriginal = Open-Bitmap $positionsHeaderSource
$positionsModified = Open-Bitmap $positionsHeaderSource
$positionsFourSource = Open-Bitmap $portfolioLowerSource
try {
    Tile-SourcePixels $positionsOriginal (New-Rect 195 104 8 8) $positionsModified (New-Rect 198 104 181 32)

    $positionsOne = New-Rect 316 111 11 19
    $positionsFour = New-Rect 466 847 13 19
    $positionsSix = New-Rect 231 111 14 19
    $positionsSuffix = New-Rect 251 111 128 19

    Copy-Pixels $positionsOriginal $positionsOne $positionsModified ([System.Drawing.Point]::new(208, 111))
    Copy-Pixels $positionsFourSource $positionsFour $positionsModified ([System.Drawing.Point]::new(222, 111))
    Copy-Pixels $positionsOriginal $positionsSix $positionsModified ([System.Drawing.Point]::new(238, 111))
    Copy-Pixels $positionsOriginal $positionsSuffix $positionsModified ([System.Drawing.Point]::new(258, 111))

    Add-Proof 'positions-header-prefix-1' $positionsHeaderSource $positionsOriginal $positionsOne $positionsHeaderModifiedPath $positionsModified (New-Rect 208 111 11 19)
    Add-Proof 'positions-header-prefix-4-from-plan-row' $portfolioLowerSource $positionsFourSource $positionsFour $positionsHeaderModifiedPath $positionsModified (New-Rect 222 111 13 19)
    Add-Proof 'positions-header-prefix-6' $positionsHeaderSource $positionsOriginal $positionsSix $positionsHeaderModifiedPath $positionsModified (New-Rect 238 111 14 19)
    Add-Proof 'positions-header-existing-suffix-052.61-EUR' $positionsHeaderSource $positionsOriginal $positionsSuffix $positionsHeaderModifiedPath $positionsModified (New-Rect 258 111 128 19)

    Save-Png $positionsModified $positionsHeaderModifiedPath
}
finally {
    $positionsOriginal.Dispose()
    $positionsModified.Dispose()
    $positionsFourSource.Dispose()
}

# Compact market total: 38 122.10 EUR -> 188 122.10 EUR, plus untouched dropdown.
$marketOriginal = Open-Bitmap $marketSource
$marketModified = Open-Bitmap $marketSource
try {
    Tile-SourcePixels $marketOriginal (New-Rect 180 91 8 8) $marketModified (New-Rect 185 91 207 32)

    $marketOne = New-Rect 242 97 10 16
    $marketEight = New-Rect 224 97 11 16
    $marketSuffix = New-Rect 242 97 111 16
    $marketChevron = New-Rect 363 92 18 26

    Copy-Pixels $marketOriginal $marketOne $marketModified ([System.Drawing.Point]::new(202, 97))
    Copy-Pixels $marketOriginal $marketEight $marketModified ([System.Drawing.Point]::new(215, 97))
    Copy-Pixels $marketOriginal $marketEight $marketModified ([System.Drawing.Point]::new(230, 97))
    Copy-Pixels $marketOriginal $marketSuffix $marketModified ([System.Drawing.Point]::new(248, 97))
    Copy-Pixels $marketOriginal $marketChevron $marketModified ([System.Drawing.Point]::new(371, 92))

    Add-Proof 'markets-prefix-1' $marketSource $marketOriginal $marketOne $marketModifiedPath $marketModified (New-Rect 202 97 10 16)
    Add-Proof 'markets-prefix-first-8' $marketSource $marketOriginal $marketEight $marketModifiedPath $marketModified (New-Rect 215 97 11 16)
    Add-Proof 'markets-prefix-8' $marketSource $marketOriginal $marketEight $marketModifiedPath $marketModified (New-Rect 230 97 11 16)
    Add-Proof 'markets-existing-suffix-122.10-EUR' $marketSource $marketOriginal $marketSuffix $marketModifiedPath $marketModified (New-Rect 248 97 111 16)
    Add-Proof 'markets-existing-chevron' $marketSource $marketOriginal $marketChevron $marketModifiedPath $marketModified (New-Rect 371 92 18 26)

    Save-Png $marketModified $marketModifiedPath
}
finally {
    $marketOriginal.Dispose()
    $marketModified.Dispose()
}

# Build the actual image-only UI assets. Every segment is an unscaled crop from a
# real video frame; the status bar is always excluded.
$portfolioTrack = Join-Path $outputDir 'portfolio-track.png'
New-StackedImage $portfolioTrack @(
    @{ path = $portfolioTopModifiedPath; x = 0; y = 70; height = 725 },
    @{ path = $portfolioLowerModifiedPath; x = 0; y = 600; height = 535 }
)

$portfolioNav = Join-Path $outputDir 'nav-portfolio.png'
New-Crop $portfolioLowerModifiedPath (New-Rect 0 1155 592 125) $portfolioNav
$portfolioNavGlyphs = Join-Path $outputDir 'nav-portfolio-glyphs.png'

$positionsHeader = Join-Path $outputDir 'positions-header.png'
New-OverlayFromRegions $positionsHeaderModifiedPath (New-Rect 0 70 592 184) $positionsHeader @(
    @{ x = 0; y = 0; width = 592; height = 100 },
    @{ x = 24; y = 105; width = 143; height = 70 },
    @{ x = 177; y = 105; width = 131; height = 70 },
    @{ x = 318; y = 105; width = 146; height = 70 },
    @{ x = 475; y = 105; width = 117; height = 70 }
)

$positionsTrack = Join-Path $outputDir 'positions-track.png'
New-StackedImage $positionsTrack @(
    @{ path = (Join-Path $reviewDir 'frame-030.png'); x = 0; y = 254; height = 48 },
    @{ path = (Join-Path $reviewDir 'frame-030.png'); x = 0; y = 302; height = 834 },
    @{ path = (Join-Path $reviewDir 'frame-031.png'); x = 0; y = 970; height = 104 },
    @{ path = (Join-Path $reviewDir 'frame-035.png'); x = 0; y = 306; height = 728 },
    @{ path = (Join-Path $reviewDir 'frame-037.png'); x = 0; y = 686; height = 412 },
    @{ path = (Join-Path $reviewDir 'frame-041.png'); x = 0; y = 436; height = 208 },
    @{ path = (Join-Path $reviewDir 'frame-043.png'); x = 0; y = 318; height = 727 }
)

$marketsHeader = Join-Path $outputDir 'markets-header.png'
New-OverlayFromRegions $marketModifiedPath (New-Rect 0 70 592 194) $marketsHeader @(
    @{ x = 0; y = 0; width = 592; height = 100 },
    @{ x = 24; y = 105; width = 165; height = 70 },
    @{ x = 199; y = 105; width = 151; height = 70 },
    @{ x = 361; y = 105; width = 111; height = 70 },
    @{ x = 507; y = 105; width = 63; height = 70 }
)

$marketsTrack = Join-Path $outputDir 'markets-track.png'
New-StackedImage $marketsTrack @(
    @{ path = $marketModifiedPath; x = 0; y = 264; height = 62 },
    @{ path = $marketModifiedPath; x = 0; y = 326; height = 818 },
    @{ path = (Join-Path $reviewDir 'frame-012.png'); x = 0; y = 750; height = 406 },
    @{ path = (Join-Path $reviewDir 'frame-013.png'); x = 0; y = 986; height = 103 }
)

$marketsNav = Join-Path $outputDir 'nav-markets.png'
New-Crop $marketModifiedPath (New-Rect 0 1155 592 125) $marketsNav
$marketsNavGlyphs = Join-Path $outputDir 'nav-markets-glyphs.png'
New-NavGlyphLayer $marketsNav $marketsNavGlyphs
New-PortfolioNavGlyphLayer $marketsNavGlyphs $portfolioNav $portfolioNavGlyphs

# Native XTB launch animation frames, losslessly cropped from the supplied video.
$splashFrame1 = Join-Path $outputDir 'splash-01.png'
$splashFrame2 = Join-Path $outputDir 'splash-02.png'
$splashFrame3 = Join-Path $outputDir 'splash-03.png'
New-Crop (Join-Path $reviewDir 'frame-003.png') (New-Rect 0 70 592 1210) $splashFrame1
New-Crop (Join-Path $reviewDir 'frame-004.png') (New-Rect 0 70 592 1210) $splashFrame2
New-Crop (Join-Path $reviewDir 'frame-005.png') (New-Rect 0 70 592 1210) $splashFrame3

# Visual before/after evidence sheet. It contains only unscaled source crops.
$proofSheetPath = Join-Path $proofDir 'before-after.png'
$proofSheet = [System.Drawing.Bitmap]::new(800, 310, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$proofGraphics = [System.Drawing.Graphics]::FromImage($proofSheet)
try {
    $proofGraphics.Clear([System.Drawing.Color]::FromArgb(19, 18, 21))
    $pairs = @(
        @{ before = $portfolioTopSource; after = $portfolioTopModifiedPath; rect = (New-Rect 100 195 390 70); y = 0 },
        @{ before = $portfolioLowerSource; after = $portfolioLowerModifiedPath; rect = (New-Rect 190 95 210 45); y = 75 },
        @{ before = $portfolioLowerSource; after = $portfolioLowerModifiedPath; rect = (New-Rect 340 625 220 50); y = 125 },
        @{ before = $portfolioLowerSource; after = $portfolioLowerModifiedPath; rect = (New-Rect 340 830 220 55); y = 180 },
        @{ before = $positionsHeaderSource; after = $positionsHeaderModifiedPath; rect = (New-Rect 190 95 210 45); y = 240 }
    )
    foreach ($pair in $pairs) {
        $beforeBitmap = Open-Bitmap $pair.before
        $afterBitmap = Open-Bitmap $pair.after
        try {
            $beforeCrop = $beforeBitmap.Clone($pair.rect, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $afterCrop = $afterBitmap.Clone($pair.rect, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            try {
                $proofGraphics.DrawImageUnscaled($beforeCrop, 0, $pair.y)
                $proofGraphics.DrawImageUnscaled($afterCrop, 400, $pair.y)
            }
            finally {
                $beforeCrop.Dispose()
                $afterCrop.Dispose()
            }
        }
        finally {
            $beforeBitmap.Dispose()
            $afterBitmap.Dispose()
        }
    }
    Save-Png $proofSheet $proofSheetPath
}
finally {
    $proofGraphics.Dispose()
    $proofSheet.Dispose()
}

$assetFiles = @(
    $portfolioTrack,
    $portfolioNav,
    $positionsHeader,
    $positionsTrack,
    $marketsHeader,
    $marketsTrack,
    $marketsNav,
    $portfolioTopModifiedPath,
    $portfolioLowerModifiedPath,
    $marketModifiedPath,
    $positionsHeaderModifiedPath,
    $proofSheetPath
)

$manifest = [pscustomobject]@{
    generatedAt = (Get-Date).ToString('o')
    method = 'lossless-pixel-copy-only'
    browserRenderedVisibleText = $false
    imageScalingDuringAssetBuild = $false
    arithmetic = [pscustomobject]@{
        tradesEur = 146052.61
        investmentPlansEur = 12069.49
        totalEur = 188122.10
        exactEquation = $null
        tradesProfitEur = -4500.18
        plansProfitEur = -30.51
        totalProfitEur = -4530.69
        exactProfitEquation = '-4 500.18 + -30.51 = -4 530.69'
    }
    glyphCopies = $proofRecords
    allGlyphCopiesExact = -not ($proofRecords | Where-Object { -not $_.exactPixelMatch })
    outputs = @($assetFiles | ForEach-Object {
        [pscustomobject]@{
            file = $_
            sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash.ToLowerInvariant()
        }
    })
}

$manifestPath = Join-Path $proofDir 'pixel-proof.json'
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding utf8

if (-not $manifest.allGlyphCopiesExact) {
    throw 'At least one composed glyph is not an exact pixel match.'
}

Write-Output "Built image-only UI assets in $outputDir"
Write-Output "Exact glyph copies: $($proofRecords.Count)"
Write-Output "Proof manifest: $manifestPath"
