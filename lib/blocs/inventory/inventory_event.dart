import 'package:equatable/equatable.dart';
import '../../models/product.dart';
import '../../models/form_field.dart'; // ── ADD THIS IMPORT

abstract class InventoryEvent extends Equatable {
  const InventoryEvent();
  @override List<Object?> get props =>[];
}

class LoadInventory extends InventoryEvent {
  const LoadInventory();
}

class AddProduct extends InventoryEvent {
  final Product product;
  const AddProduct(this.product);
  @override List<Object?> get props => [product];
}

class UpdateProduct extends InventoryEvent {
  final Product product;
  const UpdateProduct(this.product);
  @override List<Object?> get props => [product];
}

class DeleteProduct extends InventoryEvent {
  final int productId;
  const DeleteProduct(this.productId);
  @override List<Object?> get props => [productId];
}

class SearchInventory extends InventoryEvent {
  final String query;
  const SearchInventory(this.query);
  @override List<Object?> get props => [query];
}

// ── ADDED EVENT FOR FORM BUILDER ──
class UpdateCustomFields extends InventoryEvent {
  final List<FormFields> customFields;
  const UpdateCustomFields(this.customFields);
  @override List<Object?> get props => [customFields];
}