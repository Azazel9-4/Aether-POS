import 'package:isar/isar.dart';

part 'shop_config.g.dart';

@embedded
class FieldDefinition {
  String label = ""; 
  String type = "text"; 
  List<String> options =[]; 
  String? categoryFilter; 
  
  // NEW: Layout Control!
  bool isHalfWidth = false; // true = side-by-side, false = full width row
}

@embedded
class StoredPalette {
  String id = '';
  String name = '';
  int darkPrimary = 0xFF1A1A2E;
  int darkSecondary = 0xFF16213E;
  int darkAccent = 0xFFE94560;
  int lightPrimary = 0xFFF5F4FF;
  int lightSecondary = 0xFFE8E6FF;
  int lightAccent = 0xFFE94560;
}

@embedded
class StoredFormField {
  String id = '';
  String label = '';
  int typeIndex = 0; // FieldType.index
  bool isHalf = false;
  List<String> options = [];
}

@collection
class ShopConfig {
  Id id = Isar.autoIncrement; 
  @Index()
  String? tenantId; 
  bool isActivated = false; 
  String? activationCode;
  String? storePasskey;
  bool isCurrent = false; // 👈 which tenant is active right now


  // --- 1. BRANDING & THEME ---
  String shopName = "My POS Store";
  String? logoPath; // Path to the local image file
  int primaryColorValue = 0xFF6200EE; // Default Purple
  bool isDarkMode = true;

  // Add these 3 new fields
  String fontFamily = 'Default';
  int fontColorValue = 0xFFFFFFFF;
  String activePaletteId = '';
  List<StoredPalette> customPalettes = [];

  // --- 2. THE FORM BUILDER ---
  List<FieldDefinition> productFormTemplate =[];
  List<StoredFormField> productFormFields = [];
}