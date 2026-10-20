import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:googleapis_auth/googleapis_auth.dart';

import '../../core/library_store.dart';
import '../../core/models.dart';
import 'classroom_models.dart';
import 'classroom_scheduler.dart';
import 'google_classroom_clients.dart';
import 'sync_repository.dart';
import 'sync_service.dart';

class ClassroomSyncController extends ChangeNotifier {
  final LibraryStore store;
  final ClassroomSession session;
  late final ClassroomSyncRepository repository;
  AuthClient? _client;
  ClassroomSyncService? _service;
  StreamSubscription<SyncProgress>? _progressSubscription;
  List<LinkedClassroomCourse> courses = const [];
  ClassroomSyncPhase phase = ClassroomSyncPhase.notConnected;
  SyncProgress progress = const SyncProgress(ClassroomSyncPhase.notConnected);
  final Map<String, SyncPlan> previews = {};
  Object? error;
  bool busy = false;

  ClassroomSyncController(this.store, {ClassroomSession? session})
    : session = session ?? GoogleClassroomSession() {
    repository = ClassroomSyncRepository(store);
  }

  bool get connected => store.settings['classroomConnected'] == true;

  List<LinkedClassroomCourse> get activeCourses =>
      courses.where((c) => c.course.courseState != 'ARCHIVED').toList();

  List<LinkedClassroomCourse> get archivedCourses =>
      courses.where((c) => c.course.courseState == 'ARCHIVED').toList();

  Future<void> load() async {
    courses = await repository.courses();
    phase = !connected
        ? ClassroomSyncPhase.notConnected
        : store.settings['classroomNeedsReconnect'] == true
        ? ClassroomSyncPhase.needsReconnect
        : courses.isEmpty
        ? ClassroomSyncPhase.noCourses
        : ClassroomSyncPhase.upToDate;
    progress = SyncProgress(phase);
    notifyListeners();
  }

  Future<void> connect() async {
    await _guard(() async {
      phase = ClassroomSyncPhase.connecting;
      notifyListeners();
      _client = await session.connect();
      _attachService();
      final remote = await _service!.listCourses();
      await repository.rememberCourses(remote);
      await store.setSetting('classroomConnected', true, notify: false);
      await store.setSetting('classroomNeedsReconnect', false, notify: false);
      courses = await repository.courses();
      phase = courses.isEmpty
          ? ClassroomSyncPhase.noCourses
          : ClassroomSyncPhase.upToDate;
    });
  }

  Future<void> _ensureService({bool interactive = false}) async {
    if (_service != null) return;
    _client = interactive
        ? await session.connect()
        : await session.silentClient();
    if (_client == null) {
      await store.setSetting('classroomNeedsReconnect', true, notify: false);
      phase = ClassroomSyncPhase.needsReconnect;
      throw const FormatException('Reconnect Google Classroom to continue.');
    }
    _attachService();
  }

  void _attachService() {
    final client = _client;
    if (client == null) return;
    _service = ClassroomSyncService.google(store, client);
    _progressSubscription?.cancel();
    _progressSubscription = _service!.progress.listen((value) {
      progress = value;
      phase = value.phase;
      notifyListeners();
    });
  }

  Future<void> setEnabled(
    LinkedClassroomCourse linked,
    bool enabled, {
    String? subjectId,
  }) async {
    await _guard(() async {
      if (enabled && subjectId == null) {
        final existing = await store.subjects();
        final match = existing.where(
          (subject) => normalize(subject.name) == normalize(linked.course.name),
        );
        subjectId = match.isNotEmpty
            ? match.first.id
            : await store.saveSubject(linked.course.name, cover: 'ink');
      }
      await repository.setCourseEnabled(
        linked.course,
        enabled: enabled,
        subjectId: enabled ? subjectId : linked.subjectId,
      );
      courses = await repository.courses();
      if (courses.any((course) => course.enabled)) {
        await ClassroomScheduler.schedule();
      } else {
        await ClassroomScheduler.cancel();
      }
    });
  }

  Future<void> mapSubject(LinkedClassroomCourse linked, String subjectId) =>
      setEnabled(linked, true, subjectId: subjectId);

  Future<SyncPlan?> preview(LinkedClassroomCourse linked) async {
    SyncPlan? result;
    await _guard(() async {
      await _ensureService();
      result = await _service!.previewCourse(linked.course.id);
      previews[linked.course.id] = result!;
      courses = await repository.courses();
    });
    return result;
  }

  Future<void> sync(
    LinkedClassroomCourse linked, {
    bool confirmFirstSync = false,
  }) async {
    await _guard(() async {
      await _ensureService();
      final latest = (await repository.courses()).firstWhere(
        (course) => course.course.id == linked.course.id,
      );
      final plan = previews.remove(linked.course.id);
      await _service!.syncCourse(
        latest,
        plan: plan,
        confirmFirstSync: confirmFirstSync,
      );
      courses = await repository.courses();
    });
  }

  Future<void> syncAll() async {
    await _guard(() async {
      await _ensureService();
      for (final course in (await repository.courses()).where(
        (course) => course.enabled,
      )) {
        final plan = await _service!.previewCourse(course.course.id);
        if (!course.firstSyncConfirmed) {
          previews[course.course.id] = plan;
          phase = ClassroomSyncPhase.awaitingConfirmation;
          continue;
        }
        await _service!.syncCourse(course, plan: plan);
      }
      courses = await repository.courses();
    });
  }

  Future<void> resetMemory(String courseId) async {
    await repository.resetCourseMemory(courseId);
    previews.remove(courseId);
    courses = await repository.courses();
    notifyListeners();
  }

  Future<void> disconnect() async {
    _service?.cancel();
    await _progressSubscription?.cancel();
    _progressSubscription = null;
    await _service?.close();
    _service = null;
    _client?.close();
    _client = null;
    await ClassroomScheduler.cancel();
    Object? disconnectError;
    try {
      await session.disconnect();
    } catch (caught) {
      disconnectError = caught;
    } finally {
      // Local links must always be removed, even if Google cannot be reached
      // while its cached authorization is being revoked.
      await repository.disconnect();
    }
    courses = const [];
    previews.clear();
    phase = ClassroomSyncPhase.notConnected;
    progress = const SyncProgress(ClassroomSyncPhase.notConnected);
    error = disconnectError;
    notifyListeners();
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    error = null;
    // The phase the page was in before the action started. A failed action
    // must not leave the page stuck in a phase it never reached (CS2).
    final previous = phase;
    notifyListeners();
    try {
      await action();
    } catch (caught) {
      error = caught;
      phase = isAuthFailure(caught)
          ? ClassroomSyncPhase.needsReconnect
          : previous == ClassroomSyncPhase.connecting
          ? ClassroomSyncPhase.notConnected
          : previous;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _service?.cancel();
    _progressSubscription?.cancel();
    _service?.close();
    _client?.close();
    super.dispose();
  }
}
