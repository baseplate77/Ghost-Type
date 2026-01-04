class Replacement {
  final String id;
  final String original;
  final String replacement;

  Replacement({
    required this.id,
    required this.original,
    required this.replacement,
  });

  Map<String, dynamic> toJson() {
    return {'id': id, 'original': original, 'replacement': replacement};
  }

  factory Replacement.fromJson(Map<String, dynamic> json) {
    return Replacement(
      id: json['id'],
      original: json['original'],
      replacement: json['replacement'],
    );
  }
}
