import 'package:flutter/material.dart';

import '../family/person_setup.dart';

/// S-04 first login ("sign up"): name, age, gender, phone and consent, then a photo (PRD F-01, D-15, D-52, D-109).
class ProfileSetupScreen extends StatelessWidget {
  const ProfileSetupScreen({super.key});

  @override
  Widget build(BuildContext context) => const PersonSetup(me: true);
}
