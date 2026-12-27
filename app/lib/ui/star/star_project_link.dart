import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../links/external_link_opener.dart';
import '../../update/update_config.dart' show updateRepo;

/// The public repository page, opened by direct links outside any prompt.
final starProjectPage = Uri.https('github.com', '/$updateRepo');

/// Opens the project page in the browser, falling back to copying its address.
Future<void> openStarProject(ProviderContainer container, ScaffoldMessengerState? messenger) async {
  final page = starProjectPage;
  if (await container.read(externalLinkOpenerProvider)(page)) return;
  try {
    await Clipboard.setData(ClipboardData(text: page.toString()));
  } catch (_) {
    // No clipboard either: the message still says where to go.
  }
  messenger?.showSnackBar(SnackBar(content: Text(appL10n.shellBrowserUrlCopied)));
}
