import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:googleapis_auth/googleapis_auth.dart';

import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../core/platform_bridge.dart';
import 'classroom_models.dart';
import 'classroom_scheduler.dart';
import 'google_classroom_clients.dart';
import 'sync_repository.dart';
import 'sync_service.dart';

class ClassroomSyncController extends ChangeNotifier {
  final LibraryStore store;
  final ClassroomSession session;
  final ClassroomSyncService Function(LibraryStore, AuthClient)? serviceFactory;
  late ClassroomSyncRepository repository;
  AuthClient? _client;
  ClassroomSyncService? _service;
  StreamSubscription<SyncProgress>? _progressSubscription;
  List<LinkedClassroomCourse> courses = const [];
  ClassroomSyncPhase phase = ClassroomSyncPhase.notConnected;
  SyncProgress progress = const SyncProgress(ClassroomSyncPhase.notConnected);
  final Map<String, SyncPlan> previews = {};
  Object? error;
  bool busy = false;
  bool _disposed = false;
  bool _shuttingDown = false;
  Future<void>? _operation;
  Future<void>? _shutdown;
  List<Map<String, Object?>> items = const [];
  List<Map<String, Object?>> activity = const [];
  List<Subject> subjects = const [];
  bool loading = true;
  bool wasCanceled = false;
  Timer? _reloadTimer;
  static final _shared = Expando<ClassroomSyncController>();
  int? _owners;
  factory ClassroomSyncController.shared(LibraryStore store) {
    final controller = _shared[store] ??= ClassroomSyncController(store)
      .._owners = 0;
    controller._owners = (controller._owners ?? 0) + 1;
    return controller;
  }
  void release() {
    if (_owners == null) {
      dispose();
      return;
    }
    _owners = _owners! - 1;
    if (_owners == 0 && !busy) {
      _shared[store] = null;
      dispose();
    }
  }

