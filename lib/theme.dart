import 'package:flutter/material.dart';

/// Strong red for low stock, out of stock and negative profit.
/// Slightly brighter in dark mode so it stays readable.
Color redOf(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFF5252)
    : const Color(0xFFD32F2F);

/// Soft red card background for things that need attention.
const kRedTint = Color(0x1AD32F2F);
