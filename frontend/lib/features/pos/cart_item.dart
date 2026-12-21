class CartItem {
  final String? productId;
  final String name;
  final double price;
  final double costPrice;
  final double? maxStock;
  int quantity;

  CartItem({
    this.productId,
    required this.name,
    required this.price,
    this.costPrice = 0.0,
    this.maxStock,
    required this.quantity,
  });

  double get subtotal => price * quantity;
  double get profit => (price - costPrice) * quantity;
}
