import 'dart:js_interop';

@JS('require')
external _Fs _require(String module);

extension type _Fs(JSObject _) implements JSObject {
  external String readFileSync(String path, String encoding);
}

/// The text of the file at [path] (see helpers.dart), when the tests run
/// as JavaScript in Node: `dart test -p node`.
String readFile(String path) => _require('fs').readFileSync(path, 'utf8');
