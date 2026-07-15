import 'package:isar/isar.dart';

part 'product.g.dart'; 

@embedded
class ProductAttribute {
  String key = "";     
  String value = "";   
}

@collection
class Product {
  Id id = Isar.autoIncrement; // The Local Offline ID (int)
  @Index()
  String? tenantId; // <-- ADDED FOR MULTI-TENANCY

  @Index()
  String? cloudId; 

  String name = "";
  String category = "General";
  double price = 0.0;
  
  // --- NEW FIELDS FOR THE UI ---
  int stock = 99; 
  List<int>? imageBytes; // Isar stores Uint8List images as List<int>
  
  List<ProductAttribute> customAttributes =[];

  // --- HELPER FOR CLAUDE'S UI ---
  // @ignore tells Isar not to save this to the database, it's just a helper for the UI!
  @ignore
  Map<String, String> get customFields {
    return { for (var attr in customAttributes) attr.key : attr.value };
  }

  // --- THE TWO-WAY SYNC ENGINE ---
  bool isSynced = false; 
  bool isDeleted = false; 
  DateTime lastModified = DateTime.now(); 
}