// Example go_router configuration for a simple e-commerce app.
// Run: dart run build_runner build
// Output: route_map.md

class CheckoutArgs {
  final String cartId;
  final bool expressShipping;
  CheckoutArgs({required this.cartId, required this.expressShipping});
}

class ProductFilterArgs {
  final String? category;
  final double? maxPrice;
  ProductFilterArgs({this.category, this.maxPrice});
}

class AppRouter {
  // Path constants
  static const home = '/';
  static const products = '/products';
  static const productDetail = '/products/:id';
  static const cart = '/cart';
  static const checkout = '/checkout';
  static const orders = '/orders';
  static const orderDetail = '/orders/:orderId';
  static const profile = '/profile';
  static const login = '/login';
  static const register = '/register';
  static const adminDashboard = '/admin';
  static const adminProducts = '/admin/products';
  static const adminOrders = '/admin/orders';

  // Access-level lists
  static const publicRoutes = [home, products, productDetail, login, register];
  static const adminRoutes = [adminDashboard, adminProducts, adminOrders];

  // GoRouter instance (parsed statically — no runtime reflection needed)
  static final routes = [
    GoRoute(
      path: home,
      name: 'home',
      builder: (context, state) => const HomePage(),
    ),
    GoRoute(
      path: '/products',
      name: 'products',
      builder: (context, state) {
        final args = state.extra as ProductFilterArgs?;
        return ProductsPage(filter: args);
      },
      routes: [
        GoRoute(
          path: ':id',
          name: 'productDetail',
          builder: (context, state) =>
              ProductDetailPage(id: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: '/cart',
      name: 'cart',
      builder: (context, state) => const CartPage(),
    ),
    GoRoute(
      path: '/checkout',
      name: 'checkout',
      builder: (context, state) {
        final args = state.extra as CheckoutArgs;
        return CheckoutPage(args: args);
      },
    ),
    GoRoute(
      path: '/orders',
      name: 'orders',
      builder: (context, state) {
        final filter = state.queryParameters['status'];
        return OrdersPage(statusFilter: filter);
      },
      routes: [
        GoRoute(
          path: ':orderId',
          name: 'orderDetail',
          builder: (context, state) =>
              OrderDetailPage(id: state.pathParameters['orderId']!),
        ),
      ],
    ),
    GoRoute(
      path: '/profile',
      name: 'profile',
      builder: (context, state) => const ProfilePage(),
    ),
    GoRoute(
      path: '/login',
      name: 'login',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/register',
      name: 'register',
      builder: (context, state) => const RegisterPage(),
    ),
    GoRoute(
      path: '/admin',
      name: 'adminDashboard',
      builder: (context, state) => const AdminDashboardPage(),
      routes: [
        GoRoute(
          path: 'products',
          name: 'adminProducts',
          builder: (context, state) {
            final search = state.queryParameters['q'];
            return AdminProductsPage(search: search);
          },
        ),
        GoRoute(
          path: 'orders',
          name: 'adminOrders',
          builder: (context, state) {
            final status = state.queryParameters['status'];
            final page = state.queryParameters['page'];
            return AdminOrdersPage(status: status, page: page);
          },
        ),
      ],
    ),
  ];
}

// Placeholder widget classes (not real — just so the router file is valid Dart)
class GoRoute {
  final String path;
  final String? name;
  final dynamic Function(dynamic, dynamic) builder;
  final List<GoRoute> routes;
  const GoRoute(
      {required this.path,
      this.name,
      required this.builder,
      this.routes = const []});
}

class HomePage {
  const HomePage();
}

class ProductsPage {
  const ProductsPage({dynamic filter});
}

class ProductDetailPage {
  const ProductDetailPage({required String id});
}

class CartPage {
  const CartPage();
}

class CheckoutPage {
  const CheckoutPage({required CheckoutArgs args});
}

class OrdersPage {
  const OrdersPage({String? statusFilter});
}

class OrderDetailPage {
  const OrderDetailPage({required String id});
}

class ProfilePage {
  const ProfilePage();
}

class LoginPage {
  const LoginPage();
}

class RegisterPage {
  const RegisterPage();
}

class AdminDashboardPage {
  const AdminDashboardPage();
}

class AdminProductsPage {
  const AdminProductsPage({String? search});
}

class AdminOrdersPage {
  const AdminOrdersPage({String? status, String? page});
}
