import 'package:flutter/widgets.dart';

/// Public entry gate: browsing the SMART MIND app does not require
/// a phone number, account registration, or an active subscription.
/// Privileged actions remain protected by their own backend authorization.
class RegistrationGate extends StatelessWidget {
  const RegistrationGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
