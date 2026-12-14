import 'package:flutter/material.dart';

import 'home_constants.dart';

class HowItWorksStrip extends StatelessWidget {
  const HowItWorksStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HOW IT WORKS',
            style: TextStyle(
              color: HomeColors.primary,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'A simpler way to get tested',
            style: TextStyle(
              color: HomeColors.navy,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: _ProcessStep(
                  number: '01',
                  accentColor: HomeColors.primary,
                  accentSoft: HomeColors.primarySoft,
                  title: 'Choose a test',
                  description: 'Book online',
                ),
              ),
              _connector(),
              const Expanded(
                child: _ProcessStep(
                  number: '02',
                  accentColor: HomeColors.secondary,
                  accentSoft: HomeColors.secondarySoft,
                  title: 'Sample collection',
                  description: 'At your doorstep',
                ),
              ),
              _connector(),
              const Expanded(
                child: _ProcessStep(
                  number: '03',
                  accentColor: HomeColors.accent,
                  accentSoft: HomeColors.accentSoft,
                  title: 'Get your report',
                  description: 'View it in the app',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _connector() {
    return Padding(
      padding: const EdgeInsets.only(top: 13),
      child: SizedBox(
        width: 17,
        child: Container(
          height: 1,
          color: HomeColors.border,
        ),
      ),
    );
  }
}

class _ProcessStep extends StatelessWidget {
  const _ProcessStep({
    required this.number,
    required this.accentColor,
    required this.accentSoft,
    required this.title,
    required this.description,
  });

  final String number;
  final Color accentColor;
  final Color accentSoft;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step $number: $title. $description.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 27,
            height: 27,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: accentSoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: const TextStyle(
                color: accentColor,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: HomeColors.textPrimary,
              fontSize: 11.2,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: HomeColors.textSecondary,
              fontSize: 10,
              height: 1.25,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
