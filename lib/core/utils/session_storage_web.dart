import 'package:web/web.dart' as web;

String? readSessionStorage(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeSessionStorage(String key, String value) {
  try {
    web.window.sessionStorage.setItem(key, value);
  } catch (_) {}
}

void removeSessionStorage(String key) {
  try {
    web.window.sessionStorage.removeItem(key);
  } catch (_) {}
}
