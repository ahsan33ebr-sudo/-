/// Non-web builds (tests on the Dart VM) have no browser download mechanism.
void downloadTextFile(String fileName, String content) {
  throw UnsupportedError('File download is only available in the web build ($fileName).');
}
