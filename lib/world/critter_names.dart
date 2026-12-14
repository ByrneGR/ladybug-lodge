import 'dart:math';

import 'critters.dart';

/// A name for a new hatchling of [type], from its kind's
/// [CritterType.names] (its own name if it has none), skipping any in
/// [taken] (ignoring case) while others are left. [except] is skipped too,
/// so asking for another always changes it. After v1's
/// `suggestCritterName`.
String suggestName(
  CritterType type, {
  Iterable<String> taken = const [],
  String? except,
  Random? random,
}) {
  final names = type.names.isEmpty ? [type.name] : type.names;
  final used = {
    for (final name in taken) name.trim().toLowerCase(),
    if (except != null) except.trim().toLowerCase(),
  };
  final fresh = [
    for (final name in names)
      if (!used.contains(name.toLowerCase())) name,
  ];
  final others = [
    for (final name in names)
      if (name != except) name,
  ];
  final pool = fresh.isNotEmpty
      ? fresh
      : others.isNotEmpty
      ? others
      : names;
  return pool[(random ?? Random()).nextInt(pool.length)];
}
