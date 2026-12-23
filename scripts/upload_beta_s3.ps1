param(
    [Parameter(Mandatory = $true)][string]$FilePath,
    [Parameter(Mandatory = $true)][string]$Owner,
    [Parameter(Mandatory = $true)][string]$Repo,
    [Parameter(Mandatory = $true)][string]$Tag,
    [Parameter(Mandatory = $true)][string]$ReleaseName,
    [Parameter(Mandatory = $true)][string]$AssetName
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $FilePath)) {
    throw "File not found: $FilePath"
}

$token = $env:GITHUB_TOKEN
if (-not $token) {
    $token = $env:GH_TOKEN
}
if (-not $token -and (Get-Command gh -ErrorAction SilentlyContinue)) {
    $token = (& gh auth token 2>$null | Out-String).Trim()
}
if (-not $token) {
    throw "Missing GitHub token! Set GITHUB_TOKEN or login with 'gh auth login'."
}

$headers = @{
    Authorization = "Bearer $token"
    Accept        = "application/vnd.github+json"
    "User-Agent"  = "Resolution-GMTPC-Uploader"
}

$apiBase = "https://api.github.com/repos/$Owner/$Repo"

# Find or create release "beta flutter"
$release = $null
try {
    $release = Invoke-RestMethod -Method Get -Uri "$apiBase/releases/tags/$Tag" -Headers $headers
} catch {
    Write-Host "[INFO] Release '$Tag' not found. Creating '$ReleaseName'..."
    $body = @{
        tag_name   = $Tag
        name       = $ReleaseName
        body       = "Automated beta flutter release for $Owner/$Repo"
        prerelease = $true
        draft      = $false
    } | ConvertTo-Json
    $release = Invoke-RestMethod -Method Post -Uri "$apiBase/releases" -Headers $headers -ContentType "application/json" -Body $body
}

$releaseId = $release.id
Write-Host "[INFO] Target release: $ReleaseName (id=$releaseId, tag=$Tag)"

# Delete existing asset with same name before uploading
foreach ($asset in @($release.assets)) {
    if ($asset.name -eq $AssetName) {
        Write-Host "[INFO] Removing old asset '$AssetName' (id=$($asset.id))..."
        Invoke-RestMethod -Method Delete -Uri "$apiBase/releases/assets/$($asset.id)" -Headers $headers | Out-Null
    }
}

$fileFull = (Resolve-Path $FilePath).Path
$fileSize = (Get-Item $fileFull).Length
$uploadUrl = "https://uploads.github.com/repos/$Owner/$Repo/releases/$releaseId/assets?name=$([uri]::EscapeDataString($AssetName))"
$maxRetries = 20
$minPeakMbps = 7.0

for ($attempt = 1; $attempt -le ($maxRetries + 1); $attempt++) {
    $isFinalAttempt = ($attempt -eq ($maxRetries + 1))
    Write-Host ""
    Write-Host "=== Edge S3 Upload Attempt $attempt / $($maxRetries + 1) ==="

    $req = [System.Net.HttpWebRequest]::Create($uploadUrl)
    $req.Method = "POST"
    $req.ContentType = "application/octet-stream"
    $req.ContentLength = $fileSize
    $req.AllowWriteStreamBuffering = $false
    $req.Timeout = 300000
    $req.ReadWriteTimeout = 300000
    $req.Headers.Add("Authorization", "Bearer $token")
    $req.Accept = "application/vnd.github+json"
    $req.UserAgent = "Resolution-GMTPC-Uploader"

    $peakMbps = 0.0
    $abortedForSpeed = $false
    $buffer = New-Object byte[] 65536
    $sent = [int64]0
    $windowBytes = [int64]0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $winSw = [System.Diagnostics.Stopwatch]::StartNew()

    $fs = [System.IO.File]::OpenRead($fileFull)
    try {
        $reqStream = $req.GetRequestStream()
        try {
            while (($read = $fs.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $reqStream.Write($buffer, 0, $read)
                $sent += $read
                $windowBytes += $read

                if ($winSw.Elapsed.TotalSeconds -ge 0.5) {
                    $mbps = ($windowBytes * 8.0) / 1000000.0 / $winSw.Elapsed.TotalSeconds
                    if ($mbps -gt $peakMbps) { $peakMbps = $mbps }
                    $pct = [Math]::Round(($sent * 100.0) / $fileSize, 1)
                    Write-Host ("  [SPEED] {0:N2} Mbps | Peak: {1:N2} Mbps | {2:N1}%" -f $mbps, $peakMbps, $pct)
                    $windowBytes = 0
                    $winSw.Restart()

                    if (-not $isFinalAttempt -and $sw.Elapsed.TotalSeconds -ge 2.5 -and $peakMbps -le $minPeakMbps) {
                        Write-Host ("  [RETRY] Peak {0:N2} Mbps <= {1:N1} Mbps. Aborting & retrying..." -f $peakMbps, $minPeakMbps)
                        $abortedForSpeed = $true
                        break
                    }
                }
            }
        } finally {
            $reqStream.Dispose()
        }
    } finally {
        $fs.Dispose()
    }

    if ($abortedForSpeed) {
        try { $req.Abort() } catch { }
        Start-Sleep -Seconds 2
        continue
    }

    if ($winSw.Elapsed.TotalSeconds -gt 0.05 -and $windowBytes -gt 0) {
        $mbps = ($windowBytes * 8.0) / 1000000.0 / $winSw.Elapsed.TotalSeconds
        if ($mbps -gt $peakMbps) { $peakMbps = $mbps }
    }

    try {
        $resp = $req.GetResponse()
        $resp.Close()
        Write-Host ("[SUCCESS] Uploaded '$AssetName' in {0:N2}s | Peak: {1:N2} Mbps" -f $sw.Elapsed.TotalSeconds, $peakMbps)
        exit 0
    } catch {
        Write-Host "[WARN] Upload response failed: $($_.Exception.Message)"
        if ($isFinalAttempt) {
            throw
        }
        Start-Sleep -Seconds 2
    }
}

exit 1
