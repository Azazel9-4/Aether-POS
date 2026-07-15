// lib/models/form_field.dart

enum FieldType { text, number, barcode, toggle, dropdown, multiline }

class FormFields {
  final String id;
  String label;
  FieldType type;
  bool isHalf;
  List<String> options;

  FormFields({
    required this.id,
    this.label = '',
    this.type = FieldType.text,
    this.isHalf = false,
    this.options = const [],
  });

  // Default fields — Category has NO preset options (user defines them in Form Builder)
  static List<FormFields> get defaults => [];
    //FormFields(id: '1', label: 'Barcode',          type: FieldType.barcode,   isHalf: true),
    //FormFields(id: '2', label: 'Category',          type: FieldType.dropdown,  isHalf: true,
        //options: []), // ── No defaults; user adds options in Form Builder
    //FormFields(id: '3', label: 'Requires ID Check', type: FieldType.toggle,    isHalf: false),


  /// Deep-copy helper so the bloc can safely clone the list
  FormFields copyWith({
    String? id,
    String? label,
    FieldType? type,
    bool? isHalf,
    List<String>? options,
  }) =>
      FormFields(
        id:      id      ?? this.id,
        label:   label   ?? this.label,
        type:    type    ?? this.type,
        isHalf:  isHalf  ?? this.isHalf,
        options: options ?? List.from(this.options),
      );
}