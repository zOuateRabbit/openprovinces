import 'dart:io';

/// The text of the file at [path] (see helpers.dart).
String readFile(String path) => File(path).readAsStringSync();
