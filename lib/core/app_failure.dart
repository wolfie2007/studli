import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

/// The short list of things that can actually go wrong in Studli.
///
/// The app used to call every failure "damaged", which told the user the
/// wrong thing: a cancelled password prompt, a file that is no longer on the
/// phone and a format Studli cannot read are three different problems with
/// three different next steps. One taxonomy, one sentence per kind (C4).
enum FailureKind {
  /// The phone refused access to a file, a folder or a setting.
  permission,

  /// The file is locked and needs a password.
  password,

  /// The format is not one Studli can open.
  unsupported,

  /// The file is not on this device any more.
  missing,

  /// The bytes are there but cannot be read.
  corrupt,

  /// A remote service or the network failed.
  network,

  /// Anything with no better home.
  unknown,
}

/// A named failure with one sentence of plain copy.
///
/// [kind] drives the styling, [message] says what happened. A caller that
/// already knows better than the default sentence passes one in.
class AppFailure implements Exception {
  AppFailure(
    FailureKind kind, {
    this.detail,
    this.cause,
    String? message,
  }) : kind = kind,
       message = message ?? defaultMessage(kind);

  final FailureKind kind;

  /// What happened, in one sentence, in the user's words.
  final String message;

  /// An optional second line with the specifics.
  final String? detail;

  /// The original error, kept for the cause chain.
  final Object? cause;

  /// The sentence used when the caller has no better copy of its own.
  static String defaultMessage(FailureKind kind) => switch (kind) {
    FailureKind.permission => 'Studli is not allowed to open this.',
    FailureKind.password =>
      'This file is locked. It needs a password before it can be read.',
    FailureKind.unsupported => 'Studli cannot open this kind of file.',
    FailureKind.missing => 'This file is no longer on this device.',
    FailureKind.corrupt => 'This file could not be read. It may be damaged.',
    FailureKind.network =>
      'The connection failed. Check the network and try again.',
    FailureKind.unknown =>
      'This could not finish. Your library is untouched. Try again.',
  };

  /// Names an arbitrary error so no surface has to guess.
  factory AppFailure.from(Object error, {String? detail}) {
    if (error is AppFailure) return error;
    if (error is PdfPasswordException) {
      return AppFailure(FailureKind.password, detail: detail, cause: error);
    }
    if (error is PlatformException) {
      return AppFailure(
        _platformKind(error.code),
        detail: detail,
        cause: error,
        message: error.message,
      );
    }
    if (error is FileSystemException) {
      return AppFailure(
        _fileKind(error),
        detail: detail,
        cause: error,
        message: error.message,
      );
    }
    if (error is TimeoutException || error is SocketException) {
      return AppFailure(FailureKind.network, detail: detail, cause: error);
    }
    if (error is FormatException) {
      // The library raises FormatException with copy that is already exact.
      return AppFailure(
        FailureKind.unknown,
        detail: detail,
        cause: error,
        message: error.message,
      );
    }
    return AppFailure(FailureKind.unknown, detail: detail, cause: error);
  }

  static FailureKind _platformKind(String code) {
    final value = code.toLowerCase();
    if (value.contains('permission') ||
        value.contains('unauthorized') ||
        value.contains('denied') ||
        value.contains('auth')) {
      return FailureKind.permission;
    }
    if (value.contains('network') ||
        value.contains('timeout') ||
        value.contains('unavailable') ||
        value.contains('host')) {
      return FailureKind.network;
    }
    return FailureKind.unknown;
  }

  static FailureKind _fileKind(FileSystemException error) {
    final text = '${error.message} ${error.osError?.message ?? ''}'
        .toLowerCase();
    if (text.contains('permission') || text.contains('denied')) {
      return FailureKind.permission;
    }
    if (text.contains('no such file') ||
        text.contains('cannot find') ||
        text.contains('not found')) {
      return FailureKind.missing;
    }
    return FailureKind.unknown;
  }

  @override
  String toString() => message;
}
