param(
    [Parameter(Mandatory = $true)][string]$SourceDir,
    [Parameter(Mandatory = $true)][string]$OutputExe
)

$ErrorActionPreference = "Stop"

$srcFull = (Resolve-Path $SourceDir).Path
$outFull = [System.IO.Path]::GetFullPath($OutputExe)
$outDir = [System.IO.Path]::GetDirectoryName($outFull)
if (-not (Test-Path $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$tmpDir = Join-Path $env:TEMP ("res_gmtpc_sfx_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

try {
    $zipPath = Join-Path $tmpDir "payload.zip"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($srcFull, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)

    $stubCs = Join-Path $tmpDir "Stub.cs"
    $stubExe = Join-Path $tmpDir "Stub.exe"

    $code = @"
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;

class Program {
    [STAThread]
    static void Main(string[] args) {
        try {
            string self = Process.GetCurrentProcess().MainModule.FileName;
            FileInfo fi = new FileInfo(self);
            string extractRoot = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Resolution-GMTPC",
                "runtime_" + fi.Length + "_" + fi.LastWriteTimeUtc.Ticks
            );
            string targetExe = Path.Combine(extractRoot, "resolution_gmtpc.exe");
            if (!File.Exists(targetExe)) {
                if (Directory.Exists(extractRoot)) {
                    try { Directory.Delete(extractRoot, true); } catch { }
                }
                Directory.CreateDirectory(extractRoot);
                using (FileStream fs = new FileStream(self, FileMode.Open, FileAccess.Read, FileShare.Read)) {
                    if (fs.Length < 16) return;
                    fs.Seek(-16, SeekOrigin.End);
                    byte[] trailer = new byte[16];
                    fs.Read(trailer, 0, 16);
                    long magic = BitConverter.ToInt64(trailer, 8);
                    if (magic != 0x4350544D47534552L) return;
                    long payloadLen = BitConverter.ToInt64(trailer, 0);
                    long payloadStart = fs.Length - 16 - payloadLen;
                    string tmpZip = Path.Combine(extractRoot, "_payload.zip");
                    using (FileStream zfs = new FileStream(tmpZip, FileMode.Create, FileAccess.Write)) {
                        fs.Seek(payloadStart, SeekOrigin.Begin);
                        byte[] buf = new byte[81920];
                        long rem = payloadLen;
                        while (rem > 0) {
                            int r = fs.Read(buf, 0, (int)Math.Min(buf.Length, rem));
                            if (r <= 0) break;
                            zfs.Write(buf, 0, r);
                            rem -= r;
                        }
                    }
                    ZipFile.ExtractToDirectory(tmpZip, extractRoot);
                    try { File.Delete(tmpZip); } catch { }
                }
            }
            var psi = new ProcessStartInfo(targetExe) {
                WorkingDirectory = extractRoot,
                UseShellExecute = false
            };
            Process.Start(psi);
        } catch (Exception ex) {
            Console.Error.WriteLine(ex.Message);
        }
    }
}
"@
    Set-Content -Path $stubCs -Value $code -Encoding UTF8

    $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    if (-not (Test-Path $csc)) {
        $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"
    }
    if (-not (Test-Path $csc)) {
        throw "csc.exe not found"
    }

    & $csc /nologo /target:winexe /optimize+ /r:System.IO.Compression.FileSystem.dll /out:$stubExe $stubCs
    if ($LASTEXITCODE -ne 0) {
        throw "csc compilation failed"
    }

    $zipBytes = [System.IO.File]::ReadAllBytes($zipPath)
    $stubBytes = [System.IO.File]::ReadAllBytes($stubExe)
    $payloadLenBytes = [BitConverter]::GetBytes([int64]$zipBytes.Length)
    $magicBytes = [BitConverter]::GetBytes([int64]0x4350544D47534552L)

    $outStream = [System.IO.File]::Create($outFull)
    try {
        $outStream.Write($stubBytes, 0, $stubBytes.Length)
        $outStream.Write($zipBytes, 0, $zipBytes.Length)
        $outStream.Write($payloadLenBytes, 0, 8)
        $outStream.Write($magicBytes, 0, 8)
    } finally {
        $outStream.Dispose()
    }

    $sizeMb = [Math]::Round((Get-Item $outFull).Length / 1MB, 2)
    Write-Host "Packaged standalone EXE: $outFull ($sizeMb MB)"
} finally {
    if (Test-Path $tmpDir) {
        Remove-Item -Path $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
