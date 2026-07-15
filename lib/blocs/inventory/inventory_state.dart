import 'package:equatable/equatable.dart';
import '../../models/product.dart';
import '../../models/form_field.dart'; // ── ADD THIS IMPORT

abstract class InventoryState extends Equatable {
  const InventoryState();
  @override List<Object?> get props =>[];
}

class InventoryInitial extends InventoryState {
  const InventoryInitial();
}

class InventoryLoaded extends InventoryState {
  final List<Product> products;
  final List<FormFields> customFields; // ── ADDED FIELD

  const InventoryLoaded(this.products, this.customFields);

  @override 
  List<Object?> get props => [products, customFields];
}