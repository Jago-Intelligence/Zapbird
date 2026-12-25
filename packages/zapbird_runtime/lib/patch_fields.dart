/// Values of fields added to existing classes by a save that kept the app
/// running.
///
/// An object made before the save has no room for a field added after it, so
/// the patch keeps the value here instead, beside the object. The key names the
/// field (its library, class and name), so later saves, whose patches are new
/// code, find the same values. An object's values go when the object does.
library;

final _slots = <String, Expando<_Box>>{};

final class _Box {
  _Box(this.value);
  Object? value;
}

/// The value of the added field [key] of [self], starting from [initial] the
/// first time it is read.
@pragma('vm:entry-point')
@pragma('dyn-module:callable')
T readPatchField<T>(Object self, String key, T Function() initial) {
  final slot = _slots[key] ??= Expando<_Box>('zapbird field $key');
  var box = slot[self];
  if (box == null) {
    box = _Box(initial());
    slot[self] = box;
  }
  return box.value as T;
}

/// Sets the added field [key] of [self] to [value] and returns it.
@pragma('vm:entry-point')
@pragma('dyn-module:callable')
T writePatchField<T>(Object self, String key, T value) {
  final slot = _slots[key] ??= Expando<_Box>('zapbird field $key');
  final box = slot[self];
  if (box == null) {
    slot[self] = _Box(value);
  } else {
    box.value = value;
  }
  return value;
}
