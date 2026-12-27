/// Official DSH release metadata and pasted download links. Pure Dart so the
/// selection screen and native hand-off share one definition without I/O.
library;

const dshNpmPackage = '@deepseek-ai/dsh';
const dshGithubRepo = 'deepseek-ai/deepseek-harness';
final Uri dshNpmRegistryUri = Uri.https('registry.npmjs.org', '/@deepseek-ai%2Fdsh');
final Uri dshGithubReleasesUri = Uri.https('api.github.com', '/repos/$dshGithubRepo/releases');

enum DshReleaseSource { npm, github, link }

class DshRelease {
  const DshRelease({
    required this.source,
    required this.version,
    required this.downloadUrl,
    this.integrity,
    this.size,
  });

  final DshReleaseSource source;
  final String version;
  final Uri downloadUrl;
  final String? integrity;
  final int? size;
}

class DshReleaseFormatException implements Exception {
  const DshReleaseFormatException(this.message);
  final String message;
  @override
  String toString() => 'DshReleaseFormatException: $message';
}

final _version = RegExp(r'^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$');
final _safeArchive = RegExp(r'\.(?:tgz|tar\.gz|zip)$', caseSensitive: false);

Uri _httpsUrl(Object? raw, String field) {
  final uri = raw is String ? Uri.tryParse(raw) : null;
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    throw DshReleaseFormatException('$field must be an HTTPS URL');
  }
  return uri;
}

/// Parses the official npm registry document into selectable DSH versions.
/// The registry object is large; only release metadata is retained here.
List<DshRelease> parseDshNpmMetadata(Object? json) {
  if (json is! Map) throw const DshReleaseFormatException('npm metadata must be an object');
  final versions = json['versions'];
  if (versions is! Map) throw const DshReleaseFormatException('npm metadata has no version map');
  final releases = <DshRelease>[];
  for (final entry in versions.entries) {
    final version = entry.key;
    final data = entry.value;
    if (version is! String || !_version.hasMatch(version) || data is! Map) continue;
    final dist = data['dist'];
    if (dist is! Map) continue;
    try {
      releases.add(DshRelease(
        source: DshReleaseSource.npm,
        version: version,
        downloadUrl: _httpsUrl(dist['tarball'], 'npm tarball'),
        integrity: dist['integrity'] is String ? dist['integrity'] as String : null,
        size: dist['unpackedSize'] is num ? (dist['unpackedSize'] as num).toInt() : null,
      ));
    } on DshReleaseFormatException {
      // One malformed historical release must not hide the others.
    }
  }
  if (releases.isEmpty) throw const DshReleaseFormatException('npm metadata has no usable releases');
  return List.unmodifiable(releases.reversed);
}

/// Parses GitHub Releases. Only uploaded archives are installable candidates;
/// repository source snapshots are not packaged DSH engines and are skipped.
List<DshRelease> parseDshGithubReleases(Object? json) {
  if (json is! List) throw const DshReleaseFormatException('GitHub releases must be a list');
  final releases = <DshRelease>[];
  for (final raw in json) {
    if (raw is! Map || raw['draft'] == true) continue;
    final tag = raw['tag_name'];
    final assets = raw['assets'];
    if (tag is! String || assets is! List) continue;
    final version = tag.replaceFirst(RegExp(r'^(?:dsh-)?v'), '');
    if (!_version.hasMatch(version)) continue;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = asset['name'];
      if (name is! String || !name.toLowerCase().contains('dsh') || !_safeArchive.hasMatch(name)) continue;
      try {
        releases.add(DshRelease(
          source: DshReleaseSource.github,
          version: version,
          downloadUrl: _httpsUrl(asset['browser_download_url'], 'release asset'),
          size: asset['size'] is num ? (asset['size'] as num).toInt() : null,
          integrity: asset['digest'] is String ? asset['digest'] as String : null,
        ));
      } on DshReleaseFormatException {
        // Skip malformed asset URLs.
      }
    }
  }
  return List.unmodifiable(releases);
}

/// Validates a link pasted by the user. The native installer still verifies
/// the archive structure before replacing anything.
DshRelease parseDshDownloadLink(String input) {
  final uri = _httpsUrl(input.trim(), 'download link');
  final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
  if (name.isEmpty || !_safeArchive.hasMatch(name)) {
    throw const DshReleaseFormatException('download link must point to a .tgz, .tar.gz or .zip archive');
  }
  var version = '粘贴链接';
  final match = RegExp(r'dsh-(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\.(?:tgz|zip)$').firstMatch(name);
  if (match != null) version = match.group(1)!;
  return DshRelease(source: DshReleaseSource.link, version: version, downloadUrl: uri);
}
