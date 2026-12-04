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
$cliVersion = "0.2.0"
$cliSha256 = "REPLACE_WITH_V0.2.0_SHA256"

$cliDir = Join-Path $rootPath "Crashpad\Tools\Windows\bugsplat-cli-$cliVersion"
$cli = Join-Path $cliDir "bugsplat.exe"
$symbolFile = "$appName.exe"

# Download the BugSplat CLI if this version isn't there yet
if (-not (Test-Path $cli)) {
    if ($cliSha256 -like "REPLACE_WITH_*") {
        Write-Error "The BugSplat CLI checksum in $PSCommandPath is a placeholder. Set `$cliSha256 to the SHA-256 of the v$cliVersion Windows archive."
        exit 1
    }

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

        Expand-Archive -Path $archive -DestinationPath (Join-Path $tempDir "extracted") -Force
        New-Item -ItemType Directory -Path $cliDir -Force | Out-Null
        Move-Item -Path (Join-Path $tempDir "extracted\bugsplat.exe") -Destination $cli -Force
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
