import 'package:flutter/material.dart';

Widget buildAnswerButton(int answer, VoidCallback onPressed) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      final screenWidth = MediaQuery.of(context).size.width;
      final scale = screenWidth / 360;
      final adjustedScale = screenWidth > 600 ? scale.clamp(0.8, 1.5) : scale;
      final isTablet = screenWidth > 600;

      final buttonWidth = isTablet ? screenWidth * 0.5 : 100 * adjustedScale;
      final buttonHeight = isTablet ? screenWidth * 0.15 : 50 * adjustedScale;
      final fontSize = isTablet ? screenWidth * 0.05 : 18 * adjustedScale;

      return SizedBox(
        width: buttonWidth.clamp(80, 300),
        height: buttonHeight.clamp(40, 100),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.colorScheme.secondary,
            foregroundColor: theme.colorScheme.onSecondary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12 * adjustedScale),
            ),
            elevation: 4,
          ),
          child: Text(
            answer.toString(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: fontSize.clamp(16, 28),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    },
  );
}
