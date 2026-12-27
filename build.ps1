# Compiles the battery reader and packs dist\G502Battery_<version>.rmskin.
# Needs only Windows: it uses the C# compiler that ships with .NET Framework 4.
param([string]$Version = '1.0.0')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$bin = Join-Path $root 'skin\G502Battery\@Resources\bin'
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $bin, $dist | Out-Null
& $csc /nologo /optimize+ /platform:anycpu /target:exe "/out:$bin\G502Battery.exe" "$root\src\G502Battery.cs"
if ($LASTEXITCODE -ne 0) { throw 'Compile failed' }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$out = Join-Path $dist "G502Battery_$Version.rmskin"
if (Test-Path $out) { Remove-Item $out }
$zip = [IO.Compression.ZipFile]::Open($out, 'Create')
try {
    $manifest = "[rmskin]`r`nName=G502 Battery`r`nAuthor=rm968211`r`nVersion=$Version`r`nLoadType=Skin`r`nLoad=G502Battery\G502Battery.ini`r`nVariableFiles=G502Battery\@Resources\Settings.inc`r`nMinimumRainmeter=4.5.0.0`r`nMinimumWindows=6.1`r`n"
    $writer = New-Object IO.StreamWriter($zip.CreateEntry('RMSKIN.ini').Open(), [Text.Encoding]::Unicode)
    $writer.Write($manifest); $writer.Dispose()
    $skin = Join-Path $root 'skin'
    Get-ChildItem $skin -Recurse -File | Where-Object Name -ne 'last.txt' | ForEach-Object {
        $name = 'Skins/' + $_.FullName.Substring($skin.Length + 1).Replace('\', '/')
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $name)
    }
} finally { $zip.Dispose() }

# Rainmeter's installer expects a 16-byte footer: zip size, flags, "RMSKIN\0".
$size = (Get-Item $out).Length
$fs = [IO.File]::Open($out, 'Append')
try {
    $footer = [BitConverter]::GetBytes([int64]$size) + [byte]0 + [Text.Encoding]::ASCII.GetBytes("RMSKIN`0")
    $fs.Write($footer, 0, $footer.Length)
} finally { $fs.Dispose() }
Write-Output $out
