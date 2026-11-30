param(
    [string]$VideoPath = 'D:\XTB\xtb-loading-source.mp4',
    [string]$OutputDirectory = 'D:\XTB\splash-frames-dense',
    [double]$StartSeconds = 1.0,
    [double]$EndSeconds = 2.45,
    [double]$FramesPerSecond = 12.0
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Drawing

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null

$player = [System.Windows.Media.MediaPlayer]::new()
$player.Volume = 0
$player.ScrubbingEnabled = $true
$player.Open([Uri]::new($VideoPath))

$deadline = [DateTime]::UtcNow.AddSeconds(8)
while (($player.NaturalVideoWidth -le 0 -or $player.NaturalVideoHeight -le 0) -and [DateTime]::UtcNow -lt $deadline) {
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
        [Action]{},
        [System.Windows.Threading.DispatcherPriority]::Background
    )
    Start-Sleep -Milliseconds 40
}

if ($player.NaturalVideoWidth -le 0 -or $player.NaturalVideoHeight -le 0) {
    $player.Close()
    throw 'Windows Media Foundation could not decode the supplied MP4.'
}

$width = $player.NaturalVideoWidth
$height = $player.NaturalVideoHeight
$frameCount = [int][Math]::Floor(($EndSeconds - $StartSeconds) * $FramesPerSecond) + 1

for ($index = 0; $index -lt $frameCount; $index++) {
    $seconds = $StartSeconds + ($index / $FramesPerSecond)
    $player.Position = [TimeSpan]::FromSeconds($seconds)
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
        [Action]{},
        [System.Windows.Threading.DispatcherPriority]::Render
    )
    Start-Sleep -Milliseconds 55

    $visual = [System.Windows.Media.DrawingVisual]::new()
    $context = $visual.RenderOpen()
    $context.DrawVideo($player, [System.Windows.Rect]::new(0, 0, $width, $height))
    $context.Close()

    $render = [System.Windows.Media.Imaging.RenderTargetBitmap]::new(
        $width,
        $height,
        96,
        96,
        [System.Windows.Media.PixelFormats]::Pbgra32
    )
    $render.Render($visual)

    $encoder = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($render))
    $rawPath = Join-Path $OutputDirectory ('raw-{0:D3}.png' -f $index)
    $stream = [IO.File]::Open($rawPath, [IO.FileMode]::Create)
    try { $encoder.Save($stream) } finally { $stream.Dispose() }

    $source = [System.Drawing.Bitmap]::FromFile($rawPath)
    try {
        $cropY = [Math]::Min(70, [Math]::Max(0, $source.Height - 1))
        $crop = $source.Clone(
            [System.Drawing.Rectangle]::new(0, $cropY, $source.Width, $source.Height - $cropY),
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
        )
        try {
            $outputPath = Join-Path $OutputDirectory ('splash-{0:D3}.png' -f $index)
            $crop.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        }
        finally { $crop.Dispose() }
    }
    finally { $source.Dispose() }
    Remove-Item -LiteralPath $rawPath
}

$player.Close()
Write-Output "Extracted $frameCount dense splash frames at ${FramesPerSecond}fps ($width x $height source)."
