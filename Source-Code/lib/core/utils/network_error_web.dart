bool isNetworkError(Object error) {
  final text = error.toString();
  return text.contains('ClientException') ||
      text.contains('XMLHttpRequest') ||
      text.contains('Failed to fetch') ||
      text.contains('NetworkError');
}
