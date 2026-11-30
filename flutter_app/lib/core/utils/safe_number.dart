/// Parses a number from user, file or model input, accepting only finite
/// values. `double.tryParse` happily returns NaN for "NaN" and Infinity for
/// "Infinity" or "1e400", and NaN slips through range checks because every
/// comparison with it is false. Anything not finite is treated as "no
/// number".
double? parseFinite(Object? input) {
  if (input == null) return null;
  final v = input is num ? input.toDouble() : double.tryParse('$input'.trim());
  return v != null && v.isFinite ? v : null;
}

/// True for a finite value inside [min, max] (inclusive).
bool inRange(double? v, double min, double max) =>
    v != null && v.isFinite && v >= min && v <= max;
