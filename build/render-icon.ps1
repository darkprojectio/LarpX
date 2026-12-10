param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..\assets')
)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$xaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Width="256" Height="256">
  <Grid.Background>
    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#1A0B26" Offset="0"/>
      <GradientStop Color="#0A0410" Offset="1"/>
    </LinearGradientBrush>
  </Grid.Background>
  <Border Margin="6" CornerRadius="52" BorderThickness="3" BorderBrush="#4DFF5C86" Background="#120A1E">
    <Viewbox Margin="44">
      <Canvas Width="800" Height="900">
        <Path Data="M240 210 H350 L400 260 V540 H600 V660 L560 700 H240 Z" Fill="Transparent" Stroke="#FF5C86"
              StrokeThickness="16" StrokeLineJoin="Miter" Opacity="0.45" RenderTransformOrigin="0.5,0.5">
          <Path.RenderTransform><SkewTransform AngleX="-9"/></Path.RenderTransform>
        </Path>
        <Path Data="M240 210 H350 L400 260 V540 H600 V660 L560 700 H240 Z" Stroke="#FFF3DA"
              StrokeThickness="7" StrokeLineJoin="Miter" StrokeStartLineCap="Square" StrokeEndLineCap="Square"
              RenderTransformOrigin="0.5,0.5">
          <Path.Fill>
            <LinearGradientBrush StartPoint="0.05,0" EndPoint="0.85,1">
              <GradientStop Color="#FF4D9D" Offset="0"/>
              <GradientStop Color="#FF6A3D" Offset="0.34"/>
              <GradientStop Color="#FF9A2E" Offset="0.68"/>
              <GradientStop Color="#FFD94A" Offset="1"/>
            </LinearGradientBrush>
          </Path.Fill>
          <Path.RenderTransform><SkewTransform AngleX="-9"/></Path.RenderTransform>
        </Path>
      </Canvas>
    </Viewbox>
  </Border>
</Grid>
'@

$root = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
$root.Measure((New-Object System.Windows.Size(256, 256)))
$root.Arrange((New-Object System.Windows.Rect(0, 0, 256, 256)))
$root.UpdateLayout()

$bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(256, 256, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
$bmp.Render($root)

$png = New-Object System.IO.MemoryStream
$enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
$enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
$enc.Save($png)
$pngBytes = $png.ToArray()

$pngPath = Join-Path $OutDir 'logo.png'
[System.IO.File]::WriteAllBytes($pngPath, $pngBytes)

# PNG-based ICO (Windows Vista+)
$icoPath = Join-Path $OutDir 'icon.ico'
$fs = [System.IO.File]::Create($icoPath)
$bw = New-Object System.IO.BinaryWriter($fs)
$bw.Write([UInt16]0)      # reserved
$bw.Write([UInt16]1)      # type: icon
$bw.Write([UInt16]1)      # count
$bw.Write([Byte]0)        # width 256
$bw.Write([Byte]0)        # height 256
$bw.Write([Byte]0)        # palette
$bw.Write([Byte]0)        # reserved
$bw.Write([UInt16]1)      # planes
$bw.Write([UInt16]32)     # bpp
$bw.Write([UInt32]$pngBytes.Length)
$bw.Write([UInt32]22)     # offset
$bw.Write($pngBytes)
$bw.Close()
$fs.Close()

Write-Output $pngPath
Write-Output $icoPath
