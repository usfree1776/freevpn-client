import 'package:fl_clash/models/models.dart';

import 'backend_client.dart';

class FreeVpnTrafficReporter {
  int? _baselineUp;
  int? _baselineDown;
  int _pendingUp = 0;
  int _pendingDown = 0;
  bool _reporting = false;

  int get pendingUp => _pendingUp;
  int get pendingDown => _pendingDown;
  bool get hasPending => _pendingUp > 0 || _pendingDown > 0;

  void observe(Traffic total) {
    final up = total.up.toInt();
    final down = total.down.toInt();
    final baselineUp = _baselineUp;
    final baselineDown = _baselineDown;
    if (baselineUp == null || baselineDown == null) {
      _baselineUp = up;
      _baselineDown = down;
      _pendingUp = 0;
      _pendingDown = 0;
      return;
    }
    if (up < baselineUp || down < baselineDown) {
      _baselineUp = up;
      _baselineDown = down;
      _pendingUp = 0;
      _pendingDown = 0;
      return;
    }
    _pendingUp = up - baselineUp;
    _pendingDown = down - baselineDown;
  }

  void reset() {
    _baselineUp = null;
    _baselineDown = null;
    _pendingUp = 0;
    _pendingDown = 0;
  }

  Future<FreeVpnTrafficTotals?> report(
    FreeVpnBackendClient client,
    Traffic total,
  ) async {
    observe(total);
    if (!hasPending || _reporting) {
      return null;
    }
    _reporting = true;
    final upDelta = _pendingUp;
    final downDelta = _pendingDown;
    try {
      final totals = await client.reportTraffic(upDelta, downDelta);
      if (totals == null) {
        return null;
      }
      _baselineUp = (_baselineUp ?? 0) + upDelta;
      _baselineDown = (_baselineDown ?? 0) + downDelta;
      _pendingUp -= upDelta;
      _pendingDown -= downDelta;
      if (_pendingUp < 0) _pendingUp = 0;
      if (_pendingDown < 0) _pendingDown = 0;
      return totals;
    } finally {
      _reporting = false;
    }
  }
}

String freeVpnFormatBytes(num bytes) {
  final value = bytes.toDouble();
  if (value < 1024) {
    return '${value.toStringAsFixed(0)} B';
  }
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
