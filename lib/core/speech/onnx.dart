import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef OnnxTensor = ({Float32List values, List<int> shape});

/// Runs models with the ONNX Runtime library that comes with sherpa_onnx for Android, for the
/// voices sherpa_onnx itself does not know.
///
/// Its C API is a table of functions whose order never changes; the numbers below are places in
/// `struct OrtApi` of onnxruntime_c_api.h.
class Onnx {
  Onnx({String library = 'libonnxruntime.so', this.threads = 2})
    : _api = _table(DynamicLibrary.open(library)) {
    _environment = _create(
      (out) =>
          _f(3)
              .cast<
                NativeFunction<Pointer<Void> Function(Int32, Pointer<Utf8>, Pointer<Pointer<Void>>)>
              >()
              .asFunction<Pointer<Void> Function(int, Pointer<Utf8>, Pointer<Pointer<Void>>)>()(
            3, // errors only
            _name,
            out,
          ),
    );
    _memory = _create(
      (out) => _f(69)
          .cast<NativeFunction<Pointer<Void> Function(Int32, Int32, Pointer<Pointer<Void>>)>>()
          .asFunction<Pointer<Void> Function(int, int, Pointer<Pointer<Void>>)>()(0, 0, out),
    );
  }

  final int threads;
  final Pointer<Pointer<Void>> _api;
  final _name = 'voice'.toNativeUtf8();
  late final Pointer<Void> _environment;
  late final Pointer<Void> _memory;
  final _sessions = <Pointer<Void>>[];

  static Pointer<Pointer<Void>> _table(DynamicLibrary library) {
    final base = library
        .lookupFunction<Pointer<Pointer<Void>> Function(), Pointer<Pointer<Void>> Function()>(
          'OrtGetApiBase',
        )();
    const version = 17;
    final table = base.value
        .cast<NativeFunction<Pointer<Pointer<Void>> Function(Uint32)>>()
        .asFunction<Pointer<Pointer<Void>> Function(int)>()(version);
    if (table == nullptr) throw StateError('ONNX Runtime is too old');
    return table;
  }

  Pointer<Void> _f(int place) => (_api + place).value;

  void _release(int place, Pointer<Void> object) =>
      _f(
            place,
          )
          .cast<NativeFunction<Void Function(Pointer<Void>)>>()
          .asFunction<void Function(Pointer<Void>)>()(
        object,
      );

  void _check(Pointer<Void> status) {
    if (status == nullptr) return;
    final message = _f(2)
        .cast<NativeFunction<Pointer<Utf8> Function(Pointer<Void>)>>()
        .asFunction<Pointer<Utf8> Function(Pointer<Void>)>()(status)
        .toDartString();
    _release(93, status);
    throw StateError('ONNX Runtime: $message');
  }

  Pointer<Void> _create(Pointer<Void> Function(Pointer<Pointer<Void>> out) call) => using((arena) {
    final out = arena<Pointer<Void>>();
    _check(call(out));
    return out.value;
  });

  /// Loads a model; it lives until [free].
  Pointer<Void> load(String path) {
    final options = _create(
      (out) => _f(10)
          .cast<NativeFunction<Pointer<Void> Function(Pointer<Pointer<Void>>)>>()
          .asFunction<Pointer<Void> Function(Pointer<Pointer<Void>>)>()(out),
    );
    try {
      _check(
        _f(24)
            .cast<NativeFunction<Pointer<Void> Function(Pointer<Void>, Int32)>>()
            .asFunction<Pointer<Void> Function(Pointer<Void>, int)>()(options, threads),
      );
      final session = using((arena) {
        final file = path.toNativeUtf8(allocator: arena);
        return _create(
          (out) => _f(7)
              .cast<
                NativeFunction<
                  Pointer<Void> Function(
                    Pointer<Void>,
                    Pointer<Utf8>,
                    Pointer<Void>,
                    Pointer<Pointer<Void>>,
                  )
                >
              >()
              .asFunction<
                Pointer<Void> Function(
                  Pointer<Void>,
                  Pointer<Utf8>,
                  Pointer<Void>,
                  Pointer<Pointer<Void>>,
                )
              >()(_environment, file, options, out),
        );
      });
      _sessions.add(session);
      return session;
    } finally {
      _release(100, options);
    }
  }

