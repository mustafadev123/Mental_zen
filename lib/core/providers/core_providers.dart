import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/system_clock.dart';
import '../../domain/services/clock.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());