  void _storeChanged() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 80), () async {
      if (_disposed) return;
      try {
        courses = await repository.courses();
        items = await repository.details();
        activity = await repository.activity();
        subjects = await store.subjects();
        if (!busy) {
          phase = store.settings['classroomNeedsReconnect'] == true
              ? ClassroomSyncPhase.needsReconnect
              : connected
              ? _inventoryPhase
              : ClassroomSyncPhase.notConnected;
        }
        _notify();
      } catch (_) {
        /* load/action surfaces a closed or replaced store. */
      }
    });
  }

  void stop() {
    wasCanceled = true;
    _service?.cancel();
    _client?.close();
    _client = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _releaseService() async {
    final service = _service;
    _service = null;
    service?.cancel();
    _client?.close();
    _client = null;
    await service?.close();
    await _progressSubscription?.cancel();
    _progressSubscription = null;
  }

  Future<void> get shutdownComplete => _shutdown ?? Future.value();

  ClassroomSyncController(
    this.store, {
    ClassroomSession? session,
    this.serviceFactory,
  }) : session =
           session ??
           GoogleClassroomSession(
             accountId: store.settings['classroomAccountId'] as String?,
             accountEmail: store.settings['classroomAccountEmail'] as String?,
           ) {
    repository = ClassroomSyncRepository(store);
    store.addListener(_storeChanged);
  }

  bool get connected => store.settings['classroomConnected'] == true;

  List<LinkedClassroomCourse> get activeCourses =>
      courses.where((c) => c.course.courseState == 'ACTIVE').toList();

  List<LinkedClassroomCourse> get archivedCourses =>
      courses.where((c) => c.course.courseState == 'ARCHIVED').toList();

  ClassroomSyncPhase get _inventoryPhase {
    if (courses.isEmpty) return ClassroomSyncPhase.noCourses;
    if (courses.any((course) => course.status == 'partialFailure')) {
      return ClassroomSyncPhase.partialFailure;
    }
    if (courses.any((course) => course.status == 'storageLow')) {
      return ClassroomSyncPhase.storageLow;
    }
    return ClassroomSyncPhase.upToDate;
  }

  Future<void> load() async {
    try {
      if (!busy) await repository.recoverInterrupted();
      courses = await repository.courses();
      items = await repository.details();
      activity = await repository.activity();
      subjects = await store.subjects();
      phase = !connected
          ? ClassroomSyncPhase.notConnected
          : store.settings['classroomNeedsReconnect'] == true
          ? ClassroomSyncPhase.needsReconnect
          : _inventoryPhase;
      progress = SyncProgress(phase);
    } catch (caught) {
      error = caught;
    }
    loading = false;
    _notify();
  }

  Future<void> connect() async {
    // Explicit reconnect adopts the current account epoch once. Retrying this
    // operation must still reject a replacement published during authorization.
    final connectionRepository = ClassroomSyncRepository(store);
    await _guard(() async {
      repository = connectionRepository;
      phase = ClassroomSyncPhase.connecting;
      _notify();
      await _releaseService();
      _client = await session.connect();
      if (_disposed || _shuttingDown) {
        _client?.close();
        _client = null;
        throw const SyncCanceled();
      }
      await _bindAccount(interactive: true);
      _attachService();
      final remote = await _service!.listCourses();
      await repository.rememberCourses(remote);
      final identity = session is RenewingClassroomSession
          ? (session as RenewingClassroomSession).accountId
          : store.settings['classroomAccountId'];
      await repository.updateConnection({
        'classroomConnected': true,
        'classroomNeedsReconnect': false,
        'classroomAccountId': identity,
        if (session is IdentifiedClassroomSession)
          'classroomAccountEmail':
              (session as IdentifiedClassroomSession).accountEmail,
      });
      courses = await repository.courses();
      phase = _inventoryPhase;
      loading = false;
      store.changed();
    });
  }

  Future<void> _ensureService({bool interactive = false}) async {
    await _releaseService();
    _client = interactive
        ? await session.connect()
        : await session.silentClient();
    if (_client == null) {
      await store.setSetting('classroomNeedsReconnect', true, notify: false);
      phase = ClassroomSyncPhase.needsReconnect;
      throw const FormatException('Reconnect Google Classroom to continue.');
    }
    if (wasCanceled) {
      _client?.close();
      _client = null;
      throw const SyncCanceled();
    }
    if (_disposed || _shuttingDown) {
      _client?.close();
      _client = null;
      throw const SyncCanceled();
    }
    await _bindAccount();
    _attachService();
  }

  Future<void> _bindAccount({bool interactive = false}) async {
    await repository.assertAccount();
    final account = session is RenewingClassroomSession
        ? session as RenewingClassroomSession
        : null;
    if (account == null || account.accountId == null) {
      return;
    }
    final previous = store.settings['classroomAccountId'];
    final legacyOwner =
        previous == null &&
        connected &&
        (await repository.courses()).isNotEmpty;
    if ((previous != null && previous != account.accountId) || legacyOwner) {
      if (!interactive) {
        throw const SyncUnavailable(
          'Reconnect Google Classroom to confirm this account change.',
        );
      }
      if (previous != null && previous != account.accountId) {
        await repository.disconnect();
        previews.clear();
      }
      if (legacyOwner) {
        // Unknown-owner links remain retained but require explicit selection.
        await store.lock.synchronized(() async {
          await repository.assertAccount();
          await store.db.update('classroom_courses', {
            'enabled': 0,
            'autoSave': 0,
          }, where: 'accountId IS NULL');
        });
      }
    }
    await repository.updateConnection({
      'classroomAccountId': account.accountId,
    });
  }

  Future<void> refreshCourses() => _guard(() async {
    await _ensureService();
    final remote = await _service!.listCourses();
    await repository.rememberCourses(remote);
    await store.setSetting('classroomNeedsReconnect', false, notify: false);
    courses = await repository.courses();
    phase = _inventoryPhase;
  });

  void _attachService() {
    final client = _client;
    if (client == null) return;
    _service =
        serviceFactory?.call(store, client) ??
        ClassroomSyncService.google(
          store,
          client,
          authorizeConversion: () =>
              authorizeOfficeConversion(session, interactive: true),
        );
    _progressSubscription?.cancel();
    _progressSubscription = _service!.progress.listen((value) {
      progress = value;
      phase = value.phase;
      _notify();
    });
  }

  Future<void> setEnabled(
    LinkedClassroomCourse linked,
    bool enabled, {
    String? subjectId,
  }) async {
    await _guard(() async {
      subjectId ??= linked.subjectId;
      if (enabled && subjectId == null) {
        final suggested = limited(
          '${linked.course.name}${linked.course.section.isEmpty ? '' : ' · ${linked.course.section}'}',
          120,
        );
        final existing = await store.subjects();
        final match = existing.where(
          (subject) => normalize(subject.name) == normalize(suggested),
        );
        subjectId = match.isNotEmpty
            ? match.first.id
            : await store.saveSubject(suggested, cover: 'ink');
      }
      final owner = await repository.acquireLease(linked.course.id);
      Future<void> validateMapping() async {
        if (wasCanceled || _disposed || _shuttingDown) {
          throw const SyncCanceled();
        }
        await repository.checkLease(linked.course.id, owner);
      }

      try {
        final targets = <String, String>{};
        if (subjectId != null && linked.subjectId != subjectId) {
          final rows = await repository.details(courseId: linked.course.id);
          var requiredBytes = 25 * 1024 * 1024;
          for (final row in rows) {
            if (row['deletedByUser'] == 1 || row['localDocId'] == null) {
              continue;
            }
            final material = await store.item(row['localDocId'] as String);
            if (material != null && material.subjectId != subjectId) {
              requiredBytes += material.size;
            }
          }
          final free = await PlatformBridge.freeSpace(store.root.path);
          if (free > 0 && free < requiredBytes) {
            throw const FormatException(
              'Free more space before copying this course to another subject.',
            );
          }
          for (final row in rows) {
            if (row['deletedByUser'] == 1 || row['localDocId'] == null) {
              continue;
            }
            await validateMapping();
            final original = await store.item(row['localDocId'] as String);
            if (original == null) continue;
            final target = await store.ensureMaterialInSubject(
              original.id,
              subjectId!,
              validateCommit: validateMapping,
            );
            targets[row['remoteFileId'] as String] = target;
          }
        }
        await validateMapping();
        await repository.setCourseEnabled(
          linked.course,
          enabled: enabled,
          subjectId: subjectId,
          relinks: targets,
          owner: owner,
        );
      } finally {
        await repository.releaseLease(linked.course.id, owner);
      }
      previews.remove(linked.course.id);
      courses = await repository.courses();
      if (courses.any((course) => course.enabled && course.autoSave)) {
        await ClassroomScheduler.schedule();
      } else {
        await ClassroomScheduler.cancel();
      }
    });
  }

  Future<void> mapSubject(LinkedClassroomCourse linked, String subjectId) =>
      setEnabled(linked, linked.enabled, subjectId: subjectId);

  Future<void> setAutoSave(LinkedClassroomCourse course, bool value) =>
      _guard(() async {
        await repository.setAutoSave(course.course.id, value);
        courses = await repository.courses();
        if (courses.any((c) => c.enabled && c.autoSave)) {
          await ClassroomScheduler.schedule();
        } else {
          await ClassroomScheduler.cancel();
        }
      });

  Future<void> checkCourse(LinkedClassroomCourse linked) => _guard(() async {
    await _ensureService();
    final plan = await _service!.previewCourse(linked.course.id);
    previews[linked.course.id] = plan;
    courses = await repository.courses();
    items = await repository.details();
    phase = _inventoryPhase;
  });

  Future<void> actOnFile(
    LinkedClassroomCourse course,
    String remoteId, {
    bool restore = false,
  }) async {
    await _guard(() async {
      await _ensureService();
      final result = await _service!.syncCourse(
        course,
        confirmFirstSync: true,
        onlyIds: {remoteId},
        requestLatest: true,
        restore: restore,
      );
      progress = result;
      phase = result.phase;
      courses = await repository.courses();
      items = await repository.details();
    });
  }

  Future<void> keepVersion(String courseId, String remoteId) =>
      _guard(() async {
        await repository.acknowledgeVersion(courseId, remoteId);
        items = await repository.details();
      });

  Future<SyncPlan?> preview(LinkedClassroomCourse linked) async {
    SyncPlan? result;
    await _guard(() async {
      await _ensureService();
      result = await _service!.previewCourse(linked.course.id);
      await store.setSetting('classroomNeedsReconnect', false, notify: false);
      previews[linked.course.id] = result!;
      courses = await repository.courses();
    });
    return result;
  }

  Future<void> sync(
    LinkedClassroomCourse linked, {
    bool confirmFirstSync = false,
    SyncPlan? approvedPlan,
  }) async {
    await _guard(() async {
      await _ensureService();
      final latest = (await repository.courses()).firstWhere(
        (course) => course.course.id == linked.course.id,
      );
      final plan = approvedPlan ?? previews.remove(linked.course.id);
      final result = await _service!.syncCourse(
        latest,
        plan: plan,
        confirmFirstSync: confirmFirstSync,
      );
      progress = result;
      phase = result.phase;
      courses = await repository.courses();
      items = await repository.details();
    });
  }

  Future<void> syncAll() async {
    await _guard(() async {
      await _ensureService();
      await repository.rememberCourses(await _service!.listCourses());
      for (final course in (await repository.courses()).where(
        (course) => course.enabled && course.course.courseState == 'ACTIVE',
      )) {
        try {
          if (!course.autoSave || !course.firstSyncConfirmed) {
            final plan = await _service!.previewCourse(course.course.id);
            previews[course.course.id] = plan;
            continue;
          }
          await _service!.syncCourse(course);
        } on SyncCanceled {
          rethrow;
        } catch (caught) {
          if (isAuthFailure(caught)) rethrow;
          if (caught is! SyncUnavailable) error = classroomError(caught);
        }
      }
      courses = await repository.courses();
      items = await repository.details();
      phase = _inventoryPhase;
    });
  }

  Future<void> resetMemory(String courseId) async {
    _service?.cancel();
    await _operation;
    await _releaseService();
    await _guard(() async {
      await repository.resetCourseMemory(courseId);
      previews.remove(courseId);
      courses = await repository.courses();
    });
  }

  Future<void> disconnect() async {
    if (_shuttingDown) return;
    _shuttingDown = true;
    _service?.cancel();
    await _operation;
    await _releaseService();
    Object? disconnectError;
    try {
      await ClassroomScheduler.cancel();
      await session.disconnect();
    } catch (caught) {
      disconnectError = caught;
    } finally {
      // Local links must always be removed, even if Google cannot be reached
      // while its cached authorization is being revoked.
      try {
        await repository.disconnect();
      } finally {
        _shuttingDown = false;
      }
    }
    courses = const [];
    previews.clear();
    items = const [];
    phase = ClassroomSyncPhase.notConnected;
    progress = const SyncProgress(ClassroomSyncPhase.notConnected);
    error = disconnectError;
    _shuttingDown = false;
    _notify();
  }

  Future<void> _guard(Future<void> Function() action) {
    if (busy || _disposed || _shuttingDown) return Future.value();
    final completer = Completer<void>();
    _operation = completer.future;
    _runGuard(
      action,
    ).then(completer.complete, onError: completer.completeError);
    return completer.future;
  }

  Future<void> _runGuard(Future<void> Function() action) async {
    busy = true;
    wasCanceled = false;
    error = null;
    final previous = phase;
    _notify();
    try {
      try {
        await action();
      } catch (caught) {
        final renewable = session is RenewingClassroomSession
            ? session as RenewingClassroomSession
            : null;
        if (!isAuthFailure(caught) ||
            renewable == null ||
            _disposed ||
            _shuttingDown) {
          rethrow;
        }
        await _releaseService();
        await renewable.invalidateAuthorization();
        await action(); // One retry only; never loop on revoked credentials.
      }
      if (_disposed || _shuttingDown) return;
    } on SyncCanceled {
      wasCanceled = true;
      if (!_disposed && !_shuttingDown) phase = previous;
    } catch (caught) {
      error = caught;
      final auth = isAuthFailure(caught);
      if (auth) {
        await store.setSetting('classroomNeedsReconnect', true, notify: false);
      }
      phase = auth
          ? ClassroomSyncPhase.needsReconnect
          : previous == ClassroomSyncPhase.connecting
          ? ClassroomSyncPhase.notConnected
          : previous;
      await _releaseService();
    } finally {
      busy = false;
      _notify();
      if (_owners == 0 && !_disposed) {
        _shared[store] = null;
        dispose();
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    store.removeListener(_storeChanged);
    _reloadTimer?.cancel();
    _disposed = true;
    _shuttingDown = true;
    _service?.cancel();
    _shutdown = () async {
      await _operation;
      await _releaseService();
    }();
    super.dispose();
  }
}