  /// [inputs] hold [Int64List] or [Float32List] with the shape.
  List<OnnxTensor> run(
    Pointer<Void> session,
    Map<String, (TypedData, List<int>)> inputs,
    List<String> outputs,
  ) => using((arena) {
    final inputNames = arena<Pointer<Utf8>>(inputs.length);
    final inputValues = arena<Pointer<Void>>(inputs.length);
    final outputNames = arena<Pointer<Utf8>>(outputs.length);
    final outputValues = arena<Pointer<Void>>(outputs.length);
    for (final (i, name) in outputs.indexed) {
      outputNames[i] = name.toNativeUtf8(allocator: arena);
      outputValues[i] = nullptr;
    }
    var made = 0;
    try {
      for (final MapEntry(key: name, value: (data, shape)) in inputs.entries) {
        inputNames[made] = name.toNativeUtf8(allocator: arena);
        final bytes = arena<Uint8>(data.lengthInBytes);
        bytes.asTypedList(data.lengthInBytes).setAll(0, Uint8List.sublistView(data));
        final dimensions = arena<Int64>(shape.length);
        for (final (i, size) in shape.indexed) {
          dimensions[i] = size;
        }
        inputValues[made] = _create(
          (out) =>
              _f(49)
                  .cast<
                    NativeFunction<
                      Pointer<Void> Function(
                        Pointer<Void>,
                        Pointer<Uint8>,
                        Size,
                        Pointer<Int64>,
                        Size,
                        Int32,
                        Pointer<Pointer<Void>>,
                      )
                    >
                  >()
                  .asFunction<
                    Pointer<Void> Function(
                      Pointer<Void>,
                      Pointer<Uint8>,
                      int,
                      Pointer<Int64>,
                      int,
                      int,
                      Pointer<Pointer<Void>>,
                    )
                  >()(
                _memory,
                bytes,
                data.lengthInBytes,
                dimensions,
                shape.length,
                data is Int64List ? 7 : 1, // ONNXTensorElementDataType
                out,
              ),
        );
        made++;
      }
      _check(
        _f(9)
            .cast<
              NativeFunction<
                Pointer<Void> Function(
                  Pointer<Void>,
                  Pointer<Void>,
                  Pointer<Pointer<Utf8>>,
                  Pointer<Pointer<Void>>,
                  Size,
                  Pointer<Pointer<Utf8>>,
                  Size,
                  Pointer<Pointer<Void>>,
                )
              >
            >()
            .asFunction<
              Pointer<Void> Function(
                Pointer<Void>,
                Pointer<Void>,
                Pointer<Pointer<Utf8>>,
                Pointer<Pointer<Void>>,
                int,
                Pointer<Pointer<Utf8>>,
                int,
                Pointer<Pointer<Void>>,
              )
            >()(
          session,
          nullptr,
          inputNames,
          inputValues,
          made,
          outputNames,
          outputs.length,
          outputValues,
        ),
      );
      return [for (var i = 0; i < outputs.length; i++) _read(outputValues[i])];
    } finally {
      for (var i = 0; i < made; i++) {
        _release(96, inputValues[i]);
      }
      for (var i = 0; i < outputs.length; i++) {
        if (outputValues[i] != nullptr) _release(96, outputValues[i]);
      }
    }
  });

  OnnxTensor _read(Pointer<Void> value) {
    Pointer<Void> call(int place, Pointer<Void> object, Pointer<Void> out) => _f(place)
        .cast<NativeFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>>()
        .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>()(object, out);

    final info = _create((out) => call(65, value, out.cast()));
    try {
      return using((arena) {
        final count = arena<Size>();
        _check(call(61, info, count.cast()));
        final sizes = arena<Int64>(count.value);
        _check(
          _f(62)
              .cast<NativeFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, Size)>>()
              .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, int)>()(
            info,
            sizes,
            count.value,
          ),
        );
        final shape = [for (var i = 0; i < count.value; i++) sizes[i]];
        final data = _create((out) => call(51, value, out.cast()));
        final length = shape.fold(1, (a, b) => a * b);
        return (
          values: Float32List.fromList(data.cast<Float>().asTypedList(length)),
          shape: shape,
        );
      });
    } finally {
      _release(99, info);
    }
  }

  void free() {
    for (final session in _sessions) {
      _release(95, session);
    }
    _sessions.clear();
    _release(94, _memory);
    _release(92, _environment);
    malloc.free(_name);
  }
}
