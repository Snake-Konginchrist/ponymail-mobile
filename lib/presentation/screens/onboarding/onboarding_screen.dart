import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/extensions/build_context_x.dart';

import '../../widgets/pony_mark.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              const PonyMark(size: 88),
              const SizedBox(height: 28),
              Text(
                context.l10n.onboardingTitle,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.l10n.onboardingSubtitle,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => context.go('/settings/accounts/new'),
                  child: Text(context.l10n.continueToInbox),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
