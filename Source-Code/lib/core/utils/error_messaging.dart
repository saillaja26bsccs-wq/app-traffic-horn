import 'dart:io';

import 'package:flutter/foundation.dart';

/// Exact, actionable error wording for local data, network and map-service
/// failures. Never hides the underlying error or substitutes unrelated data.
abstract final class ErrorMessaging {
  static bool _isNetwork(Object error) =>
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException;

  /// Describes a failed local read or derived-data build.
  static String dataLoad(String context, Object error) {
    final suffix = _isNetwork(error)
        ? 'Check your connection and try again. Previously cached summaries '
            'are shown only when the exact matching snapshot is available.'
        : error is FormatException
            ? 'The stored data is malformed, so nothing unverified is shown. '
                'Try again; if it persists, use "Delete local data" in Settings '
                'to clear damaged local records.'
            : 'Check available device storage, then try again.';
    return 'Could not load $context: $error. $suffix';
  }

  /// Describes a failed background map-tile fetch.
  static String mapTiles(Object error) {
    final hint = _isNetwork(error)
        ? 'Check your network connection, then retry map tiles. No substitute '
            'or falsely current background map is shown.'
        : 'The map tile service returned an error. Retry tiles or use the list '
            'view; local and cached area overlays remain available with their '
            'last-updated time.';
    return '$error. $hint';
  }

  /// Describes a failed local write (save/edit/delete/claim).
  static String localWrite(String context, Object error) => error is FormatException
      ? '$context failed because the stored data is malformed ($error). '
          'Nothing unverified was saved. If this persists, use "Delete local '
          'data" in Settings.'
      : '$context failed: $error. Check available device storage and try again.';
}
