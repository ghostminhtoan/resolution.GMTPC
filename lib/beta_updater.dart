import 'dart:convert';
import 'dart:io';

typedef ProgressCallback = void Function(double progress, String detail);

class BetaUpdater {
  static const _owner = 'ghostminhtoan';
  static const _repo = 'resolution.GMTPC';
  static const _tag = 'beta-flutter';
  static const _assetName = 'Resolution-GMTPC.exe';

  static Future<String?> downloadAndApplyUpdate({
    required ProgressCallback onProgress,
    required void Function() onBeforeExit,
  }) async {
    final client = HttpClient()
      ..userAgent = 'Resolution-GMTPC-Updater'
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      onProgress(0.05, 'Checking release...');
      final apiUri = Uri.parse(
        'https://api.github.com/repos/$_owner/$_repo/releases/tags/$_tag',
      );
      final metaReq = await client.getUrl(apiUri);
      metaReq.headers.set('Accept', 'application/vnd.github+json');
      final metaResp = await metaReq.close();

      if (metaResp.statusCode != 200) {
        return 'HTTP ${metaResp.statusCode}';
      }

      final metaBody = await metaResp.transform(utf8.decoder).join();
      final json = jsonDecode(metaBody) as Map<String, dynamic>;
      final assets = (json['assets'] as List<dynamic>? ?? []);

      String? downloadUrl;
      for (final item in assets) {
        final m = item as Map<String, dynamic>;
        if (m['name'] == _assetName) {
          downloadUrl = m['browser_download_url'] as String?;
          break;
        }
      }
      if (downloadUrl == null && assets.isNotEmpty) {
        final first = assets.first as Map<String, dynamic>;
        downloadUrl = first['browser_download_url'] as String?;
      }
      if (downloadUrl == null || downloadUrl.isEmpty) {
        return 'No asset found in release $_tag';
      }

      onProgress(0.1, 'Downloading $_assetName...');
      final dlReq = await client.getUrl(Uri.parse(downloadUrl));
      dlReq.followRedirects = true;
      final dlResp = await dlReq.close();
      if (dlResp.statusCode != 200) {
        return 'Download HTTP ${dlResp.statusCode}';
      }

      final total = dlResp.contentLength;
      final tmpExe = File(
        '${Directory.systemTemp.path}\\Resolution-GMTPC-update.exe',
      );
      final sink = tmpExe.openWrite();
      var received = 0;

      await for (final chunk in dlResp) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final pct = received / total;
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
          onProgress(pct, '$mb / $totalMb MB (${(pct * 100).toStringAsFixed(0)}%)');
        } else {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          onProgress(0.5, '$mb MB');
        }
      }
      await sink.flush();
      await sink.close();

      final currentExe = Platform.resolvedExecutable;
      final scriptFile = File(
        '${Directory.systemTemp.path}\\res_gmtpc_apply_update.ps1',
      );
      await scriptFile.writeAsString('''
Start-Sleep -Seconds 2
Copy-Item -Path "${tmpExe.path}" -Destination "$currentExe" -Force
Start-Process -FilePath "$currentExe"
Remove-Item -Path "${tmpExe.path}" -Force -ErrorAction SilentlyContinue
Remove-Item -Path "${scriptFile.path}" -Force -ErrorAction SilentlyContinue
''');

      onProgress(1.0, 'Applying update...');
      await Process.start(
        'powershell',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          scriptFile.path,
        ],
        mode: ProcessStartMode.detached,
      );

      onBeforeExit();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      client.close(force: true);
    }
  }
}
