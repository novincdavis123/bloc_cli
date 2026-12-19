// GENERATED DATA MODELS FOR FEATURE: Pet

class Pet {
  final int? id;
  final Category? category;
  final String? name;
  final List<String>? photoUrls;
  final List<Tag>? tags;
  final String? status;

  Pet({this.id, this.category, this.name, this.photoUrls, this.tags, this.status});

  factory Pet.fromJson(Map<String, dynamic> json) => Pet(
    id: json['id'] == null ? null : (json['id'] as num).toInt(),
    category: json['category'] == null ? null : Category.fromJson(Map<String, dynamic>.from(json['category'] as Map)),
    name: json['name'] == null ? null : json['name'].toString(),
    photoUrls: json['photoUrls'] == null ? null : (json['photoUrls'] as List).map((e) => e.toString()).toList(),
    tags: json['tags'] == null ? null : (json['tags'] as List).map((e) => Tag.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    status: json['status'] == null ? null : json['status'].toString(),
  );

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    if (category != null) 'category': category?.toJson(),
    if (name != null) 'name': name,
    if (photoUrls != null) 'photoUrls': photoUrls,
    if (tags != null) 'tags': tags?.map((e) => e.toJson()).toList(),
    if (status != null) 'status': status,
  };
}

class Category {
  final int? id;
  final String? name;

  Category({this.id, this.name});

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] == null ? null : (json['id'] as num).toInt(),
    name: json['name'] == null ? null : json['name'].toString(),
  );

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    if (name != null) 'name': name,
  };
}

class Tag {
  final int? id;
  final String? name;

  Tag({this.id, this.name});

  factory Tag.fromJson(Map<String, dynamic> json) => Tag(
    id: json['id'] == null ? null : (json['id'] as num).toInt(),
    name: json['name'] == null ? null : json['name'].toString(),
  );

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    if (name != null) 'name': name,
  };
}

