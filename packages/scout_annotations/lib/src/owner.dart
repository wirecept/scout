/// Declares ownership of a screen, service, or feature module.
///
/// Useful when the owner differs from the default team, or when you want
/// to express ownership without a full `@Capability` annotation.
/// `scout diff` uses owner information to notify the right team when a
/// breaking change is detected.
///
/// ```dart
/// @Owner('payments-team')
/// class CheckoutScreen extends StatelessWidget { ... }
/// ```
class Owner {
  /// Team or individual identifier (e.g. 'payments-team', 'alice@example.com').
  final String value;

  const Owner(this.value);
}
