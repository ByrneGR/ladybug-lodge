import '../world/milestones.dart';
import 'demo.dart';
import 'raking_demo.dart';

/// The demo that helps with [milestone], or null: its help card then has a
/// See demo button.
Demo? demoFor(Milestone? milestone) => switch (milestone) {
  Milestone.rake || Milestone.bullseye => rakingDemo,
  _ => null,
};
