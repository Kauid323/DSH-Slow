import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'dsh_release.dart';

class DshReleaseHttpException implements Exception {
  const DshReleaseHttpException(this.statusCode);
  final int statusCode;
  @override
  String toString() => 'DshReleaseHttpException($statusCode)';
}

class DshDownloadChecksumException implements Exception {
  const DshDownloadChecksumException();
  @override
  String toString() => 'DshDownloadChecksumException';
}

class DshDownloadCancelled implements Exception {
  const DshDownloadCancelled();
}

/// Fetches official release metadata and downloads a chosen archive into the
/// app's private storage. Installing it is a separate native transaction.
class DshReleaseService {
  DshReleaseService(this._client, {this.timeout = const Duration(seconds: 30)});
  final http.Client _client;
  final Duration timeout;

  Future<List<DshRelease>> npmReleases() async {
    final response = await _client.get(dshNpmRegistryUri).timeout(timeout);
    if (response.statusCode != 200) throw DshReleaseHttpException(response.statusCode);
    return parseDshNpmMetadata(jsonDecode(response.body));
  }

  Future<List<DshRelease>> githubReleases() async {
    final response = await _client.get(
      dshGithubReleasesUri,
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(timeout);
    if (response.statusCode != 200) throw DshReleaseHttpException(response.statusCode);
    return parseDshGithubReleases(jsonDecode(response.body));
  }

  /// Streams [release] to a private `.part` file and renames it only after the
  /// registry digest has matched. Returns the verified archive.
  Future<File> download(
    DshRelease release, {
    required Directory directory,
    void Function(int received, int? total)? onProgress,
    bool Function()? cancelled,
  }) async {
    await directory.create(recursive: true);
    final rawName = release.downloadUrl.pathSegments.last;
    final name = rawName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (name.isEmpty || name.startsWith('.')) throw const DshReleaseFormatException('invalid archive name');
    final target = File('${directory.path}/$name');
    final partial = File('${target.path}.part');
    final request = http.Request('GET', release.downloadUrl);
    final response = await _client.send(request).timeout(timeout);
    if (response.statusCode != 200) {
      await response.stream.drain<void>();
      throw DshReleaseHttpException(response.statusCode);
    }
    final expected = _expectedDigest(release.integrity);
    final digestSink = _DigestSink();
    final hash = expected == null
        ? null
        : (expected.key == 'sha512' ? crypto.sha512 : crypto.sha256).startChunkedConversion(digestSink);
    IOSink? sink;
    try {
      sink = partial.openWrite(mode: FileMode.writeOnly);
      var received = 0;
      final total = response.contentLength ?? release.size;
      await for (final chunk in response.stream) {
        if (cancelled?.call() ?? false) throw const DshDownloadCancelled();
        received += chunk.length;
        hash?.add(chunk);
        sink.add(chunk);
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (expected != null) {
        hash!.close();
        final actual = digestSink.value.toString();
        if (actual != expected.value) {
          await partial.delete();
          throw const DshDownloadChecksumException();
        }
      }
      if (await target.exists()) await target.delete();
      return await partial.rename(target.path);
    } on Object {
      await sink?.close();
      sink = null;
      if (await partial.exists()) await partial.delete();
      rethrow;
    } finally {
      await sink?.close();
    }
  }
}

class _DigestSink implements Sink<crypto.Digest> {
  crypto.Digest value = crypto.Digest(const []);
  @override
  void add(crypto.Digest data) => value = data;
  @override
  void close() {}
}

({String key, String value})? _expectedDigest(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (raw.contains('-')) {
    final dash = raw.indexOf('-');
    final key = raw.substring(0, dash);
    final value = raw.substring(dash + 1);
    if (key == 'sha512' || key == 'sha256') return (key: key, value: value);
  }
  if (raw.startsWith('sha256:')) return (key: 'sha256', value: raw.substring(7));
  return null;
}

final dshReleaseServiceProvider = Provider<DshReleaseService>(
  (ref) => DshReleaseService(http.Client()),
);
