/// Represents a single autocomplete suggestion from /api/search.
class SearchResultModel {
  final String type;     // "hospital" or "temple"
  final int id;
  final String name;
  final String subtitle; // address or location

  const SearchResultModel({
    required this.type,
    required this.id,
    required this.name,
    required this.subtitle,
  });

  factory SearchResultModel.fromJson(Map<String, dynamic> json) {
    return SearchResultModel(
      type: json['type'] as String,
      id: json['id'] as int,
      name: json['name'] as String,
      subtitle: json['subtitle'] as String,
    );
  }

  bool get isHospital => type == 'hospital';
  bool get isTemple => type == 'temple';
}
