import 'dart:convert';

import 'core.dart';

class ApkArtifact {
  const ApkArtifact({
    required this.abi,
    required this.url,
    required this.sha256,
    required this.size,
  });
  final String abi, url, sha256;
  final int size;

  String get sizeLabel =>
      size > 0 ? '${(size / 1048576).toStringAsFixed(1)} MB' : '';
}

class ReleaseUpdate {
  const ReleaseUpdate({
    required this.version,
    required this.buildNumber,
    required this.notes,
    required this.apks,
  });
  final String version, notes;
  final int buildNumber;
  final Map<String, ApkArtifact> apks;

  bool get isNewer => buildNumber > appBuild;

  ApkArtifact? pickFor(List<String> deviceAbis) {
    for (final abi in deviceAbis) {
      final hit = apks[abi];
      if (hit != null) return hit;
    }
    return apks['universal'] ?? apks['arm64-v8a'] ?? apks.values.firstOrNull;
  }
}

class DownloadProgress {
  const DownloadProgress({
    required this.percent,
    required this.downloaded,
    required this.total,
  });
  final int percent, downloaded, total;
}

ReleaseUpdate? parseReleaseUpdate(String rawJson) {
  final decoded = jsonDecode(rawJson);
  if (decoded is! Map<String, dynamic>) return null;
  final version = (decoded['version'] as String?)?.trim() ?? '';
  final build = decoded['build_number'];
  final buildNumber = build is int
      ? build
      : int.tryParse(build?.toString() ?? '') ?? 0;
  if (version.isEmpty || buildNumber <= 0) return null;
  final notes = (decoded['notes'] as String?)?.trim() ?? '';
  final apks = <String, ApkArtifact>{};
  final rawApks = decoded['apks'];
  if (rawApks is Map) {
    for (final entry in rawApks.entries) {
      final k = entry.key.toString();
      final v = entry.value;
      if (v is! Map) continue;
      final url = (v['url'] as String?)?.trim() ?? '';
      final sha = (v['sha256'] as String?)?.trim().toLowerCase() ?? '';
      final sz = v['size'] is int
          ? v['size'] as int
          : int.tryParse(v['size']?.toString() ?? '') ?? 0;
      if (url.startsWith('https://') &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(sha)) {
        apks[k] = ApkArtifact(abi: k, url: url, sha256: sha, size: sz);
      }
    }
  }
  return ReleaseUpdate(
    version: version,
    buildNumber: buildNumber,
    notes: notes,
    apks: apks,
  );
}
