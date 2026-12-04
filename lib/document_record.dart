import 'dart:convert';

class DocumentRecord {
  const DocumentRecord({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.pages,
    required this.pdfPath,
    this.ocrText = '',
    this.tags = const [],
    this.folder = '',
    this.isFavorite = false,
    this.trashedAt,
    this.updatedAt,
    this.editRevision = 0,
    this.paperSizeId = 'a4',
    this.fileHash = '',
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final List<String> pages;
  final String pdfPath;
  final String ocrText;
  final List<String> tags;
  final String folder;
  final bool isFavorite;
  final DateTime? trashedAt;
  final DateTime? updatedAt;
  final int editRevision;
  final String paperSizeId;
  final String fileHash;

  int get pageCount => pages.length;
  bool get isImportedPdf => pages.isEmpty;
  bool get isTrashed => trashedAt != null;
  DateTime get modifiedAt => updatedAt ?? createdAt;

  DocumentRecord copyWith({
    String? name,
    List<String>? pages,
    String? pdfPath,
    String? ocrText,
    List<String>? tags,
    String? folder,
    bool? isFavorite,
    DateTime? trashedAt,
    bool clearTrashedAt = false,
    DateTime? updatedAt,
    int? editRevision,
    String? paperSizeId,
    String? fileHash,
  }) {
    return DocumentRecord(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      pages: pages ?? this.pages,
      pdfPath: pdfPath ?? this.pdfPath,
      ocrText: ocrText ?? this.ocrText,
      tags: tags ?? this.tags,
      folder: folder ?? this.folder,
      isFavorite: isFavorite ?? this.isFavorite,
      trashedAt: clearTrashedAt ? null : (trashedAt ?? this.trashedAt),
      updatedAt: updatedAt ?? this.updatedAt,
      editRevision: editRevision ?? this.editRevision,
      paperSizeId: paperSizeId ?? this.paperSizeId,
      fileHash: fileHash ?? this.fileHash,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'pages': pages,
    'pdfPath': pdfPath,
    'ocrText': ocrText,
    'tags': tags,
    'folder': folder,
    'isFavorite': isFavorite,
    if (trashedAt != null) 'trashedAt': trashedAt!.toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    'editRevision': editRevision,
    'paperSizeId': paperSizeId,
    'fileHash': fileHash,
  };

  String toJsonString() => jsonEncode(toJson());

  factory DocumentRecord.fromJson(Map<String, dynamic> json) {
    return DocumentRecord(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      pages: List<String>.from(json['pages'] as List),
      pdfPath: json['pdfPath'] as String,
      ocrText: json['ocrText'] as String? ?? '',
      tags: List<String>.from(json['tags'] as List? ?? const []),
      folder: json['folder'] as String? ?? '',
      isFavorite: json['isFavorite'] as bool? ?? false,
      trashedAt: json['trashedAt'] == null
          ? null
          : DateTime.tryParse(json['trashedAt'] as String),
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.tryParse(json['updatedAt'] as String),
      editRevision: (json['editRevision'] as num?)?.toInt() ?? 0,
      paperSizeId: json['paperSizeId'] as String? ?? 'a4',
      fileHash: json['fileHash'] as String? ?? '',
    );
  }
}
