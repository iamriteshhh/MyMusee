import 'package:flutter/foundation.dart';

import '../data/stats_repository.dart';
import '../models/domain.dart';
import '../ui/utils/formatters.dart';

class StatsController extends ChangeNotifier {
  StatsController(this._repo);

  final StatsRepository _repo;

  String _selectedMonth = formatMonthKey(DateTime.now());
  List<String> _months = [formatMonthKey(DateTime.now())];
  SoundCapsuleStats? _stats;
  bool _loading = false;

  String get selectedMonth => _selectedMonth;
  List<String> get availableMonths => _months;
  SoundCapsuleStats? get stats => _stats;
  bool get loading => _loading;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _months = await _repo.availableMonths();
      if (!_months.contains(_selectedMonth)) {
        _selectedMonth = _months.first;
      }
      _stats = await _repo.loadMonthStats(_selectedMonth);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> selectMonth(String monthKey) async {
    if (_selectedMonth == monthKey) return;
    _selectedMonth = monthKey;
    await load();
  }
}
