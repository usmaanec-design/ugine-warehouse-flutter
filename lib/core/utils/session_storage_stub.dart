final Map<String, String> _memoryStorage = {};

String? readSessionStorage(String key) => _memoryStorage[key];

void writeSessionStorage(String key, String value) {
  _memoryStorage[key] = value;
}

void removeSessionStorage(String key) {
  _memoryStorage.remove(key);
}
