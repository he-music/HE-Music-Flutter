class SearchDefaultEntry {
  const SearchDefaultEntry({required this.key, required this.description});

  final String key;
  final String description;

  String get displayText =>
      description.trim().isEmpty ? key : '$key ${description.trim()}';
}
