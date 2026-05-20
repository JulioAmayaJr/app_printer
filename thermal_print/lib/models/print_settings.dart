import 'dart:convert';

enum PaperWidth { mm58, mm80 }

enum FontScale { x1, x1_5, x2 }

extension PaperWidthExt on PaperWidth {
  int get dots => this == PaperWidth.mm58 ? 384 : 576;
  String get label => this == PaperWidth.mm58 ? '58mm' : '80mm';
}

extension FontScaleExt on FontScale {
  double get value {
    switch (this) {
      case FontScale.x1:
        return 1.0;
      case FontScale.x1_5:
        return 1.5;
      case FontScale.x2:
        return 2.0;
    }
  }

  String get label => '${value}x';
}

class PrintSettings {
  final PaperWidth paperWidth;
  final int copies;
  final double marginTopMm;
  final double marginBottomMm;
  final double marginLeftMm;
  final double marginRightMm;
  final FontScale fontScale;
  final bool autoCut;
  final bool autoPrint;

  const PrintSettings({
    this.paperWidth = PaperWidth.mm80,
    this.copies = 1,
    this.marginTopMm = 0,
    this.marginBottomMm = 5,
    this.marginLeftMm = 0,
    this.marginRightMm = 0,
    this.fontScale = FontScale.x1,
    this.autoCut = true,
    this.autoPrint = true,
  });

  PrintSettings copyWith({
    PaperWidth? paperWidth,
    int? copies,
    double? marginTopMm,
    double? marginBottomMm,
    double? marginLeftMm,
    double? marginRightMm,
    FontScale? fontScale,
    bool? autoCut,
    bool? autoPrint,
  }) {
    return PrintSettings(
      paperWidth: paperWidth ?? this.paperWidth,
      copies: copies ?? this.copies,
      marginTopMm: marginTopMm ?? this.marginTopMm,
      marginBottomMm: marginBottomMm ?? this.marginBottomMm,
      marginLeftMm: marginLeftMm ?? this.marginLeftMm,
      marginRightMm: marginRightMm ?? this.marginRightMm,
      fontScale: fontScale ?? this.fontScale,
      autoCut: autoCut ?? this.autoCut,
      autoPrint: autoPrint ?? this.autoPrint,
    );
  }

  Map<String, dynamic> toJson() => {
        'paperWidth': paperWidth.name,
        'copies': copies,
        'marginTopMm': marginTopMm,
        'marginBottomMm': marginBottomMm,
        'marginLeftMm': marginLeftMm,
        'marginRightMm': marginRightMm,
        'fontScale': fontScale.name,
        'autoCut': autoCut,
        'autoPrint': autoPrint,
      };

  factory PrintSettings.fromJson(Map<String, dynamic> json) => PrintSettings(
        paperWidth: PaperWidth.values.firstWhere(
          (e) => e.name == json['paperWidth'],
          orElse: () => PaperWidth.mm80,
        ),
        copies: json['copies'] as int? ?? 1,
        marginTopMm: (json['marginTopMm'] as num?)?.toDouble() ?? 0,
        marginBottomMm: (json['marginBottomMm'] as num?)?.toDouble() ?? 5,
        marginLeftMm: (json['marginLeftMm'] as num?)?.toDouble() ?? 0,
        marginRightMm: (json['marginRightMm'] as num?)?.toDouble() ?? 0,
        fontScale: FontScale.values.firstWhere(
          (e) => e.name == json['fontScale'],
          orElse: () => FontScale.x1,
        ),
        autoCut: json['autoCut'] as bool? ?? true,
        autoPrint: json['autoPrint'] as bool? ?? true,
      );

  String toJsonString() => jsonEncode(toJson());

  factory PrintSettings.fromJsonString(String s) =>
      PrintSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
