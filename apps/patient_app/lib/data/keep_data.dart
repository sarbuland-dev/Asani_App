import 'package:flutter_riverpod/flutter_riverpod.dart';

/// D-111: a live read that fails after its data arrived keeps showing that data. The error counts only while there is
/// nothing to show. (`when(skipError: true)` is not enough: while Riverpod tries again by itself the value is "loading".)
extension KeepData<T> on AsyncValue<T> {
  /// Failed, and nothing to show.
  bool get failed => hasError && !hasValue;

  R show<R>({required R Function() loading, required R Function(Object error) error, required R Function(T data) data}) {
    if (hasError) return hasValue ? data(requireValue) : error(this.error!);
    return when(loading: loading, error: (e, _) => error(e), data: data);
  }

  /// Like [whenData], which drops the value as soon as there is an error.
  AsyncValue<R> mapData<R>(R Function(T data) change) => hasError && hasValue ? AsyncData(change(requireValue)) : whenData(change);
}
