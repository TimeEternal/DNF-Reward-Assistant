import 'dart:io';

import '../../domain/models/run_models.dart';

class FileLogger {
  FileLogger({required this.logDirPath});

  final String logDirPath;
  Future<void> _writes = Future.value();
  bool _dirEnsured = false;
  final StringBuffer _pendingRunLines = StringBuffer();
  final StringBuffer _pendingAppLines = StringBuffer();
  bool _drainScheduled = false;

  Future<void> flush() => _writes;

  File get _appLog => File('$logDirPath${Platform.pathSeparator}app.log');
  File get _latestRunLog =>
      File('$logDirPath${Platform.pathSeparator}latest-run.log');

  Future<void> _ensureDir() async {
    if (_dirEnsured) return;
    final dir = Directory(logDirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dirEnsured = true;
  }

  Future<void> _flushBuffers() async {
    if (_pendingRunLines.isEmpty && _pendingAppLines.isEmpty) return;
    await _ensureDir();
    if (_pendingRunLines.isNotEmpty) {
      final chunk = _pendingRunLines.toString();
      _pendingRunLines.clear();
      await _latestRunLog.writeAsString(chunk, mode: FileMode.append);
    }
    if (_pendingAppLines.isNotEmpty) {
      final chunk = _pendingAppLines.toString();
      _pendingAppLines.clear();
      await _appLog.writeAsString(chunk, mode: FileMode.append);
    }
  }

  Future<void> _write(Future<void> Function() operation) {
    return _writes = _writes.then((_) async {
      try {
        await operation();
      } on FileSystemException {
        _dirEnsured = false;
      }
    });
  }

  void _scheduleDrain() {
    if (_drainScheduled) return;
    _drainScheduled = true;
    _write(() async {
      _drainScheduled = false;
      await _flushBuffers();
    });
  }

  static String formatRunEventLine(RunLogEvent event) {
    final stepPart = event.stepName != null ? '[${event.stepName}] ' : '';
    return '[${event.timestamp}] [${event.level.name.toUpperCase()}] $stepPart${event.message}\n';
  }

  Future<void> clear() => _write(() async {
    _pendingRunLines.clear();
    _pendingAppLines.clear();
    _dirEnsured = false;
    for (final file in [_appLog, _latestRunLog]) {
      if (await file.exists()) await file.delete();
    }
  });

  Future<void> logApp(String tag, String message) {
    _pendingAppLines.write(
      '[${DateTime.now().toIso8601String()}] [$tag] $message\n',
    );
    _scheduleDrain();
    return _writes;
  }

  Future<void> startRunLog(String header) => _write(() async {
    await _flushBuffers();
    await _ensureDir();
    await _latestRunLog.writeAsString(
      '=== $header (${DateTime.now().toIso8601String()}) ===\n',
    );
  });

  Future<void> appendRunEvent(RunLogEvent event) {
    final line = formatRunEventLine(event);
    _pendingRunLines.write(line);
    _pendingAppLines.write(line);
    _scheduleDrain();
    return _writes;
  }
}
