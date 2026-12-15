param(
    [Parameter(Mandatory=$true)][string]$rootPath,      # %1
    [Parameter(Mandatory=$true)][string]$symbolsDir,    # %2
    [Parameter(Mandatory=$true)][string]$database,      # %3
    [Parameter(Mandatory=$true)][string]$appName,       # %4
    [Parameter(Mandatory=$true)][string]$version        # %5
)

# The BugSplat CLI reads the database's OAuth Client ID and Client Secret from these variables.
# Without them, skip the upload so the sample still builds.
if (-not $env:BUGSPLAT_CLIENT_ID -or -not $env:BUGSPLAT_CLIENT_SECRET) {
    Write-Warning "BUGSPLAT_CLIENT_ID and BUGSPLAT_CLIENT_SECRET are not set, so symbols were not uploaded."
    exit 0
}

# The BugSplat CLI release to download. To move to a newer release, change both values; the
# checksum is in the .sha256 file beside the archive on the release page.
$cliVersion = "0.4.0"
$cliSha256 = "7c73f67c95ceba357097d28d4599c8b5054c74e7c11128e4c2de30d44e319cc8"

$cliDir = Join-Path $rootPath "Crashpad\Tools\Windows\bugsplat-cli-$cliVersion"
$cli = Join-Path $cliDir "bugsplat.exe"
$symbolFile = "$appName.exe"

# Download the BugSplat CLI if this version isn't there yet
if (-not (Test-Path $cli)) {
    $archiveName = "bugsplat-cli-x86_64-pc-windows-msvc.zip"
    $url = "https://github.com/BugSplat-Git/bugsplat-cli/releases/download/v$cliVersion/$archiveName"
    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ([System.IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    $archive = Join-Path $tempDir $archiveName

    try {
        Write-Host "Downloading BugSplat CLI v$cliVersion..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = "SilentlyContinue"
        Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing

        $actual = (Get-FileHash -Algorithm SHA256 -Path $archive).Hash
        if ($actual -ne $cliSha256) {
            Write-Error "Checksum mismatch for ${archiveName}: expected $cliSha256, got $actual"
            exit 1
        }

        Expand-Archive -Path $archive -DestinationPath (Join-Path $tempDir "extracted") -Force -ErrorAction Stop
        New-Item -ItemType Directory -Path $cliDir -Force -ErrorAction Stop | Out-Null
        Move-Item -Path (Join-Path $tempDir "extracted\bugsplat.exe") -Destination $cli -Force -ErrorAction Stop
        Write-Host "Downloaded BugSplat CLI to $cli"
    }
    catch {
        Write-Error "Failed to download the BugSplat CLI: $_"
        exit 1
    }
    finally {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

& $cli symbols upload -b $database -a $appName -v $version -d $symbolsDir -f $symbolFile -m

if ($LASTEXITCODE -ne 0) {
    Write-Error "Symbol upload failed with exit code $LASTEXITCODE"
    exit $LASTEXITCODE
}
