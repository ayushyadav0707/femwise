$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'website'
$apkDirectory = Join-Path $root 'build/app/outputs/flutter-apk'
$pubspec = Get-Content -Raw -LiteralPath (Join-Path $root 'pubspec.yaml')
$versionMatch = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)\+\d+')
if (!$versionMatch.Success) { throw 'Could not read the Android version from pubspec.yaml.' }
$version = $versionMatch.Groups[1].Value
$destination = Join-Path $root "build/website/femwise-$version"

$siteFiles = @(
    'index.html', 'vercel.json', 'css/style.css', 'js/main.js',
    'assets/brand/illustration.png', 'assets/brand/femwise-icon.png',
    'assets/screens/4.jpg', 'assets/screens/7.jpg', 'assets/screens/10.jpg',
    'assets/screens/12.jpg', 'assets/screens/13.jpg', 'assets/screens/14.jpg',
    'assets/screens/f1.jpg', 'assets/screens/f2.jpg', 'assets/screens/f3.jpg',
    'assets/screens/o1.jpg', 'assets/screens/o2.jpg'
)
$files = @{}
foreach ($file in $siteFiles) {
    $files[$file] = Join-Path $source $file
}
$downloadNames = @{
    'arm64-v8a' = 'Femwise.apk'
    'armeabi-v7a' = 'Femwise-32bit.apk'
}
foreach ($abi in $downloadNames.Keys) {
    $apk = Join-Path $apkDirectory "FemWise-$version-$abi.apk"
    if (!(Test-Path -LiteralPath $apk -PathType Leaf)) {
        $apk = Join-Path $apkDirectory "app-$abi-release.apk"
    }
    if (!(Test-Path -LiteralPath $apk -PathType Leaf)) {
        throw "Missing the $abi APK. Build both signed release APKs first."
    }
    $files["downloads/$($downloadNames[$abi])"] = $apk
}

if (Test-Path -LiteralPath $destination) {
    $expected = @($files.Keys | ForEach-Object { Join-Path $destination $_ })
    $expected += Join-Path $destination '.gitignore'
    $expected += Join-Path $destination '.vercel/project.json'
    $expected += Join-Path $destination '.vercel/README.txt'
    $unexpected = Get-ChildItem -LiteralPath $destination -File -Force -Recurse |
        Where-Object { $_.FullName -notin $expected }
    if ($unexpected) {
        throw "The output folder contains extra files. Move them out before preparing: $destination"
    }
}

foreach ($entry in $files.GetEnumerator()) {
    $target = Join-Path $destination $entry.Key
    New-Item -Path (Split-Path $target -Parent) -ItemType Directory -Force | Out-Null
    Copy-Item -LiteralPath $entry.Value -Destination $target -Force
}

$html = Get-Content -LiteralPath (Join-Path $source 'index.html') -Raw -Encoding UTF8
$html = $html -replace '(?<=data-apk-version>)[^<]+', $version
[IO.File]::WriteAllText((Join-Path $destination 'index.html'), $html)
$bytes = ($files.Keys | ForEach-Object { (Get-Item -LiteralPath (Join-Path $destination $_)).Length } | Measure-Object -Sum).Sum

Write-Output "Vercel deployment folder: $destination"
Write-Output "Total file size: $bytes bytes"
Write-Output "Deploy with: npx vercel deploy --prod --archive=tgz --cwd `"$destination`""
